import 'customer_reviews_service.dart';
import 'package:flutter/foundation.dart';

import 'profile_image.dart';
import 'delete_business_listing.dart';
import 'upload_image.dart';
import 'create_business_listing.dart';
import 'listing_time.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';

//Written by Vincent Nguyen 
//Based on Kims format time in food detail page
//Turns HH:MM:SS into standard time such as 9:00 PM
String _formatPickupEnd(String time) {
  final text = time.trim().toUpperCase();
  final match = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM)?$')
      .firstMatch(text);
  if (match == null) {
    return time;
  }

  final hr = int.parse(match.group(1)!);
  final min = match.group(2)!;
  final period = match.group(3);

  if (period != null) {
    return '$hr:$min $period';
  }

  String suffix = 'AM';
  if (hr >= 12) {
    suffix = 'PM';
  }
  int shown = hr % 12;
  if (shown == 0) {
    shown = 12;
  }
  return '$shown:$min $suffix';
}

// Business data service — fetches from Supabase, caches in memory.
class BusinessProfileService extends ChangeNotifier {
  // ── Singleton ──
  static final BusinessProfileService _instance = BusinessProfileService._();
  factory BusinessProfileService() => _instance;
  BusinessProfileService._();


  // ─────────────────────── PROFILE ───────────────────────

  final Map<String, dynamic> _profile = {};

  Map<String, dynamic> get profile => Map.unmodifiable(_profile);
  //Edited by Vincent Nguyen
  //Added first name and last name
  static const _columns = {
    'business_name': 'business_name',
    'first_name': 'first_name',
    'last_name': 'last_name',
    'address': 'location',
    'phone': 'phone_number',
    'description': 'description',
    'cuisine_type': 'categories',
    'category': 'categories',
    'business_hours': 'business_hours',
  };

  Future<bool> updateField(String field, dynamic value) async {
    final column = _columns[field];
    final business_id = _profile['business_id'];

    if (column == null || business_id == null) {
      return false;
    }

    try {
      final response = await Supabase.instance.client
          .from('businesses')
          .update({column: value})
          .eq('business_id', business_id)
          .select();

      if (response.isEmpty) {
        return false;
      }

      _profile[field] = value;
      _profile['updated_at'] = DateTime.now().toIso8601String();
      notifyListeners();
      return true;
    } catch (error) {
      print('error $error');
      return false;
    }
  }

  Future<bool> updateHours(Map<String, dynamic> hours) {
    return updateField('business_hours', hours);
  }

  //Written by Vincent Nguyen 
  //Business can now edit their profile and it will save their address and update their longitude and latitude now
  Future<bool> updateAddress(
    String address,
    double latitude,
    double longitude,
  ) async {
    final business_id = _profile['business_id'];

    if (business_id == null) {
      return false;
    }

    try {
      final response = await Supabase.instance.client
          .from('businesses')
          .update({
            'location': address,
            'latitude': latitude,
            'longitude': longitude,
          })
          .eq('business_id', business_id)
          .select();

      if (response.isEmpty) {
        return false;
      }

      _profile['address'] = address;
      _profile['latitude'] = latitude;
      _profile['longitude'] = longitude;
      _profile['updated_at'] = DateTime.now().toIso8601String();
      notifyListeners();
      return true;
    } catch (error) {
      print('error $error');
      return false;
    }
  }

  // ─────────────────────── LISTINGS ───────────────────────

  final List<Map<String, dynamic>> _listings = [];

  List<Map<String, dynamic>> get listings =>
      List<Map<String, dynamic>>.from(_listings);

  // Load profile and listings from Supabase for the current business user.
  // Edited by Vincent Nguyen 
  // Edited by Vincent Nguyen 
  //Added is_draft column, and profile picture
  Future<void> loadListings() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final business = await Supabase.instance.client
          .from('businesses')
          .select('*')
          .eq('firebase_uid', user.uid)
          .maybeSingle();

      if (business == null || business['business_id'] == null) return;

