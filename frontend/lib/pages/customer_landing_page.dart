import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'dart:math';
import 'package:frontend/data/business_listings.dart';
import 'package:frontend/services/fetch_business_listing_customer.dart';
import 'package:go_router/go_router.dart';
import 'package:google_places_flutter/google_places_flutter.dart';
import 'package:google_places_flutter/model/prediction.dart';
import '../services/saved_listings.dart';
import '../widgets/business_listings_customer.dart';
import '../theme/app_theme.dart';
import '../widgets/notification_bell.dart';
import 'category_results_page.dart';
import 'customer_search_page.dart';
import 'food_detail_page.dart';
import 'customer_all_listings_page.dart';
import 'customer_my_orders_page.dart';
import 'customer_cart_page.dart';
import '../services/notifications_service.dart';
import '../services/customer_cart_service.dart';
import '../widgets/close_form.dart';

/// Displays nearby food listings, saved items, and customer navigation.
class CustomerLandingPage extends StatefulWidget {
  const CustomerLandingPage({super.key});

  @override
  State<CustomerLandingPage> createState() => _CustomerLandingPageState();
}

class _CustomerLandingPageState extends State<CustomerLandingPage> {
  // Get nearby business listings based on customer location.
  List<BusinessListings> _listings = [];

  // Random 3-item samples for the home sections.
  // Picked again on every load/refresh, not on every rebuild.
  List<BusinessListings> _hotDealSample = [];
  List<BusinessListings> _nearbySample = [];
  bool _isLoadingListings = true;
  String? _listingMessages;
  List<String> _customerAllergies = [];

  @override
  void initState() {
    super.initState();
    _loadNearbyListings();
    _loadingSavedListings();
    savedListingsChanged.addListener(_onSavedChanged);
  }

  // keeps the saved tab in sync with hearts pressed on other pages
  void _onSavedChanged() {
    final change = savedListingsChanged.value;
    if (change == null || !mounted) {
      return;
    }

    setState(() {
      if (change.saved) {
        savedItems.add(change.listingId);
        final listing = change.listing;
        if(listing != null && !_savedListings.any((l) => l.listing_id == change.listingId)){
          _savedListings.add(listing);
        }
      }
      else {
        savedItems.remove(change.listingId);
        _savedListings.removeWhere((l) => l.listing_id == change.listingId);
      }
    });

    // no listing object came with it, so fetch it from the database
    if (change.saved && change.listing == null) {
      _loadingSavedListings();
    }
  }

  Future<void> _refreshPage() async {
    await Future.wait([
      _loadNearbyListings(),
      _loadingSavedListings(),
    ]);
  }


  // Pick 3 random hot deals and 3 random nearby listings.
  void _pickSamples() {
    final hot = _listings.where((l) => l.isHotDeal).toList()..shuffle(Random());
    // Deals Near You skips hot deals (they have their own section).
    final all = _listings.where((l) => !l.isHotDeal).toList()..shuffle(Random());

    _hotDealSample = hot.take(3).toList();
    _nearbySample = all.take(3).toList();
  }

  //Written by Vincent Nguyen
  //Swaps the shown deals for their newest version without picking new random ones
  //Deals that were deleted or sold out are removed
  void _updateSamples() {
    final latest = <String, BusinessListings>{};
    for(final listing in _listings){
      latest[listing.listing_id] = listing;
    }

    final hot = <BusinessListings>[];
    for(final listing in _hotDealSample){
      final fresh = latest[listing.listing_id];
      if(fresh != null){
        hot.add(fresh);
      }
    }

    final nearby = <BusinessListings>[];
    for(final listing in _nearbySample){
      final fresh = latest[listing.listing_id];
      if(fresh != null){
        nearby.add(fresh);
      }
    }

    _hotDealSample = hot;
    _nearbySample = nearby;
  }

  //Written by Vincent Nguyen
  //Reloads listings and saved items when the customer comes back to home
  void _refreshAfterReturn() {
    if(!mounted){
      return;
    }
    _loadingSavedListings();
    _loadNearbyListings(reshuffle: false);
  }

  Future<void> _loadNearbyListings({bool reshuffle = true}) async {
    if (!mounted) return;

    if(reshuffle){
      setState(() {
        _isLoadingListings = true;
        _listingMessages = null;
      });
    }

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        if (mounted) {
          setState(() {
            _listings = [];
            _listingMessages = 'Please sign in to view nearby deals.';
          });
        }
        return;
      }

