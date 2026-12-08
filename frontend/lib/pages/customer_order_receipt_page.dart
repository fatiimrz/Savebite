import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'customer_order_review_sheet.dart';

// Receipt for completed orders from one store.
// It looks like a paper receipt, and the QR can be tapped to show it bigger.
class CustomerOrderReceiptPage extends StatefulWidget {
  final String businessName;
  final List<Map<String, dynamic>> orders;
  final bool Function(Map<String, dynamic> order) canWriteReview;
  final bool Function(String orderId) isReviewed;
  final Future<void> Function(Map<String, dynamic> order) onWriteReview;

  const CustomerOrderReceiptPage({
    super.key,
    required this.businessName,
    required this.orders,
    required this.canWriteReview,
    required this.isReviewed,
    required this.onWriteReview,
  });

  @override
  State<CustomerOrderReceiptPage> createState() =>
      _CustomerOrderReceiptPageState();
}

class _CustomerOrderReceiptPageState extends State<CustomerOrderReceiptPage> {
  static const _textDark = Color(0xFF1F2A24);
  static const _textMuted = Color(0xFF8A8F8C);
  static const _accent = Color(0xFF2E7D57);
  static const _dashColor = Color(0xFFBDBDB5);
  static const _paperBg = Color(0xFFEDEBE4);

  // ---------- small helpers ----------