      // Auto-fill profile from Supabase business data
      _profile['business_name'] = business['business_name'];
      _profile['address'] = business['location']; // DB column is 'location'
      _profile['phone'] =
          business['phone_number']; // DB column is 'phone_number'
      _profile['description'] = business['description'];
      _profile['first_name'] = business['first_name'];
      _profile['last_name'] = business['last_name'];
      // DB column is 'categories'
      _profile['category'] = business['categories'];
      if (business['business_hours'] != null) {
        _profile['business_hours'] = business['business_hours'];
      }
      _profile['profile_image_url'] = business['profile_image_url'];
      _profile['is_approved'] = business['is_approved'] ?? false;

      final businessId = business['business_id'] as String;
      _profile['business_id'] = businessId;

      // Fetch latest approval action (for rejection reason display)
      try {
        final historyRes = await Supabase.instance.client
            .from('approval_history')
            .select('action, feedback')
            .eq('business_id', businessId)
            .order('created_at', ascending: false)
            .limit(1);
        if (historyRes.isNotEmpty) {
          _profile['approval_status'] =
              historyRes[0]['action']?.toString() ?? '';
          _profile['approval_feedback'] =
              historyRes[0]['feedback']?.toString() ?? '';
        }
      } catch (_) {
        // Non-critical — banner still works without it
      }

      final rows = await Supabase.instance.client
          .from('business_listings')
          .select('*')
          .eq('business_id', businessId)
          .order('created_at', ascending: false);

      _listings.clear();
      _drafts.clear();
      for (final row in rows) {
        final List<String> imageUrls = [];
        final multi_Urls = row['image_urls'];
        if (multi_Urls is List) {
          for (final url in multi_Urls) {
            imageUrls.add(url.toString());
          }
        }

        final item = {
          'id': row['listing_id']?.toString() ?? '',
          'title': row['title'] ?? '',
          'description': row['description'] ?? '',
          'original_price': (row['price'] as num?)?.toDouble(),
          'discount_price': (row['discounted_price'] as num?)?.toDouble(),
          'allergens': row['allergens'] ?? '',
          'ingredients': row['ingredients'] ?? '',
          'quantity': (row['quantity'] as num?)?.toInt() ?? 0,
          'category': row['category'] ?? '',
          'pickup_end': row['pickup_end_time'] ?? '',
          'image_url': row['image_url'] ?? '',
          'image_urls': imageUrls,
          'status': (row['is_available'] == true) ? 'active' : 'inactive',
          'is_available': (row['is_available'] == true),
          'is_draft': (row['is_draft'] == true),
          'is_hot_deal': (row['is_hot_deal'] == true),
          'hot_deal_started_at': row['hot_deal_started_at'],
          'hot_deal_percent': row['hot_deal_percent'],
          'dietary_tags': row['dietary_tags'] ?? [],
          'expires_at': row['expires_at'],
          'created_at': row['created_at'] ?? '',
          'updated_at': row['updated_at'] ?? '',
        };

        if (row['is_draft'] == true) {
          _drafts.add(item);
        } else {
          _listings.add(item);
        }
      }
      