      final customer = await Supabase.instance.client
          .from('customers')
          .select('first_name, location, latitude, longitude, customer_preferences_json')
          .eq('firebase_uid', user.uid)
          .maybeSingle();

      // Display the location saved in the customer profile.
      final savedLocation = customer?['location']?.toString().trim();
      final savedFirstName = customer?['first_name']?.toString().trim();

      if (mounted) {
        setState(() {
          _firstName =
              savedFirstName != null && savedFirstName.isNotEmpty
                  ? savedFirstName
                  : null;
          selectedLocation =
              savedLocation != null && savedLocation.isNotEmpty
                  ? savedLocation
                  : 'Set your location';
        });
      }

      final latitude = (customer?['latitude'] as num?)?.toDouble();
      final longitude = (customer?['longitude'] as num?)?.toDouble();

      if (latitude == null || longitude == null) {
        if (mounted) {
          setState(() {
            _listings = [];
            _listingMessages =
                'Your location is not available. Please update your profile.';
          });
        }
        return;
      }
  //edited below by jen line 96 to 110
      final rawPreferences = customer?['customer_preferences_json'];

      final Map<String, dynamic> prefs =
          rawPreferences is Map
              ? Map<String, dynamic>.from(rawPreferences)
              : {};

      final customerRadius = (prefs['distance'] as num?)?.toDouble() ?? 10;

      final budgetMin = (prefs['budget_min'] as num?)?.toDouble();
      final budgetMax = (prefs['budget_max'] as num?)?.toDouble();
      final budgetMaxExclusive = prefs['budget_max_exclusive'] == true;

      final rawAllergies = prefs['allergies'];

      final customerAllergies = rawAllergies is List
          ? rawAllergies.map((item) => item.toString()).toList()
          : <String>[];

      // Fetch nearby listings using the Supabase RPC function.
      final rows = await fetchingBusinessListingNearby(
        longitude,
        latitude,
        customerRadius,
      );

      if (!mounted) return;

