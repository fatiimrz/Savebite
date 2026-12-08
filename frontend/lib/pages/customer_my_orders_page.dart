import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/business_listings.dart';
import '../theme/app_theme.dart';
import 'track_my_order_page.dart';

import '../services/store_review_service.dart';
import 'customer_write_review_page.dart';

import '../services/cart_order_group_service.dart';
import 'store_order_details_page.dart';
import 'customer_order_receipt_page.dart';
import 'customer_order_review_sheet.dart';

class CustomerMyOrdersPage extends StatefulWidget {
  const CustomerMyOrdersPage({super.key});

  @override
  State<CustomerMyOrdersPage> createState() => _CustomerMyOrdersPageState();
}

class _CustomerMyOrdersPageState extends State<CustomerMyOrdersPage> {
  bool _isLoading = true;
  bool _isOpeningOrder = false;
  String? _errorMessage;

  List<Map<String, dynamic>> _orders = [];

  int _selectedTab = 0;

  Set<String> _reviewedOrderIds = <String>{};

  // UI colors
  static const Color _textDark = Color(0xFF292D2A);
  static const Color _textMuted = Color(0xFF898983);
  static const Color _accent = Color(0xFF426B5B);
  static const Color _accentLight = Color(0xFFEAF2EC);
  static const Color _border = Color(0xFFE9E5DE);
  static const Color _cardBackground = Colors.white;
  static const Color _softBackground = Color(0xFFF8F7F4);

  @override
  void initState() {
    super.initState();
    CartOrderGroupService.instance.addListener(_refreshGroups);
    _loadOrders();
  }

