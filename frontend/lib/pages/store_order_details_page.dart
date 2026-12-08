import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

// Written by Nahyun: A single detail page for both individual and grouped orders.
class StoreOrderDetailsPage extends StatefulWidget {
  final String businessName;
  final List<Map<String, dynamic>> orders;
  final int initialIndex;
  final Set<String> reviewedOrderIds;
  final Future<void> Function(Map<String, dynamic>, BuildContext) onTrackOrder;
  final Future<void> Function(Map<String, dynamic>) onReviewOrder;

  const StoreOrderDetailsPage({
    super.key,
    required this.businessName,
    required this.orders,
    required this.onTrackOrder,
    required this.onReviewOrder,
    this.initialIndex = 0,
    this.reviewedOrderIds = const {},
  });

  @override
  State<StoreOrderDetailsPage> createState() => _StoreOrderDetailsPageState();
}

class _StoreOrderDetailsPageState extends State<StoreOrderDetailsPage> {
  static const _dark = Color(0xFF292D2A);
  static const _green = Color(0xFF426B5B);
  static const _muted = Color(0xFF898983);
  static const _bg = Color(0xFFF8F7F4);
  static const _border = Color(0xFFE9E5DE);
  late final PageController _controller;
  late int _index;
  late List<Map<String, dynamic>> _orders;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _orders = widget.orders.map((e) => Map<String, dynamic>.from(e)).toList();
    _index = widget.initialIndex
        .clamp(0, _orders.isEmpty ? 0 : _orders.length - 1)
        .toInt();
    _controller = PageController(initialPage: _index);
    _refreshStatuses();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _refreshStatuses() async {
    if (_orders.isEmpty) return;
    try {
      final ids = _orders
          .map((e) => e['order_id']?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
      if (ids.isEmpty) return;
      final rows = await Supabase.instance.client
          .from('orders')
          .select('order_id, status, qr_code_token')
          .inFilter('order_id', ids);
      if (!mounted) return;
      final latest = <String, Map<String, dynamic>>{
        for (final row in rows)
          row['order_id'].toString(): Map<String, dynamic>.from(row),
      };
      setState(() {
        for (final order in _orders) {
          final row = latest[order['order_id']?.toString()];
          if (row != null) order.addAll(row);
        }
      });
    } catch (e) {
      debugPrint('Unable to refresh order status: $e');
    }
  }

  List<Map<String, dynamic>> _items(Map<String, dynamic> order) {
    final value = order['items'];
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  String _title(Map<String, dynamic> order) {
    final items = _items(order);
    if (items.isEmpty) return 'Food Item';
    return items
        .map((item) => item['listing_title']?.toString() ?? 'Food Item')
        .join(', ');
  }

  int _quantity(Map<String, dynamic> order) => _items(order).fold<int>(
    0,
    (sum, item) => sum + ((item['quantity'] as num?)?.toInt() ?? 0),
  );

  double _total(Map<String, dynamic> order) => _items(order).fold<double>(
    0,
    (sum, item) =>
        sum +
        ((item['quantity'] as num?)?.toInt() ?? 0) *
            ((item['price_at_time'] as num?)?.toDouble() ?? 0),
  );

  String _status(Map<String, dynamic> order) =>
      (order['status']?.toString() ?? 'reserved').toLowerCase();

  bool _completed(String status) =>
      ['completed', 'picked_up', 'picked up'].contains(status);

  String _statusText(String status) {
    if (_completed(status)) return 'COMPLETED';
    if (['ready', 'ready_for_pickup', 'ready for pickup'].contains(status)) {
      return 'READY FOR PICKUP';
    }
    if (['cancelled', 'canceled'].contains(status)) return 'CANCELLED';
    return 'RESERVED';
  }

  Color _statusColor(String status) {
    if (_completed(status)) return const Color(0xFF577A94);
    if (status.startsWith('ready')) return const Color(0xFFD18A35);
    if (status.startsWith('cancel')) return const Color(0xFFB65F58);
    return _green;
  }

  Future<void> _openDirections(Map<String, dynamic> order) async {
    try {
      final businessId = order['business_id']?.toString() ?? '';
      if (businessId.isEmpty) throw Exception('Store location is unavailable.');
      final business = await Supabase.instance.client
          .from('businesses')
          .select('location, latitude, longitude')
          .eq('business_id', businessId)
          .maybeSingle();
      if (business == null) throw Exception('Store location is unavailable.');
      final lat = business['latitude'];
      final lng = business['longitude'];
      final location = business['location']?.toString().trim() ?? '';
      final destination = lat != null && lng != null ? '$lat,$lng' : location;
      if (destination.isEmpty)
        throw Exception('Store location is unavailable.');
      final url = Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'destination': destination,
      });
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Could not open directions.');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _track(Map<String, dynamic> order) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onTrackOrder(order, context);
      await _refreshStatuses();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'Order Details',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: _bg,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            onPressed: _refreshStatuses,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh status',
          ),
        ],
      ),
      body: _orders.isEmpty
          ? const Center(child: Text('No orders found.'))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Row(
                    children: [
                      const Icon(Icons.storefront_outlined, color: _green),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.businessName,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: _dark,
                              ),
                            ),
                            Text(
                              _orders.length == 1
                                  ? '1 reservation · 1 QR code'
                                  : '${_orders.length} reservations · ${_orders.length} QR codes',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _orders.length,
                    onPageChanged: (value) => setState(() => _index = value),
                    itemBuilder: (context, i) {
                      final order = _orders[i];
                      final status = _status(order);
                      final qr = order['qr_code_token']?.toString() ?? '';
                      final orderId = order['order_id']?.toString() ?? '';
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: _border),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _statusColor(status)
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      _statusText(status),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: _statusColor(status),
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${i + 1} / ${_orders.length}',
                                    style: const TextStyle(color: _muted),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              Text(
                                _title(order),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: _dark,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${_quantity(order)} item(s)  ·  \$${_total(order).toStringAsFixed(2)}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 20),
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: _border),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: qr.isEmpty
                                      ? const SizedBox(
                                          height: 210,
                                          width: 210,
                                          child: Center(
                                            child: Text('QR unavailable'),
                                          ),
                                        )
                                      : QrImageView(
                                          data: qr,
                                          version: QrVersions.auto,
                                          size: 210,
                                          backgroundColor: Colors.white,
                                        ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                qr.isNotEmpty
                                    ? 'Pickup Code: ' +
                                          (qr.length > 8
                                              ? qr.substring(0, 8).toUpperCase()
                                              : qr.toUpperCase())
                                    : 'ORDER #' +
                                          (orderId.length > 8
                                              ? orderId
                                                    .substring(0, 8)
                                                    .toUpperCase()
                                              : orderId.toUpperCase()),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                onPressed: _busy ? null : () => _track(order),
                                icon: const Icon(Icons.route_outlined),
                                label: const Text('Track This Order'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _dark,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: () => _openDirections(order),
                                icon: const Icon(Icons.directions_outlined),
                                label: const Text('Directions to Store'),
                              ),
                              if (_completed(status)) ...[
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: () => widget.onReviewOrder(order),
                                  icon: Icon(
                                    widget.reviewedOrderIds.contains(orderId)
                                        ? Icons.rate_review_outlined
                                        : Icons.star_outline,
                                  ),
                                  label: Text(
                                    widget.reviewedOrderIds.contains(orderId)
                                        ? 'View Review'
                                        : 'Write Review',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (_orders.length > 1)
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: _index > 0
                                ? () => _controller.animateToPage(
                                    _index - 1,
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOut,
                                  )
                                : null,
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Expanded(
                            child: Text(
                              'QR ${_index + 1} of ${_orders.length}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _dark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _index < _orders.length - 1
                                ? () => _controller.animateToPage(
                                    _index + 1,
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOut,
                                  )
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
