import 'package:firebase_auth/firebase_auth.dart';

import '../services/allergy_service.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/business_listings.dart';
import '../theme/app_theme.dart';
import '../services/customer_cart_service.dart';
import '../services/saved_listings.dart';
import 'customer_cart_page.dart';
import 'customer_store_detail_page.dart';

class FoodDetailPage extends StatefulWidget {
  final BusinessListings listing;

  const FoodDetailPage({super.key, required this.listing});

  @override
  State<FoodDetailPage> createState() => _FoodDetailPageState();
}

class _FoodDetailPageState extends State<FoodDetailPage> {
  // Written by Nahyun: Image slider
  final PageController _imagePageController = PageController();

  List<String> _customerAllergies = [];
  List<String> _imageUrls = [];
  int _currentImageIndex = 0;

  // Saved (heart) state for this listing.
  String? _customerId;
  bool _isSaved = false;
  Future<void> _saveQueue = Future.value();
  late BusinessListings _listing;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    _listing = widget.listing;

    // Show the existing main image immediately.
    if (widget.listing.imageURL.isNotEmpty) {
      _imageUrls = [widget.listing.imageURL];
    }

    _loadListingImages();
    _loadCustomerAllergies();
    _loadSavedState();
    _refreshListing();
    savedListingsChanged.addListener(_onSavedChanged);
  }

  // hearts pressed on other pages (like the store page) show up here too
  void _onSavedChanged() {
    final change = savedListingsChanged.value;
    if (change == null || !mounted) return;
    if (change.listingId != widget.listing.listing_id) return;

    setState(() => _isSaved = change.saved);
  }


  //Written by Vincent Nguyen
  //Gets the newest version of the listing so business edits show up right away
  Future<void> _refreshListing() async {
    try{
      final row = await Supabase.instance.client
          .from('business_listings')
          .select()
          .eq('listing_id', widget.listing.listing_id)
          .maybeSingle();

      if(!mounted){
        return;
      }

      if(row == null || row['is_draft'] == true){
        setState(() => _gone = true);
        return;
      }

      final data = <String, dynamic>{
        ...row,
        'business_name': widget.listing.business_name,
      };

      setState(() {
        _listing = BusinessListings.fromJson(data);
      });
    }
    catch(error){
      debugPrint('Error refreshing listing: $error');
    }
  }

  // Load the customer's saved state for this listing (same logic as the landing page).
  Future<void> _loadSavedState() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final res = await Supabase.instance.client
          .from('customers')
          .select('customer_id')
          .eq('firebase_uid', user.uid)
          .maybeSingle();

      final customerId = res?['customer_id'] as String?;
      if (customerId == null) return;

      final savedIds = await fetchSavedListingsId(customerId);

      if (!mounted) return;

      setState(() {
        _customerId = customerId;
        _isSaved = savedIds.contains(widget.listing.listing_id);
      });
    } catch (error) {
      debugPrint('Error loading saved state: $error');
    }
  }

  // Save / unsave this listing from the heart button.
  Future<void> _toggleSaved() async {
    final customerId = _customerId;
    if (customerId == null) return;

    final wasSaved = _isSaved;
    setState(() => _isSaved = !wasSaved);

    // wait for the last request, then send this one
    _saveQueue = _saveQueue.then((_) async {
      final ok = wasSaved
          ? await unSaveListing(customerId, widget.listing.listing_id)
          : await saveListing(
              customerId,
              widget.listing.listing_id,
              listing: widget.listing,
            );

      if (!ok && mounted) {
        setState(() => _isSaved = wasSaved);
      }
    });
    await _saveQueue;
  }

  // Written by Nahyun: Load all uploaded images without changing Vincent's model.
  Future<void> _loadListingImages() async {
    try {
      final response = await Supabase.instance.client
          .from('business_listings')
          .select('image_urls')
          .eq('listing_id', widget.listing.listing_id)
          .maybeSingle();

      if (!mounted) return;

      final rawImages = response?['image_urls'];

      if (rawImages is List) {
        final images = rawImages
            .map((image) => image.toString().trim())
            .where((url) => url.isNotEmpty)
            .take(3)
            .toList();

        if (images.isNotEmpty) {
          setState(() {
            _imageUrls = images;
            _currentImageIndex = 0;
          });

          if (_imagePageController.hasClients) {
            _imagePageController.jumpToPage(0);
          }
        }
      }
    } catch (error) {
      // Keep the original main image if the query fails.
      debugPrint('Error loading listing images: $error');
    }
  }

  Future<void> _loadCustomerAllergies() async {
    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) return;

      final customer = await Supabase.instance.client
          .from('customers')
          .select('customer_preferences_json')
          .eq('firebase_uid', user.uid)
          .maybeSingle();

      final rawPreferences = customer?['customer_preferences_json'];

      final Map<String, dynamic> preferences = rawPreferences is Map
          ? Map<String, dynamic>.from(rawPreferences)
          : {};

      final rawAllergies = preferences['allergies'];

      final allergies = rawAllergies is List
          ? rawAllergies.map((item) => item.toString()).toList()
          : <String>[];

      if (!mounted) return;

      setState(() {
        _customerAllergies = allergies;
      });
    } catch (error) {
      debugPrint('Error loading customer allergies: $error');
    }
  }

  @override
  void dispose() {
    savedListingsChanged.removeListener(_onSavedChanged);
    _imagePageController.dispose();
    super.dispose();
  }

  // Written by Nahyun: Image slider
  Widget _buildImageSlider() {
    if (_imageUrls.isEmpty) {
      return _imagePlaceholder();
    }

    return SizedBox(
      height: 250,
      child: Stack(
        children: [
          PageView.builder(
            controller: _imagePageController,
            itemCount: _imageUrls.length,
            onPageChanged: (index) {
              setState(() {
                _currentImageIndex = index;
              });
            },
            itemBuilder: (context, index) {
              return Image.network(
                _imageUrls[index],
                width: double.infinity,
                height: 250,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) {
                  return _imagePlaceholder();
                },
              );
            },
          ),

          // Written by Nahyun: Show page number only when multiple images exist.
          if (_imageUrls.length > 1)
            Positioned(
              top: 16,
              right: 64,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_currentImageIndex + 1} / ${_imageUrls.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

          // Written by Nahyun: Page indicator dots.
          if (_imageUrls.length > 1)
            Positioned(
              bottom: 14,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_imageUrls.length, (index) {
                  final isSelected = index == _currentImageIndex;

                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: isSelected ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  // Written by Nahyun: Preserve the existing image fallback.
  Widget _imagePlaceholder() {
    return Container(
      height: 250,
      width: double.infinity,
      color: AppTheme.seed.withValues(alpha: 0.1),
      child: const Center(
        child: Icon(Icons.restaurant, size: 60, color: AppTheme.seed),
      ),
    );
  }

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

  @override
  Widget build(BuildContext context) {
    final listing = _listing;

    final discount = listing.discountPercent;

    bool canReserve = listing.canReserve;
    if(_gone){
      canReserve = false;
    }

    final allergyMatches = AllergyService.findMatches(
      customerAllergies: _customerAllergies,
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    final hasAllergyInfo = AllergyService.hasFoodInformation(
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Food Details'),
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    primary: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Written by Nahyun: Image slider with deal badges and heart (same as listing cards)
                        Stack(
                          children: [
                            _buildImageSlider(),

                            if (canReserve && discount > 0)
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

                            if (canReserve && listing.isHotDeal)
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
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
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
                                  onPressed: canReserve ? _toggleSaved : null,
                                  icon: Icon(
                                    _isSaved
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    color: !canReserve
                                        ? Colors.grey
                                        : _isSaved
                                        ? AppTheme.seed
                                        : AppTheme.iconGrey,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Category
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.seed.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  listing.category.isNotEmpty
                                      ? listing.category
                                      : 'Uncategorized',
                                  style: const TextStyle(
                                    color: AppTheme.seed,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),

                              if (_customerAllergies.isNotEmpty) ...[
                                const SizedBox(height: 20),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.shade50,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.orange.shade200,
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.warning_amber_outlined,
                                        color: Colors.orange.shade800,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          allergyMatches.isNotEmpty
                                              ? 'Potential allergy match: ${allergyMatches.join(', ')}. Check the ingredients and contact the business about possible cross-contact before reserving.'
                                              : !hasAllergyInfo
                                              ? 'Allergy information is unavailable. Contact the business before reserving.'
                                              : 'No selected allergy matches were found in the listed information. This does not guarantee the food is safe.',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: Colors.orange.shade900,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              const SizedBox(height: 14),

                              // Food title
                              Text(
                                listing.title,
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.headingDark,
                                ),
                              ),

                              const SizedBox(height: 6),

                              // Business profile
                              // UI update: Navigate to the store detail page.
                              InkWell(
                                onTap: listing.business_id.isEmpty
                                    ? null
                                    : () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                CustomerStoreDetailPage(
                                                  businessId:
                                                      listing.business_id,
                                                  businessName:
                                                      listing.business_name,
                                                ),
                                          ),
                                        );
                                      },
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor: AppTheme.seed
                                            .withValues(alpha: 0.10),
                                        child: const Icon(
                                          Icons.storefront_outlined,
                                          color: AppTheme.seed,
                                        ),
                                      ),

                                      const SizedBox(width: 12),

                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              listing.business_name,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color: AppTheme.headingDark,
                                              ),
                                            ),

                                            const SizedBox(height: 3),

                                            Text(
                                              listing.business_id.isEmpty
                                                  ? 'Store information unavailable'
                                                  : 'View store and other available food',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppTheme.bodyGrey,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      if (listing.business_id.isNotEmpty)
                                        const Icon(
                                          Icons.chevron_right,
                                          color: AppTheme.iconGrey,
                                        ),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(height: 20),

                              // Price
                              Row(
                                children: [
                                  Text(
                                    '\$${listing.finalPrice.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.seed,
                                    ),
                                  ),

                                  const SizedBox(width: 12),

                                  //Hot Deal: the sale price is crossed out too
                                  if (listing.isHotDeal) ...[
                                    Text(
                                      '\$${listing.discounted_price.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        color: AppTheme.bodyGrey,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],

                                  Text(
                                    '\$${listing.price.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      color: AppTheme.bodyGrey,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),

                                  const Spacer(),

                                  if (discount > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade50,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '$discount% OFF',
                                        style: TextStyle(
                                          color: Colors.red.shade700,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (listing.isHotDeal) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange.shade50,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '🔥 Hot Deal: extra ${listing.hotDealPercentText}% off the sale price',
                                    style: TextStyle(
                                      color: Colors.orange.shade800,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],

                              const SizedBox(height: 24),
                              const Divider(),
                              const SizedBox(height: 20),

                              // Description
                              _sectionTitle('Description'),
                              const SizedBox(height: 8),

                              Text(
                                listing.description.isNotEmpty
                                    ? listing.description
                                    : 'No description available.',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.bodyGrey,
                                  height: 1.5,
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Ingredients
                              _sectionTitle('Ingredients'),
                              const SizedBox(height: 8),

                              Text(
                                listing.ingredients.isNotEmpty
                                    ? listing.ingredients
                                    : 'Not provided',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.bodyGrey,
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Allergens
                              _sectionTitle('Allergen Information'),
                              const SizedBox(height: 8),

                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.warning_amber_outlined,
                                      color: Colors.orange.shade800,
                                    ),

                                    const SizedBox(width: 10),

                                    Expanded(
                                      child: Text(
                                        listing.allergens.isNotEmpty
                                            ? listing.allergens
                                            : 'Allergen information not provided. Please check with the business.',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Colors.orange.shade900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 24),

                              // Pickup
                              _sectionTitle('Pickup Information'),
                              const SizedBox(height: 12),

                              _infoRow(
                                Icons.access_time,
                                'Pickup Time',
                                _pickupText(listing),
                              ),

                              const SizedBox(height: 12),

                              _infoRow(
                                Icons.inventory_2_outlined,
                                'Available Quantity',
                                '${listing.quantity} remaining',
                              ),

                              const SizedBox(height: 30),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Add to Cart button
                Container(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    20,
                    20,
                    20 + MediaQuery.of(context).padding.bottom,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: AppTheme.fieldBorder),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: canReserve
                          ? () {
                              final added = CustomerCartService.instance
                                  .addItem(listing);

                              if (!added) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Unable to add more of this item.',
                                    ),
                                  ),
                                );
                                return;
                              }

                              final messenger = ScaffoldMessenger.of(context);
                              final navigator = Navigator.of(context);

                              messenger.hideCurrentSnackBar();

                              messenger.showSnackBar(
                                SnackBar(
                                  content: const Text('Added to cart!'),
                                  duration: const Duration(seconds: 3),
                                  action: SnackBarAction(
                                    label: 'VIEW CART',
                                    onPressed: () {
                                      messenger.removeCurrentSnackBar();

                                      if (!navigator.mounted) return;

                                      navigator.pushReplacement(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const CustomerCartPage(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                            }
                          : null,
                      child: Text(
                        canReserve ? 'Add to Cart' : 'Currently Unavailable',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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

  String _pickupText(BusinessListings listing) {
    final end = _formatTime(listing.pickup_end_time);
    if (listing.pickup_start_time.isEmpty ||
        listing.pickup_start_time == listing.pickup_end_time) {
      return 'By $end';
    }
    return '${_formatTime(listing.pickup_start_time)} - $end';
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: AppTheme.headingDark,
      ),
    );
  }

  Widget _infoRow(IconData icon, String title, String value) {
    return Row(
      children: [
        Icon(icon, size: 22, color: AppTheme.seed),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
              ),

              const SizedBox(height: 3),

              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppTheme.headingDark,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
