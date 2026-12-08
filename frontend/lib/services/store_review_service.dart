import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:typed_data';

//Written by Nahyun: Customer -> Business Review Service.
// Uses store_reviews only. Does not modify Vincent's customer_reviews.

final _supabase = Supabase.instance.client;

//Written by Nahyun: Get the currently signed-in customer's ID.
Future<String> _getCurrentCustomerId() async {
  final user = FirebaseAuth.instance.currentUser;

  if (user == null) {
    throw Exception('Please sign in first.');
  }

  final customer = await _supabase
      .from('customers')
      .select('customer_id')
      .eq('firebase_uid', user.uid)
      .single();

  return customer['customer_id'].toString();
}

//Written by Jen : modified a review for a completed order.
Future<void> createStoreReview({
  required String orderId,
  required int rating,
  required String comment,
  required bool isAnonymous,
  List<String> photoUrls = const [],
}) async {
  final customerId = await _getCurrentCustomerId();

  if (rating < 1 || rating > 5) {
    throw Exception('Rating must be between 1 and 5.');
  }

  if (comment.trim().isEmpty) {
    throw Exception('Please enter a comment.');
  }

  // Verify that the order belongs to this customer and is completed.
  final order = await _supabase
      .from('orders')
      .select('order_id, customer_id, business_id, status, completed_at')
      .eq('order_id', orderId)
      .eq('customer_id', customerId)
      .eq('status', 'completed')
      .maybeSingle();

  if (order == null) {
    throw Exception('Only your completed orders can be reviewed.');
  }

  // Check the 5-day review deadline.
  final completedAtValue = order['completed_at'];

  if (completedAtValue == null) {
    throw Exception('The order completion date could not be found.');
  }

  final completedAt = DateTime.tryParse(
    completedAtValue.toString(),
  )?.toUtc();

  if (completedAt == null) {
    throw Exception('The order completion date is invalid.');
  }

  final reviewDeadline = completedAt.add(const Duration(days: 5));

  if (DateTime.now().toUtc().isAfter(reviewDeadline)) {
    throw Exception('The 5-day review period has expired.');
  }

  // Prevent multiple reviews for the same order.
  final existingReview = await _supabase
      .from('store_reviews')
      .select('review_id')
      .eq('order_id', orderId)
      .maybeSingle();

  if (existingReview != null) {
    throw Exception('You have already reviewed this order.');
  }

  await _supabase.from('store_reviews').insert({
    'order_id': orderId,
    'customer_id': customerId,
    'business_id': order['business_id'],
    'rating': rating,
    'comment': comment.trim(),
    'photo_urls': photoUrls,
    'is_anonymous': isAnonymous,
  });
}


