import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminService {
  static final _supabase = Supabase.instance.client;

  /// Generate a simple UUID v4 string
  static String _generateUuid() {
    final rng = Random();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 1
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    final s = bytes.map(hex).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
  }

  // ── Admin email check (from Supabase admins table) ──
  static Future<bool> isAdmin(String email) async {
    try {
      final res = await _supabase
          .from('admins')
          .select('id')
          .eq('email', email.trim().toLowerCase())
          .maybeSingle();
      return res != null;
    } catch (_) {
      return false;
    }
  }

  // ── Gemini AI ──
  static const String _geminiKey =
      'AQ.Ab8RN6KO4Ji-YJkEqw3QacdohlXlwhyjSGcqmze5p5BIdKki4w';
  static const String _geminiModel = 'gemini-3.8-flash';

  static Future<String> askAI(
    String question,
    Map<String, dynamic> context,
  ) async {
    final url =
        'https://generativelanguage.googleapis.com/v1beta/models/$_geminiModel:generateContent?key=$_geminiKey';

    final systemPrompt =
        '''You are SaveBite's admin analytics assistant. You help the admin understand their business data.
Answer questions about the platform's performance, compare businesses, identify trends, and give actionable insights.
Keep answers concise (2-4 paragraphs max). Use numbers from the data provided. If the data doesn't contain enough info to answer, say so.

Here is the current platform data:
${jsonEncode(context)}''';

    try {
      final response = await http
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': '$systemPrompt\n\nQuestion: $question'},
                  ],
                },
              ],
              'generationConfig': {'temperature': 0.7, 'maxOutputTokens': 1024},
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text = data['candidates']?[0]?['content']?['parts']?[0]?['text'];
        return text ?? 'No response generated.';
      } else {
        return 'Error: Could not get AI response (${response.statusCode})';
      }
    } catch (e) {
      return 'Error connecting to AI: $e';
    }
  }

  // ── Dashboard Analytics ──

  static Future<int> getTotalBusinesses() async {
    final res = await _supabase
        .from('businesses')
        .select('business_id')
        .count(CountOption.exact);
    return res.count;
  }

  static Future<int> getTotalCustomers() async {
    final res = await _supabase
        .from('customers')
        .select('customer_id')
        .count(CountOption.exact);
    return res.count;
  }

  static Future<int> getTotalOrders() async {
    final res = await _supabase
        .from('orders')
        .select('order_id')
        .not('status', 'in', '(cancelled,canceled,no_show)')
        .count(CountOption.exact);
    return res.count;
  }

  static Future<int> getActiveListings() async {
    final res = await _supabase
        .from('business_listings')
        .select('listing_id')
        .eq('is_available', true)
        .count(CountOption.exact);
    return res.count;
  }

  // ── Business Analytics (comparison) ──

  static Future<List<Map<String, dynamic>>> getBusinessAnalytics() async {
    final businesses = await _supabase.from('businesses').select();
    final bizList = List<Map<String, dynamic>>.from(businesses);

    final orders = await _supabase.from('orders').select('*, order_items(*)');
    final orderList = List<Map<String, dynamic>>.from(orders);

    final listings = await _supabase.from('business_listings').select();
    final listingList = List<Map<String, dynamic>>.from(listings);

    List<Map<String, dynamic>> savedListings = [];
    try {
      final saved = await _supabase.from('customer_saved_listings').select();
      savedListings = List<Map<String, dynamic>>.from(saved);
    } catch (_) {}

    final List<Map<String, dynamic>> analytics = [];
    for (final biz in bizList) {
      final bid = biz['business_id']?.toString() ?? '';
      if (bid.isEmpty) continue;

      final bizOrders = orderList
          .where((o) => o['business_id']?.toString() == bid)
          .toList();
      final completedOrders = bizOrders
          .where((o) => o['status'] == 'completed')
          .toList();
      final totalOrders = bizOrders.length;

      double revenue = 0;
      int totalItems = 0;
      for (final order in bizOrders) {
        final items = order['order_items'] as List? ?? [];
        for (final item in items) {
          final price =
              (item['price_at_time'] ?? item['price_at_purchase'] ?? 0)
                  .toDouble();
          final int qty = ((item['quantity'] ?? 1) as num).toInt();
          revenue += price * qty;
          totalItems += qty;
        }
      }

      final bizListings = listingList
          .where((l) => l['business_id']?.toString() == bid)
          .toList();
      final activeListings = bizListings
          .where((l) => l['is_available'] == true)
          .length;

      final listingIds = bizListings
          .map((l) => l['listing_id']?.toString())
          .toSet();
      final savedCount = savedListings
          .where((s) => listingIds.contains(s['listing_id']?.toString()))
          .length;

      final completionRate = totalOrders > 0
          ? (completedOrders.length / totalOrders * 100).round()
          : 0;
      final avgOrderValue = totalOrders > 0 ? revenue / totalOrders : 0.0;

      analytics.add({
        'business_id': bid,
        'business_name': biz['business_name'] ?? 'Unknown',
        'email': biz['email'] ?? '',
        'total_orders': totalOrders,
        'completed_orders': completedOrders.length,
        'completion_rate': completionRate,
        'revenue': revenue,
        'avg_order_value': avgOrderValue,
        'total_listings': bizListings.length,
        'active_listings': activeListings,
        'total_items_sold': totalItems,
        'saved_count': savedCount,
      });
    }

    analytics.sort(
      (a, b) => (b['revenue'] as double).compareTo(a['revenue'] as double),
    );
    return analytics;
  }

  /// Build context object for AI queries
  static Future<Map<String, dynamic>> buildAIContext() async {
    final analytics = await getBusinessAnalytics();
    final statusBreakdown = await getOrderStatusBreakdown();
    final totalCustomers = await getTotalCustomers();

    return {
      'total_customers': totalCustomers,
      'total_businesses': analytics.length,
      'order_status_breakdown': statusBreakdown,
      'business_analytics': analytics
          .map(
            (a) => {
              'name': a['business_name'],
              'orders': a['total_orders'],
              'completed': a['completed_orders'],
              'completion_rate': '${a['completion_rate']}%',
              'revenue': '\$${(a['revenue'] as double).toStringAsFixed(2)}',
              'avg_order':
                  '\$${(a['avg_order_value'] as double).toStringAsFixed(2)}',
              'listings': a['total_listings'],
              'active_listings': a['active_listings'],
              'items_sold': a['total_items_sold'],
              'saves': a['saved_count'],
            },
          )
          .toList(),
    };
  }

  // ── Existing methods ──

  static Future<List<Map<String, dynamic>>> getAllBusinesses() async {
    final res = await _supabase
        .from('businesses')
        .select()
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<List<Map<String, dynamic>>> getAllCustomers() async {
    final res = await _supabase
        .from('customers')
        .select()
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<List<Map<String, dynamic>>> getAllOrders() async {
    final res = await _supabase
        .from('orders')
        .select('*, order_items(*)')
        .order('created_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<List<Map<String, dynamic>>> getAllListings() async {
    final res = await _supabase
        .from('business_listings')
        .select()
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<List<Map<String, dynamic>>> getTopBusinesses() async {
    final res = await _supabase
        .from('orders')
        .select('business_id')
        .not('status', 'in', '(cancelled,canceled,no_show)');
    final orders = List<Map<String, dynamic>>.from(res);
    final Map<String, int> counts = {};
    for (final o in orders) {
      final bid = o['business_id']?.toString() ?? '';
      if (bid.isNotEmpty) counts[bid] = (counts[bid] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(10).toList();
    final List<Map<String, dynamic>> result = [];
    for (final entry in top) {
      try {
        final biz = await _supabase
            .from('businesses')
            .select('business_name')
            .eq('business_id', entry.key)
            .maybeSingle();
        result.add({
          'business_id': entry.key,
          'business_name': biz?['business_name'] ?? 'Unknown',
          'order_count': entry.value,
        });
      } catch (_) {
        result.add({
          'business_id': entry.key,
          'business_name': 'Unknown',
          'order_count': entry.value,
        });
      }
    }
    return result;
  }

  static Future<List<Map<String, dynamic>>> getRecentActivity() async {
    final res = await _supabase
        .from('orders')
        .select('*, order_items(*)')
        .order('created_at', ascending: false)
        .limit(20);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<Map<String, int>> getOrderStatusBreakdown() async {
    final res = await _supabase.from('orders').select('status');
    final orders = List<Map<String, dynamic>>.from(res);
    final Map<String, int> breakdown = {};
    for (final o in orders) {
      final status = (o['status'] ?? 'unknown').toString();
      breakdown[status] = (breakdown[status] ?? 0) + 1;
    }
    return breakdown;
  }

  static Future<List<Map<String, dynamic>>> getAllFeedback() async {
    try {
      final res = await _supabase
          .from('customer_reviews')
          .select()
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res);
    } catch (_) {
      return [];
    }
  }

  static Future<void> updateBusinessApproval(
    String businessId,
    bool approved,
  ) async {
    await _supabase
        .from('businesses')
        .update({'is_approved': approved})
        .eq('business_id', businessId);
  }

  static Future<Map<String, List<Map<String, dynamic>>>>
  getListingsGroupedByBusiness() async {
    final listings = await getAllListings();
    final Set<String> bizIds = {};
    for (final l in listings) {
      final bid = l['business_id']?.toString() ?? '';
      if (bid.isNotEmpty) bizIds.add(bid);
    }
    final Map<String, Map<String, dynamic>> bizInfo = {};
    for (final bid in bizIds) {
      try {
        final biz = await _supabase
            .from('businesses')
            .select('business_name, location, profile_image_url')
            .eq('business_id', bid)
            .maybeSingle();
        bizInfo[bid] = {
          'business_name': biz?['business_name'] ?? 'Unknown Business',
          'location': biz?['location'] ?? '',
          'profile_image_url': biz?['profile_image_url'] ?? '',
        };
      } catch (_) {
        bizInfo[bid] = {
          'business_name': 'Unknown Business',
          'location': '',
          'profile_image_url': '',
        };
      }
    }
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final l in listings) {
      final bid = l['business_id']?.toString() ?? '';
      final info =
          bizInfo[bid] ??
          {
            'business_name': 'Unknown Business',
            'city': '',
            'state': '',
            'address': '',
          };
      final name = info['business_name'] as String;
      // Attach business info to each listing
      l['_biz_name'] = name;
      l['_biz_location'] = info['location'];
      l['_biz_profile_image'] = info['profile_image_url'];
      grouped.putIfAbsent(name, () => []);
      grouped[name]!.add(l);
    }
    return grouped;
  }

  static Future<void> deleteListing(String listingId, {String? reason}) async {
    // Get listing + business info before deleting
    String? businessId;
    String? listingTitle;
    try {
      final listing = await _supabase
          .from('business_listings')
          .select('business_id, title')
          .eq('listing_id', listingId)
          .maybeSingle();
      businessId = listing?['business_id']?.toString();
      listingTitle = listing?['title']?.toString() ?? 'Unknown listing';
    } catch (_) {}

    // Delete the listing
    await _supabase
        .from('business_listings')
        .delete()
        .eq('listing_id', listingId);

    // Create notification for the business if we have business_id
    if (businessId != null && businessId.isNotEmpty) {
      try {
        await _supabase.from('notifications').insert({
          'notification_id': _generateUuid(),
          'business_id': businessId,
          'type': 'listing_deleted',
          'title': 'Listing Removed by Admin',
          'message':
              'Your listing "$listingTitle" was removed by an admin.${reason != null && reason.isNotEmpty ? ' Reason: $reason' : ''}',
          'is_read': false,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
        print('[AdminService] Notification created for business $businessId');
      } catch (e) {
        print('[AdminService] Failed to create notification: $e');
      }
    }
  }

  /// Platform-wide weekly order activity for heatmap (5 time slots x 7 days)
  static Future<Map<String, dynamic>> getPlatformWeeklyActivity() async {
    final res = await _supabase
        .from('orders')
        .select('created_at, status')
        .not('status', 'in', '(cancelled,canceled,no_show)');
    final orders = List<Map<String, dynamic>>.from(res);

    final grid = List.generate(5, (_) => List.filled(7, 0));
    int totalOrders = 0;
    int peakVal = 0;
    String peakLabel = '';

    final timeLabels = ['6-9a', '9-12p', '12-3p', '3-6p', '6-9p'];
    final dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    for (final o in orders) {
      final raw = o['created_at'];
      if (raw == null) continue;
      try {
        final dt = DateTime.parse(raw.toString());
        final hour = dt.hour;
        int slot = -1;
        if (hour >= 6 && hour < 9)
          slot = 0;
        else if (hour >= 9 && hour < 12)
          slot = 1;
        else if (hour >= 12 && hour < 15)
          slot = 2;
        else if (hour >= 15 && hour < 18)
          slot = 3;
        else if (hour >= 18 && hour < 21)
          slot = 4;
        if (slot < 0) continue;

        final dayIdx = dt.weekday - 1;
        grid[slot][dayIdx]++;
        totalOrders++;

        if (grid[slot][dayIdx] > peakVal) {
          peakVal = grid[slot][dayIdx];
          peakLabel = '${dayLabels[dayIdx]} ${timeLabels[slot]}';
        }
      } catch (_) {}
    }

    return {
      'grid': grid,
      'totalOrders': totalOrders,
      'peakValue': peakVal,
      'peakLabel': peakLabel,
      'timeLabels': timeLabels,
      'dayLabels': dayLabels,
    };
  }

  /// Revenue breakdown by business for bar chart
  static Future<List<Map<String, dynamic>>> getRevenueByBusiness() async {
    final analytics = await getBusinessAnalytics();
    return analytics
        .map(
          (a) => {
            'name': a['business_name'] as String,
            'revenue': a['revenue'] as double,
          },
        )
        .toList();
  }

  // ── Approval Management ──

 
  /// Update business approval status with reason/feedback
  static Future<void> updateBusinessApprovalWithFeedback(
    String businessId,
    String status, // 'approved', 'rejected', 'pending', 'more_info'
    String? feedback,
  ) async {
    // Written by Jen: Set a 24-hour deletion deadline when a business is rejected.
    final rejectionDeletionAt = status == 'rejected'
        ? DateTime.now().toUtc().add(const Duration(hours: 24)).toIso8601String()
        : null;

    await _supabase
        .from('businesses')
        .update({
          'is_approved': status == 'approved',
          'rejection_deletion_at': rejectionDeletionAt,
        })
        .eq('business_id', businessId);

    // Log the approval action
    await _supabase.from('approval_history').insert({
      'business_id': businessId,
      'action': status,
      'feedback': feedback ?? '',
      'admin_email': '',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }


  /// Get approval history for a business (or all)
  static Future<List<Map<String, dynamic>>> getApprovalHistory({
    String? businessId,
  }) async {
    try {
      var query = _supabase
          .from('approval_history')
          .select()
          .order('created_at', ascending: false);
      if (businessId != null) {
        query = _supabase
            .from('approval_history')
            .select()
            .eq('business_id', businessId)
            .order('created_at', ascending: false);
      }
      final res = await query;
      final history = List<Map<String, dynamic>>.from(res);

      // Enrich each entry with business_name from businesses table
      for (var entry in history) {
        final bizId = entry['business_id']?.toString() ?? '';
        if (bizId.isNotEmpty) {
          try {
            final biz = await _supabase
                .from('businesses')
                .select('business_name')
                .eq('business_id', bizId)
                .maybeSingle();
            entry['business_name'] = biz?['business_name'] ?? 'Unknown';
          } catch (_) {
            entry['business_name'] = 'Unknown';
          }
        }
        // Map 'action' column to 'status' for UI compatibility
        entry['status'] = entry['action'] ?? 'pending';
      }
      return history;
    } catch (_) {
      return [];
    }
  }

  // ── Categories Management ──

  /// Get all listing categories
  static Future<List<Map<String, dynamic>>> getCategories() async {
    try {
      final res = await _supabase
          .from('listing_categories')
          .select()
          .order('name');
      return List<Map<String, dynamic>>.from(res);
    } catch (_) {
      return [];
    }
  }

  /// Add a new category
  static Future<void> addCategory(String name, String? icon) async {
    await _supabase.from('listing_categories').insert({
      'name': name,
      'icon': icon ?? 'category',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Delete a category
  static Future<void> deleteCategory(String categoryId) async {
    await _supabase.from('listing_categories').delete().eq('id', categoryId);
  }

  // ── Business Reviews ──

  /// Get all business reviews (admin simplified reviews)
  static Future<List<Map<String, dynamic>>> getBusinessReviews() async {
    try {
      final res = await _supabase
          .from('admin_business_reviews')
          .select()
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res);
    } catch (_) {
      return [];
    }
  }

  /// Submit a simplified business review
  static Future<void> submitBusinessReview({
    required String businessId,
    required int starRating,
    required List<String> tags,
    required List<String> issues,
    String? notes,
  }) async {
    await _supabase.from('admin_business_reviews').insert({
      'business_id': businessId,
      'star_rating': starRating,
      'tags': tags,
      'issues': issues,
      'notes': notes ?? '',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Update an existing business review
  static Future<void> updateBusinessReview({
    required String reviewId,
    required int starRating,
    required List<String> tags,
    required List<String> issues,
    String? notes,
  }) async {
    await _supabase.from('admin_business_reviews').update({
      'star_rating': starRating,
      'tags': tags,
      'issues': issues,
      'notes': notes ?? '',
    }).eq('id', reviewId);
  }

  /// Create a notification for a business
  static Future<void> createBusinessNotification({
    required String businessId,
    required String type,
    required String title,
    required String message,
  }) async {
    try {
      await _supabase.from('notifications').insert({
        'notification_id': _generateUuid(),
        'business_id': businessId,
        'type': type,
        'title': title,
        'message': message,
        'is_read': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {}
  }

  /// Submit business response to admin info request (called from business side)
  static Future<void> submitInfoResponse({
    required String businessId,
    required String response,
  }) async {
    // Log the response in approval_history
    await _supabase.from('approval_history').insert({
      'business_id': businessId,
      'action': 'info_response',
      'feedback': response,
      'admin_email': '',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });

    // Also update business status back to pending so admin knows to re-review
    await _supabase
        .from('businesses')
        .update({'is_approved': false})
        .eq('business_id', businessId);

    // Update the latest approval_history entry to pending
    await _supabase.from('approval_history').insert({
      'business_id': businessId,
      'action': 'pending',
      'feedback':
          'Business submitted additional information — awaiting re-review.',
      'admin_email': '',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  // ── Business Detail ──

  /// Get full detail for a single business
  static Future<Map<String, dynamic>> getBusinessDetail(
    String businessId,
  ) async {
    final biz = await _supabase
        .from('businesses')
        .select()
        .eq('business_id', businessId)
        .single();

    final orders = await _supabase
        .from('orders')
        .select('*, order_items(*)')
        .eq('business_id', businessId)
        .order('created_at', ascending: false);
    final orderList = List<Map<String, dynamic>>.from(orders);

    final listings = await _supabase
        .from('business_listings')
        .select()
        .eq('business_id', businessId);
    final listingList = List<Map<String, dynamic>>.from(listings);

    int completedOrders = 0;
    double totalRevenue = 0;
    int totalItems = 0;
    final Map<String, int> statusBreakdown = {};

    for (final order in orderList) {
      final status = (order['status'] ?? 'unknown').toString().toLowerCase();
      statusBreakdown[status] = (statusBreakdown[status] ?? 0) + 1;

      if (status == 'completed' ||
          status == 'picked_up' ||
          status == 'picked up') {
        completedOrders++;
        final items = order['order_items'] as List? ?? [];
        for (final item in items) {
          final price =
              (item['price_at_time'] ?? item['price_at_purchase'] ?? 0)
                  .toDouble();
          final qty = ((item['quantity'] ?? 1) as num).toInt();
          totalRevenue += price * qty;
          totalItems += qty;
        }
      }
    }

    return {
      ...biz,
      'orders': orderList,
      'listings': listingList,
      'total_orders': orderList.length,
      'completed_orders': completedOrders,
      'total_revenue': totalRevenue,
      'total_items_sold': totalItems,
      'active_listings': listingList
          .where((l) => l['is_available'] == true)
          .length,
      'status_breakdown': statusBreakdown,
      'completion_rate': orderList.isNotEmpty
          ? (completedOrders / orderList.length * 100).round()
          : 0,
    };
  }
}
