import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'dashboard/dashboard_widgets.dart';

// Displays order details and status statistics for a selected business.
class AdminOrdersDetailPage extends StatelessWidget {
  final String businessName;
  final List<Map<String, dynamic>> orders;
  final String focusMetric;

  const AdminOrdersDetailPage({
    super.key,
    required this.businessName,
    required this.orders,
    this.focusMetric = 'all',
  });

  // Builds the order statistics and filtered order list.
  @override
  Widget build(BuildContext context) {
    // Compute stats from completed orders only (matching service logic)
    int completed = 0, cancelled = 0, noShow = 0, readyForPickup = 0, pending = 0;
    double completedRevenue = 0;
    int completedItemsSold = 0;

    for (final o in orders) {
      final status = o['status']?.toString().toLowerCase() ?? 'pending';
      switch (status) {
        case 'completed':
        case 'picked_up':
        case 'picked up':
          completed++;
          final items = o['order_items'] as List? ?? [];
          for (final item in items) {
            final price = (item['price_at_time'] ?? item['price_at_purchase'] ?? 0).toDouble();
            final int qty = ((item['quantity'] ?? 1) as num).toInt();
            completedRevenue += price * qty;
            completedItemsSold += qty;
          }
          break;
        case 'cancelled': cancelled++; break;
        case 'no_show': noShow++; break;
        case 'ready_for_pickup': readyForPickup++; break;
        default: pending++; break;
      }
    }

    final completionRate = orders.isEmpty ? 0.0 : (completed / orders.length * 100);

    // Filter based on focus
    List<Map<String, dynamic>> filtered;
    String pageTitle;
    switch (focusMetric) {
      case 'completed':
        filtered = orders.where((o) {
          final s = o['status']?.toString().toLowerCase() ?? '';
          return s == 'completed' || s == 'picked_up' || s == 'picked up';
        }).toList();
        pageTitle = 'Completed Orders';
        break;
      default:
        filtered = List.from(orders);
        pageTitle = 'All Orders';
    }

    filtered.sort((a, b) {
      final aDate = a['created_at']?.toString() ?? '';
      final bDate = b['created_at']?.toString() ?? '';
      return bDate.compareTo(aDate);
    });

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(pageTitle, style: const TextStyle(fontFamily: 'Fredoka', fontSize: 18)),
        backgroundColor: AppTheme.background,
        foregroundColor: AppTheme.headingDark,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Business name subtitle
          Text(businessName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
          const SizedBox(height: 12),

          // Status breakdown
          DashCard(
            title: 'Status Breakdown',
            child: Column(
              children: [
                _statusRow('Completed', completed, DashColors.green),
                _statusRow('Ready for Pickup', readyForPickup, DashColors.purple),
                _statusRow('Pending', pending, DashColors.blue),
                _statusRow('Cancelled', cancelled, DashColors.orange),
                _statusRow('No Show', noShow, DashColors.red),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Completion Rate', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Text(
                      '${completionRate.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700,
                        color: completionRate >= 70 ? DashColors.green : completionRate >= 40 ? DashColors.orange : DashColors.red,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Order list
          DashCard(
            title: '$pageTitle (${filtered.length})',
            child: filtered.isEmpty
                ? const DashEmpty(text: 'No orders')
                : Column(
                    children: [
                      for (int i = 0; i < filtered.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: AppTheme.fieldBorder),
                        _orderRow(filtered[i]),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // Displays an order status and its corresponding count.
  Widget _statusRow(String label, int count, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          Text('$count', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }

  // Displays an individual order with its items, total, date, and status.
  Widget _orderRow(Map<String, dynamic> order) {
    final status = order['status']?.toString() ?? 'unknown';
    final items = order['order_items'] as List? ?? [];
    final date = _formatDate(order['created_at']);

    double total = 0;
    int itemCount = 0;
    for (final item in items) {
      final price = (item['price_at_time'] ?? item['price_at_purchase'] ?? 0).toDouble();
      final int qty = ((item['quantity'] ?? 1) as num).toInt();
      total += price * qty;
      itemCount += qty;
    }

    final itemNames = items.map((item) {
      final title = item['listing_title'] ?? item['title'] ?? '';
      return title.toString();
    }).where((t) => t.isNotEmpty).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$itemCount item${itemCount == 1 ? '' : 's'} · $date', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                if (itemNames.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(itemNames.join(', '), style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
                const SizedBox(height: 3),
                Text(dashMoney(total), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppTheme.headingDark)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _statusColor(status).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(_statusLabel(status), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _statusColor(status))),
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

  // Returns a readable label for an order status.
  String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'completed': case 'picked_up': case 'picked up': return 'Completed';
      case 'cancelled': return 'Cancelled';
      case 'no_show': return 'No Show';
      case 'ready_for_pickup': return 'Ready';
      default: return 'Pending';
    }
  }

  // Returns the color associated with an order status.
  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed': case 'picked_up': case 'picked up': return DashColors.green;
      case 'cancelled': return DashColors.orange;
      case 'no_show': return DashColors.red;
      case 'ready_for_pickup': return DashColors.purple;
      default: return DashColors.blue;
    }
  }
}
