import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/allergy_service.dart';

import '../data/business_listings.dart';
import '../services/fetch_business_listing_customer.dart';
import '../theme/app_theme.dart';
import '../services/category_service.dart';
import 'customer_store_detail_page.dart';
import 'food_detail_page.dart';

class CustomerSearchPage extends StatefulWidget {
  const CustomerSearchPage({super.key});

  @override
  State<CustomerSearchPage> createState() => _CustomerSearchPageState();
}

class _CustomerSearchPageState extends State<CustomerSearchPage> {
  static const Color _ink = Color(0xFF244B3E);
  static const Color _muted = Color(0xFF77837B);
  static const Color _softGreen = Color(0xFFEAF3EC);
  static const Color _line = Color(0xFFE4E8E1);

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final MapController _mapController = MapController();

  LatLng? _customerLocation;
  bool _isLoading = true;
  String? _errorMessage;

  List<BusinessListings> _listings = [];
  List<String> _customerAllergies = [];

  final Map<String, LatLng> _businessLocations = {};

  // Business profile images from businesses.profile_image_url.
  // Key: business_id
  // Value: profile_image_url
  final Map<String, String> _businessProfileImages = {};

  String searchText = '';
  String? selectedBusinessId;
  bool showListView = false;
  bool _showSearchSuggestions = false;

  double _customerDistance = 10;
  double _selectedDistance = 10;
  double? _selectedBudget;
  String? _selectedCategory;
  bool _distanceInitialized = false;
  bool _hotDealsOnly = false;
  bool _availableNow = false;
  String _sortBy = 'closest';

  static const Map<String, String> _sortLabels = {
    'closest': 'Closest first',
    'price': 'Lowest price',
    'discount': 'Biggest discount',
  };

  static const List<double> _distanceOptions = [5, 10, 25, 50, 100];

  List<String> _categories = CategoryService.categories;