  List<Map<String, dynamic>> _itemsOf(Map<String, dynamic> order) {
    final value = order['items'];

    if (value is List) {
      return value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    return [];
  }

  int _qtyOf(Map<String, dynamic> item) {
    return (item['quantity'] as num?)?.toInt() ?? 0;
  }

  double _lineTotal(Map<String, dynamic> item) {
    final price = (item['price_at_time'] as num?)?.toDouble() ?? 0;
    return _qtyOf(item) * price;
  }

  double _subtotalOf(Map<String, dynamic> order) {
    double total = 0;

    for (final item in _itemsOf(order)) {
      total += _lineTotal(item);
    }

    return total;
  }

  String _shortId(String orderId) {
    final id = orderId.toUpperCase();

    return id.length > 8 ? id.substring(0, 8) : id;
  }

  DateTime? _completedAt(Map<String, dynamic> order) {
    final value = order['completed_at'];

    if (value == null) return null;

    return DateTime.tryParse(value.toString())?.toLocal();
  }

  // Same five-day rule as the write screen.
  bool _reviewEnded(Map<String, dynamic> order) {
    final completedAt = _completedAt(order);

    if (completedAt == null) return false;

    return DateTime.now().isAfter(completedAt.add(const Duration(days: 5)));
  }

  String _dayText(DateTime? date) {
    if (date == null) return '';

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

    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  String _timeText(DateTime? date) {
    if (date == null) return '';

    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour < 12 ? 'AM' : 'PM';

    return '$hour:$minute $period';
  }

  // ---------- actions ----------

  Future<void> _writeReview(Map<String, dynamic> order) async {
    await widget.onWriteReview(order);

    if (mounted) setState(() {});
  }

  void _showQrBig(String token) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(ctx),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              QrImageView(data: token, size: 260),
              const SizedBox(height: 10),
              const Text(
                'Show this code at pickup',
                style: TextStyle(color: _textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- pieces of the paper ----------

  Widget _dashedLine() {
    return SizedBox(
      height: 1,
      child: Row(
        children: List.generate(
          60,
          (i) => Expanded(
            child: Container(color: i.isEven ? _dashColor : Colors.transparent),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: bold ? _textDark : _textMuted,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 16 : 13,
              color: _textDark,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemRow(Map<String, dynamic> item) {
    final name = item['listing_title']?.toString() ?? 'Food Item';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 6,
            child: Text(
              name,
              style: const TextStyle(fontSize: 13, color: _textDark),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '${_qtyOf(item)}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _textDark),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '\$${_lineTotal(item).toStringAsFixed(2)}',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, color: _textDark),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableHeader() {
    const style = TextStyle(
      fontSize: 11,
      letterSpacing: 1,
      color: _textMuted,
      fontWeight: FontWeight.w700,
    );

    return const Padding(
      padding: EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          Expanded(flex: 6, child: Text('ITEM', style: style)),
          Expanded(
            flex: 2,
            child: Text('QTY', textAlign: TextAlign.center, style: style),
          ),
          Expanded(
            flex: 3,
            child: Text('AMOUNT', textAlign: TextAlign.right, style: style),
          ),
        ],
      ),
    );
  }

  Widget _buildPaper(Map<String, dynamic> order) {
    final orderId = order['order_id']?.toString() ?? '';
    final token = order['qr_code_token']?.toString() ?? '';
    final completedAt = _completedAt(order);
    final items = _itemsOf(order);
    final subtotal = _subtotalOf(order);

    return ClipPath(
      clipper: _ZigzagClipper(),
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 34),
        child: Column(
          children: [
            Text(
              widget.businessName.toUpperCase(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: _textDark,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'PICKUP RECEIPT',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 2,
                color: _textMuted,
              ),
            ),
            const SizedBox(height: 14),
            _dashedLine(),
            const SizedBox(height: 10),
            _infoRow('Order No.', '#${_shortId(orderId)}'),
            _infoRow('Date', _dayText(completedAt)),
            _infoRow('Time', _timeText(completedAt)),
            _infoRow('Status', 'Completed'),
            const SizedBox(height: 10),
            _dashedLine(),
            const SizedBox(height: 10),
            _tableHeader(),
            for (final item in items) _itemRow(item),
            const SizedBox(height: 10),
            _dashedLine(),
            const SizedBox(height: 8),
            _infoRow('Subtotal', '\$${subtotal.toStringAsFixed(2)}'),
            _infoRow('Total', '\$${subtotal.toStringAsFixed(2)}', bold: true),
            const SizedBox(height: 10),
            _dashedLine(),
            const SizedBox(height: 18),
            // Tap the QR to make it bigger.
            GestureDetector(
              onTap: token.isEmpty ? null : () => _showQrBig(token),
              child: Column(
                children: [
                  if (token.isEmpty)
                    const SizedBox(
                      height: 120,
                      child: Center(
                        child: Text(
                          'QR unavailable',
                          style: TextStyle(color: _textMuted),
                        ),
                      ),
                    )
                  else
                    QrImageView(data: token, size: 120),
                  const SizedBox(height: 6),
                  if (token.isNotEmpty)
                    const Text(
                      'Tap to enlarge',
                      style: TextStyle(fontSize: 11, color: _textMuted),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Thank you for saving food!',
              style: TextStyle(
                fontSize: 13,
                fontStyle: FontStyle.italic,
                color: _textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Review buttons sit under the paper, not inside it.
  Widget _buildReviewArea(Map<String, dynamic> order) {
    final orderId = order['order_id']?.toString() ?? '';
    final isReviewed = widget.isReviewed(orderId);

    if (isReviewed) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => showOrderReviewSheet(context, orderId),
          icon: const Icon(Icons.rate_review_outlined, size: 18),
          label: const Text('View Review'),
          style: OutlinedButton.styleFrom(
            backgroundColor: const Color(0xFFEAF2EC),
            foregroundColor: _accent,
            side: BorderSide.none,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      );
    }

    if (widget.canWriteReview(order)) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () => _writeReview(order),
          icon: const Icon(Icons.star_outline_rounded, size: 19),
          label: const Text('Write Review'),
          style: FilledButton.styleFrom(
            backgroundColor: _accent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      );
    }

    if (_reviewEnded(order)) {
      return const Center(
        child: Text(
          'The 5-day review period has ended.',
          style: TextStyle(fontSize: 12, color: _textMuted),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _paperBg,
      appBar: AppBar(
        title: const Text('Receipt'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: _textDark,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          for (final order in widget.orders) ...[
            _buildPaper(order),
            const SizedBox(height: 10),
            _buildReviewArea(order),
            const SizedBox(height: 22),
          ],
        ],
      ),
    );
  }
}

// Cuts a zigzag edge on the bottom of the receipt paper.
class _ZigzagClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const toothWidth = 12.0;
    const toothHeight = 8.0;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - toothHeight);

    double x = size.width;

    while (x > 0) {
      path.lineTo(x - toothWidth / 2, size.height);
      path.lineTo(x - toothWidth, size.height - toothHeight);
      x -= toothWidth;
    }

    path.lineTo(0, size.height - toothHeight);
    path.close();

    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
