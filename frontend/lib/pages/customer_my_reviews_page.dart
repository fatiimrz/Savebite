import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/close_form.dart';
import '../theme/app_theme.dart';
import '../services/store_review_service.dart';

// Written by Nahyun: Display and manage reviews written by the current customer.
class CustomerMyReviewsPage extends StatefulWidget {
  const CustomerMyReviewsPage({super.key});

  @override
  State<CustomerMyReviewsPage> createState() =>
      _CustomerMyReviewsPageState();
}

class _CustomerMyReviewsPageState
    extends State<CustomerMyReviewsPage> {
  List<Map<String, dynamic>> _reviews = [];

  bool _isLoading = true;
  String? _errorMessage;

  static const Color _textDark = AppTheme.headingDark;
  static const Color _textGrey = AppTheme.bodyGrey;
  static const Color _green = AppTheme.seed;
  static const Color _line = Color(0xFFE8E8E5);

  @override
  void initState() {
    super.initState();
    _loadReviews();
  }

  // ============================================================
  // LOAD MY REVIEWS
  // ============================================================

  //Written by Nahyun: Load reviews written by the signed-in customer.
  Future<void> _loadReviews() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final reviews = await fetchMyReviews();

      //Written by Nahyun: Add store and ordered food information.
      final enrichedReviews = await _loadReviewDetails(reviews);

      if (!mounted) return;

      setState(() {
        _reviews = enrichedReviews;
      });
    } catch (error) {
      debugPrint('Error loading my reviews: $error');

      if (!mounted) return;

      setState(() {
        _errorMessage = 'Failed to load your reviews.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Written by Nahyun: Fetch store names and order information for review cards.
  Future<List<Map<String, dynamic>>> _loadReviewDetails(
    List<Map<String, dynamic>> reviews,
  ) async {
    if (reviews.isEmpty) {
      return reviews;
    }

    final supabase = Supabase.instance.client;

    final businessIds = reviews
        .map((review) => review['business_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final orderIds = reviews
        .map((review) => review['order_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final businessNames = <String, String>{};
    final orderItems = <String, List<Map<String, dynamic>>>{};

    // Written by Nahyun: Fetch business names.
    if (businessIds.isNotEmpty) {
      final businesses = await supabase
          .from('businesses')
          .select('business_id, business_name')
          .inFilter('business_id', businessIds);

      for (final business in businesses) {
        final businessId =
            business['business_id']?.toString() ?? '';

        final businessName =
            business['business_name']?.toString() ?? '';

        if (businessId.isNotEmpty) {
          businessNames[businessId] = businessName;
        }
      }
    }

    // Written by Nahyun: Fetch food items associated with each reviewed order.
    if (orderIds.isNotEmpty) {
      final items = await supabase
          .from('order_items')
          .select('order_id, listing_title')
          .inFilter('order_id', orderIds);

      for (final item in items) {
        final orderId = item['order_id']?.toString() ?? '';

        if (orderId.isNotEmpty) {
          orderItems.putIfAbsent(orderId, () => []).add(
            Map<String, dynamic>.from(item),
          );
        }
      }
    }

    // Written by Nahyun: Attach business and food details to each review.
    for (final review in reviews) {
      final businessId =
          review['business_id']?.toString() ?? '';

      final orderId =
          review['order_id']?.toString() ?? '';

      final items = orderItems[orderId] ?? [];

      review['business_name'] =
          businessNames[businessId] ?? 'Unknown Store';

      review['items'] = items;

      review['food_name'] = items
          .map((item) => item['listing_title']?.toString() ?? '')
          .where((title) => title.isNotEmpty)
          .join(', ');
    }

    return reviews;
  }


  // ============================================================
  // DELETE REVIEW
  // ============================================================

  //Written by Nahyun: Ask for confirmation before deleting a review.
  Future<void> _confirmDeleteReview(
    Map<String, dynamic> review,
  ) async {
    final reviewId = review['review_id']?.toString() ?? '';

    if (reviewId.isEmpty) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: CloseForm(
            title: 'Delete Review?',
            onClose: () => Navigator.pop(context, false),
          ),
          content: const Text(
            'Are you sure you want to delete this review? This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    try {
      // Written by Nahyun: Use the existing review deletion service.
      await deleteStoreReview(reviewId);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Review deleted successfully!'),
        ),
      );

      // Written by Nahyun: Refresh the list after deleting a review.
      await _loadReviews();
    } catch (error) {
      debugPrint('Error deleting review: $error');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    }
  }

  // ============================================================
  // REVIEW PHOTOS
  // ============================================================

  // Written by Nahyun: Display photos attached to a review.
  Widget _buildReviewPhotos(Map<String, dynamic> review) {
    final rawPhotos = review['photo_urls'];

    if (rawPhotos is! List || rawPhotos.isEmpty) {
      return const SizedBox.shrink();
    }

    final photos = rawPhotos
        .whereType<String>()
        .where((url) => url.trim().isNotEmpty)
        .toList();

    if (photos.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SizedBox(
        height: 90,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: photos.length,
          separatorBuilder: (context, index) =>
              const SizedBox(width: 8),
          itemBuilder: (context, index) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                photos[index],
                width: 90,
                height: 90,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: 90,
                    height: 90,
                    color: const Color(0xFFF2F2F0),
                    child: const Icon(
                      Icons.image_not_supported_outlined,
                      color: _textGrey,
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  // ============================================================
  // REVIEW CARD
  // ============================================================

  // Written by Nahyun: Display one review with Delete buttons.
  Widget _buildReviewCard(Map<String, dynamic> review) {
    final businessName =
        review['business_name']?.toString() ?? 'Unknown Store';

    final foodName =
        review['food_name']?.toString() ?? '';

    final rating =
        (review['rating'] as num?)?.toInt() ?? 0;

    final comment =
        review['comment']?.toString() ?? '';

    final createdAt = DateTime.tryParse(
      review['created_at']?.toString() ?? '',
    );

    final date = createdAt == null
        ? ''
        : '${createdAt.toLocal().month}/${createdAt.toLocal().day}/${createdAt.toLocal().year}';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Written by Nahyun: Store name.
          Row(
            children: [
              const Icon(
                Icons.storefront_outlined,
                size: 20,
                color: _green,
              ),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  businessName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _textDark,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Written by Nahyun: Star rating and review date.
          Row(
            children: [
              ...List.generate(5, (index) {
                return Icon(
                  index < rating
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: const Color(0xFFF5B942),
                  size: 19,
                );
              }),

              const Spacer(),

              Text(
                date,
                style: const TextStyle(
                  fontSize: 11,
                  color: _textGrey,
                ),
              ),
            ],
          ),

          // Written by Nahyun: Ordered food names.
          if (foodName.isNotEmpty) ...[
            const SizedBox(height: 10),

            Row(
              children: [
                const Icon(
                  Icons.restaurant_outlined,
                  size: 14,
                  color: _textGrey,
                ),

                const SizedBox(width: 6),

                Expanded(
                  child: Text(
                    foodName,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _textGrey,
                    ),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 12),

          // Written by Nahyun: Review comment.
          Text(
            comment,
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: _textDark,
            ),
          ),

          // Written by Nahyun: Review photos.
          _buildReviewPhotos(review),

          const SizedBox(height: 16),

          const Divider(
            height: 1,
            color: _line,
          ),

          const SizedBox(height: 12),

          // Written by Nahyun: Review management buttons.
          
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: () => _confirmDeleteReview(review),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 17,
                ),
                label: const Text('Delete'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(
                    color: Color(0xFFE9C7C7),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'My Reviews',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: _textDark,
          ),
        ),
        centerTitle: true,
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(),
                  )
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _errorMessage!,
                              style: const TextStyle(
                                color: _textGrey,
                              ),
                            ),

                            const SizedBox(height: 16),

                            FilledButton(
                              onPressed: _loadReviews,
                              child: const Text('Try Again'),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadReviews,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(20),
                          children: [
                            // Written by Nahyun: Review count.
                            Text(
                              'My Reviews (${_reviews.length})',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: _textDark,
                              ),
                            ),

                            const SizedBox(height: 8),

                            const Text(
                              'Manage the reviews you have written.',
                              style: TextStyle(
                                fontSize: 13,
                                color: _textGrey,
                              ),
                            ),

                            const SizedBox(height: 24),

                            if (_reviews.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: 60,
                                ),
                                child: Center(
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.rate_review_outlined,
                                        size: 48,
                                        color: _textGrey,
                                      ),

                                      SizedBox(height: 14),

                                      Text(
                                        'You have not written any reviews yet.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: _textGrey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              ..._reviews.map(_buildReviewCard),
                          ],
                        ),
                      ),
          ),
        ),
      ),
    );
  }
}