  @override
  void initState() {
    super.initState();
    _loadCustomerAndListings();
    CategoryService.getCategories().then((cats) {
      if (mounted) setState(() => _categories = cats);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _mapController.dispose();
    super.dispose();
  }

  // ============================================================
  // LOAD CUSTOMER, LISTINGS, BUSINESS LOCATIONS AND PROFILE PHOTOS
  // ============================================================

  Future<void> _loadCustomerAndListings() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final firebaseUser = FirebaseAuth.instance.currentUser;

      if (firebaseUser == null) {
        throw Exception('Please sign in to view nearby deals.');
      }

      final supabase = Supabase.instance.client;

      final customer = await supabase
          .from('customers')
          .select('latitude, longitude, customer_preferences_json')
          .eq('firebase_uid', firebaseUser.uid)
          .maybeSingle();

      if (customer == null) {
        throw Exception('Customer profile was not found.');
      }

      final latitude = (customer['latitude'] as num?)?.toDouble();

      final longitude = (customer['longitude'] as num?)?.toDouble();

      if (latitude == null || longitude == null) {
        throw Exception(
          'Customer location is not available. Please update your profile.',
        );
      }

      final preferences =
          customer['customer_preferences_json'] as Map<String, dynamic>?;
      final rawAllergies = preferences?['allergies'];

      final customerAllergies = rawAllergies is List
          ? rawAllergies.map((item) => item.toString()).toList()
          : <String>[]; // Edited by Jen

      final savedDistance =
          (preferences?['distance'] as num?)?.toDouble() ?? 10;

      if (!_distanceInitialized) {
        _selectedDistance = savedDistance;
        _distanceInitialized = true;
      }

      _customerDistance = savedDistance;

      // Keep Vincent's existing nearby-listings RPC.
      final rows = await fetchingBusinessListingNearby(
        longitude,
        latitude,
        _selectedDistance,
      );

      final listings = rows.map(BusinessListings.fromJson).toList();

      final businessIds = listings
          .map((listing) => listing.business_id)
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      final locations = <String, LatLng>{};

      // NEW: Business profile photo map.
      final profileImages = <String, String>{};

      // Preserve coordinates returned by the listings RPC.
      for (final listing in listings) {
        if (listing.business_id.isNotEmpty &&
            listing.latitude != null &&
            listing.longitude != null) {
          locations[listing.business_id] = LatLng(
            listing.latitude!,
            listing.longitude!,
          );
        }
      }

      // Fetch business coordinates and profile images together.
      if (businessIds.isNotEmpty) {
        try {
          final businesses = await supabase
              .from('businesses')
              .select('business_id, latitude, longitude, profile_image_url')
              .inFilter('business_id', businessIds);

          for (final business in businesses) {
            final id = business['business_id']?.toString();

            if (id == null || id.isEmpty) {
              continue;
            }

            final lat = (business['latitude'] as num?)?.toDouble();

            final lng = (business['longitude'] as num?)?.toDouble();

            if (lat != null && lng != null) {
              locations[id] = LatLng(lat, lng);
            }

            // NEW: Read actual business profile image URL.
            final profileImageUrl =
                business['profile_image_url']?.toString().trim() ?? '';

            if (profileImageUrl.isNotEmpty) {
              profileImages[id] = profileImageUrl;
            }
          }
        } catch (error) {
          debugPrint('Error loading business information: $error');
        }
      }

      if (!mounted) return;

      setState(() {
        _customerLocation = LatLng(latitude, longitude);
        _listings = listings;
        _customerAllergies = customerAllergies;

        _businessLocations
          ..clear()
          ..addAll(locations);

        // NEW: Save profile images for markers and cards.
        _businessProfileImages
          ..clear()
          ..addAll(profileImages);

        selectedBusinessId = null;
      });
    } catch (error) {
      debugPrint('Error loading search listings: $error');

      if (!mounted) return;

      setState(() {
        _listings = [];
        _businessLocations.clear();
        _businessProfileImages.clear();

        _errorMessage = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ============================================================
  // FILTERING
  // ============================================================

  //Edited by Vincent Nguyen 10/29/26
  //Includes available now, sory by and hot deals
  List<BusinessListings> get filteredDeals {
    final query = searchText.trim().toLowerCase();

    final results = _listings.where((listing) {
      final matchesSearch =
          query.isEmpty ||
          listing.title.toLowerCase().contains(query) ||
          listing.business_name.toLowerCase().contains(query) ||
          listing.category.toLowerCase().contains(query) ||
          listing.description.toLowerCase().contains(query);

      final matchesBudget =
          _selectedBudget == null || listing.finalPrice <= _selectedBudget!;

      final matchesCategory =
          _selectedCategory == null ||
          listing.category.toLowerCase() == _selectedCategory!.toLowerCase();

      final matchesDistance =
          listing.distanceMiles == null ||
          listing.distanceMiles! <= _selectedDistance;

      final matchesHotDeal = !_hotDealsOnly || listing.isHotDeal;

      final matchesAvailableNow = !_availableNow || _pickupStillOpen(listing);

      return matchesSearch &&
          matchesBudget &&
          matchesCategory &&
          matchesDistance &&
          matchesHotDeal &&
          matchesAvailableNow;
    }).toList();

    if (_sortBy == 'price') {
      results.sort((a, b) => a.finalPrice.compareTo(b.finalPrice));
    }
    if (_sortBy == 'discount') {
      results.sort((a, b) => b.discountPercent.compareTo(a.discountPercent));
    }
    return results;
  }

  //True if the pickup time hasn't passed yet.
  //expires_at is pickup end + 1 hour, so pickup end = expires_at - 1 hour
  bool _pickupStillOpen(BusinessListings listing) {
    final expires = listing.expiresAt;
    if (expires == null) {
      return listing.canReserve;
    }
    final pickupEnd = expires.subtract(const Duration(hours: 1));
    return DateTime.now().isBefore(pickupEnd);
  }

  Map<String, List<BusinessListings>> _groupByBusiness(
    List<BusinessListings> listings,
  ) {
    final grouped = <String, List<BusinessListings>>{};

    for (final listing in listings) {
      if (listing.business_id.isEmpty) continue;

      grouped.putIfAbsent(listing.business_id, () => []).add(listing);
    }

    return grouped;
  }

  List<BusinessListings> get _searchSuggestions =>
      searchText.trim().isEmpty ? [] : filteredDeals;

  // ============================================================
  // NAVIGATION AND SELECTION
  // ============================================================

  void _selectBusiness(String businessId) {
    setState(() {
      selectedBusinessId = businessId;
      _showSearchSuggestions = false;
      showListView = false;
    });

    _searchFocusNode.unfocus();

    final location = _businessLocations[businessId];

    if (location != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mapController.move(location, 14);
        }
      });
    }
  }

  void _selectSearchResult(BusinessListings listing) {
    _selectBusiness(listing.business_id);
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocusNode.unfocus();

    setState(() {
      searchText = '';
      selectedBusinessId = null;
      _showSearchSuggestions = false;
    });
  }

  void _openFoodDetail(BusinessListings listing) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FoodDetailPage(listing: listing)),
    );
  }

  void _openStoreDetail(List<BusinessListings> listings) {
    if (listings.isEmpty || listings.first.business_id.isEmpty) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerStoreDetailPage(
          businessId: listings.first.business_id,
          businessName: listings.first.business_name,
        ),
      ),
    );
  }

  // ============================================================
  // FILTER STATE
  // ============================================================

  //Written by Vincent Nguyen 10/29/26
  //Counts how many filters are being applying to display to customer
  int get _activeFilterCount {
    int count = 0;
    if (_selectedDistance != _customerDistance) {
      count++;
    }
    if (_selectedBudget != null) {
      count++;
    }
    if (_selectedCategory != null) {
      count++;
    }
    if (_hotDealsOnly) {
      count++;
    }
    if (_availableNow) {
      count++;
    }
    if (_sortBy != 'closest') {
      count++;
    }
    return count;
  }

  bool get _hasActiveFilters => _activeFilterCount > 0;

  Future<void> _clearAllFilters() async {
    final distanceChanged = _selectedDistance != _customerDistance;

    setState(() {
      _selectedDistance = _customerDistance;
      _selectedBudget = null;
      _selectedCategory = null;
      _hotDealsOnly = false;
      _availableNow = false;
      _sortBy = 'closest';
      selectedBusinessId = null;
      _showSearchSuggestions = false;
    });

    if (distanceChanged) {
      await _loadCustomerAndListings();
    }
  }

  Future<void> _removeDistanceFilter() async {
    setState(() {
      _selectedDistance = _customerDistance;
      selectedBusinessId = null;
    });

    await _loadCustomerAndListings();
  }

  void _removeBudgetFilter() {
    setState(() {
      _selectedBudget = null;
      selectedBusinessId = null;
    });
  }

  void _removeCategoryFilter() {
    setState(() {
      _selectedCategory = null;
      selectedBusinessId = null;
    });
  }

  // ============================================================
  // FILTER BOTTOM SHEET
  // ============================================================

  void _showFilterSheet() {
    double temporaryDistance = _selectedDistance;
    double? temporaryBudget = _selectedBudget;
    String? temporaryCategory = _selectedCategory;
    bool tempHotDeals = _hotDealsOnly;
    bool tempAvailableNow = _availableNow;
    String tempSort = _sortBy;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Find your perfect deal',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),

                  const Text(
                    'Make nearby discoveries your own.',
                    style: TextStyle(color: AppTheme.bodyGrey),
                  ),

                  const SizedBox(height: 24),

                  const Text(
                    'Distance',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),

                  const SizedBox(height: 8),

                  DropdownButtonFormField<double>(
                    value: temporaryDistance,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(
                        Icons.near_me_outlined,
                        color: AppTheme.seed,
                      ),
                    ),
                    items: [
                      if (!_distanceOptions.contains(temporaryDistance))
                        DropdownMenuItem(
                          value: temporaryDistance,
                          child: Text(
                            'Within ${temporaryDistance.toStringAsFixed(0)} miles',
                          ),
                        ),
                      ..._distanceOptions.map(
                        (distance) => DropdownMenuItem(
                          value: distance,
                          child: Text(
                            'Within ${distance.toStringAsFixed(0)} miles',
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setSheetState(() => temporaryDistance = value);
                      }
                    },
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    'Budget',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),

                  const SizedBox(height: 8),

                  DropdownButtonFormField<double?>(
                    value: temporaryBudget,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(
                        Icons.attach_money,
                        color: AppTheme.seed,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem<double?>(
                        value: null,
                        child: Text('Any price'),
                      ),
                      DropdownMenuItem<double?>(
                        value: 5,
                        child: Text('Up to \$5'),
                      ),
                      DropdownMenuItem<double?>(
                        value: 10,
                        child: Text('Up to \$10'),
                      ),
                      DropdownMenuItem<double?>(
                        value: 15,
                        child: Text('Up to \$15'),
                      ),
                      DropdownMenuItem<double?>(
                        value: 25,
                        child: Text('Up to \$25'),
                      ),
                      DropdownMenuItem<double?>(
                        value: 50,
                        child: Text('Up to \$50'),
                      ),
                    ],
                    onChanged: (value) {
                      setSheetState(() => temporaryBudget = value);
                    },
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    'Category',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),

                  const SizedBox(height: 8),

                  DropdownButtonFormField<String?>(
                    value: temporaryCategory,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(
                        Icons.restaurant_outlined,
                        color: AppTheme.seed,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All categories'),
                      ),
                      ..._categories.map(
                        (category) => DropdownMenuItem<String?>(
                          value: category,
                          child: Text(category),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      setSheetState(() => temporaryCategory = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  //Written by Vincent Nguyen 10/29/26
                  //The toggles and dropdown menu for filtering
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      '🔥 Hot Deals only',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text('Extra 15% off the sale price'),
                    value: tempHotDeals,
                    activeTrackColor: AppTheme.seed,
                    onChanged: (value) {
                      setSheetState(() => tempHotDeals = value);
                    },
                  ),

                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Available now',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text('Pickup time has not passed yet'),
                    value: tempAvailableNow,
                    activeTrackColor: AppTheme.seed,
                    onChanged: (value) {
                      setSheetState(() => tempAvailableNow = value);
                    },
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'Sort by',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),

                  const SizedBox(height: 8),

                  DropdownButtonFormField<String>(
                    value: tempSort,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(
                        Icons.swap_vert_rounded,
                        color: AppTheme.seed,
                      ),
                    ),
                    items: _sortLabels.entries.map((entry) {
                      return DropdownMenuItem<String>(
                        value: entry.key,
                        child: Text(entry.value),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setSheetState(() => tempSort = value);
                      }
                    },
                  ),

                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _clearAllFilters();
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Clear Filters'),
                    ),
                  ),

                  const SizedBox(height: 10),

                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        final distanceChanged =
                            temporaryDistance != _selectedDistance;

                        setState(() {
                          _selectedDistance = temporaryDistance;
                          _selectedBudget = temporaryBudget;
                          _selectedCategory = temporaryCategory;
                          _hotDealsOnly = tempHotDeals;
                          _availableNow = tempAvailableNow;
                          _sortBy = tempSort;
                          selectedBusinessId = null;
                          _showSearchSuggestions = false;
                        });

                        Navigator.pop(sheetContext);

                        if (distanceChanged) {
                          _loadCustomerAndListings();
                        }
                      },
                      child: const Text('Show Deals'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // ACTIVE FILTER CHIPS
  // ============================================================

  Widget _buildActiveFilters() {
    if (!_hasActiveFilters) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (_selectedDistance != _customerDistance)
                  InputChip(
                    label: Text('${_selectedDistance.toStringAsFixed(0)} mi'),
                    onDeleted: _removeDistanceFilter,
                    deleteIcon: const Icon(Icons.close, size: 15),
                  ),

                if (_selectedBudget != null)
                  InputChip(
                    label: Text(
                      'Under \$${_selectedBudget!.toStringAsFixed(0)}',
                    ),
                    onDeleted: _removeBudgetFilter,
                    deleteIcon: const Icon(Icons.close, size: 15),
                  ),

                if (_selectedCategory != null)
                  InputChip(
                    label: Text(_selectedCategory!),
                    onDeleted: _removeCategoryFilter,
                    deleteIcon: const Icon(Icons.close, size: 15),
                  ),
                if (_hotDealsOnly)
                  InputChip(
                    label: const Text('🔥 Hot Deals'),
                    onDeleted: () {
                      setState(() => _hotDealsOnly = false);
                    },
                    deleteIcon: const Icon(Icons.close, size: 16),
                  ),
                if (_availableNow)
                  InputChip(
                    label: const Text('Available now'),
                    onDeleted: () {
                      setState(() => _availableNow = false);
                    },
                    deleteIcon: const Icon(Icons.close, size: 16),
                  ),
                if (_sortBy != 'closest')
                  InputChip(
                    label: Text(_sortLabels[_sortBy] ?? ''),
                    onDeleted: () {
                      setState(() => _sortBy = 'closest');
                    },
                    deleteIcon: const Icon(Icons.close, size: 16),
                  ),
              ],
            ),
          ),

          TextButton(onPressed: _clearAllFilters, child: const Text('Clear')),
        ],
      ),
    );
  }

  // ============================================================
  // BUSINESS PROFILE AVATAR
  // ============================================================

  Widget _buildBusinessAvatar({
    required String businessId,
    double size = 32,
    bool selected = false,
  }) {
    final imageUrl = _businessProfileImages[businessId]?.trim() ?? '';

    Widget fallback() {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: selected ? Colors.white.withOpacity(0.18) : _softGreen,
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        child: Icon(
          Icons.storefront_rounded,
          size: size * 0.58,
          color: selected ? Colors.white : AppTheme.seed,
        ),
      );
    }

    if (imageUrl.isEmpty) {
      return fallback();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.32),
      child: Image.network(
        imageUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return fallback();
        },
      ),
    );
  }

  // ============================================================
  // BUSINESS MAP MARKERS
  // ============================================================

  List<Marker> _buildBusinessMarkers(List<BusinessListings> results) {
    final grouped = _groupByBusiness(results);
    final markers = <Marker>[];

    for (final entry in grouped.entries) {
      final location = _businessLocations[entry.key];

      if (location == null) continue;

      final selected = selectedBusinessId == entry.key;

      final listings = entry.value;

      final lowestPrice = listings
          .map((listing) => listing.finalPrice)
          .reduce((a, b) => a < b ? a : b);

      markers.add(
        Marker(
          point: location,
          width: 164,
          height: 80,
          child: GestureDetector(
            onTap: () => _selectBusiness(entry.key),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? _ink : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? _ink : _line,
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.13),
                        blurRadius: 9,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // NEW: Actual business profile photo.
                      _buildBusinessAvatar(
                        businessId: entry.key,
                        size: 32,
                        selected: selected,
                      ),

                      const SizedBox(width: 7),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              listings.first.business_name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: selected ? Colors.white : _ink,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),

                            const SizedBox(height: 2),

                            Text(
                              '${listings.length} deals · from \$${lowestPrice.toStringAsFixed(2)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: selected ? Colors.white70 : _muted,
                                fontSize: 9,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Icon(
                  Icons.arrow_drop_down,
                  size: 20,
                  color: selected ? _ink : Colors.white,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return markers;
  }

  // ============================================================
  // LISTING IMAGE
  // ============================================================

  Widget _buildListingImage(
    BusinessListings listing, {
    required double width,
    required double height,
  }) {
    Widget fallback() {
      return Container(
        width: width,
        height: height,
        color: _softGreen,
        child: const Icon(Icons.restaurant_rounded, color: AppTheme.seed),
      );
    }

    if (listing.imageURL.trim().isEmpty) {
      return fallback();
    }

    return Image.network(
      listing.imageURL,
      width: width,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => fallback(),
    );
  }

  // ============================================================
  // SEARCH HEADER
  // ============================================================

  Widget _buildSearchHeader(int dealCount, int storeCount) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: _line),
                  ),
                  child: TextField(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    style: const TextStyle(fontSize: 14, color: _ink),
                    decoration: InputDecoration(
                      hintText: 'Search food or stores...',
                      hintStyle: const TextStyle(fontSize: 13, color: _muted),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: _muted,
                      ),
                      suffixIcon: searchText.isNotEmpty
                          ? IconButton(
                              onPressed: _clearSearch,
                              icon: const Icon(Icons.close, size: 19),
                            )
                          : null,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      border: InputBorder.none,
                    ),
                    onChanged: (value) {
                      setState(() {
                        searchText = value;
                        selectedBusinessId = null;
                        _showSearchSuggestions = value.trim().isNotEmpty;
                      });
                    },
                    onSubmitted: (_) {
                      final suggestions = _searchSuggestions;

                      if (suggestions.isNotEmpty) {
                        _selectSearchResult(suggestions.first);
                      }
                    },
                  ),
                ),
              ),

              const SizedBox(width: 10),

              Stack(
                clipBehavior: Clip.none,
                children: [
                  Material(
                    color: _softGreen,
                    borderRadius: BorderRadius.circular(15),
                    child: InkWell(
                      onTap: _showFilterSheet,
                      borderRadius: BorderRadius.circular(15),
                      child: const SizedBox(
                        width: 50,
                        height: 52,
                        child: Icon(Icons.tune_rounded, color: _ink),
                      ),
                    ),
                  ),

                  if (_activeFilterCount > 0)
                    Positioned(
                      top: -5,
                      right: -5,
                      child: CircleAvatar(
                        radius: 10,
                        backgroundColor: AppTheme.seed,
                        child: Text(
                          '$_activeFilterCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 10),

          Row(
            children: [
              _headerStat(
                Icons.near_me_outlined,
                'Within ${_selectedDistance.toStringAsFixed(0)} mi',
              ),

              const SizedBox(width: 13),

              _headerStat(Icons.storefront_outlined, '$storeCount stores'),

              const SizedBox(width: 13),

              _headerStat(Icons.local_offer_outlined, '$dealCount deals'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerStat(IconData icon, String label) {
    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.seed),

          const SizedBox(width: 4),

          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SEARCH SUGGESTIONS
  // ============================================================

  Widget _buildSearchSuggestions() {
    final suggestions = _searchSuggestions;

    final grouped = _groupByBusiness(suggestions);

    final query = searchText.trim().toLowerCase();

    final matchingStores = grouped.entries
        .where(
          (entry) =>
              entry.value.first.business_name.toLowerCase().contains(query),
        )
        .toList();

    return Container(
      constraints: const BoxConstraints(maxHeight: 235),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.fieldBorder),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 12),
        ],
      ),

      // Material ensures ListTile ink effects are visible.
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: suggestions.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No matching food or stores found.',
                  style: TextStyle(color: AppTheme.bodyGrey),
                ),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  if (matchingStores.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(14, 12, 14, 4),
                      child: Text(
                        'STORES',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.bodyGrey,
                          letterSpacing: 1,
                        ),
                      ),
                    ),

                    ...matchingStores.map(
                      (entry) => ListTile(
                        dense: true,

                        // NEW: Business profile image.
                        leading: _buildBusinessAvatar(
                          businessId: entry.key,
                          size: 40,
                        ),

                        title: Text(
                          entry.value.first.business_name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),

                        subtitle: Text('${entry.value.length} deals available'),

                        trailing: IconButton(
                          tooltip: 'View store',
                          icon: const Icon(
                            Icons.open_in_new_rounded,
                            color: AppTheme.seed,
                            size: 20,
                          ),
                          onPressed: () => _openStoreDetail(entry.value),
                        ),

                        onTap: () => _selectBusiness(entry.key),
                      ),
                    ),
                  ],

                  const Padding(
                    padding: EdgeInsets.fromLTRB(14, 10, 14, 4),
                    child: Text(
                      'FOOD',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.bodyGrey,
                        letterSpacing: 1,
                      ),
                    ),
                  ),

                  ...suggestions
                      .take(12)
                      .map(
                        (listing) => ListTile(
                          dense: true,

                          leading: const Icon(
                            Icons.restaurant_menu_rounded,
                            color: AppTheme.seed,
                          ),

                          title: Text(
                            listing.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),

                          subtitle: Text(
                            listing.business_name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),

                          trailing: Text(
                            '\$${listing.finalPrice.toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: AppTheme.seed,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          onTap: () => _selectSearchResult(listing),
                        ),
                      ),
                ],
              ),
      ),
    );
  }

  // ============================================================
  // MAIN BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final results = filteredDeals;

    final grouped = _groupByBusiness(results);

    final selectedListings = selectedBusinessId == null
        ? null
        : grouped[selectedBusinessId];

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new, size: 20, color: _ink),
        ),
        title: const Text(
          'Discover',
          style: TextStyle(
            color: _ink,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: CircleAvatar(
              backgroundColor: _softGreen,
              child: Icon(
                Icons.local_offer_rounded,
                color: AppTheme.seed,
                size: 20,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                _buildSearchHeader(results.length, grouped.length),

                _buildActiveFilters(),

                if (_showSearchSuggestions && searchText.trim().isNotEmpty)
                  _buildSearchSuggestions(),

                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _errorMessage != null
                      ? _buildErrorView()
                      : showListView
                      ? _buildListView(results)
                      : _buildMapView(results, selectedListings),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // ERROR VIEW
  // ============================================================

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 42, color: AppTheme.iconGrey),

            const SizedBox(height: 12),

            Text(
              _errorMessage ?? 'Unable to load listings.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.bodyGrey),
            ),

            const SizedBox(height: 16),

            FilledButton(
              onPressed: _loadCustomerAndListings,
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // MAP VIEW
  // ============================================================

  Widget _buildMapView(
    List<BusinessListings> results,
    List<BusinessListings>? selectedListings,
  ) {
    final customerLocation = _customerLocation;

    if (customerLocation == null) {
      return const Center(child: Text('Customer location is not available.'));
    }

    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: customerLocation,
              initialZoom: 10,
              minZoom: 3,
              maxZoom: 18,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.savebite.frontend',
              ),

              MarkerLayer(markers: _buildBusinessMarkers(results)),

              MarkerLayer(
                markers: [
                  Marker(
                    point: customerLocation,
                    width: 70,
                    height: 55,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: Colors.blue,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                        ),

                        const SizedBox(height: 3),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'You',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppTheme.bodyGrey,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
        ),

        Positioned(
          top: 14,
          left: 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.10),
                  blurRadius: 10,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.storefront_rounded,
                  color: AppTheme.seed,
                  size: 17,
                ),

                const SizedBox(width: 6),

                Text(
                  '${_groupByBusiness(results).length} stores nearby',
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),

        Positioned(
          right: 14,
          bottom: selectedListings == null ? 24 : 258,
          child: Column(
            children: [
              _buildMapButton(
                icon: Icons.add,
                onTap: () {
                  final camera = _mapController.camera;

                  _mapController.move(
                    camera.center,
                    (camera.zoom + 1).clamp(3.0, 18.0).toDouble(),
                  );
                },
              ),

              const SizedBox(height: 9),

              _buildMapButton(
                icon: Icons.remove,
                onTap: () {
                  final camera = _mapController.camera;

                  _mapController.move(
                    camera.center,
                    (camera.zoom - 1).clamp(3.0, 18.0).toDouble(),
                  );
                },
              ),

              const SizedBox(height: 9),

              _buildMapButton(
                icon: Icons.my_location,
                onTap: () => _mapController.move(customerLocation, 10),
              ),

              const SizedBox(height: 9),

              _buildMapButton(
                icon: Icons.view_list_rounded,
                onTap: () {
                  setState(() {
                    showListView = true;
                    selectedBusinessId = null;
                    _showSearchSuggestions = false;
                  });
                },
              ),
            ],
          ),
        ),

        if (selectedListings != null)
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: _buildStorePreview(selectedListings),
          ),

        if (results.isEmpty)
          Center(
            child: Container(
              padding: const EdgeInsets.all(20),
              margin: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 38,
                    color: AppTheme.iconGrey,
                  ),

                  SizedBox(height: 8),

                  Text(
                    'No deals found',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),

                  SizedBox(height: 4),

                  Text(
                    'Try changing your search or filters.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ============================================================
  // MAP CONTROL BUTTON
  // ============================================================

  Widget _buildMapButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      elevation: 3,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(width: 44, height: 44, child: Icon(icon, color: _ink)),
      ),
    );
  }

  // ============================================================
  // SELECTED STORE PREVIEW
  // ============================================================

  Widget _buildStorePreview(List<BusinessListings> listings) {
    final store = listings.first;
    final shown = listings.take(2).toList();

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.fieldBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.14),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // NEW: Actual business profile image.
              _buildBusinessAvatar(businessId: store.business_id, size: 40),

              const SizedBox(width: 10),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.business_name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),

                    Text(
                      '${listings.length} deals  •  '
                      '${store.distanceMiles?.toStringAsFixed(1) ?? '?'} mi away',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.bodyGrey,
                      ),
                    ),
                  ],
                ),
              ),

              IconButton(
                onPressed: () {
                  setState(() {
                    selectedBusinessId = null;
                  });
                },
                icon: const Icon(Icons.close, size: 19),
              ),
            ],
          ),

          const SizedBox(height: 10),

          ...shown.map(
            (listing) => Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: InkWell(
                onTap: () => _openFoodDetail(listing),
                borderRadius: BorderRadius.circular(10),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: _buildListingImage(listing, width: 38, height: 38),
                    ),

                    const SizedBox(width: 9),

                    Expanded(
                      child: Text(
                        listing.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                    ),

                    const SizedBox(width: 6),

                    Text(
                      '\$${listing.finalPrice.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.seed,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          SizedBox(
            width: double.infinity,
            height: 39,
            child: FilledButton.icon(
              onPressed: () => _openStoreDetail(listings),
              icon: const Icon(Icons.storefront_rounded, size: 17),
              label: const Text('Explore This Store'),
              style: FilledButton.styleFrom(
                backgroundColor: _ink,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LIST VIEW
  // ============================================================

  Widget _buildListView(List<BusinessListings> results) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fresh finds for you',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    Text(
                      '${results.length} nearby deals',
                      style: const TextStyle(
                        color: AppTheme.bodyGrey,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    showListView = false;
                    selectedBusinessId = null;
                  });
                },
                icon: const Icon(Icons.map_outlined, size: 17),
                label: const Text('Map'),
              ),
            ],
          ),
        ),

        Expanded(
          child: results.isEmpty
              ? const Center(
                  child: Text(
                    'No deals found',
                    style: TextStyle(color: AppTheme.bodyGrey),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: results.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final listing = results[index];

                    final discount = listing.discountPercent;

                    final allergyMatches = AllergyService.findMatches(
                      customerAllergies: _customerAllergies,
                      ingredients: listing.ingredients,
                      allergens: listing.allergens,
                    );

                    final hasAllergyInfo = AllergyService.hasFoodInformation(
                      ingredients: listing.ingredients,
                      allergens: listing.allergens,
                    );

                    return Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      elevation: 1.5,
                      child: InkWell(
                        onTap: () => _openFoodDetail(listing),
                        borderRadius: BorderRadius.circular(18),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: _buildListingImage(
                                      listing,
                                      width: 105,
                                      height: 112,
                                    ),
                                  ),

                                  if (discount > 0)
                                    Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.seed,
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                        ),
                                        child: Text(
                                          '$discount% OFF',
                                          style: const TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),

                              const SizedBox(width: 12),

                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    InkWell(
                                      onTap: () => _openStoreDetail([listing]),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.storefront_outlined,
                                            size: 13,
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
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),

                                          const Icon(
                                            Icons.chevron_right,
                                            size: 14,
                                            color: AppTheme.seed,
                                          ),
                                        ],
                                      ),
                                    ),

                                    const SizedBox(height: 5),

                                    Text(
                                      listing.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _ink,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),

                                    if (listing.description.trim().isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text(
                                          listing.description,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: AppTheme.bodyGrey,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),

                                    if (_customerAllergies.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.shade50,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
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
                                                      ? 'Potential allergy match: ${allergyMatches.join(', ')}'
                                                      : !hasAllergyInfo
                                                      ? 'Allergy information unavailable. Check with the business.'
                                                      : 'No selected allergy matches found. This does not guarantee safety.',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    color:
                                                        Colors.orange.shade900,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),

                                    const SizedBox(height: 7),

                                    Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 7,
                                      children: [
                                        Text(
                                          '\$${listing.price.toStringAsFixed(2)}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.bodyGrey,
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                        //Written by Vincent Nguyen 10/29/26
                                        //Now in search page it stays consistent throughout the app with hot deal pricing
                                        if (listing.isHotDeal)
                                          Text(
                                            '\$${listing.discounted_price.toStringAsFixed(2)}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.bodyGrey,
                                              decoration:
                                                  TextDecoration.lineThrough,
                                            ),
                                          ),

                                        Text(
                                          '\$${listing.finalPrice.toStringAsFixed(2)}',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            color: AppTheme.seed,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),

                                        if (listing.isHotDeal)
                                          const Text(
                                            '🔥 Hot Deal',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.orange,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                      ],
                                    ),

                                    const SizedBox(height: 5),

                                    Text(
                                      '${listing.distanceMiles?.toStringAsFixed(1) ?? '?'} mi'
                                      '  •  Pickup by ${listing.pickup_end_time}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppTheme.bodyGrey,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