      debugPrint(
        'Loaded ${_listings.length} listings + ${_drafts.length} drafts from Supabase',
      );
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading listings: $e');
    }
  }

  // Add a new listing and return its generated ID.
  String addListing(Map<String, dynamic> listing) {
    final id = listing['id'] ?? 'lst-${DateTime.now().millisecondsSinceEpoch}';
    listing['id'] = id;
    listing['status'] = listing['status'] ?? 'active';
    listing['created_at'] ??= DateTime.now().toIso8601String();
    listing['updated_at'] = listing['created_at'];
    _listings.insert(0, listing);
    notifyListeners();
    return id.toString();
  }

  // Update an existing listing by ID.
  void updateListing(String id, Map<String, dynamic> updates) {
    final index = _listings.indexWhere((l) => l['id'] == id);
    if (index != -1) {
      _listings[index].addAll(updates);
      _listings[index]['updated_at'] = DateTime.now().toIso8601String();
      notifyListeners();
    }
  }

  //Delete Listing
  //Written by Vincent Nguyen
  //Updated old deleteListing, so now it deletes from Supabase instead of memory
  Future<bool> deleteListing(String id) async {
    final listing = getListingById(id);
    if (listing == null) {
      return false;
    }

    final title = (listing['title'] ?? '').toString();
    final image_urls = List<String>.from(listing['image_urls'] ?? []);

    final success = await deleteBusinessListing(id, title, image_urls);

    if (success) {
      _listings.removeWhere((l) => l['id'] == id);
      notifyListeners();
    }
    return success;
  }

  // Get one listing by ID.
  Map<String, dynamic>? getListingById(String id) {
    try {
      return _listings.firstWhere((l) => l['id'] == id);
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────── DRAFTS ───────────────────────
  // Drafts are stored in Supabase with is_draft=true and loaded in loadListings().

  final List<Map<String, dynamic>> _drafts = [];

  List<Map<String, dynamic>> get drafts =>
      List<Map<String, dynamic>>.from(_drafts);

  // Save a new draft or update an existing one.
  // Persists to Supabase with is_draft=true.
  Future<String> saveDraft(Map<String, dynamic> draft) async {
    final id = draft['id'] ?? 'draft-${DateTime.now().millisecondsSinceEpoch}';
    draft['id'] = id;
    draft['is_draft'] = true;
    draft['updated_at'] = DateTime.now().toIso8601String();
    draft['created_at'] ??= DateTime.now().toIso8601String();

    // Update in-memory list immediately for UI responsiveness
    final existing = _drafts.indexWhere((d) => d['id'] == id);
    if (existing != -1) {
      _drafts[existing] = draft;
    } else {
      _drafts.insert(0, draft);
    }
    notifyListeners();

    // Persist to Supabase in background
    try {
      final businessId = (_profile['business_id'] ?? '').toString();
      if (businessId.isEmpty) return id;

      // Upload any in-memory image bytes to storage
      final List<String> imageUrls = List<String>.from(
        draft['image_urls'] ?? [],
      );
      final draftBytes = draft['draft_image_bytes'];
      if (draftBytes is List && imageUrls.isEmpty) {
        for (final b in draftBytes) {
          if (b is Uint8List) {
            final url = await upLoadListingImage(b, businessId, fileExt: 'jpg');
            if (url != null) imageUrls.add(url);
          }
        }
      }

      if (id.startsWith('draft-')) {
        // New draft — insert into Supabase
        final success = await createDraftListing(
          business_id: businessId,
          title: draft['title'] ?? '',
          image_urls: imageUrls,
          description: draft['description'] ?? '',
          price: (draft['original_price'] as num?)?.toDouble(),
          discounted_price: (draft['discount_price'] as num?)?.toDouble(),
          allergens: draft['allergens'] ?? '',
          ingredients: draft['ingredients'] ?? '',
          quantity: (draft['quantity'] as num?)?.toInt(),
          category: draft['category'] ?? 'Other',
          pickup_time: draft['pickup_end'] ?? '',
          is_hot_deal: draft['is_hot_deal'] == true,
          dietary_tags: List<String>.from(draft['dietary_tags'] ?? []),
        );
        if (success) {
          // Reload to get the real Supabase ID
          await loadListings();
        }
      } else {
        // Existing Supabase draft — update in place
        await Supabase.instance.client
            .from('business_listings')
            .update({
              'title': draft['title'] ?? '',
              'description': draft['description'] ?? '',
              'price': draft['original_price'],
              'discounted_price': draft['discount_price'],
              'allergens': draft['allergens'] ?? '',
              'ingredients': draft['ingredients'] ?? '',
              'quantity': (draft['quantity'] as num?)?.toInt() ?? 0,
              'category': draft['category'] ?? '',
              'pickup_end_time': draft['pickup_end'],
              'image_urls': imageUrls,
              'image_url': imageUrls.isNotEmpty ? imageUrls.first : '',
              'is_hot_deal': draft['is_hot_deal'] ?? false,
              'is_available': draft['is_available'] ?? false,
              'dietary_tags': draft['dietary_tags'] ?? [],
            })
            .eq('listing_id', id);
      }
    } catch (e) {
      debugPrint('Error saving draft to Supabase: $e');
    }

    return id;
  }

  // Delete a draft by ID. Also removes from Supabase if it has a real ID.
  Future<void> deleteDraft(String id) async {
    _drafts.removeWhere((d) => d['id'] == id);
    notifyListeners();

    // If it's a Supabase draft (not in-memory only), delete from DB
    if (!id.startsWith('draft-')) {
      try {
        await Supabase.instance.client
            .from('business_listings')
            .delete()
            .eq('listing_id', id);
      } catch (e) {
        debugPrint('Error deleting draft from Supabase: $e');
      }
    }
  }

  // Publish a draft — uploads images, inserts into Supabase, reloads listings.
  // Remove a draft from the local list immediately (before async publish).
  // Added by Fatima Raza 
  void removeDraftLocal(String draftId) {
    _drafts.removeWhere((d) => d['id'] == draftId);
    notifyListeners();
  }

  // Modified by Fatima Raza  — now updates existing Supabase draft row
  // instead of inserting a duplicate, and accepts optional savedDraft parameter.
  Future<bool> publishDraft(
    String draftId, {
    Map<String, dynamic>? savedDraft,
  }) async {
    Map<String, dynamic> draft;
    final index = _drafts.indexWhere((d) => d['id'] == draftId);
    if (index != -1) {
      draft = Map<String, dynamic>.from(_drafts[index]);
    } else if (savedDraft != null) {
      draft = Map<String, dynamic>.from(savedDraft);
    } else {
      return false;
    }

    final businessId = (_profile['business_id'] ?? '').toString();
    if (businessId.isEmpty) return false;

    // Check if business is approved before allowing publish
    try {
      final bizRow = await Supabase.instance.client
          .from('businesses')
          .select('is_approved')
          .eq('business_id', businessId)
          .maybeSingle();
      if (bizRow == null || bizRow['is_approved'] != true) {
        debugPrint('Business not approved — blocking publish');
        return false;
      }
    } catch (_) {
      // On any error checking approval, block to be safe
      debugPrint('Error checking approval status — blocking publish');
      return false;
    }

    // Upload draft image bytes to Supabase Storage
    final List<String> uploadedUrls = [];
    final draftBytes = draft['draft_image_bytes'];
    if (draftBytes is List) {
      for (final b in draftBytes) {
        if (b is Uint8List) {
          final url = await upLoadListingImage(b, businessId);
          if (url != null) uploadedUrls.add(url);
        }
      }
    }

    // Also keep any existing image URLs from the draft
    final existingUrls = draft['image_urls'];
    final List<String> allUrls = [];
    if (existingUrls is List) {
      for (final u in existingUrls) {
        allUrls.add(u.toString());
      }
    }
    allUrls.addAll(uploadedUrls);

    final firstImage = allUrls.isNotEmpty ? allUrls.first : '';

    final expiresAt = calcExpiresAt((draft['pickup_end'] ?? '').toString());
    final currentStart = draft['hot_deal_started_at']?.toString();

    bool isHotDeal = draft['is_hot_deal'] == true;

    if (isHotDeal) {
      final allowed = await canUseHotDeal(businessId, currentStart);
      if (!allowed) {
        isHotDeal = false;
      }
    }

    final hotDealStart = hotDealStartFor(isHotDeal, currentStart);

    String? startTime;
    final pickupEnd = (draft['pickup_end'] ?? '').toString();
    if (pickupEnd.isNotEmpty) {
      startTime = await businessOpenTimeToday(businessId, pickupEnd);
    }

    // Publish to Supabase — update existing draft row or insert new
    try {
      final draftId = draft['id']?.toString() ?? '';
      final isInMemory = draftId.startsWith('draft-');

      if (!isInMemory && draftId.isNotEmpty) {
        // Draft exists in Supabase — UPDATE the row to publish it
        await Supabase.instance.client
            .from('business_listings')
            .update({
              'image_url': firstImage,
              'image_urls': allUrls,
              'title': draft['title'] ?? '',
              'description': draft['description'] ?? '',
              'price': draft['original_price'],
              'discounted_price': draft['discount_price'],
              'allergens': draft['allergens'] ?? '',
              'ingredients': draft['ingredients'] ?? '',
              'quantity': draft['quantity'] ?? 0,
              'category': draft['category'] ?? 'Other',
              'pickup_end_time':
                  (draft['pickup_end'] ?? '').toString().isNotEmpty
                  ? draft['pickup_end']
                  : null,
              'pickup_start_time': startTime,
              'is_available': true,
              'is_draft': false,
              'is_hot_deal': isHotDeal,
              'hot_deal_started_at': hotDealStart,
              'expires_at': expiresAt,
            })
            .eq('listing_id', draftId);
      } else {
        // In-memory draft — INSERT new row
        await Supabase.instance.client.from('business_listings').insert({
          'business_id': businessId,
          'image_url': firstImage,
          'image_urls': allUrls,
          'title': draft['title'] ?? '',
          'description': draft['description'] ?? '',
          'price': draft['original_price'],
          'discounted_price': draft['discount_price'],
          'allergens': draft['allergens'] ?? '',
          'ingredients': draft['ingredients'] ?? '',
          'quantity': draft['quantity'] ?? 0,
          'category': draft['category'] ?? 'Other',
          'pickup_start_time': startTime,
          'pickup_end_time': (draft['pickup_end'] ?? '').toString().isNotEmpty
              ? draft['pickup_end']
              : null,
          'is_available': true,
          'is_draft': false,
          'is_hot_deal': isHotDeal,
          'hot_deal_started_at': hotDealStart,
          'expires_at': expiresAt,
        }).select();
      }

      // Remove from drafts (if not already removed by removeDraftLocal)
      if (index != -1 && index < _drafts.length) {
        _drafts.removeAt(index);
        notifyListeners();
      }

      // Reload from Supabase to get the real listing ID
      await loadListings();
      return true;
    } catch (e) {
      debugPrint('Error publishing draft: $e');
      return false;
    }
  }

  // ─────────────────────── ORDERS ───────────────────────

  final List<Map<String, dynamic>> _orders = [];

  List<Map<String, dynamic>> get orders =>
      List<Map<String, dynamic>>.from(_orders);

  // Fetch orders from Supabase for this business.
  // Joins order_items -> orders -> customers to get full order info.
  Future<void> loadOrders() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Get business_id from profile
    final businessId = _profile['business_id']?.toString() ?? '';
    if (businessId.isEmpty) {
      debugPrint('loadOrders: no business_id in profile');
      return;
    }

    try {
      // Query orders directly by business_id (the orders table has this column)
      final orderRows = await Supabase.instance.client
          .from('orders')
          .select(
            'order_id, customer_id, business_id, status, qr_code_token, created_at, completed_at',
          )
          .eq('business_id', businessId)
          .order('created_at', ascending: false);

      debugPrint(
        'loadOrders: fetched ${orderRows.length} orders for business $businessId',
      );

      if (orderRows.isEmpty) {
        _orders.clear();
        notifyListeners();
        return;
      }

      // Get order_items for each order
      final orderIds = orderRows
          .map((o) => o['order_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();

      final itemRows = await Supabase.instance.client
          .from('order_items')
          .select(
            'order_item_id, order_id, listing_id, quantity, price_at_time, listing_title',
          )
          .inFilter('order_id', orderIds);

      final Map<String, String> pickupEndByListing = {};
      final listingIds = itemRows
          .map((i) => i['listing_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      if (listingIds.isNotEmpty) {
        try {
          final listingRows = await Supabase.instance.client
              .from('business_listings')
              .select('listing_id, pickup_end_time')
              .inFilter('listing_id', listingIds);

          for (final l in listingRows) {
            pickupEndByListing[l['listing_id']?.toString() ?? ''] =
                l['pickup_end_time']?.toString() ?? '';
          }
        } catch (error) {
          print('error $error');
        }
      }

      // Group items by order_id
      final Map<String, List<Map<String, dynamic>>> itemsByOrder = {};
      for (final item in itemRows) {
        final oid = item['order_id']?.toString() ?? '';
        itemsByOrder.putIfAbsent(oid, () => []);
        itemsByOrder[oid]!.add(Map<String, dynamic>.from(item));
      }

      // Get customer info
      final customerIds = orderRows
          .map((o) => o['customer_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      Map<String, Map<String, dynamic>> customersMap = {};
      if (customerIds.isNotEmpty) {
        try {
          final customerRows = await Supabase.instance.client
              .from('customers')
              .select('customer_id, first_name, last_name, phone_number, email')
              .inFilter('customer_id', customerIds);

          for (final c in customerRows) {
            customersMap[c['customer_id']?.toString() ?? ''] =
                Map<String, dynamic>.from(c);
          }
        } catch (e) {
          debugPrint('loadOrders: could not fetch customers: $e');
        }
      }

      Set<String> reviewedIds = {};
      try {
        reviewedIds = await fetchReviewedOrders(orderIds);
      } catch (error) {
        print('error $error');
      }

      _orders.clear();

      for (final order in orderRows) {
        final orderId = order['order_id']?.toString() ?? '';
        final customerId = order['customer_id']?.toString() ?? '';
        final customer = customersMap[customerId];
        final firstName = customer?['first_name'] ?? '';
        final lastName = customer?['last_name'] ?? '';
        final customerName = '$firstName $lastName'.trim();

        final items = itemsByOrder[orderId] ?? [];
        final listingTitle = items.isNotEmpty
            ? (items.first['listing_title'] ?? '')
            : '';
        final listingId = items.isNotEmpty
            ? (items.first['listing_id']?.toString() ?? '')
            : '';

        final totalPrice = items.fold<double>(
          0,
          (sum, item) =>
              sum +
              ((item['price_at_time'] as num?)?.toDouble() ?? 0) *
                  ((item['quantity'] as num?)?.toInt() ?? 1),
        );

        String pickupText = 'N/A';
        final endRaw = pickupEndByListing[listingId];
        if (endRaw != null && endRaw.isNotEmpty) {
          pickupText = 'Pickup by ${_formatPickupEnd(endRaw)}';
        }

        final totalQty = items.fold<int>(
          0,
          (sum, item) => sum + ((item['quantity'] as num?)?.toInt() ?? 1),
        );

        _orders.add({
          'id': orderId,
          'order_number': 'ORD-$orderId',
          'listing_id': listingId,
          'listing_title': listingTitle,
          'customer_name': customerName.isNotEmpty ? customerName : 'Customer',
          'customer_phone': customer?['phone_number'] ?? '',
          'customer_email': customer?['email'] ?? '',
          'status': (order['status'] ?? 'pending').toString().toLowerCase(),
          'total_price': totalPrice > 0 ? totalPrice : null,
          'pickup_time': pickupText,
          'qr_code': order['qr_code_token'] ?? 'QR-$orderId',
          'created_at': order['created_at'] ?? '',
          'completed_at': order['completed_at'],
          'quantity': totalQty,
          'items': items,
          'customer_id': customerId,
          'reviewed': reviewedIds.contains(orderId),
        });
      }

      notifyListeners();
      debugPrint('Loaded ${_orders.length} orders from Supabase');
    } catch (e) {
      debugPrint('Error loading orders: $e');
    }
  }

  String addOrder({
    required String listingId,
    required String listingTitle,
    String? customerName,
    double? totalPrice,
    String? pickupTime,
  }) {
    final num = 'ORD-${DateTime.now().millisecondsSinceEpoch}';
    final qr = 'QR-${DateTime.now().millisecondsSinceEpoch}';
    final order = <String, dynamic>{
      'id': num,
      'order_number': num,
      'listing_id': listingId,
      'listing_title': listingTitle,
      'customer_name': customerName ?? 'Walk-in Customer',
      'status': 'pending',
      'total_price': totalPrice,
      'pickup_time': pickupTime ?? 'Today',
      'qr_code': qr,
      'created_at': DateTime.now().toIso8601String(),
    };
    _orders.insert(0, order);
    notifyListeners();
    return num;
  }

  // Update order status in Supabase and locally — Fatima Raza
  //
  // Regular status updates can only move a reserved order to ready for pickup.
  // Orders must be verified by QR code before they can be marked completed.
  Future<bool> updateOrderStatus(String orderId, String newStatus) async {
    // Orders must use QR verification before they can be marked completed.
    if (newStatus != 'ready_for_pickup') {
      debugPrint(
        'Status update blocked: use QR verification to complete an order.',
      );
      return false;
    }

    try {
      final updatedRows = await Supabase.instance.client
          .from('orders')
          .update({'status': newStatus})
          .eq('order_id', orderId)
          .eq('status', 'reserved')
          .select('order_id, status');

      if (updatedRows.isEmpty) {
        debugPrint(
          'Status update failed: no reserved order was updated. '
          'Check the order ID, current status, and Supabase permissions.',
        );
        return false;
      }

      final index = _orders.indexWhere(
        (o) => (o['order_id'] ?? o['id']).toString() == orderId,
      );

      if (index != -1) {
        _orders[index]['status'] = updatedRows.first['status'];
        notifyListeners();
      }

      debugPrint(
        'Order $orderId updated to ${updatedRows.first['status']} in Supabase.',
      );

      return true;
    } catch (e) {
      debugPrint('Error updating order status: $e');
      return false;
    }
  }

  // Verify a pickup using the order's QR code and mark it completed.
  // An order must already be ready_for_pickup before it can be completed.
  Future<Map<String, dynamic>?> verifyPickup(String code) async {
    final upper = code.trim().toUpperCase();
    final index = _orders.indexWhere((o) {
      final qr = (o['qr_code'] ?? o['qr_code_token'] ?? '').toString();
      final match =
          qr == code ||
          qr.toUpperCase() == upper ||
          (qr.length >= 8 &&
              upper.length >= 8 &&
              qr.substring(0, 8).toUpperCase() ==
                  upper.substring(0, 8).toUpperCase());
      return match && o['status'] == 'ready_for_pickup';
    });

    if (index == -1) {
      debugPrint(
        'QR verification failed: no ready-for-pickup order matches this code.',
      );
      return null;
    }

    final order = _orders[index];
    final orderId = (order['order_id'] ?? order['id'])?.toString();

    if (orderId == null || orderId.isEmpty) {
      throw Exception('Order ID is missing.');
    }

    try {
      final completedAt = DateTime.now().toUtc().toIso8601String();

      final updatedOrder = await Supabase.instance.client
          .from('orders')
          .update({'status': 'completed', 'completed_at': completedAt})
          .eq('order_id', orderId)
          .eq('status', 'ready_for_pickup')
          .select('order_id, status, completed_at')
          .maybeSingle();

      if (updatedOrder == null) {
        throw Exception(
          'No order was updated. It may no longer be ready for pickup, '
          'or Supabase permissions may prevent the update.',
        );
      }

      _orders[index]['status'] = updatedOrder['status'];
      _orders[index]['completed_at'] = updatedOrder['completed_at'];

      notifyListeners();

      debugPrint('Order $orderId verified and marked completed in Supabase.');

      return _orders[index];
    } catch (e) {
      debugPrint('Failed to verify pickup: $e');
      rethrow;
    }
  }

  //Written by Vincent Nguyen
  //uploads business profile pic and deletes the old image. First default image is a letter
  Future<bool> updateProfileImage(Uint8List bytes, String fileExt) async {
    final business_id = _profile['business_id'];
    if (business_id == null) {
      return false;
    }

    final newUrl = await uploadProfileImage(
      table: 'businesses',
      idCol: 'business_id',
      id: business_id.toString(),
      bytes: bytes,
      fileExt: fileExt,
      oldUrl: _profile['profile_image_url']?.toString(),
    );

    if (newUrl == null) {
      return false;
    }

    _profile['profile_image_url'] = newUrl;
    notifyListeners();
    return true;
  }

  Future<bool> deleteProfileImage() async {
    final business_id = _profile['business_id'];

    if (business_id == null) {
      return false;
    }

    final res = await removeProfileImage(
      table: 'businesses',
      idCol: 'business_id',
      id: business_id.toString(),
      oldUrl: _profile['profile_image_url']?.toString(),
    );

    if (res) {
      _profile['profile_image_url'] = null;
      notifyListeners();
    }
    return res;
  }

  // Written by Nahyun: Fetch public business details for Customer Store Detail Page.
  // Uses business_id instead of the currently signed-in user's Firebase UID.
  Future<Map<String, dynamic>?> fetchBusinessDetails(String businessId) async {
    try {
      final business = await Supabase.instance.client
          .from('businesses')
          .select(
            'business_id, business_name, profile_image_url, '
            'location, phone_number, description, '
            'categories, business_hours, latitude, longitude',
          )
          .eq('business_id', businessId)
          .maybeSingle();

      return business;
    } catch (error) {
      debugPrint('Error fetching business details: $error');
      rethrow;
    }
  }

  // Returns real order counts grouped by distance from this business.
  Future<Map<String, int>> loadOrderDistributionByArea() async {
    final businessId = _profile['business_id']?.toString();

    if (businessId == null || businessId.isEmpty) {
      return {};
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'get_order_distribution_by_area',
        params: {'p_business_id': businessId},
      );

      final distribution = <String, int>{};

      for (final row in response as List) {
        distribution[row['area'].toString()] = (row['count'] as num).toInt();
      }

      return distribution;
    } catch (e) {
      debugPrint('Error loading order distribution: $e');
      return {};
    }
  }
}
