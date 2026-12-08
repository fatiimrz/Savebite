import '../services/allergy_service.dart';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../data/business_listings.dart';

class BusinessListingCard extends StatelessWidget {
  final BusinessListings listing;
  final bool isSaved;
  final VoidCallback onSave;
  final VoidCallback onTap;
  final List<String> customerAllergies;

  const BusinessListingCard({
    super.key,
    required this.listing,
    required this.isSaved,
    required this.onSave,
    required this.onTap,
    required this.customerAllergies,
  });

  Widget _imagePlaceHolder() {
    return Container(
      height: 150,
      width: double.infinity,
      color: Colors.grey.shade200,
      child: const Icon(Icons.fastfood, color: AppTheme.iconGrey, size: 40),
    );
  }

  //Nahyun: Convert pickup time from 24-hour format to 12-hour AM/PM format.
  String _formatPickupTime(String time) {
    try {
      final parts = time.split(':');
      final hour = int.parse(parts[0]);
      final minute = parts[1];

      final period = hour >= 12 ? 'PM' : 'AM';
      final formattedHour = hour % 12 == 0 ? 12 : hour % 12;

      return '$formattedHour:$minute $period';
    } catch (_) {
      return time;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isExpired = !listing.canReserve;
    // modified by jen
    final allergyMatches = AllergyService.findMatches(
      customerAllergies: customerAllergies,
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    final hasAllergyInfo = AllergyService.hasFoodInformation(
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    // Nahyun: Calculate the discount percentage.
    // Edited by Vincent Nguyen 10/28/26. Final price includes hot deals discount
    final discount = listing.discountPercent;

    Color priceColor = AppTheme.seed;
    if (isExpired) {
      priceColor = Colors.grey;
    }

    return Opacity(
      opacity: isExpired ? 0.65 : 1.0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          // Nahyun: Remove the fixed width and right margin
          // so the card fits the available screen width.
          width: double.infinity,
          decoration: BoxDecoration(
            color: isExpired ? Colors.grey.shade100 : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.fieldBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(16),
                      topRight: Radius.circular(16),
                    ),
                    child: listing.imageURL.isNotEmpty
                        ? Image.network(
                            listing.imageURL,
                            height: 150,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return _imagePlaceHolder();
                            },
                          )
                        : _imagePlaceHolder(),
                  ),

                  // Nahyun: Discount badge.
                  if (!isExpired && discount > 0)
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF44336),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$discount% OFF',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  if (!isExpired && listing.isHotDeal)
                    Positioned(
                      left: 12,
                      top: 46,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.orange,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '🔥 Hot Deal +${listing.hotDealPercentText}% off',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                  if (isExpired)
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'UNAVAILABLE',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        onPressed: isExpired ? null : onSave,
                        icon: Icon(
                          isSaved ? Icons.favorite : Icons.favorite_border,
                          color: isExpired
                              ? Colors.grey
                              : isSaved
                              ? AppTheme.seed
                              : AppTheme.iconGrey,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Business name and distance
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            listing.business_name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isExpired
                                  ? Colors.grey
                                  : AppTheme.bodyGrey,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if (listing.distanceMiles != null) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.near_me_outlined,
                            size: 12,
                            color: AppTheme.iconGrey,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '${listing.distanceMiles} mi',
                            style: TextStyle(
                              color: isExpired
                                  ? Colors.grey
                                  : AppTheme.bodyGrey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 8),

                    // Food title
                    Text(
                      listing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isExpired
                            ? Colors.grey.shade700
                            : AppTheme.headingDark,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),

                    // Nahyun: Display a short food description.
                    if (listing.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),

                      Text(
                        listing.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.bodyGrey,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],

                    //written by jen
                    if (customerAllergies.isNotEmpty) ...[
                      const SizedBox(height: 12),

                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.orange.shade300),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.orange.shade800,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                allergyMatches.isNotEmpty
                                    ? 'Potential allergy match: ${allergyMatches.join(', ')}. Check ingredients and cross-contact with the business.'
                                    : !hasAllergyInfo
                                    ? 'Allergy information is unavailable. Check with the business before reserving.'
                                    : 'No selected allergy matches were found in the listed information. This does not guarantee the food is safe.',
                                style: TextStyle(
                                  color: Colors.orange.shade900,
                                  fontSize: 12,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),

                    // Prices
                    Row(
                      children: [
                        Text(
                          '\$${listing.price.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: AppTheme.bodyGrey,
                            fontSize: 13,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),

                        const SizedBox(width: 8),
                        if (listing.isHotDeal) ...[
                          Text(
                            '\$${listing.discounted_price.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 13,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],

                        Text(
                          '\$${listing.finalPrice.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: priceColor,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Pickup time
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule,
                          size: 14,
                          color: AppTheme.iconGrey,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            //Nahyun: Display pickup time in AM/PM format.
                            'Pickup by ${_formatPickupTime(listing.pickup_end_time)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
