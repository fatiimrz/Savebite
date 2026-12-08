import 'package:flutter/material.dart';

import '../data/business_listings.dart';
import '../theme/app_theme.dart';
import 'food_detail_page.dart';
import 'customer_store_detail_page.dart';

// Displays available food listings with sorting and Hot Deals options.
class CustomerAllListingsPage extends StatefulWidget {
  final List<BusinessListings> listings;
  // Hot Deals See All: same page, different wording.
  final bool hotDealsMode;

  const CustomerAllListingsPage({
    super.key,
    required this.listings,
    this.hotDealsMode = false,
  });

  @override
  State<CustomerAllListingsPage> createState() =>
      _CustomerAllListingsPageState();
}

class _CustomerAllListingsPageState
    extends State<CustomerAllListingsPage> {
  String _selectedSort = 'recommended';

  final Map<String, String> _sortOptions = {
    'recommended': 'Recommended',
    'newest': 'Newest First',
    'price_low': 'Price: Low',
    'price_high': 'Price: High',
    'discount': 'Highest Discount',
    'nearest': 'Nearest First',
    'pickup': 'Pickup Ending Soon',
  };

  double _discountPercentage(BusinessListings listing) {
    return listing.discountPercent.toDouble();
  }

  int? _pickupMinutes(String time) {
    final parts = time.split(':');

    if (parts.length < 2) return null;

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null || minute == null) return null;

    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return null;
    }

    return hour * 60 + minute;
  }

  List<BusinessListings> _getSortedListings() {
    final sortedListings =
        List<BusinessListings>.from(widget.listings);

    switch (_selectedSort) {
      case 'newest':
        sortedListings.sort((a, b) {
          if (a.created_at == null && b.created_at == null) return 0;
          if (a.created_at == null) return 1;
          if (b.created_at == null) return -1;

          return b.created_at!.compareTo(a.created_at!);
        });
        break;

      case 'price_low':
        sortedListings.sort(
          (a, b) =>
              a.finalPrice.compareTo(b.finalPrice),
        );
        break;

      case 'price_high':
        sortedListings.sort(
          (a, b) =>
              b.finalPrice.compareTo(a.finalPrice),
        );
        break;

      case 'discount':
        sortedListings.sort(
          (a, b) => _discountPercentage(b)
              .compareTo(_discountPercentage(a)),
        );
        break;

      case 'nearest':
        sortedListings.sort((a, b) {
          if (a.distanceMiles == null && b.distanceMiles == null) {
            return 0;
          }
          if (a.distanceMiles == null) return 1;
          if (b.distanceMiles == null) return -1;

          return a.distanceMiles!.compareTo(b.distanceMiles!);
        });
        break;

      case 'pickup':
        sortedListings.sort((a, b) {
          final aMinutes = _pickupMinutes(a.pickup_end_time);
          final bMinutes = _pickupMinutes(b.pickup_end_time);

          if (aMinutes == null && bMinutes == null) return 0;
          if (aMinutes == null) return 1;
          if (bMinutes == null) return -1;

          return aMinutes.compareTo(bMinutes);
        });
        break;

      case 'recommended':
      default:
        break;
    }

    return sortedListings;
  }

  void _openFoodDetails(
    BuildContext context,
    BusinessListings listing,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FoodDetailPage(listing: listing),
      ),
    );
  }

  void _openStoreDetails(
    BuildContext context,
    BusinessListings listing,
  ) {
    if (listing.business_id.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerStoreDetailPage(
          businessId: listing.business_id,
          businessName: listing.business_name,
        ),
      ),
    );
  }

  String _formatTime(String time) {
    if (time.isEmpty) return 'Not specified';

    final parts = time.split(':');

    if (parts.length < 2) return time;

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null || minute == null) return time;

    final period = hour >= 12 ? 'PM' : 'AM';
    final formattedHour = hour % 12 == 0 ? 12 : hour % 12;

    return '$formattedHour:${minute.toString().padLeft(2, '0')} $period';
  }

  Widget _imagePlaceholder() {
    return Container(
      width: 112,
      height: 132,
      color: AppTheme.seed.withValues(alpha: 0.08),
      child: const Icon(
        Icons.restaurant,
        color: AppTheme.seed,
        size: 32,
      ),
    );
  }

  Widget _buildListingCard(
    BuildContext context,
    BusinessListings listing,
  ) {
    final isExpired = !listing.canReserve;

    final discount = listing.discountPercent;

    return Opacity(
      opacity: isExpired ? 0.65 : 1.0,
      child: InkWell(
        onTap: () => _openFoodDetails(context, listing),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppTheme.fieldBorder,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Food image
              ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
                child: SizedBox(
                  width: 112,
                  height: 132,
                  child: Stack(
                    children: [
                      listing.imageURL.isNotEmpty
                          ? Image.network(
                              listing.imageURL,
                              width: 112,
                              height: 132,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) {
                                return _imagePlaceholder();
                              },
                            )
                          : _imagePlaceholder(),

                      if (isExpired)
                        Positioned(
                          left: 6,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius:
                                  BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Unavailable',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // Listing information
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    12,
                    10,
                    12,
                    10,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      // Food title
                      Text(
                        listing.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.headingDark,
                          height: 1.2,
                        ),
                      ),

                      const SizedBox(height: 5),

                      // Store name - opens store details
                      InkWell(
                        onTap: listing.business_id.isEmpty
                            ? null
                            : () => _openStoreDetails(
                                  context,
                                  listing,
                                ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.storefront_outlined,
                              size: 14,
                              color: AppTheme.seed,
                            ),

                            const SizedBox(width: 4),

                            Expanded(
                              child: Text(
                                listing.business_name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.seed,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),

                            if (listing.business_id.isNotEmpty)
                              const Icon(
                                Icons.chevron_right,
                                size: 16,
                                color: AppTheme.seed,
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 9),

                      // Prices and discount
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment:
                            WrapCrossAlignment.center,
                        children: [
                          Text(
                            '\$${listing.finalPrice.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: AppTheme.seed,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (listing.isHotDeal)
                            Text(
                              '\$${listing.discounted_price.toStringAsFixed(2)}',
                              style: const TextStyle(
                                color: AppTheme.bodyGrey,
                                fontSize: 11,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),

                          if (listing.price > listing.finalPrice)
                            Text(
                              '\$${listing.price.toStringAsFixed(2)}',
                              style: const TextStyle(
                                color: AppTheme.bodyGrey,
                                fontSize: 11,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          if (discount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius:
                                    BorderRadius.circular(5),
                              ),
                              child: Text(
                                '$discount% OFF',
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (listing.isHotDeal)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  '🔥 Hot Deal',
                                  style: TextStyle(
                                    color: Colors.orange.shade800,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                        ],
                      ),

                      const SizedBox(height: 8),

                      // Pickup time and distance
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time,
                            size: 12,
                            color: AppTheme.iconGrey,
                          ),

                          const SizedBox(width: 3),

                          Expanded(
                            child: Text(
                              'By ${_formatTime(listing.pickup_end_time)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.bodyGrey,
                                fontSize: 11,
                              ),
                            ),
                          ),

                          if (listing.distanceMiles != null) ...[
                            const SizedBox(width: 5),

                            const Icon(
                              Icons.near_me_outlined,
                              size: 12,
                              color: AppTheme.iconGrey,
                            ),

                            const SizedBox(width: 2),

                            Text(
                              '${listing.distanceMiles!.toStringAsFixed(1)} mi',
                              style: const TextStyle(
                                color: AppTheme.bodyGrey,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sortedListings = _getSortedListings();

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(widget.hotDealsMode ? 'Explore Hot Deals' : 'Explore Food'),
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  widget.hotDealsMode ? 'Explore Hot Deals!' : 'Food Near You',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(
                        color: AppTheme.headingDark,
                        fontWeight: FontWeight.bold,
                      ),
                ),

                const SizedBox(height: 6),

                Text(
                  widget.hotDealsMode
                      ? 'Limited-time deals from nearby businesses.'
                      : 'Explore available food from nearby businesses.',
                  style: TextStyle(
                    color: AppTheme.bodyGrey,
                    fontSize: 13,
                  ),
                ),

                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${sortedListings.length} listings found',
                        style: const TextStyle(
                          color: AppTheme.seed,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                    PopupMenuButton<String>(
                      tooltip: 'Sort listings',
                      initialValue: _selectedSort,
                      color: Colors.white,
                      surfaceTintColor: Colors.transparent,
                      elevation: 5,
                      shadowColor: Colors.black.withValues(alpha: 0.10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 205,
                        maxWidth: 225,
                      ),
                      position: PopupMenuPosition.under,
                      menuPadding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      onSelected: (value) {
                        setState(() {
                          _selectedSort = value;
                        });
                      },
                      itemBuilder: (context) {
                        return _sortOptions.entries.map((option) {
                          final isSelected =
                              _selectedSort == option.key;

                          return PopupMenuItem<String>(
                            value: option.key,
                            height: 40,
                            padding: EdgeInsets.zero,
                            child: Container(
                              height: 36,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFFF1F6EB)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      option.value,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? AppTheme.seed
                                            : AppTheme.headingDark,
                                      ),
                                    ),
                                  ),

                                  if (isSelected)
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 17,
                                      color: AppTheme.seed,
                                    ),
                                ],
                              ),
                            ),
                          );
                        }).toList();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F6EB),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: AppTheme.seed.withValues(alpha: 0.15),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.swap_vert_rounded,
                              size: 17,
                              color: AppTheme.seed,
                            ),

                            const SizedBox(width: 5),

                            Text(
                              _sortOptions[_selectedSort] ?? 'Recommended',
                              style: const TextStyle(
                                color: AppTheme.seed,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),

                            const SizedBox(width: 3),

                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 17,
                              color: AppTheme.seed,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                if (sortedListings.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 80),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.restaurant_outlined,
                            size: 48,
                            color: AppTheme.iconGrey,
                          ),

                          SizedBox(height: 12),

                          Text(
                            'No food listings available nearby.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.bodyGrey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...sortedListings.map(
                    (listing) => Padding(
                      padding:
                          const EdgeInsets.only(bottom: 12),
                      child: _buildListingCard(
                        context,
                        listing,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}