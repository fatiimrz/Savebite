import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../services/store_review_service.dart';

class CustomerStoreReviewsPage extends StatefulWidget {
  final String businessId;
  final String businessName;

  const CustomerStoreReviewsPage({
    super.key,
    required this.businessId,
    required this.businessName,
  });

  @override
  State<CustomerStoreReviewsPage> createState() =>
      _CustomerStoreReviewsPageState();
}

class _CustomerStoreReviewsPageState extends State<CustomerStoreReviewsPage> {
  List<Map<String, dynamic>> _reviews = [];

  bool _isLoading = true;
  String? _errorMessage;

  String _sortBy = 'newest';
  int? _starFilter;

  static const Color _textDark = AppTheme.headingDark;
  static const Color _textGrey = AppTheme.bodyGrey;
  static const Color _green = AppTheme.seed;
  static const Color _line = Color(0xFFE8E8E5);

  @override
  void initState() {
    super.initState();
    _loadReviews();
  }

  // Written by Nahyun: Load reviews for the selected business.
  Future<void> _loadReviews() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final reviews = await fetchStoreReviews(widget.businessId);

      if (!mounted) return;

      setState(() {
        _reviews = reviews;
      });
    } catch (error) {
      debugPrint('Error loading store reviews: $error');

      if (!mounted) return;

      setState(() {
        _errorMessage = 'Failed to load reviews.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Written by Vincent Nguyen 
  // Counts how many reviews has that particular amount of star count
  int _countForStars(int stars) {
    int count = 0;
    for (final review in _reviews) {
      final rating = (review['rating'] as num?)?.toInt() ?? 0;
      if (rating == stars) {
        count++;
      }
    }
    return count;
  }

  // Written by Vincent Nguyen 
  // Gets the date of a review
  DateTime _reviewDate(Map<String, dynamic> review) {
    final date = DateTime.tryParse(review['created_at']?.toString() ?? '');
    if (date == null) {
      return DateTime(2026);
    }
    return date;
  }

  // Written by Vincent Nguyen
  // Reviews matching star count and sorts them by dropdown
  List<Map<String, dynamic>> _visibleReviews() {
    final visible = <Map<String, dynamic>>[];
    for (final review in _reviews) {
      final rating = (review['rating'] as num?)?.toInt() ?? 0;
      if (_starFilter == null || rating == _starFilter) {
        visible.add(review);
      }
    }

    visible.sort((a, b) {
      final ratingA = (a['rating'] as num?)?.toInt() ?? 0;
      final ratingB = (b['rating'] as num?)?.toInt() ?? 0;

      if (_sortBy == 'oldest') {
        return _reviewDate(a).compareTo(_reviewDate(b));
      }

      if (_sortBy == 'highest') {
        if (ratingA != ratingB) {
          return ratingB.compareTo(ratingA);
        }
      } else if (_sortBy == 'lowest') {
        if (ratingA != ratingB) {
          return ratingA.compareTo(ratingB);
        }
      }

      return _reviewDate(b).compareTo(_reviewDate(a));
    });

    return visible;
  }

  // Written by Vincent Nguyen 
  // Text for no reviews
  String _emptyText() {
    if (_starFilter == null) {
      return 'No reviews yet.';
    }
    return 'No $_starFilter-star reviews yet.';
  }

  // Written by Vincent Nguyen 
  // Tappable button for the star row used in filtering
  Widget _buildStarChip(int? stars, String label) {
    final selected = _starFilter == stars;

    Color textColor = _textGrey;
    Color borderColor = _line;
    if (selected) {
      textColor = _green;
      borderColor = _green;
    }

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) {
          setState(() => _starFilter = stars);
        },
        selectedColor: _green.withValues(alpha: 0.15),
        backgroundColor: Colors.white,
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
        side: BorderSide(color: borderColor),
      ),
    );
  }

  // Written by Vincent Nguyen 
  // Sort dropdown and the star chips (All, 5 stars down to 1 star) with counts
  Widget _buildFilterBar() {
    final chips = <Widget>[];
    chips.add(_buildStarChip(null, 'All (${_reviews.length})'));
    for (int stars = 5; stars >= 1; stars--) {
      chips.add(_buildStarChip(stars, '$stars★ (${_countForStars(stars)})'));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Sort:',
              style: TextStyle(fontSize: 12, color: _textGrey),
            ),
            const SizedBox(width: 8),
            DropdownButton<String>(
              value: _sortBy,
              underline: const SizedBox.shrink(),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _textDark,
              ),
              items: const [
                DropdownMenuItem(value: 'newest', child: Text('Newest first')),
                DropdownMenuItem(value: 'oldest', child: Text('Oldest first')),
                DropdownMenuItem(
                  value: 'highest',
                  child: Text('Highest to lowest stars'),
                ),
                DropdownMenuItem(
                  value: 'lowest',
                  child: Text('Lowest to highest stars'),
                ),
              ],
              onChanged: (value) {
                if (value == null) {
                  return;
                }
                setState(() => _sortBy = value);
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: chips),
        ),
      ],
    );
  }

  // Written by Nahyun: Display the store's overall rating.
  Widget _buildRatingSummary() {
    final averageRating = calculateAverageRating(_reviews);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Text(
            widget.businessName,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),

          const SizedBox(height: 18),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.star_rounded,
                color: Color(0xFFF5B942),
                size: 34,
              ),

              const SizedBox(width: 8),

              Text(
                '${averageRating.toStringAsFixed(1)} / 5.0',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: _textDark,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            '${_reviews.length} reviews',
            style: const TextStyle(fontSize: 13, color: _textGrey),
          ),
        ],
      ),
    );
  }

  // Written by Nahyun: Display photos attached to a customer review.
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
        height: 100,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: photos.length,
          separatorBuilder: (_, index) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                photos[index],
                width: 100,
                height: 100,
                fit: BoxFit.cover,
                errorBuilder: (_, error, stackTrace) {
                  return Container(
                    width: 100,
                    height: 100,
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
  // CUSTOMER PROFILE
  // ============================================================

  // Written by Nahyun: Display the review author's name and profile photo.
  Widget _buildCustomerProfile(Map<String, dynamic> review) {
    final customerName = review['customer_name']?.toString() ?? 'Customer';

    final profileImageUrl =
        review['customer_profile_image_url']?.toString() ?? '';

    return Row(
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: const Color(0xFFEAF2EC),
          backgroundImage: profileImageUrl.isNotEmpty
              ? NetworkImage(profileImageUrl)
              : null,
          child: profileImageUrl.isEmpty
              ? const Icon(Icons.person_outline, color: _green, size: 22)
              : null,
        ),

        const SizedBox(width: 10),

        Expanded(
          child: Text(
            customerName,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
        ),
      ],
    );
  }

  // Written by Nahyun: Display an individual customer review.
  Widget _buildReviewCard(Map<String, dynamic> review) {
    final rating = (review['rating'] as num?)?.toInt() ?? 0;

    final comment = review['comment']?.toString() ?? '';

    final createdAt = DateTime.tryParse(review['created_at']?.toString() ?? '');

    final date = createdAt == null
        ? ''
        : '${createdAt.toLocal().month}/${createdAt.toLocal().day}/${createdAt.toLocal().year}';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Written by Nahyun: Show customer profile above the review rating.
          _buildCustomerProfile(review),

          const SizedBox(height: 12),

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
                style: const TextStyle(fontSize: 11, color: _textGrey),
              ),
            ],
          ),

          if (review['food_name']?.toString().isNotEmpty == true) ...[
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
                    review['food_name'].toString(),
                    style: const TextStyle(fontSize: 12, color: _textGrey),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 12),

          Text(
            comment,
            style: const TextStyle(fontSize: 13, height: 1.5, color: _textDark),
          ),

          // Written by Nahyun: Show review photos when available.
          _buildReviewPhotos(review),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleReviews = _visibleReviews();
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'Store Reviews',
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
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                ? Center(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(color: _textGrey),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadReviews,
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        _buildRatingSummary(),

                        const SizedBox(height: 24),

                        const Text(
                          'Customer Reviews',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: _textDark,
                          ),
                        ),

                        const SizedBox(height: 12),

                        if (_reviews.isNotEmpty) ...[
                          _buildFilterBar(),
                          const SizedBox(height: 16),
                        ],

                        if (visibleReviews.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Center(
                              child: Text(
                                _emptyText(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _textGrey,
                                ),
                              ),
                            ),
                          )
                        else
                          ...visibleReviews.map(_buildReviewCard),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
