import 'package:flutter/foundation.dart';

import '../data/business_listings.dart';

class CartItem {
  final BusinessListings listing;
  final int quantity;

  const CartItem({required this.listing, required this.quantity});

  double get total => listing.finalPrice * quantity;

  CartItem copyWith({int? quantity}) {
    return CartItem(listing: listing, quantity: quantity ?? this.quantity);
  }
}

class CustomerCartService extends ChangeNotifier {
  CustomerCartService._();

  static final CustomerCartService instance = CustomerCartService._();

  final List<CartItem> _items = [];

  List<CartItem> get items => List.unmodifiable(_items);

  int get itemCount => _items.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal => _items.fold(0.0, (sum, item) => sum + item.total);

  bool contains(String listingId) {
    return _items.any((item) => item.listing.listing_id == listingId);
  }

  bool addItem(BusinessListings listing) {
    if (!listing.canReserve) {
      return false;
    }

    final index = _items.indexWhere(
      (item) => item.listing.listing_id == listing.listing_id,
    );

    if (index == -1) {
      _items.add(CartItem(listing: listing, quantity: 1));
    } else {
      final current = _items[index];

      if (current.quantity >= listing.quantity) {
        return false;
      }

      _items[index] = current.copyWith(quantity: current.quantity + 1);
    }

    notifyListeners();
    return true;
  }

  void updateQuantity(String listingId, int quantity) {
    final index = _items.indexWhere(
      (item) => item.listing.listing_id == listingId,
    );

    if (index == -1) return;

    if (quantity <= 0) {
      removeItem(listingId);
      return;
    }

    final item = _items[index];

    if (quantity > item.listing.quantity) return;

    _items[index] = item.copyWith(quantity: quantity);
    notifyListeners();
  }

  void removeItem(String listingId) {
    _items.removeWhere((item) => item.listing.listing_id == listingId);

    notifyListeners();
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}
