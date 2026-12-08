
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/allergy_service.dart';

import '../services/customer_cart_service.dart';
import '../services/cart_order_group_service.dart';
import '../theme/app_theme.dart';
import '../widgets/close_form.dart';
import 'customer_my_orders_page.dart';
import 'customer_search_page.dart';
import 'reservation_page.dart';

// Displays the customer's cart, grouped by store, with reservation options.
class CustomerCartPage extends StatefulWidget {
  const CustomerCartPage({super.key});

  @override
  State<CustomerCartPage> createState() => _CustomerCartPageState();
}

class _CustomerCartPageState extends State<CustomerCartPage> {
  final cart = CustomerCartService.instance;
  List<String> _customerAllergies = [];

  // Written by Nahyun: Tracks selected stores and reservation state.
  final Set<String> _selectedStores = {};
  bool _isReserving = false;

  @override
  void initState() {
    super.initState();
    cart.addListener(_refresh);
    _selectedStores.addAll(_groupedItems.keys);
    _loadCustomerAllergies();
  }

  @override
  void dispose() {
    cart.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;

    final availableStores = _groupedItems.keys.toSet();

    _selectedStores.removeWhere(
      (id) => !availableStores.contains(id),
    );

    setState(() {});
  }

  // Written by Nahyun
  // Group cart items by store.
  Map<String, List<CartItem>> get _groupedItems {
    final groups = <String, List<CartItem>>{};

    for (final item in cart.items) {
      final businessId = item.listing.business_id;

      groups.putIfAbsent(businessId, () => <CartItem>[]);
      groups[businessId]!.add(item);
    }

    return groups;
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

      final rawPreferences =
          customer?['customer_preferences_json'];

      final preferences = rawPreferences is Map
          ? Map<String, dynamic>.from(rawPreferences)
          : <String, dynamic>{};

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

  double get _selectedSubtotal {
    double total = 0;

    for (final entry in _groupedItems.entries) {
      if (_selectedStores.contains(entry.key)) {
        for (final item in entry.value) {
          total += item.total;
        }
      }
    }

    return total;
  }

  int get _selectedItemCount {
    int count = 0;

    for (final entry in _groupedItems.entries) {
      if (_selectedStores.contains(entry.key)) {
        for (final item in entry.value) {
          count += item.quantity;
        }
      }
    }

    return count;
  }

  void _toggleSelectAll(bool? selected) {
    setState(() {
      if (selected == true) {
        _selectedStores.addAll(_groupedItems.keys);
      } else {
        _selectedStores.clear();
      }
    });
  }

  // Written by Nahyun: Use the existing reservation backend for each listing.
  // Save the returned order IDs as a store group for My Orders.
  Future<void> _reserveStores(List<String> businessIds) async {
    if (_isReserving || businessIds.isEmpty) return;

    final groups = _groupedItems;
    final selectedGroups = businessIds
        .where((id) => groups.containsKey(id))
        .toList();

    if (selectedGroups.isEmpty) return;

    final selectedItems = <CartItem>[];

    for (final businessId in selectedGroups) {
      selectedItems.addAll(groups[businessId]!);
    }

    if (selectedItems.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: CloseForm(
          title: 'Confirm Reservation',
          onClose: () => Navigator.pop(dialogContext, false),
        ),
        content: Text(
          'Reserve ${selectedItems.length} food listing(s) '
          'from ${selectedGroups.length} store(s)?\n\n'
          'Each food listing will have its own pickup QR code.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Reserve'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isReserving = true;
    });

    int successCount = 0;
    final failedItems = <String>[];

    final successfulOrdersByStore =
        <String, List<String>>{};

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('Please sign in before reserving food.');
      }

      for (final item in selectedItems) {
        try {
          if (!mounted) break;

          // Reservation API call happens only in ReservationPage (Jen's flow).
          final result = await Navigator.push<dynamic>(
            context,
            MaterialPageRoute(
              builder: (_) => ReservationPage(
                listing: item.listing,
                initialQuantity: item.quantity,
              ),
            ),
          );

          // User backed out of this item: it stays in the cart.
          if (result == null) continue;

          if (result is! Map) {
            throw Exception('Unexpected reservation response.');
          }

          final reservation = Map<String, dynamic>.from(result);

          final orderId = reservation['order_id']?.toString();

          if (orderId == null || orderId.isEmpty) {
            throw Exception('Reservation order ID is missing.');
          }

          final businessId = item.listing.business_id;

          successfulOrdersByStore
              .putIfAbsent(businessId, () => <String>[])
              .add(orderId);

          cart.removeItem(item.listing.listing_id);
          successCount++;
        } catch (error) {
          debugPrint(
            'Reservation failed for ${item.listing.title}: $error',
          );

          failedItems.add(item.listing.title);
        }
      }
    } catch (error) {
      debugPrint('Reservation process failed: $error');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.toString().replaceFirst('Exception: ', ''),
            ),
          ),
        );
      }
    } finally {
      // Written by Nahyun: Keep successfully created orders together
      // even if another listing fails.
      for (final entry in successfulOrdersByStore.entries) {
        final matchingItems = selectedItems.where(
          (item) => item.listing.business_id == entry.key,
        );

        if (matchingItems.isEmpty) continue;

        CartOrderGroupService.instance.addGroup(
          businessId: entry.key,
          businessName:
              matchingItems.first.listing.business_name,
          orderIds: entry.value,
        );
      }

      if (mounted) {
        setState(() {
          _isReserving = false;
        });

        if (successCount > 0) {
          // Written by Nahyun: Show the existing My Orders page.
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const CustomerMyOrdersPage(),
            ),
          );

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '$successCount reservation(s) confirmed!'
                '${failedItems.isNotEmpty ? ' Some items remain in your cart.' : ''}',
              ),
            ),
          );
        } else if (failedItems.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Unable to reserve the selected items. '
                'Please try again.',
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = cart.items;
    final groups = _groupedItems;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('My Cart'),
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (items.isNotEmpty)
            TextButton(
              onPressed: _isReserving ? null : cart.clear,
              child: const Text('Clear'),
            ),
        ],
      ),
      body: items.isEmpty
          ? _emptyCart()
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Row(
                    children: [
                      Checkbox(
                        value: groups.isNotEmpty &&
                            _selectedStores.length == groups.length,
                        onChanged:
                            _isReserving ? null : _toggleSelectAll,
                        activeColor: AppTheme.seed,
                      ),
                      const Text(
                        'Select All Stores',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.headingDark,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${groups.length} store(s)',
                        style: const TextStyle(
                          color: AppTheme.bodyGrey,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: groups.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      final entry =
                          groups.entries.elementAt(index);

                      return _storeCard(
                        entry.key,
                        entry.value,
                      );
                    },
                  ),
                ),
                _bottomSummary(),
              ],
            ),
    );
  }

  Widget _emptyCart() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.shopping_cart_outlined,
            size: 76,
            color: AppTheme.bodyGrey,
          ),
          const SizedBox(height: 16),
          const Text(
            'Your cart is empty',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: AppTheme.headingDark,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Explore food deals and add something delicious!',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.bodyGrey),
          ),
          const SizedBox(height: 24),
          Center(
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(120, 40),
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
              ),
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const CustomerSearchPage()),
              ),
              child: const Text('Explore Food'),
            ),
          ),
        ],
      ),
    );
  }

  // Written by Nahyun: Store section around the existing food cards.
  Widget _storeCard(
    String businessId,
    List<CartItem> items,
  ) {
    final businessName =
        items.first.listing.business_name;

    final subtotal = items.fold<double>(
      0,
      (sum, item) => sum + item.total,
    );

    final itemCount = items.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.fieldBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Checkbox(
                value: _selectedStores.contains(businessId),
                activeColor: AppTheme.seed,
                onChanged: _isReserving
                    ? null
                    : (selected) {
                        setState(() {
                          if (selected == true) {
                            _selectedStores.add(businessId);
                          } else {
                            _selectedStores.remove(businessId);
                          }
                        });
                      },
              ),
              const Icon(
                Icons.storefront_outlined,
                color: AppTheme.seed,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  businessName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.headingDark,
                  ),
                ),
              ),
            ],
          ),
          const Divider(),
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _cartItemCard(item),
            ),
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$itemCount item(s)',
                style: const TextStyle(
                  color: AppTheme.bodyGrey,
                ),
              ),
              Text(
                '\$${subtotal.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.headingDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _isReserving
                  ? null
                  : () => _reserveStores([businessId]),
              child: const Text('Reserve This Item(s)'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartItemCard(CartItem item) {
    final listing = item.listing;

    final allergyMatches = AllergyService.findMatches(
      customerAllergies: _customerAllergies,
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    final hasAllergyInfo = AllergyService.hasFoodInformation(
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.fieldBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  listing.imageURL,
                  width: 90,
                  height: 90,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 90,
                    height: 90,
                    color: AppTheme.seed.withValues(alpha: 0.1),
                    child: const Icon(
                      Icons.restaurant,
                      color: AppTheme.seed,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.headingDark,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      listing.business_name,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.bodyGrey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '\$${listing.finalPrice.toStringAsFixed(2)} each',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.seed,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove item',
                onPressed: _isReserving
                    ? null
                    : () => cart.removeItem(listing.listing_id),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),

          if (_customerAllergies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: Colors.orange.shade800,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        allergyMatches.isNotEmpty
                            ? 'Potential allergy match: ${allergyMatches.join(', ')}. Cross-contact is possible. Contact the business.'
                            : !hasAllergyInfo
                                ? 'Allergy information unavailable. Check with the business.'
                                : 'No selected allergy matches found. This does not guarantee safety.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.orange.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 14),
          Row(
            children: [
              IconButton(
                onPressed: !_isReserving && item.quantity > 1
                    ? () => cart.updateQuantity(
                          listing.listing_id,
                          item.quantity - 1,
                        )
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(
                '${item.quantity}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                onPressed: !_isReserving &&
                        item.quantity < listing.quantity
                    ? () => cart.updateQuantity(
                          listing.listing_id,
                          item.quantity + 1,
                        )
                    : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
              const Spacer(),
              Text(
                '\$${item.total.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.headingDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bottomSummary() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: AppTheme.fieldBorder),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Selected Subtotal',
                      style: TextStyle(color: AppTheme.bodyGrey),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '\$${_selectedSubtotal.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.seed,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${_selectedStores.length} store(s)',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.headingDark,
                      ),
                    ),
                    Text(
                      '$_selectedItemCount item(s)',
                      style: const TextStyle(
                        color: AppTheme.bodyGrey,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: _isReserving ||
                        _selectedStores.isEmpty
                    ? null
                    : () => _reserveStores(
                          _selectedStores.toList(),
                        ),
                child: _isReserving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Reserve Selected Stores'),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Each food listing has its own reservation and QR code.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.bodyGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
