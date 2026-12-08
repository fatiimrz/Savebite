import 'package:flutter/foundation.dart';

// Written by Nahyun: UI-only grouping for reservations created together.
// This does not change the orders database.
class CartOrderGroup {
  final String groupId;
  final String businessId;
  final String businessName;
  final List<String> orderIds;
  final DateTime createdAt;

  CartOrderGroup({
    required this.groupId,
    required this.businessId,
    required this.businessName,
    required this.orderIds,
    required this.createdAt,
  });
}

// Written by Nahyun: Keep store order groups in the current app session.
class CartOrderGroupService extends ChangeNotifier {
  CartOrderGroupService._();

  static final CartOrderGroupService instance = CartOrderGroupService._();

  final List<CartOrderGroup> _groups = [];

  List<CartOrderGroup> get groups => List.unmodifiable(_groups);

  // Written by Nahyun: Save one store group after successful reservations.
  void addGroup({
    required String businessId,
    required String businessName,
    required List<String> orderIds,
  }) {
    if (orderIds.isEmpty) return;

    _groups.insert(
      0,
      CartOrderGroup(
        groupId: DateTime.now().microsecondsSinceEpoch.toString(),
        businessId: businessId,
        businessName: businessName,
        orderIds: List.from(orderIds),
        createdAt: DateTime.now(),
      ),
    );

    notifyListeners();
  }

  // Written by Nahyun: Find the group containing a specific order.
  CartOrderGroup? groupForOrder(String orderId) {
    for (final group in _groups) {
      if (group.orderIds.contains(orderId)) {
        return group;
      }
    }

    return null;
  }

  // Written by Nahyun: Remove local group information on sign-out.
  void clear() {
    _groups.clear();
    notifyListeners();
  }
}
