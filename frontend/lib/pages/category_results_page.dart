import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/allergy_service.dart';

import '../data/business_listings.dart';
import '../services/fetch_business_listing_customer.dart';
import '../theme/app_theme.dart';
import 'food_detail_page.dart';


// Displays nearby food listings filtered by category.
class CategoryResultsPage extends StatefulWidget {
  final String category;

  const CategoryResultsPage({
    super.key,
    required this.category,
  });

  @override
  State<CategoryResultsPage> createState() =>
      _CategoryResultsPageState();
}

class _CategoryResultsPageState extends State<CategoryResultsPage> {
  final TextEditingController _searchController =
      TextEditingController();

  String searchText = '';

  // Actual nearby listings from Supabase
  List<BusinessListings> listings = [];
  List<String> _customerAllergies = [];

  bool isLoading = true;
  String? loadingError;

  // Prototype saved state.
  // Later this can be connected to Supabase.
  final Set<String> savedItems = <String>{};

  @override
  void initState() {
    super.initState();
    _loadListings();
  }

  // Get actual nearby listings from Supabase
  // and filter them by the selected category.
  Future<void> _loadListings() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      loadingError = null;
    });

    try {
      // Get currently signed-in customer.
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('User is not signed in.');
      }

      // Get customer location and preferred distance.
      final customer = await Supabase.instance.client
          .from('customers')
          .select('latitude, longitude, customer_preferences_json')
          .eq('firebase_uid', user.uid)
          .maybeSingle();

      final latitude =
          (customer?['latitude'] as num?)?.toDouble();

      final longitude =
          (customer?['longitude'] as num?)?.toDouble();

      if (latitude == null || longitude == null) {
        throw Exception('Customer location is not available.');
      }

      final prefs =
          customer?['customer_preferences_json']
              as Map<String, dynamic>?;
      final rawAllergies = prefs?['allergies'];

      final customerAllergies = rawAllergies is List
          ? rawAllergies.map((item) => item.toString()).toList()
          : <String>[];

      final customerRadius =
          (prefs?['distance'] as num?)?.toDouble() ?? 10;

      // Fetch nearby listings using Vincent's Supabase RPC.
      final rows = await fetchingBusinessListingNearby(
        longitude,
        latitude,
        customerRadius,
      );

      final result =
          rows.map(BusinessListings.fromJson).toList();

      // Only keep listings that match the selected category.
      // The RPC must return "category" for this filter to work.
      final filteredResult = result.where((listing) {
        return listing.category.trim().toLowerCase() ==
            widget.category.trim().toLowerCase();
      }).toList();

      if (!mounted) return;

      setState(() {
        listings = filteredResult;
        _customerAllergies = customerAllergies;
        isLoading = false;
      });
    } catch (error) {
      debugPrint('Error loading category listings: $error');

      if (!mounted) return;

      setState(() {
        loadingError = error.toString();
        isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Filter listings by search text.
  // Category filtering is already done in _loadListings().
  List<BusinessListings> get filteredDeals {
    final query = searchText.trim().toLowerCase();

    return listings.where((listing) {
      final itemName = listing.title.toLowerCase();
      final businessName =
          listing.business_name.toLowerCase();

      return query.isEmpty ||
          itemName.contains(query) ||
          businessName.contains(query);
    }).toList();
  }

  // Save / unsave listing
  void _toggleSaved(String listingId) {
    setState(() {
      if (savedItems.contains(listingId)) {
        savedItems.remove(listingId);
      } else {
        savedItems.add(listingId);
      }
    });
  }

  //Written by Vincent Nguyen
  //Reloads category listings when the customer comes back
  Future<void> _openFoodDetails(BusinessListings listing) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FoodDetailPage(
          listing: listing,
        ),
      ),
    );
    if(!mounted){
      return;
    }
    _loadListings();
  }

  // Format pickup time
  String _formatTime(String time) {
    if (time.isEmpty) return 'Not specified';

    final parts = time.split(':');

    if (parts.length < 2) return time;

    final hour = int.tryParse(parts[0]);

    if (hour == null) return time;

    final minute = parts[1];

    final period = hour >= 12 ? 'PM' : 'AM';

    final formattedHour = hour % 12 == 0 ? 12 : hour % 12;

    return '$formattedHour:$minute $period';
  }

  // Calculate discount percentage
  int _calculateDiscount(BusinessListings listing) {
    return listing.discountPercent;
  }

  @override
  Widget build(BuildContext context) {
    final results = filteredDeals;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(widget.category),
        centerTitle: true,
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    20,
                    16,
                    20,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.category,
                        style: Theme.of(context)
                            .textTheme
                            .headlineLarge,
                      ),

                      const SizedBox(height: 6),

                      Text(
                        'Explore ${widget.category.toLowerCase()} deals near you.',
                        style: const TextStyle(
                          color: AppTheme.bodyGrey,
                          fontSize: 14,
                        ),
                      ),

                      const SizedBox(height: 18),

                      // Search within selected category
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText:
                              'Search in ${widget.category}...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: searchText.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchController.clear();

                                    setState(() {
                                      searchText = '';
                                    });
                                  },
                                  icon: const Icon(Icons.close),
                                )
                              : null,
                        ),
                        onChanged: (value) {
                          setState(() {
                            searchText = value;
                          });
                        },
                      ),

                      const SizedBox(height: 18),

                      Text(
                        '${results.length} '
                        '${results.length == 1 ? 'deal' : 'deals'} available',
                        style: const TextStyle(
                          color: AppTheme.bodyGrey,
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 12),
                    ],
                  ),
                ),

                // Actual listings
                Expanded(
                  child: isLoading
                      ? const Center(
                          child: CircularProgressIndicator(),
                        )
                      : loadingError != null
                          ? _buildErrorState()
                          : results.isEmpty
                              ? _buildEmptyState()
                              : RefreshIndicator(
                                  onRefresh: _loadListings,
                                  child: ListView.separated(
                                    padding:
                                        const EdgeInsets.fromLTRB(
                                      20,
                                      4,
                                      20,
                                      30,
                                    ),
                                    itemCount: results.length,
                                    separatorBuilder:
                                        (context, index) =>
                                            const SizedBox(
                                      height: 14,
                                    ),
                                    itemBuilder:
                                        (context, index) {
                                      final listing =
                                          results[index];

                                      return _buildListingCard(
                                        listing,
                                      );
                                    },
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

  // Error state
  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline,
              size: 48,
              color: AppTheme.iconGrey,
            ),

            const SizedBox(height: 14),

            const Text(
              'Failed to load food listings',
              style: TextStyle(
                color: AppTheme.headingDark,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),

            const SizedBox(height: 12),

            TextButton(
              onPressed: _loadListings,
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  // Empty state
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _categoryIcon(widget.category),
              size: 50,
              color: AppTheme.iconGrey,
            ),

            const SizedBox(height: 14),

            const Text(
              'No deals available',
              style: TextStyle(
                color: AppTheme.headingDark,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              searchText.trim().isNotEmpty
                  ? 'No results match your search.'
                  : 'There are no ${widget.category.toLowerCase()} deals right now.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.bodyGrey,
                fontSize: 13,
              ),
            ),

            const SizedBox(height: 16),

            TextButton(
              onPressed: _loadListings,
              child: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }

  // Food listing card using actual Supabase data
  Widget _buildListingCard(BusinessListings listing) {
    final isExpired = !listing.canReserve;

    Color priceColor = AppTheme.seed;
    if (isExpired){
      priceColor = Colors.grey;
    }

    final isSaved =
        savedItems.contains(listing.listing_id);

    final discount = _calculateDiscount(listing);

    final allergyMatches = AllergyService.findMatches(
      customerAllergies: _customerAllergies,
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    final hasAllergyInfo = AllergyService.hasFoodInformation(
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    return Opacity(
      opacity: isExpired ? 0.65 : 1,
      child: InkWell(
        onTap: () => _openFoodDetails(listing),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: isExpired
                ? Colors.grey.shade100
                : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppTheme.fieldBorder,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.035),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  // Actual image from Supabase
                  ColorFiltered(
                    colorFilter: isExpired
                        ? const ColorFilter.mode(
                            Colors.grey,
                            BlendMode.saturation,
                          )
                        : const ColorFilter.mode(
                            Colors.transparent,
                            BlendMode.multiply,
                          ),
                    child: listing.imageURL.isNotEmpty
                        ? Image.network(
                            listing.imageURL,
                            width: double.infinity,
                            height: 145,
                            fit: BoxFit.cover,
                            errorBuilder:
                                (context, error, stackTrace) {
                              return _imagePlaceholder();
                            },
                          )
                        : _imagePlaceholder(),
                  ),

                  // Discount badge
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
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  // Written by Vincent Nguyen 
                  // Hot deal badge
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
                        child: const Text(
                          '🔥 Hot Deal +15% off',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                  // Unavailable label
                  if (isExpired)
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding:
                            const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius:
                              BorderRadius.circular(8),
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

                  // Save button
                  Positioned(
                    right: 10,
                    top: 10,
                    child: IconButton(
                      onPressed: isExpired
                          ? null
                          : () {
                              _toggleSaved(
                                listing.listing_id,
                              );
                            },
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                      ),
                      icon: Icon(
                        isSaved
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: isExpired
                            ? Colors.grey
                            : isSaved
                                ? AppTheme.seed
                                : AppTheme.iconGrey,
                      ),
                    ),
                  ),
                ],
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(
                  14,
                  12,
                  14,
                  14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Business name + distance
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            listing.business_name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 12,
                            ),
                          ),
                        ),

                        if (listing.distanceMiles != null) ...[
                          const Icon(
                            Icons.near_me_outlined,
                            size: 14,
                            color: AppTheme.bodyGrey,
                          ),

                          const SizedBox(width: 4),

                          Text(
                            '${listing.distanceMiles!.toStringAsFixed(1)} mi',
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 5),

                    // Food title
                    Text(
                      listing.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.headingDark,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    // Food description
                    if (listing.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 5),

                      Text(
                        listing.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.bodyGrey,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],

                    if (_customerAllergies.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 16,
                                color: Colors.orange.shade800,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  allergyMatches.isNotEmpty
                                      ? 'Potential allergy match: ${allergyMatches.join(', ')}. Cross-contact is possible.'
                                      : !hasAllergyInfo
                                          ? 'Allergy information unavailable. Check with the business.'
                                          : 'No selected allergy matches found. This does not guarantee safety.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.orange.shade900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: 10),

                    // Price
                    Row(
                      children: [
                        Text(
                          '\$${listing.price.toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: AppTheme.bodyGrey,
                            fontSize: 12,
                            decoration:
                                TextDecoration.lineThrough,
                          ),
                        ),

                        const SizedBox(width: 8),
                        if (listing.isHotDeal) ...[
                          Text(
                            '\$${listing.discounted_price.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 12,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],

                        Text(
                          '\$${listing.finalPrice.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: priceColor,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    // Pickup information
                    if (isExpired)
                      const Row(
                        children: [
                          Icon(
                            Icons.schedule,
                            size: 15,
                            color: Colors.grey,
                          ),

                          SizedBox(width: 5),

                          Text(
                            'Deal unavailable',
                            style: TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule,
                            size: 15,
                            color: AppTheme.iconGrey,
                          ),

                          const SizedBox(width: 5),

                          Expanded(
                            child: Text(
                              'Pickup by ${_formatTime(listing.pickup_end_time)}',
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

  // Image placeholder
  Widget _imagePlaceholder() {
    return Container(
      width: double.infinity,
      height: 145,
      color: AppTheme.seed.withValues(alpha: 0.10),
      child: const Center(
        child: Icon(
          Icons.restaurant,
          size: 42,
          color: AppTheme.accent,
        ),
      ),
    );
  }

  // Category icons
  IconData _categoryIcon(String category) {
    switch (category) {
      case 'Bakery':
        return Icons.bakery_dining_outlined;

      case 'Restaurant':
        return Icons.restaurant_outlined;

      case 'Cafe':
        return Icons.local_cafe_outlined;

      case 'Deli':
        return Icons.lunch_dining_outlined;

      case 'Grocery':
        return Icons.local_grocery_store_outlined;

      case 'Pizza':
        return Icons.local_pizza_outlined;

      case 'Asian':
        return Icons.ramen_dining_outlined;

      case 'Mexican':
        return Icons.fastfood_outlined;

      case 'Other':
        return Icons.more_horiz;

      default:
        return Icons.restaurant_outlined;
    }
  }
}