      setState(() {
        // Skip listings outside the saved budget.
       _listings = rows.map(BusinessListings.fromJson).where((listing) {
          final price = listing.finalPrice;

          if (budgetMin != null && price < budgetMin) return false;

          if (budgetMax != null && budgetMaxExclusive && price >= budgetMax) {
            return false;
          }

          if (budgetMax != null && !budgetMaxExclusive && price > budgetMax) {
            return false;
          }

          return true;
        }).toList();
        _customerAllergies = customerAllergies;
      });
      
    } catch (error) {
      debugPrint('Error loading nearby listings: $error');

      if (mounted) {
        setState(() {
          _listings = [];
          _listingMessages = 'Failed to load nearby food listings.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingListings = false;
          if(reshuffle){
            _pickSamples();
          }
          else{
            _updateSamples();
          }
        });
      }
    }
  }

  // Loads the saved listings into save tab
  Future<void> _loadingSavedListings() async {
    try{
      final user = FirebaseAuth.instance.currentUser;

    if(user == null){
      return;
    }

    final res = await Supabase.instance.client
      .from('customers')
      .select('customer_id')
      .eq('firebase_uid', user.uid)
      .maybeSingle();

    final customerId = res?['customer_id'] as String?;

    if(customerId == null){
      return;
    }

    final saved_ids = await fetchSavedListingsId(customerId);
    final rows = await fetchBusinessListingDetails(saved_ids.toList());

    if(!mounted){
      return;
    }

    setState(() {
      _customerId = customerId;
      savedItems = saved_ids;
      _savedListings = rows.map(BusinessListings.fromJson).toList();
    });

    }
    catch(error){
      debugPrint('Error loading saved listings: $error');
    }
    finally{
      if(mounted){
        setState(() => _loadingSaved = false);
      }
    }
  }

  // Display the location stored in Supabase.
  String selectedLocation = 'Loading location...';


  // First name shown in the "Welcome" line on the home header.
  String? _firstName;

  // Bottom navigation
  int currentIndex = 0;

  // Scroll controller for visible vertical scrollbar
  final ScrollController _scrollController = ScrollController();

  // Saved listing IDs and details loaded from Supabase.
  // Added variables used for saved item listings
  Set<String> savedItems = <String>{};
  String? _customerId;
  List<BusinessListings> _savedListings = [];
  bool _loadingSaved = true;


  @override
  void dispose() {
    savedListingsChanged.removeListener(_onSavedChanged);
    _scrollController.dispose();
    super.dispose();
  }

  // Save / unsave listing by listing ID
  // Toggle whether a listing is saved.
  Future<void> _toggleSaved(BusinessListings listing) async {
    try{
      final customerId = _customerId;
      if(customerId == null){
        return;
      }

      final isSaved = savedItems.contains(listing.listing_id);

      setState(() {
        if(isSaved){
          savedItems.remove(listing.listing_id);
          _savedListings.removeWhere((l) => l.listing_id == listing.listing_id);
        }
        else {
          savedItems.add(listing.listing_id);
          _savedListings.add(listing);
        }
      });

      final successful = isSaved
        ? await unSaveListing(customerId, listing.listing_id)
        : await saveListing(customerId, listing.listing_id, listing: listing);

      if(!successful && mounted){
        setState(() {
          if(isSaved){
            savedItems.add(listing.listing_id);
            _savedListings.add(listing);
          }
          else {
            savedItems.remove(listing.listing_id);
            _savedListings.removeWhere((l) => l.listing_id == listing.listing_id);
          }
        });
      }
    }
    catch(error){
      debugPrint('Error updating saved listing: $error');
    }
  }

  // Open actual food details page
  // reload saved list when coming back from detail
  Future<void> _openFoodDetails(BusinessListings listing) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FoodDetailPage(listing: listing)),
    );
    if (!mounted) return;
    _refreshAfterReturn();
  }

  // Open category page
  void _openCategory(String category) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryResultsPage(category: category),
      ),
    ).then((_) => _refreshAfterReturn());
  }

  // Location picker
  //
  // Use Google Places to select and save the customer location.
  // Save only location, latitude, and longitude.
  Future<void> _showLocationPicker() async {
    final _address = TextEditingController();
    final _city = TextEditingController();
    final _state = TextEditingController();
    final _zipcode = TextEditingController();

    String picked_street = '';
    double? latitude;
    double? longitude;
    String? errorMessage;
    bool isSaving = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialongState) {
            return AlertDialog(
              title: CloseForm(
                title: 'Your Location',
                onClose: () => Navigator.pop(dialogContext, false),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GooglePlaceAutoCompleteTextField(
                        textEditingController: _address,
                        googleAPIKey: "AIzaSyAUxjBPwushYeag80z1uiO1FK75XzKSiOE",
                        boxDecoration: const BoxDecoration(),
                        inputDecoration: const InputDecoration(
                          labelText: '123 Main Street',
                          prefixIcon: Icon(Icons.location_on_outlined),
                        ),
                        debounceTime: 500,
                        isLatLngRequired: true,
                        getPlaceDetailWithLatLng: (Prediction prediction) {
                          latitude = double.tryParse(prediction.lat ?? '');
                          longitude = double.tryParse(prediction.lng ?? '');
                          picked_street = _address.text.trim();
                        },
                        itemClick: (Prediction prediction) {
                          // Reused from Customer Preferences.
                          final description = prediction.description ?? '';
                          final addressParts = description.split(',');

                          if (addressParts.isNotEmpty) {
                            _address.text = addressParts[0].trim();
                          }

                          if (addressParts.length >= 3) {
                            _city.text = addressParts[1].trim();

                            int stateZipIndex;

                            if (addressParts.length >= 4) {
                              stateZipIndex = addressParts.length - 2;
                            } else {
                              stateZipIndex = 2;
                            }

                            final stateZip =
                                addressParts[stateZipIndex].trim().split(' ');

                            if (stateZip.isNotEmpty) {
                              _state.text = stateZip[0].trim();
                            }
                          }
                        },
                      ),

                      const SizedBox(height: 16),

                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _city,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'City',
                              ),
                            ),
                          ),

                          const SizedBox(width: 12),

                          Expanded(
                            child: TextFormField(
                              controller: _state,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                labelText: 'State',
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _zipcode,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Zip code',
                        ),
                      ),

                      if (errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (latitude == null ||
                              longitude == null ||
                              _address.text.trim() != picked_street) {
                            setDialongState(() {
                              errorMessage =
                                  'Please choose your address from drop down menu';
                            });
                            return;
                          }

                          if (_city.text.trim().isEmpty ||
                              _state.text.trim().isEmpty ||
                              _zipcode.text.trim().isEmpty) {
                            setDialongState(() {
                              errorMessage =
                                  'Please fill in city, state, and zip';
                            });
                            return;
                          }

                          final user = FirebaseAuth.instance.currentUser;

                          if (user == null) {
                            setDialongState(() {
                              errorMessage = 'Please sign in first.';
                            });
                            return;
                          }

                          final fullLocation =
                              '${_address.text.trim()}, ${_city.text.trim()}, ${_state.text.trim()} ${_zipcode.text.trim()}';

                          setDialongState(() {
                            isSaving = true;
                            errorMessage = null;
                          });

                          try {
                            // Update only location fields.
                            // Do not modify customer_preferences_json.
                            final updatedCustomer =
                                await Supabase.instance.client
                                    .from('customers')
                                    .update({
                                      'location': fullLocation,
                                      'latitude': latitude,
                                      'longitude': longitude,
                                    })
                                    .eq('firebase_uid', user.uid)
                                    .select('customer_id')
                                    .maybeSingle();

                            if (updatedCustomer == null) {
                              throw Exception(
                                'Customer location could not be updated.',
                              );
                            }

                            if (!dialogContext.mounted) return;

                            Navigator.pop(dialogContext, true);
                          } catch (error) {
                            if (!dialogContext.mounted) return;

                            setDialongState(() {
                              isSaving = false;
                              errorMessage =
                                  'Failed to save location. Please try again.';
                            });

                            debugPrint('Error saving customer location: $error');
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Use this location'),
                ),
              ],
            );
          },
        );
      },
    );

      // Reload the saved address and nearby listings after successful update.
    if (confirmed == true && mounted) {
      await _loadNearbyListings();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location updated successfully!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    // Match the existing Preferences dialog behavior.
    // Controllers are intentionally not disposed here because the
    // Google Places widget may still reference them during dialog dismissal.
  }

  // Open customer's shopping cart.
  void _openCart() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CustomerCartPage(),
      ),
    ).then((_) => _refreshAfterReturn());
  }

  // Read-only My Orders page; does not modify reservation logic.
  void _openMyOrders() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CustomerMyOrdersPage(),
      ),
    );
  }

  // Open a new-listing notification or the customer's orders.
  Future<void> _openFromNotification(AppNotification notification) async {
    final listingId = notification.listingId;

    if(notification.type == 'new_listing' && listingId != null){
      final rows = await fetchBusinessListingDetails([listingId]);
      if(!mounted){
        return;
      }

      BusinessListings? listing;
      if(rows.isNotEmpty){
        listing = BusinessListings.fromJson(rows.first);
      }

      if(listing == null || !listing.canReserve){
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Deal is no longer available'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      _openFoodDetails(listing);
      return;
    }

    _openMyOrders();
  }

  // Horizontal category item
  Widget _horizontalCategory(String title, IconData icon) {
    Color iconColor;

    switch (title) {
      case 'Bakery':
        iconColor = const Color(0xFFD99A6C); // Soft orange
        break;

      case 'Restaurant':
        iconColor = const Color(0xFFD98989); // Soft coral
        break;

      case 'Cafe':
        iconColor = const Color(0xFFAA896D); // Warm brown
        break;

      case 'Deli':
        iconColor = const Color(0xFF6FAE91); // Sage green
        break;

      case 'Grocery':
        iconColor = const Color(0xFF91A86A); // Olive green
        break;

      case 'Pizza':
        iconColor = const Color(0xFFE4A16B); // Peach
        break;

      case 'Asian':
        iconColor = const Color(0xFFA68AC2); // Lavender
        break;

      case 'Mexican':
        iconColor = const Color(0xFFD1AD61); // Mustard
        break;

      default:
        iconColor = const Color(0xFF929292); // Grey
    }

    return Padding(
      padding: const EdgeInsets.only(right: 18),
      child: InkWell(
        onTap: () => _openCategory(title),
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 62,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 26,
                color: iconColor,
              ),

              const SizedBox(height: 8),

              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.headingDark,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Home content
  Widget _buildHomeContent() {
    // Use the listing's isHotDeal field to build the Hot Deals section.
    // Only show listings selected as Hot Deals by businesses.
    final hotDeals = _listings.where((listing) => listing.isHotDeal).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SaveBite',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),

                if (_firstName != null)
                  Text(
                    'Welcome, $_firstName!',
                    style: const TextStyle(
                      color: AppTheme.bodyGrey,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                const SizedBox(height: 4),
              ],
            ),

            // Nahyun: My Orders button + existing notification bell.
            // Cart, My Orders, and Notifications.
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Cart (with item count badge)
                ListenableBuilder(
                  listenable: CustomerCartService.instance,
                  builder: (context, _) {
                    final cartCount = CustomerCartService.instance.itemCount;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        IconButton(
                          onPressed: _openCart,
                          tooltip: 'My Cart',
                          icon: const Icon(
                            Icons.shopping_cart_outlined,
                            color: AppTheme.seed,
                            size: 26,
                          ),
                        ),
                        if (cartCount > 0)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: IgnorePointer(
                              child: Container(
                                constraints: const BoxConstraints(minWidth: 18),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.seed,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  cartCount > 99 ? '99+' : '$cartCount',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),

                const SizedBox(width: 4),

                // My Orders
                IconButton(
                  onPressed: _openMyOrders,
                  tooltip: 'My Orders',
                  icon: const Icon(
                    Icons.shopping_bag_outlined,
                    color: AppTheme.seed,
                    size: 27,
                  ),
                ),

                const SizedBox(width: 4),

                NotificationBell(role: false, onOpen: _openFromNotification),
              ],
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Selected location
        InkWell(
          onTap: _showLocationPicker,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 10,
              horizontal: 2,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 20,
                  color: AppTheme.seed,
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Current Location',
                        style: TextStyle(
                          color: AppTheme.headingDark,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        selectedLocation,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.bodyGrey,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),

                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 24,
                  color: AppTheme.bodyGrey,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 15),

        // Categories
        Text(
          'Categories',
          style: Theme.of(context).textTheme.titleLarge,
        ),

        const SizedBox(height: 2),

        // Categories scroll horizontally.
        SizedBox(
          height: 75,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _horizontalCategory(
                'Bakery',
                Icons.bakery_dining_outlined,
              ),
              _horizontalCategory(
                'Restaurant',
                Icons.restaurant_outlined,
              ),
              _horizontalCategory(
                'Cafe',
                Icons.local_cafe_outlined,
              ),
              _horizontalCategory(
                'Deli',
                Icons.lunch_dining_outlined,
              ),
              _horizontalCategory(
                'Grocery',
                Icons.local_grocery_store_outlined,
              ),
              _horizontalCategory(
                'Pizza',
                Icons.local_pizza_outlined,
              ),
              _horizontalCategory(
                'Asian',
                Icons.ramen_dining_outlined,
              ),
              _horizontalCategory(
                'Mexican',
                Icons.fastfood_outlined,
              ),
              _horizontalCategory(
                'Other',
                Icons.more_horiz,
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // Hot Deals section.
        // Nahyun: Add See All navigation without changing
        // the existing listing retrieval or card behavior.
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.local_fire_department,
                  color: Colors.deepOrange,
                ),
                const SizedBox(width: 6),
                Text(
                  'Hot Deals',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Colors.deepOrange,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),

            TextButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CustomerAllListingsPage(
                      listings: hotDeals,
                      hotDealsMode: true,
                    ),
                  ),
                ).then((_) => _refreshAfterReturn());
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'See All',
                    style: TextStyle(
                      color: AppTheme.seed,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),

                  SizedBox(width: 4),

                  Icon(
                    Icons.arrow_forward_ios,
                    size: 12,
                    color: AppTheme.seed,
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Actual nearby food listings from Supabase
        if (_isLoadingListings)
          const SizedBox(
            height: 180,
            child: Center(
              child: CircularProgressIndicator(),
            ),
          )

        //Nahyun: Show an empty message when there are no Hot Deals.
        else if (hotDeals.isEmpty)
          SizedBox(
            height: 180,
            child: Center(
              child: Text(
                _listingMessages ?? 'No Hot Deals available nearby right now.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.bodyGrey,
                ),
              ),
            ),
          )
        else
          // Shows 3 random hot deals in a scroll box. Reloads on refresh.
          SizedBox(
            height: 440,
            child: Scrollbar(
              thumbVisibility: false,
              child: ListView.builder(
                scrollDirection: Axis.vertical,
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: _hotDealSample.length,
                itemBuilder: (context, index) {
                  final listing = _hotDealSample[index];

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: BusinessListingCard(
                      listing: listing,
                      isSaved: savedItems.contains(listing.listing_id),
                      onSave: () => _toggleSaved(listing),
                      onTap: () => _openFoodDetails(listing),
                      customerAllergies: _customerAllergies,
                    ),
                  );
                },
              ),
            ),
          ),

        const SizedBox(height: 8),

        // Deals Near You: 3 random listings + See All (existing see-all page)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Deals Near You',
              style: Theme.of(context).textTheme.titleLarge,
            ),

            TextButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CustomerAllListingsPage(
                      listings: _listings.where((l) => !l.isHotDeal).toList(),
                    ),
                  ),
                ).then((_) => _refreshAfterReturn());
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'See All',
                    style: TextStyle(
                      color: AppTheme.seed,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),

                  SizedBox(width: 4),

                  Icon(
                    Icons.arrow_forward_ios,
                    size: 12,
                    color: AppTheme.seed,
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        if (!_isLoadingListings && _nearbySample.isEmpty)
          SizedBox(
            height: 120,
            child: Center(
              child: Text(
                _listingMessages ?? 'No food listings available nearby right now.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.bodyGrey,
                ),
              ),
            ),
          )
        else if (!_isLoadingListings)
          // Shows 3 random nearby listings in a scroll box. Reloads on refresh.
          SizedBox(
            height: 440,
            child: Scrollbar(
              thumbVisibility: false,
              child: ListView.builder(
                scrollDirection: Axis.vertical,
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: _nearbySample.length,
                itemBuilder: (context, index) {
                  final listing = _nearbySample[index];

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: BusinessListingCard(
                      listing: listing,
                      isSaved: savedItems.contains(listing.listing_id),
                      onSave: () => _toggleSaved(listing),
                      onTap: () => _openFoodDetails(listing),
                      customerAllergies: _customerAllergies,
                    ),
                  );
                },
              ),
            ),
          ),

        const SizedBox(height: 24),
      ],
    );
  }

  // Saved content
  Widget _buildSavedContent() {
    // Display saved listings loaded from Supabase.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Saved', style: Theme.of(context).textTheme.headlineLarge),

        const SizedBox(height: 8),

        const Text(
          'Your saved food deals.',
          style: TextStyle(color: AppTheme.bodyGrey),
        ),

        const SizedBox(height: 24),

        if(_loadingSaved)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 80),
              child: CircularProgressIndicator(),
              ),
          )
        else if(_savedListings.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 80),
              child: Column(
                children: [
                  Icon(Icons.favorite_border, size: 48, color: AppTheme.iconGrey),
                  SizedBox(height: 12),
                  Text('No saved items', style: TextStyle(color: AppTheme.bodyGrey)),
                ],
              ),
            ),
          )

        else
          ..._savedListings.map((listing) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: BusinessListingCard(
                listing: listing,
                isSaved: true,
                onSave: () => _toggleSaved(listing),
                customerAllergies: _customerAllergies,
                onTap: () => _openFoodDetails(listing)),
            );
          })
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refreshPage,
          child: Scrollbar(
            controller: _scrollController,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: currentIndex == 2
                        ? _buildSavedContent()
                        : _buildHomeContent(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),

      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: (index) {
          // Profile
          if (index == 3) {
            context.push('/profile');
            return;
          }

          // Search
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CustomerSearchPage()),
            ).then((_) => _refreshAfterReturn());
            return;
          }

          // Home or Saved
          setState(() {
            currentIndex = index;
          });
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: AppTheme.seed,
        unselectedItemColor: AppTheme.iconGrey,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),

          BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Search'),

          BottomNavigationBarItem(
            icon: Icon(Icons.favorite_border),
            activeIcon: Icon(Icons.favorite),
            label: 'Saved',
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

// Category card
class CategoryCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  const CategoryCard({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.seed.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.fieldBorder),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 34, color: AppTheme.seed),

            const SizedBox(height: 8),

            Text(
              title,
              style: const TextStyle(
                color: AppTheme.headingDark,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}