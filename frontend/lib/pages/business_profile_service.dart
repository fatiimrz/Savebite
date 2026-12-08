import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


/// Business data service — fetches from Supabase, caches in memory.
class BusinessProfileService extends ChangeNotifier {
  // ── Singleton ──
  static final BusinessProfileService _instance = BusinessProfileService._();
  factory BusinessProfileService() => _instance;
  BusinessProfileService._();

  

  // ─────────────────────── PROFILE ───────────────────────

  final Map<String, dynamic> _profile = {};

  Map<String, dynamic> get profile => Map.unmodifiable(_profile);

  Future<bool> updateField(String field, dynamic value) async {
    try {
      _profile[field] = value;
      _profile['updated_at'] = DateTime.now().toIso8601String();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error updating field $field: $e');
      return false;
    }
  }

  Future<bool> updateHours(Map<String, dynamic> hours) async {
    try {
      _profile['business_hours'] = hours;
      _profile['updated_at'] = DateTime.now().toIso8601String();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error updating hours: $e');
      return false;
    }
  }

  // ─────────────────────── LISTINGS ───────────────────────

  final List<Map<String, dynamic>> _listings = [];

  List<Map<String, dynamic>> get listings =>
      List<Map<String, dynamic>>.from(_listings);

  /// Load profile and listings from Supabase for the current business user.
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
      _profile['address'] = business['address'];
      _profile['phone'] = business['phone'];
      _profile['description'] = business['description'];
      _profile['first_name'] = business['first_name'];
      _profile['last_name'] = business['last_name'];
      
      _profile['category'] = business['category'];
      if (business['business_hours'] != null) {
        _profile['business_hours'] = business['business_hours'];
      }

      final businessId = business['business_id'] as String;

      final rows = await Supabase.instance.client
          .from('business_listings')
          .select('*')
          .eq('business_id', businessId)
          .order('created_at', ascending: false);

      _listings.clear();
      for (final row in rows) {
        _listings.add({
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
          'status': (row['is_available'] == true) ? 'active' : 'inactive',
          'created_at': row['created_at'] ?? '',
          'updated_at': row['updated_at'] ?? '',
        });
      }
      
      debugPrint('Loaded ${_listings.length} listings from Supabase');
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading listings: $e');
    }
  }

  /// Add a new listing and return its generated ID.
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

  /// Update an existing listing by ID.
  void updateListing(String id, Map<String, dynamic> updates) {
    final index = _listings.indexWhere((l) => l['id'] == id);
    if (index != -1) {
      _listings[index].addAll(updates);
      _listings[index]['updated_at'] = DateTime.now().toIso8601String();
      notifyListeners();
    }
  }

  /// Delete a listing by ID.
  void deleteListing(String id) {
    _listings.removeWhere((l) => l['id'] == id);
    notifyListeners();
  }

  /// Get one listing by ID.
  Map<String, dynamic>? getListingById(String id) {
    try {
      return _listings.firstWhere((l) => l['id'] == id);
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────── DRAFTS ───────────────────────
  

  final List<Map<String, dynamic>> _drafts = [];

  List<Map<String, dynamic>> get drafts =>
      List<Map<String, dynamic>>.from(_drafts);

  /// Save a new draft or update an existing one.
  String saveDraft(Map<String, dynamic> draft) {
    final id = draft['id'] ?? 'draft-${DateTime.now().millisecondsSinceEpoch}';
    draft['id'] = id;
    draft['is_draft'] = true;
    draft['updated_at'] = DateTime.now().toIso8601String();
    draft['created_at'] ??= DateTime.now().toIso8601String();

    final existing = _drafts.indexWhere((d) => d['id'] == id);
    if (existing != -1) {
      _drafts[existing] = draft;
    } else {
      _drafts.insert(0, draft);
    }
    notifyListeners();
    return id;
  }

  /// Delete a draft by ID.
  void deleteDraft(String id) {
    _drafts.removeWhere((d) => d['id'] == id);
    notifyListeners();
  }

  /// Publish a draft — moves it to listings and removes from drafts.
  String publishDraft(String draftId) {
    final index = _drafts.indexWhere((d) => d['id'] == draftId);
    if (index == -1) return '';
    final draft = Map<String, dynamic>.from(_drafts[index]);
    draft.remove('is_draft');
    draft['id'] = 'lst-${DateTime.now().millisecondsSinceEpoch}';
    draft['status'] = 'active';
    draft['created_at'] = DateTime.now().toIso8601String();
    draft['updated_at'] = draft['created_at'];
    _listings.insert(0, draft);
    _drafts.removeAt(index);
    notifyListeners();
    return draft['id'].toString();
  }

  // ─────────────────────── ORDERS ───────────────────────

  final List<Map<String, dynamic>> _orders = [];

  List<Map<String, dynamic>> get orders =>
      List<Map<String, dynamic>>.from(_orders);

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

  Map<String, dynamic>? verifyPickup(String code) {
    final index = _orders.indexWhere((o) =>
        (o['qr_code'] == code || o['order_number'] == code) &&
        (o['status'] == 'pending' || o['status'] == 'confirmed'));
    if (index == -1) return null;
    _orders[index]['status'] = 'picked_up';
    _orders[index]['updated_at'] = DateTime.now().toIso8601String();
    notifyListeners();
    return _orders[index];
  }
}
