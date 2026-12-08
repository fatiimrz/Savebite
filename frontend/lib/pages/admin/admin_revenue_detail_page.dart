import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'dashboard/dashboard_widgets.dart';


// Displays revenue summaries, item revenue, and completed order details 
//for a selected business.
class AdminRevenueDetailPage extends StatelessWidget {
  final String businessName;
  final List<Map<String, dynamic>> orders;

  const AdminRevenueDetailPage({
    super.key,
    required this.businessName,
    required this.orders,
  });

  // Builds the revenue dashboard and its order breakdown sections.
  @override
  Widget build(BuildContext context) {
    // Only completed orders generate revenue
    final completedOrders = orders.where((o) {
      final s = o['status']?.toString().toLowerCase() ?? '';
      return s == 'completed' || s == 'picked_up' || s == 'picked up';
    }).toList();

    completedOrders.sort((a, b) {
      final aDate = a['created_at']?.toString() ?? '';
      final bDate = b['created_at']?.toString() ?? '';
      return bDate.compareTo(aDate);
    });

    // Calculate totals
    double totalRevenue = 0;
    int totalItemsSold = 0;
    double highestOrder = 0;
    double lowestOrder = double.infinity;
    final Map<String, double> revenueByItem = {};
    final Map<String, int> qtyByItem = {};

    for (final o in completedOrders) {
      final items = o['order_items'] as List? ?? [];
      double orderTotal = 0;
      for (final item in items) {
        final price = (item['price_at_time'] ?? item['price_at_purchase'] ?? 0).toDouble();
        final int qty = ((item['quantity'] ?? 1) as num).toInt();
        final lineTotal = price * qty;
        orderTotal += lineTotal;
        totalItemsSold += qty;

        final name = item['listing_title']?.toString() ?? item['title']?.toString() ?? 'Unknown Item';
        revenueByItem[name] = (revenueByItem[name] ?? 0) + lineTotal;
        qtyByItem[name] = (qtyByItem[name] ?? 0) + qty;
      }
      totalRevenue += orderTotal;
      if (orderTotal > highestOrder) highestOrder = orderTotal;
      if (orderTotal < lowestOrder) lowestOrder = orderTotal;
    }

    if (completedOrders.isEmpty) lowestOrder = 0;
    final avgOrder = completedOrders.isEmpty ? 0.0 : totalRevenue / completedOrders.length;
    final avgItemPrice = totalItemsSold == 0 ? 0.0 : totalRevenue / totalItemsSold;

    // Sort items by revenue descending
    final sortedItems = revenueByItem.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Revenue Breakdown', style: TextStyle(fontFamily: 'Fredoka', fontSize: 18)),
        backgroundColor: AppTheme.background,
        foregroundColor: AppTheme.headingDark,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(businessName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
          const SizedBox(height: 12),

          // Revenue summary
          DashCard(
            title: 'Revenue Summary',
            child: Column(
              children: [
                _summaryRow('Total Revenue', dashMoney(totalRevenue), DashColors.green, bold: true),
                _summaryRow('Completed Orders', '${completedOrders.length}', DashColors.blue),
                _summaryRow('Total Items Sold', '$totalItemsSold', DashColors.orange),
                const Divider(height: 20),
                _summaryRow('Average Order Value', dashMoney(avgOrder), AppTheme.headingDark),
                _summaryRow('Average Item Price', dashMoney(avgItemPrice), AppTheme.headingDark),
                _summaryRow('Highest Order', dashMoney(highestOrder), DashColors.green),
                _summaryRow('Lowest Order', dashMoney(lowestOrder), DashColors.red),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Revenue by item
          DashCard(
            title: 'Revenue by Item',
            child: sortedItems.isEmpty
                ? const DashEmpty(text: 'No item data')
                : Column(
                    children: [
                      // Header
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: const [
                            Expanded(flex: 3, child: Text('Item', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey))),
                            Expanded(flex: 1, child: Text('Qty', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey), textAlign: TextAlign.center)),
                            Expanded(flex: 2, child: Text('Revenue', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey), textAlign: TextAlign.end)),
                            Expanded(flex: 1, child: Text('%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey), textAlign: TextAlign.end)),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: AppTheme.fieldBorder),
                      for (int i = 0; i < sortedItems.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: AppTheme.fieldBorder),
                        _itemRevenueRow(
                          sortedItems[i].key,
                          qtyByItem[sortedItems[i].key] ?? 0,
                          sortedItems[i].value,
                          totalRevenue,
                          i,
                        ),
                      ],
                      const Divider(height: 1, color: AppTheme.fieldBorder),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            const Expanded(flex: 3, child: Text('Total', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                            Expanded(flex: 1, child: Text('$totalItemsSold', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700), textAlign: TextAlign.center)),
                            Expanded(flex: 2, child: Text(dashMoney(totalRevenue), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: DashColors.green), textAlign: TextAlign.end)),
                            const Expanded(flex: 1, child: Text('100%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey), textAlign: TextAlign.end)),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),

          // Per-order breakdown
          DashCard(
            title: 'Order-by-Order (${completedOrders.length})',
            child: completedOrders.isEmpty
                ? const DashEmpty(text: 'No completed orders')
                : Column(
                    children: [
                      for (int i = 0; i < completedOrders.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: AppTheme.fieldBorder),
                        _orderRow(completedOrders[i]),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // Builds a row displaying a revenue summary metric.
  Widget _summaryRow(String label, String value, Color valueColor, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w600 : FontWeight.w400)),
          Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: valueColor)),
        ],
      ),
    );
  }

  // Builds a row showing an item's quantity, revenue, and revenue percentage.
  Widget _itemRevenueRow(String name, int qty, double revenue, double total, int index) {
    final pct = total > 0 ? (revenue / total * 100) : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500), maxLines: 2, overflow: TextOverflow.ellipsis)),
          Expanded(flex: 1, child: Text('$qty', style: const TextStyle(fontSize: 12), textAlign: TextAlign.center)),
          Expanded(flex: 2, child: Text(dashMoney(revenue), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: DashColors.green), textAlign: TextAlign.end)),
          Expanded(flex: 1, child: Text('${pct.toStringAsFixed(1)}%', style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey), textAlign: TextAlign.end)),
        ],
      ),
    );
  }

  // Builds a breakdown of an individual completed order and its items.
  Widget _orderRow(Map<String, dynamic> order) {
    final items = order['order_items'] as List? ?? [];
    final date = _formatDate(order['created_at']);

    double total = 0;
    final List<Map<String, dynamic>> lineItems = [];
    for (final item in items) {
      final price = (item['price_at_time'] ?? item['price_at_purchase'] ?? 0).toDouble();
      final int qty = ((item['quantity'] ?? 1) as num).toInt();
      final lineTotal = price * qty;
      total += lineTotal;
      lineItems.add({
        'name': item['listing_title']?.toString() ?? item['title']?.toString() ?? 'Item',
        'qty': qty,
        'price': price,
        'total': lineTotal,
      });
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Order · $date', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              Text(dashMoney(total), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: DashColors.green)),
            ],
          ),
          const SizedBox(height: 6),
          for (final li in lineItems)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2),
              child: Row(
                children: [
                  Expanded(child: Text('${li['name']}', style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey))),
                  Text('${li['qty']} × ${dashMoney((li['price'] as num).toDouble())}', style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
                  const SizedBox(width: 8),
                  SizedBox(width: 60, child: Text(dashMoney((li['total'] as num).toDouble()), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500), textAlign: TextAlign.end)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // Formats an order date for display.
  String _formatDate(dynamic date) {
    if (date == null) return '';
    final d = DateTime.tryParse(date.toString());
    if (d == null) return '';
    return '${d.month}/${d.day}/${d.year}';
  }
}