//Written by Nahyun: Fetch reviews for a specific business.
// Used by Store Detail Page.
Future<List<Map<String, dynamic>>> fetchStoreReviews(
  String businessId,
) async {
  if (businessId.isEmpty) {
    return [];
  }

  final rows = await _supabase
      .from('store_reviews')
      .select()
      .eq('business_id', businessId)
      .order('created_at', ascending: false);

  //Written by Nahyun: Keep the existing review query and add ordered food names.
  final reviews = List<Map<String, dynamic>>.from(rows);

  if (reviews.isEmpty) {
    return reviews;
  }

  final orderIds = reviews
      .map((review) => review['order_id']?.toString() ?? '')
      .where((id) => id.isNotEmpty)
      .toSet()
      .toList();

  final foodNames = <String, List<String>>{};

  if (orderIds.isNotEmpty) {
    final itemRows = await _supabase
        .from('order_items')
        .select('order_id, listing_title')
        .inFilter('order_id', orderIds);

    for (final item in itemRows) {
      final orderId = item['order_id']?.toString() ?? '';
      final title = item['listing_title']?.toString() ?? '';

      if (orderId.isNotEmpty && title.trim().isNotEmpty) {
        foodNames.putIfAbsent(orderId, () => []).add(title);
      }
    }
  }
    //Written by Nahyun: Get customer IDs from store reviews.
    final customerIds = reviews
        .map((review) => review['customer_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    //Written by Nahyun: Fetch customer names and profile images.
    final customerInfo = <String, Map<String, dynamic>>{};

    if (customerIds.isNotEmpty) {
      final customerRows = await _supabase
          .from('customers')
          .select('customer_id, first_name, last_name, profile_image_url')
          .inFilter('customer_id', customerIds);

      for (final customer in customerRows) {
        final customerId = customer['customer_id']?.toString() ?? '';

        if (customerId.isNotEmpty) {
          customerInfo[customerId] = customer;
        }
      }
    }

    for (final review in reviews) {
      final orderId = review['order_id']?.toString() ?? '';

      review['food_name'] = (foodNames[orderId] ?? []).join(', ');

      //Written by Nahyun: Add customer name and profile photo to each review.
      final customerId = review['customer_id']?.toString() ?? '';
      final customer = customerInfo[customerId];

      final firstName = customer?['first_name']?.toString() ?? '';
      final lastName = customer?['last_name']?.toString() ?? '';

      final fullName = '$firstName $lastName'.trim();

      // Written by Jen: Hide customer identity when a review is anonymous.
      final isAnonymous = review['is_anonymous'] == true;

      review['customer_name'] = isAnonymous
          ? 'Anonymous Customer'
          : (fullName.isEmpty ? 'Customer' : fullName);

      review['customer_profile_image_url'] = isAnonymous
          ? ''
          : (customer?['profile_image_url']?.toString() ?? '');
    }

    return reviews;
  
}

//Written by Nahyun: Fetch reviews written by the current customer.
// Used by My Reviews page.
Future<List<Map<String, dynamic>>> fetchMyReviews() async {
  final customerId = await _getCurrentCustomerId();

  final rows = await _supabase
      .from('store_reviews')
      .select()
      .eq('customer_id', customerId)
      .order('created_at', ascending: false);

  return List<Map<String, dynamic>>.from(rows);
}

//Written by Nahyun: Find completed orders that already have a review.
// Used by My Orders to show Write Review or View Review.
Future<Set<String>> fetchReviewedOrderIds(
  List<String> orderIds,
) async {
  if (orderIds.isEmpty) {
    return <String>{};
  }

  final customerId = await _getCurrentCustomerId();

  final rows = await _supabase
      .from('store_reviews')
      .select('order_id')
      .eq('customer_id', customerId)
      .inFilter('order_id', orderIds);

  return rows
      .map((row) => row['order_id'].toString())
      .toSet();
}

//Written by Nahyun: Update only the rating and comment of an existing review.
Future<void> updateStoreReview({
  required String reviewId,
  required int rating,
  required String comment,
  List<String>? photoUrls,
}) async {
  final customerId = await _getCurrentCustomerId();

  if (rating < 1 || rating > 5) {
    throw Exception('Rating must be between 1 and 5.');
  }

  if (comment.trim().isEmpty) {
    throw Exception('Please enter a comment.');
  }

  await _supabase
      .from('store_reviews')
      .update({
        'rating': rating,
        'comment': comment.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        //Written by Nahyun: Keep existing photos unless new URLs are provided.
        if (photoUrls != null) 'photo_urls': photoUrls,
      })
      .eq('review_id', reviewId)
      .eq('customer_id', customerId);
}

//Written by Nahyun: Delete a review written by the current customer.
Future<void> deleteStoreReview(String reviewId) async {
  final customerId = await _getCurrentCustomerId();

  await _supabase
      .from('store_reviews')
      .delete()
      .eq('review_id', reviewId)
      .eq('customer_id', customerId);
}

//Written by Nahyun: Calculate the average rating from fetched reviews.
// No additional Supabase function is required.
double calculateAverageRating(
  List<Map<String, dynamic>> reviews,
) {
  if (reviews.isEmpty) {
    return 0.0;
  }

  double total = 0;

  for (final review in reviews) {
    total += (review['rating'] as num).toDouble();
  }

  return total / reviews.length;
}

// Written by Nahyun: Upload review photos to Supabase Storage.
Future<String> uploadStoreReviewPhoto({
  required String orderId,
  required Uint8List photoBytes,
  required String fileExtension,
}) async {
  final customerId = await _getCurrentCustomerId();

  final fileName =
      '${DateTime.now().microsecondsSinceEpoch}.$fileExtension';

  final filePath = '$customerId/$orderId/$fileName';

  await _supabase.storage
      .from('store-review-photos')
      .uploadBinary(
        filePath,
        photoBytes,
        fileOptions: const FileOptions(
          upsert: false,
        ),
      );

  return _supabase.storage
      .from('store-review-photos')
      .getPublicUrl(filePath);
}