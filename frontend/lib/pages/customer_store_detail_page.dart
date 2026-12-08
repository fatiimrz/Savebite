import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/business_listings.dart';
import '../theme/app_theme.dart';
import '../widgets/business_listings_customer.dart';
import '../services/business_profile_service.dart';
import '../services/saved_listings.dart';
import 'food_detail_page.dart';

// Written by Nahyun: Store review feature.
import '../services/store_review_service.dart';
import 'customer_store_reviews_page.dart';

class CustomerStoreDetailPage extends StatefulWidget {
  final String businessId;
  final String businessName;

  const CustomerStoreDetailPage({
    super.key,
    required this.businessId,
    required this.businessName,
  });

  @override
  State<CustomerStoreDetailPage> createState() =>
      _CustomerStoreDetailPageState();
}

class _CustomerStoreDetailPageState
    extends State<CustomerStoreDetailPage> {
  List<BusinessListings> _storeListings = [];
  Map<String, dynamic>? _businessDetails;
  List<String> _customerAllergies = [];

  // Saved heart - Favorites
  String? _customerId;
  Set<String> _savedIds = {};
  Future<void> _saveQueue = Future.value();

  // Written by Nahyun: Store customer review summary.
  List<Map<String, dynamic>> _storeReviews = [];
  bool _isLoadingReviews = true;

  bool _isLoading = true;
  String? _errorMessage;

  bool _showAllHours = false;
  bool _showFullDescription = false;

  static const Color _textDark = AppTheme.headingDark;
  static const Color _textGrey = AppTheme.bodyGrey;
  static const Color _line = Color(0xFFE8E8E5);

  static const Color _green = AppTheme.seed;
  static const Color _blue = Color(0xFF4B87B8);
  static const Color _purple = Color(0xFF8975B8);
  static const Color _coral = Color(0xFFEB806E);

  static const Color _softGreen = Color(0xFFFAFCF5);
  static const Color _softGreenDark = Color(0xFFF7FAF0);

  @override
  void initState() {
    super.initState();
    _loadStoreListings();
    _loadSavedIds();
    savedListingsChanged.addListener(_onSavedChanged);

    // Written by Nahyun: Load store reviews.
    _loadStoreReviews();
  }

  @override
  void dispose() {
    savedListingsChanged.removeListener(_onSavedChanged);
    super.dispose();
  }

  // hearts pressed on other pages (like the food detail page) show up here too
  void _onSavedChanged() {
    final change = savedListingsChanged.value;
    if (change == null || !mounted) return;

    setState(() {
      if (change.saved) {
        _savedIds.add(change.listingId);
      } else {
        _savedIds.remove(change.listingId);
      }
    });
  }

  Future<void> _loadStoreListings() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.businessId.isEmpty) {
        if (!mounted) return;

        setState(() {
          _storeListings = [];
          _businessDetails = null;
          _errorMessage = 'Store information is unavailable.';
        });
        return;
      }

      List<String> customerAllergies = [];

      try {
        final user = FirebaseAuth.instance.currentUser;

        if (user != null) {
          final customer = await Supabase.instance.client
              .from('customers')
              .select('customer_preferences_json')
              .eq('firebase_uid', user.uid)
              .maybeSingle();

          final rawPreferences = customer?['customer_preferences_json'];

          final Map<String, dynamic> preferences =
              rawPreferences is Map
                  ? Map<String, dynamic>.from(rawPreferences)
                  : {};

          final rawAllergies = preferences['allergies'];

          customerAllergies = rawAllergies is List
              ? rawAllergies.map((item) => item.toString()).toList()
              : <String>[];
        }
      } catch (error) {
        debugPrint('Error loading customer allergies: $error');
      }

      final businessDetails =
          await BusinessProfileService().fetchBusinessDetails(
        widget.businessId,
      );

      final response = await Supabase.instance.client
          .from('business_listings')
          .select()
          .eq('business_id', widget.businessId);

      if (!mounted) return;

      final rows = List<Map<String, dynamic>>.from(response);

      setState(() {
        _businessDetails = businessDetails;
        _customerAllergies = customerAllergies;

        _storeListings = 
            rows.map(BusinessListings.fromJson).toList()
              ..sort(
                (a, b) =>
                    a.finalPrice.compareTo(b.finalPrice),
              );
      });
    } catch (error) {
      debugPrint('Error loading store details: $error');

      if (!mounted) return;

      setState(() {
        _storeListings = [];
        _businessDetails = null;
        _errorMessage = 'Failed to load store information.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Written by Nahyun: Fetch store reviews separately.
  Future<void> _loadStoreReviews() async {
    if (!mounted) return;

    setState(() {
      _isLoadingReviews = true;
    });

    try {
      final reviews = await fetchStoreReviews(widget.businessId);

      if (!mounted) return;

      setState(() {
        _storeReviews = reviews;
      });
    } catch (error) {
      debugPrint('Error loading store reviews: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingReviews = false;
        });
      }
    }
  }

  // Written by Nahyun: Open the full store reviews page.
  void _openStoreReviews() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerStoreReviewsPage(
          businessId: widget.businessId,
          businessName: widget.businessName,
        ),
      ),
    );
  }

  Future<void> _loadSavedIds() async {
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
        _savedIds = savedIds;
      });
    } catch (error) {
      debugPrint('Error loading saved ids: $error');
    }
  }

  // customer id for the heart, in case it's not loaded yet
  Future<String?> _fetchCustomerId() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    final res = await Supabase.instance.client
        .from('customers')
        .select('customer_id')
        .eq('firebase_uid', user.uid)
        .maybeSingle();

    return res?['customer_id'] as String?;
  }

  // heart on the store card
  Future<void> _toggleSaved(BusinessListings listing) async {
    final id = listing.listing_id;
    final wasSaved = _savedIds.contains(id);

    setState(() {
      if (wasSaved) {
        _savedIds.remove(id);
      } else {
        _savedIds.add(id);
      }
    });

    // wait for the last request, then send this one
    _saveQueue = _saveQueue.then((_) async {
      final customerId = _customerId ?? await _fetchCustomerId();
      final ok = customerId != null &&
          (wasSaved
              ? await unSaveListing(customerId, id)
              : await saveListing(customerId, id, listing: listing));

      if (!ok && mounted) {
        setState(() {
          if (wasSaved) {
            _savedIds.add(id);
          } else {
            _savedIds.remove(id);
          }
        });
      }
    });
    await _saveQueue;
  }

  Future<void> _openFoodDetails(BusinessListings listing) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FoodDetailPage(listing: listing),
      ),
    );
    if (!mounted) return;
    _loadSavedIds();
  }

  String _formatTime(String time) {
    if (time.isEmpty) return '';

    final parts = time.split(':');

    if (parts.length < 2) return time;

    final hour = int.tryParse(parts[0]);
    final minute = parts[1];

    if (hour == null) return time;

    final period = hour >= 12 ? 'PM' : 'AM';
    final formattedHour = hour % 12 == 0 ? 12 : hour % 12;

    return '$formattedHour:$minute $period';
  }

  String _todayKey() {
    const days = [
      'mon',
      'tue',
      'wed',
      'thu',
      'fri',
      'sat',
      'sun',
    ];

    return days[DateTime.now().weekday - 1];
  }

  String _getHoursForDay(
    Map<dynamic, dynamic> hours,
    String day,
  ) {
    final dayData = hours[day];

    if (dayData is! Map) return 'Closed';

    final open = dayData['open']?.toString() ?? '';
    final close = dayData['close']?.toString() ?? '';

    if (open.isEmpty || close.isEmpty) return 'Closed';

    return '${_formatTime(open)} - ${_formatTime(close)}';
  }

  bool? _isStoreOpen() {
    final rawHours = _businessDetails?['business_hours'];

    if (rawHours is! Map || rawHours.isEmpty) {
      return null;
    }

    final todayData = rawHours[_todayKey()];

    if (todayData is! Map) return false;

    final open = todayData['open']?.toString() ?? '';
    final close = todayData['close']?.toString() ?? '';

    if (open.isEmpty || close.isEmpty) return false;

    int? toMinutes(String time) {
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

    final openMinutes = toMinutes(open);
    final closeMinutes = toMinutes(close);

    if (openMinutes == null || closeMinutes == null) return null;

    final now = DateTime.now();
    final currentMinutes = now.hour * 60 + now.minute;

    if (openMinutes == closeMinutes) return null;

    if (closeMinutes > openMinutes) {
      return currentMinutes >= openMinutes &&
          currentMinutes < closeMinutes;
    }

    return currentMinutes >= openMinutes ||
        currentMinutes < closeMinutes;
  }

  String _formatPhoneNumber(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.length == 10) {
      return '(${digits.substring(0, 3)}) '
          '${digits.substring(3, 6)}-'
          '${digits.substring(6)}';
    }

    if (digits.length == 11 && digits.startsWith('1')) {
      return '+1 (${digits.substring(1, 4)}) '
          '${digits.substring(4, 7)}-'
          '${digits.substring(7)}';
    }

    return phone;
  }

  Widget _buildProfileFallback() {
    return Container(
      color: AppTheme.seed.withValues(alpha: 0.09),
      child: const Center(
        child: Icon(
          Icons.storefront_rounded,
          color: AppTheme.seed,
          size: 32,
        ),
      ),
    );
  }

  Widget _buildStoreHeader(
    String businessName,
    String profileImage,
    String description,
  ) {
    final isOpen = _isStoreOpen();

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _softGreen,
            _softGreenDark,
            AppTheme.background,
          ],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 76,
                height: 76,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _green.withValues(alpha: 0.18),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: profileImage.isNotEmpty
                      ? Image.network(
                          profileImage,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) {
                            return _buildProfileFallback();
                          },
                        )
                      : _buildProfileFallback(),
                ),
              ),

              const SizedBox(width: 15),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      businessName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: _textDark,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: [
                        if (isOpen != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isOpen
                                  ? Colors.white
                                  : const Color(0xFFF1F1EF),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: isOpen ? _green : _textGrey,
                                    shape: BoxShape.circle,
                                  ),
                                ),

                                const SizedBox(width: 6),

                                Text(
                                  isOpen ? 'Open now' : 'Closed',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isOpen ? _green : _textGrey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (description.isNotEmpty) ...[
            const SizedBox(height: 15),

            Text(
              description,
              maxLines: _showFullDescription ? null : 3,
              overflow: _showFullDescription
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: _textDark,
              ),
            ),

            if (description.length > 120) ...[
              const SizedBox(height: 5),

              InkWell(
                onTap: () {
                  setState(() {
                    _showFullDescription = !_showFullDescription;
                  });
                },
                child: Text(
                  _showFullDescription
                      ? 'Show less'
                      : 'Read more',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _green,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required Color iconColor,
    required String value,
    String? subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              size: 18,
              color: iconColor,
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: _textDark,
                  ),
                ),

                if (subtitle != null) ...[
                  const SizedBox(height: 3),

                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _textGrey,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessHours() {
    final rawHours = _businessDetails?['business_hours'];

    if (rawHours is! Map || rawHours.isEmpty) {
      return const SizedBox.shrink();
    }

    final hours = Map<dynamic, dynamic>.from(rawHours);
    final today = _todayKey();
    final todayHours = _getHoursForDay(hours, today);

    const days = [
      ['mon', 'Monday'],
      ['tue', 'Tuesday'],
      ['wed', 'Wednesday'],
      ['thu', 'Thursday'],
      ['fri', 'Friday'],
      ['sat', 'Saturday'],
      ['sun', 'Sunday'],
    ];

    return Column(
      children: [
        InkWell(
          onTap: () {
            setState(() {
              _showAllHours = !_showAllHours;
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _coral.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.schedule_outlined,
                    size: 18,
                    color: _coral,
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Text(
                    todayHours == 'Closed'
                        ? 'Closed today'
                        : 'Today · $todayHours',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _textDark,
                    ),
                  ),
                ),

                // Written by Nahyun: Show review rating below phone number.
                // Existing business hours behavior remains unchanged.
                Text(
                  _showAllHours ? 'Less' : 'All hours',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _textGrey,
                  ),
                ),

                const SizedBox(width: 3),

                Icon(
                  _showAllHours
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: _textGrey,
                ),
              ],
            ),
          ),
        ),

        if (_showAllHours)
          Padding(
            padding: const EdgeInsets.fromLTRB(46, 4, 0, 10),
            child: Column(
              children: days.map((day) {
                final isToday = day[0] == today;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          day[1],
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isToday
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isToday
                                ? _textDark
                                : _textGrey,
                          ),
                        ),
                      ),

                      Text(
                        _getHoursForDay(hours, day[0]),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isToday
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: isToday
                              ? _green
                              : _textGrey,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  // Written by Nahyun: Show average rating and open all customer reviews.
  Widget _buildReviewRatingRow() {
    if (_isLoadingReviews) {
      return const SizedBox.shrink();
    }

    final averageRating = calculateAverageRating(_storeReviews);

    return InkWell(
      onTap: _openStoreReviews,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFF5B942).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.star_rounded,
                size: 20,
                color: Color(0xFFF5B942),
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Text(
                '${averageRating.toStringAsFixed(1)} / 5.0 (${_storeReviews.length})',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _textDark,
                ),
              ),
            ),

            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: _textGrey,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreInformation() {
    final business = _businessDetails;

    if (business == null) {
      return const SizedBox.shrink();
    }

    final location =
        business['location']?.toString().trim() ?? '';

    final phone =
        business['phone_number']?.toString().trim() ?? '';

    final rawHours = business['business_hours'];
    final hasHours = rawHours is Map && rawHours.isNotEmpty;

    if (location.isEmpty && phone.isEmpty && !hasHours) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (location.isNotEmpty)
            _buildInfoRow(
              icon: Icons.location_on_rounded,
              iconColor: _green,
              value: location,
            ),

          if (phone.isNotEmpty)
            _buildInfoRow(
              icon: Icons.phone_rounded,
              iconColor: _purple,
              value: _formatPhoneNumber(phone),
            ),

          // Written by Nahyun: Review rating directly below phone number.
          _buildReviewRatingRow(),

          if (hasHours) _buildBusinessHours(),
        ],
      ),
    );
  }

  Widget _buildFoodSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Available Food',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: _textDark,
                  ),
                ),
              ),

              if (!_isLoading && _errorMessage == null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _blue.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_storeListings.length} items',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _blue,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 14),

          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 50),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )
          else if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 50),
              child: Center(
                child: Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _textGrey),
                ),
              ),
            )
          else if (_storeListings.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 50),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 44,
                      color: _textGrey,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'No food listings available.',
                      style: TextStyle(color: _textGrey),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._storeListings.map((listing) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: BusinessListingCard(
                  listing: listing,
                  isSaved: _savedIds.contains(listing.listing_id),
                  onSave: () => _toggleSaved(listing),
                  onTap: () => _openFoodDetails(listing),
                  customerAllergies: _customerAllergies,
                ),
              );
            }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final businessName =
        _businessDetails?['business_name']?.toString() ??
        widget.businessName;

    final profileImage =
        _businessDetails?['profile_image_url']
                ?.toString()
                .trim() ??
            '';

    final description =
        _businessDetails?['description']?.toString().trim() ?? '';

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'Store Details',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: _textDark,
          ),
        ),
        centerTitle: true,
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: RefreshIndicator(
              onRefresh: () async {
                // Written by Nahyun: Refresh store information and reviews.
                await Future.wait([
                  _loadStoreListings(),
                  _loadStoreReviews(),
                ]);
              },
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _buildStoreHeader(
                    businessName,
                    profileImage,
                    description,
                  ),

                  if (!_isLoading)
                    _buildStoreInformation(),

                  const Divider(
                    height: 1,
                    color: _line,
                  ),

                  _buildFoodSection(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}