  void _refreshGroups() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    CartOrderGroupService.instance.removeListener(_refreshGroups);
    super.dispose();
  }

  // ============================================================
  // LOAD ORDERS
  //
  // Read-only.
  // Does not change reservation creation logic.
  //
  // If order_items.listing_title is NULL, retrieve the title
  // from business_listings using listing_id.
  // ============================================================

  Future<void> _loadOrders() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('Please sign in to view your orders.');
      }

      final supabase = Supabase.instance.client;

      final customer = await supabase
          .from('customers')
          .select('customer_id')
          .eq('firebase_uid', user.uid)
          .maybeSingle();

      final customerId = customer?['customer_id']?.toString();

      if (customerId == null || customerId.isEmpty) {
        throw Exception('Customer profile was not found.');
      }

      // TODO(BACKEND):
      // Ensure customers can read only their own orders.
      // If Firebase Auth cannot be verified by Supabase RLS,
      // use an authenticated read-only Edge Function.
      // Do not disable RLS to expose order data.

      final orderRows = await supabase
          .from('orders')
          .select(
            'order_id, customer_id, business_id, status, '
            'qr_code_token, created_at, completed_at',
          )
          .eq('customer_id', customerId)
          .order('created_at', ascending: false);

      final orders = List<Map<String, dynamic>>.from(orderRows);

      if (orders.isEmpty) {
        if (!mounted) return;

        setState(() {
          _orders = [];
          _reviewedOrderIds = <String>{};
        });

        return;
      }

      final orderIds = orders
          .map((order) => order['order_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();

      //Nahyun: Check which orders already have store reviews.
      final reviewedOrderIds = await fetchReviewedOrderIds(orderIds);

      final itemRows = await supabase
          .from('order_items')
          .select(
            'order_item_id, order_id, listing_id, quantity, '
            'price_at_time, listing_title',
          )
          .inFilter('order_id', orderIds);

      final items = List<Map<String, dynamic>>.from(itemRows);

      // ========================================================
      // FETCH FOOD TITLES FROM BUSINESS LISTINGS
      // ========================================================

      final listingIds = items
          .map((item) => item['listing_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      final listingTitles = <String, String>{};

      if (listingIds.isNotEmpty) {
        final listingRows = await supabase
            .from('business_listings')
            .select('listing_id, title')
            .inFilter('listing_id', listingIds);

        for (final listing in listingRows) {
          final id = listing['listing_id']?.toString() ?? '';

          final title = listing['title']?.toString() ?? '';

          if (id.isNotEmpty) {
            listingTitles[id] = title;
          }
        }
      }

      for (final item in items) {
        final savedTitle = item['listing_title']?.toString();

        final listingId = item['listing_id']?.toString() ?? '';

        if (savedTitle == null || savedTitle.trim().isEmpty) {
          final currentTitle = listingTitles[listingId];

          item['listing_title'] =
              currentTitle != null && currentTitle.trim().isNotEmpty
              ? currentTitle
              : 'Food Item';
        }
      }

      // ========================================================
      // FETCH BUSINESS NAMES
      // ========================================================

      final businessIds = orders
          .map((order) => order['business_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      final businessNames = <String, String>{};
      final businessProfileImages = <String, String>{};

      if (businessIds.isNotEmpty) {
        final businessRows = await supabase
            .from('businesses')
            .select('business_id, business_name, profile_image_url')
            .inFilter('business_id', businessIds);

        for (final business in businessRows) {
          final id = business['business_id']?.toString() ?? '';

          final name = business['business_name']?.toString() ?? '';

          final profileImageUrl =
              business['profile_image_url']?.toString() ?? '';

          if (id.isNotEmpty) {
            businessNames[id] = name;
            businessProfileImages[id] = profileImageUrl;
          }
        }
      }

      final combinedOrders = orders.map((order) {
        final orderId = order['order_id']?.toString() ?? '';

        final businessId = order['business_id']?.toString() ?? '';

        final orderItems = items.where((item) {
          return item['order_id']?.toString() == orderId;
        }).toList();

        return <String, dynamic>{
          ...order,
          'business_name': businessNames[businessId] ?? 'Unknown Store',
          'profile_image_url': businessProfileImages[businessId] ?? '',
          'items': orderItems,
        };
      }).toList();

      //Nahyun: Log status values that the UI does not recognize,
      // so they can be checked against the real orders.status values.
      for (final order in combinedOrders) {
        final status = _status(order);
        if (!_isKnownStatus(status)) {
          debugPrint(
            'Unrecognized order status "$status" '
            'for order ${order['order_id']}',
          );
        }
      }

      if (!mounted) return;

      setState(() {
        _orders = combinedOrders;
        _reviewedOrderIds = reviewedOrderIds;
      });
    } catch (error) {
      debugPrint('Error loading customer orders: $error');

      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // ORDER HELPERS
  // ============================================================

  List<Map<String, dynamic>> _itemsFor(Map<String, dynamic> order) {
    final value = order['items'];

    if (value is List) {
      return value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    return [];
  }

  double _orderTotal(Map<String, dynamic> order) {
    double total = 0;

    for (final item in _itemsFor(order)) {
      final quantity = (item['quantity'] as num?)?.toInt() ?? 0;

      final price = (item['price_at_time'] as num?)?.toDouble() ?? 0;

      total += quantity * price;
    }

    return total;
  }

  int _orderQuantity(Map<String, dynamic> order) {
    int quantity = 0;

    for (final item in _itemsFor(order)) {
      quantity += (item['quantity'] as num?)?.toInt() ?? 0;
    }

    return quantity;
  }

  String _shortOrderId(Map<String, dynamic> order) {
    final id = order['order_id']?.toString() ?? '';

    return id.length > 8 ? id.substring(0, 8).toUpperCase() : id.toUpperCase();
  }

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');

    if (date == null) {
      return 'Date unavailable';
    }

    final local = date.toLocal();

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${months[local.month - 1]} '
        '${local.day}, ${local.year}';
  }

  // True once the five-day review window has passed.
  bool _reviewWindowEnded(Map<String, dynamic> order) {
    final completedAt = DateTime.tryParse(
      order['completed_at']?.toString() ?? '',
    );

    if (completedAt == null) return false;

    return DateTime.now().toUtc().isAfter(
      completedAt.toUtc().add(const Duration(days: 5)),
    );
  }

  // Jen: Check whether an order is still within its five-day review period.
  bool _canWriteReview(Map<String, dynamic> order) {
    if (!_isCompleted(_status(order))) return false;

    final completedAtValue = order['completed_at'];

    if (completedAtValue == null) return false;

    final completedAt = DateTime.tryParse(completedAtValue.toString());

    if (completedAt == null) return false;

    final deadline = completedAt.toUtc().add(const Duration(days: 5));

    return DateTime.now().toUtc().isBefore(deadline);
  }

  // ============================================================
  // ORDER STATUS
  // ============================================================

  //Nahyun:
  // Reserved: Customer placed an order and received a QR code.
  // Ready: Business finished preparing the food.
  // Completed: Customer picked up the order.
  // Cancelled: The order was cancelled.
  //
  // TODO(BACKEND):
  // Ready for Pickup status updates and notifications
  // will be implemented later.
  //
  //Nahyun: Each status is matched only against explicit values.
  // Previously any unrecognized value (null, 'pending', 'expired', ...)
  // was labeled RESERVED. Confirm these sets against the real
  // orders.status values written by the backend.
  static const Set<String> _reservedValues = {'reserved'};
  static const Set<String> _readyValues = {
    'ready',
    'ready_for_pickup',
    'ready for pickup',
  };
  static const Set<String> _completedValues = {
    'completed',
    'picked up',
    'picked_up',
  };
  static const Set<String> _cancelledValues = {'cancelled', 'canceled'};

  //Nahyun: Return the raw status. Empty string when missing
  // (previously 'Unknown', which was then shown as RESERVED).
  String _status(Map<String, dynamic> order) {
    return order['status']?.toString() ?? '';
  }

  //Nahyun: Normalize before comparing.
  String _normalize(String status) => status.trim().toLowerCase();

  //Nahyun: Check if the order is completed.
  bool _isCompleted(String status) =>
      _completedValues.contains(_normalize(status));

  //Nahyun: Check if the order is cancelled.
  bool _isCancelled(String status) =>
      _cancelledValues.contains(_normalize(status));

  //Nahyun: Check if the food is ready for pickup.
  bool _isReady(String status) => _readyValues.contains(_normalize(status));

  //Nahyun: Reserved now requires an explicit reserved value.
  bool _isReserved(String status) =>
      _reservedValues.contains(_normalize(status));

  //Nahyun: True only for status values the UI has a label/color for.
  bool _isKnownStatus(String status) =>
      _isReserved(status) ||
      _isReady(status) ||
      _isCompleted(status) ||
      _isCancelled(status);

  //Nahyun: Orders still active (not ready, completed, or cancelled).
  // Used only for the Reserved TAB so unrecognized statuses are not
  // hidden; their badge still shows the raw value, not RESERVED.
  bool _belongsInReservedTab(String status) =>
      !_isReady(status) && !_isCompleted(status) && !_isCancelled(status);

  //Nahyun: Display a readable status label.
  String _statusLabel(String status) {
    if (_isCompleted(status)) return 'COMPLETED';
    if (_isCancelled(status)) return 'CANCELLED';
    if (_isReady(status)) return 'READY FOR PICKUP';
    if (_isReserved(status)) return 'RESERVED';

    //Nahyun: Show the real value instead of mislabeling it.
    final raw = status.trim();
    if (raw.isEmpty) return 'STATUS UNAVAILABLE';
    return raw.replaceAll('_', ' ').toUpperCase();
  }

  //Nahyun: Text colors darkened for readable contrast on badge backgrounds.
  Color _statusColor(String status) {
    if (_isCancelled(status)) return const Color(0xFF9E4A43);
    if (_isCompleted(status)) return const Color(0xFF3F6380);
    if (_isReady(status)) return const Color(0xFF8F5410);
    if (_isReserved(status)) return _accent;
    return const Color(0xFF5F5F5A); //Nahyun: neutral for unrecognized
  }

  Color _statusBackground(String status) {
    if (_isCancelled(status)) return const Color(0xFFF9ECEA);
    if (_isCompleted(status)) return const Color(0xFFEAF0F5);
    if (_isReady(status)) return const Color(0xFFFFF3E3);
    if (_isReserved(status)) return _accentLight;
    return const Color(0xFFEFEEEA); //Nahyun: neutral for unrecognized
  }

  IconData _statusIcon(String status) {
    if (_isCancelled(status)) return Icons.cancel_outlined;
    if (_isCompleted(status)) return Icons.task_alt_rounded;
    if (_isReady(status)) return Icons.notifications_active_outlined;
    if (_isReserved(status)) return Icons.check_circle_outline_rounded;
    return Icons.help_outline_rounded; //Nahyun: unrecognized
  }

  // ============================================================
  // FILTER ORDERS
  // ============================================================

  //Nahyun:
  // Tab 0: Reserved (active) orders.
  // Tab 1: Ready for Pickup.
  // Tab 2: Completed orders.
  // Tab 3: Cancelled orders.
  //
  // TODO(BACKEND):
  // Connect the Ready for Pickup tab after the business
  // order status update feature is implemented.

  //Nahyun: Single place that decides which tab a status belongs to.
  bool _matchesTab(String status, int tabIndex) {
    switch (tabIndex) {
      case 0:
        return _belongsInReservedTab(status);
      case 1:
        return _isReady(status);
      case 2:
        return _isCompleted(status);
      case 3:
        return _isCancelled(status);
      default:
        return false;
    }
  }

  List<Map<String, dynamic>> get _filteredOrders {
    return _orders
        .where((order) => _matchesTab(_status(order), _selectedTab))
        .toList();
  }

  //Nahyun: Build store groups without changing existing order data.
  // Groups come from the client-side CartOrderGroupService; each order
  // still has its own order_id and QR token from the server.
  List<List<Map<String, dynamic>>> get _visibleOrderGroups {
    final visibleOrders = _filteredOrders;
    final result = <List<Map<String, dynamic>>>[];
    final processedIds = <String>{};

    for (final order in visibleOrders) {
      final orderId = order['order_id']?.toString() ?? '';

      if (processedIds.contains(orderId)) continue;

      final group = CartOrderGroupService.instance.groupForOrder(orderId);

      if (group == null) {
        result.add([order]);
        processedIds.add(orderId);
        continue;
      }

      final matchingOrders = visibleOrders.where((candidate) {
        final candidateId = candidate['order_id']?.toString() ?? '';

        return group.orderIds.contains(candidateId) &&
            candidate['business_id']?.toString() == group.businessId;
      }).toList();

      if (matchingOrders.isEmpty) {
        result.add([order]);
        processedIds.add(orderId);
        continue;
      }

      result.add(matchingOrders);

      for (final matched in matchingOrders) {
        processedIds.add(matched['order_id']?.toString() ?? '');
      }
    }

    return result;
  }

  int _tabCount(int tabIndex) {
    return _orders
        .where((order) => _matchesTab(_status(order), tabIndex))
        .length;
  }

  // ============================================================
  // OPEN ORDER PAGE
  //
  // Reuse the existing Supabase data-fetching logic.
  //
  // Track Order continues using the existing TrackMyOrderPage.
  //
  // No new order or QR token is generated.
  // ============================================================

  Future<void> _openTrackOrder(
    Map<String, dynamic> order, {
    BuildContext? navigationContext,
  }) async {
    if (_isOpeningOrder) return;

    final targetContext = navigationContext ?? context;

    setState(() {
      _isOpeningOrder = true;
    });

    try {
      final orderId = order['order_id']?.toString() ?? '';

      // Refresh order status before navigating.
      final latestOrder = await Supabase.instance.client
          .from('orders')
          .select('order_id, status, qr_code_token')
          .eq('order_id', orderId)
          .maybeSingle();

      if (latestOrder == null) {
        throw Exception('Order could not be found.');
      }

      final items = _itemsFor(order);

      if (items.isEmpty) {
        throw Exception('No food items found for this order.');
      }

      // Existing pages accept one BusinessListings.
      // Current reservation flow creates one listing per order.
      //
      // TODO(BACKEND):
      // If multi-listing orders are supported in the future,
      // update these pages to display all order items.

      final firstItem = items.first;

      final listingId = firstItem['listing_id']?.toString() ?? '';

      if (listingId.isEmpty) {
        throw Exception('Listing ID is unavailable.');
      }

      // Retrieve the listing from business_listings.
      final listingRow = await Supabase.instance.client
          .from('business_listings')
          .select()
          .eq('listing_id', listingId)
          .maybeSingle();

      final quantity = (firstItem['quantity'] as num?)?.toInt() ?? 1;
      final total = _orderTotal(order);

      // Match the reservation structure expected by TrackMyOrderPage.
      final reservation = <String, dynamic>{
        'order_id': latestOrder['order_id'],
        'status': latestOrder['status'],
        'qr_code_token': latestOrder['qr_code_token'],
        'quantity': quantity,
        'total': total,
      };

      final BusinessListings listing;

      if (listingRow == null) {
        // Listing may be inactive (sold out) but the order is still valid.
        // Build a minimal listing from the order data so the QR code still shows.
        listing = BusinessListings(
          listing_id: listingId,
          business_id: order['business_id']?.toString() ?? '',
          business_name: order['business_name']?.toString() ?? '',
          //Nahyun: Use listing_title, which is the field actually
          // selected from order_items. food_name / listing_name were
          // never fetched, so the title always fell back to 'Food Item'.
          title: firstItem['listing_title']?.toString() ?? 'Food Item',
          imageURL: '',
          price: (firstItem['price_at_time'] as num?)?.toDouble() ?? 0.0,
          discounted_price:
              (firstItem['price_at_time'] as num?)?.toDouble() ?? 0.0,
          quantity: 0,
          isAvailable: false,
          pickup_end_time: '',
        );
      } else {
        // BusinessListings.fromJson expects business_name.
        // Add it from the order without changing the model.
        final listingData = <String, dynamic>{
          ...listingRow,
          'business_name': order['business_name']?.toString() ?? '',
        };

        listing = BusinessListings.fromJson(listingData);
      }

      if (!mounted || !targetContext.mounted) return;

      await Navigator.of(targetContext).push(
        MaterialPageRoute(
          builder: (_) =>
              TrackMyOrderPage(listing: listing, reservation: reservation),
        ),
      );

      //Nahyun: Refresh in BOTH paths. The fallback path previously
      // returned early, so cancel/pickup changes were not reflected.
      if (mounted) {
        await _loadOrders();
      }
    } catch (error) {
      debugPrint('Error opening order: $error');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isOpeningOrder = false;
        });
      }
    }
  }

  //Nahyun: Grouped cards ask which order to track, then open TrackMyOrderPage.
  Future<void> _pickOrderToTrack(List<Map<String, dynamic>> orders) async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: _cardBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose an order to track',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _textDark,
                ),
              ),
              const SizedBox(height: 8),
              for (final order in orders)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'ORDER #${_shortOrderId(order)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _textDark,
                    ),
                  ),
                  subtitle: Text(
                    _itemsFor(order)
                        .map(
                          (item) =>
                              (item['listing_title'] ?? 'Food Item').toString(),
                        )
                        .join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: _buildStatusBadge(_status(order)),
                  onTap: () => Navigator.pop(sheetContext, order),
                ),
            ],
          ),
        ),
      ),
    );

    if (picked != null) await _openTrackOrder(picked);
  }

  //Nahyun: All QR views now use the same store detail screen.
  Future<void> _openStoreOrderDetails(
    List<Map<String, dynamic>> orders, {
    int initialIndex = 0,
  }) async {
    if (orders.isEmpty) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (detailContext) => StoreOrderDetailsPage(
          businessName:
              orders.first['business_name']?.toString() ?? 'Unknown Store',
          orders: orders,
          initialIndex: initialIndex,
          onTrackOrder: (order, pageContext) =>
              _openTrackOrder(order, navigationContext: pageContext),
          onReviewOrder: (order) => _openReviewPage(order),
          reviewedOrderIds: _reviewedOrderIds,
        ),
      ),
    );

    if (mounted) await _loadOrders();
  }

  // Final receipt for a completed order, with its QR and review actions.
  Future<void> _openReceipt(List<Map<String, dynamic>> orders) async {
    if (orders.isEmpty) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerOrderReceiptPage(
          businessName:
              orders.first['business_name']?.toString() ?? 'Unknown Store',
          orders: orders,
          canWriteReview: _canWriteReview,
          isReviewed: (orderId) => _reviewedOrderIds.contains(orderId),
          onWriteReview: _openReviewPage,
        ),
      ),
    );

    if (mounted) await _loadOrders();
  }

  //Nahyun: Open review page for a completed order.
  Future<void> _openReviewPage(Map<String, dynamic> order) async {
    final orderId = order['order_id']?.toString() ?? '';

    if (orderId.isEmpty) return;

    // Prevent customers from submitting another review.
    if (_reviewedOrderIds.contains(orderId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You have already reviewed this order.')),
      );
      return;
    }

    // Only completed orders can be reviewed.
    if (order['status']?.toString().toLowerCase() != 'completed') {
      return;
    }

    // Check the five-day review deadline.
    final completedAtValue = order['completed_at'];

    if (completedAtValue == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Review deadline information is unavailable.'),
        ),
      );
      return;
    }

    final completedAt = DateTime.tryParse(completedAtValue.toString());

    if (completedAt == null) return;

    final reviewDeadline = completedAt.toUtc().add(const Duration(days: 5));

    if (DateTime.now().toUtc().isAfter(reviewDeadline)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The five-day review period has expired.'),
        ),
      );
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context_) => CustomerWriteReviewPage(order: order),
      ),
    );

    if (!mounted) return;

    await _loadOrders();
  }

  // ============================================================
  // FILTER TABS
  // ============================================================

  Widget _buildTabs() {
    //Nahyun: Added Ready for Pickup tab.
    const tabs = ['Reserved', 'Ready', 'Completed', 'Cancelled'];

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xFFECEAE5),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: List.generate(tabs.length, (index) {
          final selected = _selectedTab == index;

          return Expanded(
            child: InkWell(
              onTap: () {
                setState(() {
                  _selectedTab = index;
                });
              },
              borderRadius: BorderRadius.circular(11),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 2,
                ),
                decoration: BoxDecoration(
                  color: selected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      tabs[index],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? _textDark : _textMuted,
                        fontSize: 10,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      '${_tabCount(index)}',
                      style: TextStyle(
                        color: selected ? _accent : _textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  //Nahyun: Use the original order card layout for both single and grouped orders.
  Widget _buildStoreGroupCard(List<Map<String, dynamic>> orders) {
    return _buildUnifiedOrderCard(orders);
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    return _buildUnifiedOrderCard([order]);
  }

  //Nahyun: Status badge with its own background + text color + label.
  Widget _buildStatusBadge(String status) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: _statusBackground(status),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_statusIcon(status), size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              _statusLabel(status),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  //Nahyun: Pastel colors per store, [background, text].
  static const List<List<Color>> _storePastels = [
    [Color(0xFFFBE9E7), Color(0xFF9B4B3E)],
    [Color(0xFFFFF3E0), Color(0xFF8F5A1E)],
    [Color(0xFFEAF6E4), Color(0xFF4E7A3A)],
    [Color(0xFFE3F1FA), Color(0xFF3D6A8C)],
    [Color(0xFFF0E8F8), Color(0xFF6B4B8F)],
    [Color(0xFFFCF4D2), Color(0xFF7A6A1E)],
  ];

  List<Color> _storeColors(String businessId) {
    final sum = businessId.codeUnits.fold<int>(0, (a, b) => a + b);
    return _storePastels[sum % _storePastels.length];
  }

  Widget _buildUnifiedOrderCard(List<Map<String, dynamic>> orders) {
    if (orders.isEmpty) return const SizedBox.shrink();

    final order = orders.first;
    final isGroup = orders.length > 1;
    final orderId = order['order_id']?.toString() ?? '';

    // Orders in this card that can still get a review, or already have one.
    final writableOrders = orders
        .where(
          (o) =>
              _canWriteReview(o) &&
              !_reviewedOrderIds.contains(o['order_id']?.toString() ?? ''),
        )
        .toList();
    final reviewedOrders = orders
        .where(
          (o) => _reviewedOrderIds.contains(o['order_id']?.toString() ?? ''),
        )
        .toList();
    final status = _status(order);
    final colors = _storeColors(order['business_id']?.toString() ?? '');
    final businessName = order['business_name']?.toString() ?? 'Unknown Store';
    final profileImageUrl = order['profile_image_url']?.toString() ?? '';
    final totalQuantity = orders.fold<int>(
      0,
      (sum, current) => sum + _orderQuantity(current),
    );
    final totalPrice = orders.fold<double>(
      0,
      (sum, current) => sum + _orderTotal(current),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
            child: Row(
              children: [
                //Nahyun: Flexible so a long label never pushes the date off.
                Flexible(child: _buildStatusBadge(status)),
                const SizedBox(width: 10),
                Text(
                  _formatDate(order['created_at']),
                  style: const TextStyle(fontSize: 11, color: _textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: _softBackground,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: profileImageUrl.trim().isNotEmpty
                        ? Image.network(
                            profileImageUrl,
                            width: 54,
                            height: 54,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.storefront_outlined,
                                  color: _accent,
                                  size: 26,
                                ),
                          )
                        : const Icon(
                            Icons.storefront_outlined,
                            color: _accent,
                            size: 26,
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        businessName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _textDark,
                        ),
                      ),
                      const SizedBox(height: 5),
                      //Nahyun: Every item with its quantity and price.
                      ...orders.expand(_itemsFor).map((item) {
                        final qty = (item['quantity'] as num?)?.toInt() ?? 0;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  (item['listing_title'] ?? 'Food Item')
                                      .toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: _textDark,
                                  ),
                                ),
                              ),
                              Text(
                                'x$qty',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _textMuted,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 7),
                      Text(
                        //Nahyun: Each reservation is still its own order.
                        isGroup
                            ? '${orders.length} SEPARATE ORDERS'
                            : 'ORDER #${_shortOrderId(order)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: _textMuted,
                          letterSpacing: 0.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 18),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: colors[0], //Nahyun: Light store color.
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(fontSize: 12, color: _textMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$totalQuantity items',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _textDark,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  '\$${totalPrice.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: colors[1],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Row(
              children: [
                if (!_isCompleted(status))
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isOpeningOrder
                          ? null
                          : () => _openStoreOrderDetails(orders),
                      icon: const Icon(Icons.qr_code_2, size: 18),
                      label: Text(
                        isGroup ? 'View QRs (${orders.length})' : 'View QR',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _textDark,
                        side: const BorderSide(color: _border),
                        padding: const EdgeInsets.symmetric(
                          vertical: 13,
                          horizontal: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                if (!_isCompleted(status)) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      //Nahyun: Single order opens TrackMyOrderPage directly.
                      onPressed: _isOpeningOrder
                          ? null
                          : () => isGroup
                                ? _pickOrderToTrack(orders)
                                : _openTrackOrder(order),
                      icon: const Icon(Icons.route_outlined, size: 17),
                      label: Text(
                        isGroup ? 'Track Orders' : 'Track Order',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: _textDark,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          vertical: 13,
                          horizontal: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
                if (_isCompleted(status)) ...[
                  // Review button on the left. Grouped orders go through the
                  // receipt, because each order there has its own review.
                  if (writableOrders.isNotEmpty)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isOpeningOrder
                            ? null
                            : () => isGroup
                                  ? _openReceipt(orders)
                                  : _openReviewPage(order),
                        icon: const Icon(Icons.star_outline_rounded, size: 17),
                        label: const Text(
                          'Write Review',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            vertical: 13,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    )
                  else if (reviewedOrders.isNotEmpty)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => isGroup
                            ? _openReceipt(orders)
                            : showOrderReviewSheet(context, orderId),
                        icon: const Icon(Icons.rate_review_outlined, size: 18),
                        label: const Text(
                          'View Review',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: _accentLight,
                          foregroundColor: _accent,
                          side: BorderSide.none,
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            vertical: 13,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => isGroup
                            ? _openReceipt(orders)
                            : showOrderReviewSheet(
                                context,
                                orderId,
                                reviewWindowEnded: _reviewWindowEnded(order),
                              ),
                        icon: const Icon(Icons.rate_review_outlined, size: 18),
                        label: const Text(
                          'View Review',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: _accentLight,
                          foregroundColor: _accent,
                          side: BorderSide.none,
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            vertical: 13,
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isOpeningOrder
                          ? null
                          : () => _openReceipt(orders),
                      icon: const Icon(Icons.receipt_long_outlined, size: 18),
                      label: const Text(
                        'Receipt',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _textDark,
                        side: const BorderSide(color: _border),
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(
                          vertical: 13,
                          horizontal: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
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

  // ============================================================
  // EMPTY STATE
  // ============================================================

  Widget _buildEmptyState() {
    //Nahyun: Placeholder until Ready for Pickup backend is implemented.
    final isReadyTab = _selectedTab == 1;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 86,
            height: 86,
            decoration: const BoxDecoration(
              color: _accentLight,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isReadyTab
                  ? Icons.storefront_outlined
                  : Icons.shopping_bag_outlined,
              size: 38,
              color: _accent,
            ),
          ),

          const SizedBox(height: 20),

          Text(
            isReadyTab ? 'No orders ready yet' : 'Nothing here yet',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _textDark,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            isReadyTab
                ? 'Your orders will appear here when they are ready for pickup.'
                : 'Your reservations will appear here.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _textMuted),
          ),

          const SizedBox(height: 18),

          TextButton.icon(
            onPressed: _loadOrders,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Refresh'),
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
    //Nahyun: Compute groups once per build instead of per list item.
    final groups = _visibleOrderGroups;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'My Orders',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),

                  _buildTabs(),

                  const SizedBox(height: 20),

                  Expanded(
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : _errorMessage != null
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  size: 42,
                                  color: _textMuted,
                                ),

                                const SizedBox(height: 12),

                                Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: _textMuted),
                                ),

                                const SizedBox(height: 16),

                                FilledButton(
                                  onPressed: _loadOrders,
                                  child: const Text('Try Again'),
                                ),
                              ],
                            ),
                          )
                        : groups.isEmpty
                        ? _buildEmptyState()
                        : RefreshIndicator(
                            onRefresh: _loadOrders,
                            child: ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.only(bottom: 24),
                              itemCount: groups.length,
                              itemBuilder: (context, index) {
                                final orders = groups[index];

                                if (orders.length == 1) {
                                  return _buildOrderCard(orders.first);
                                }

                                return _buildStoreGroupCard(orders);
                              },
                            ),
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
}
