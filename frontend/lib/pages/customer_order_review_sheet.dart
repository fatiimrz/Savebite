import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Shows the review this customer left for one order.
// Read only, so it does not touch the write/edit flow.
Future<void> showOrderReviewSheet(
  BuildContext context,
  String orderId, {
  bool reviewWindowEnded = false,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _OrderReviewSheet(
      orderId: orderId,
      reviewWindowEnded: reviewWindowEnded,
    ),
  );
}

class _OrderReviewSheet extends StatefulWidget {
  final String orderId;
  final bool reviewWindowEnded;

  const _OrderReviewSheet({
    required this.orderId,
    required this.reviewWindowEnded,
  });

  @override
  State<_OrderReviewSheet> createState() => _OrderReviewSheetState();
}

class _OrderReviewSheetState extends State<_OrderReviewSheet> {
  static const _textDark = Color(0xFF1F2A24);
  static const _textMuted = Color(0xFF8A8F8C);

  Map<String, dynamic>? _review;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReview();
  }

  Future<void> _loadReview() async {
    try {
      final row = await Supabase.instance.client
          .from('store_reviews')
          .select()
          .eq('order_id', widget.orderId)
          .maybeSingle();

      if (!mounted) return;

      setState(() {
        _review = row;
      });
    } catch (e) {
      debugPrint('Could not load review: $e');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  String _dateText(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();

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

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final review = _review;

    if (review == null) {
      // No review was left, so explain why there is nothing to show.
      // Reviews can only be written within 5 days after pickup.
      final message = widget.reviewWindowEnded
          ? "You didn't leave a review for this item. Reviews can only be written within 5 days after pickup, and that period has ended."
          : "You haven't left a review for this item yet. You can write one within 5 days after pickup.";

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _textMuted, height: 1.4),
          ),
        ),
      );
    }

    final rating = (review['rating'] as num?)?.toInt() ?? 0;
    final comment = review['comment']?.toString().trim() ?? '';
    final photos =
        (review['photo_urls'] as List?)
            ?.map((url) => url.toString())
            .toList() ??
        [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (int i = 1; i <= 5; i++)
              Icon(
                i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
                color: const Color(0xFFF2A516),
                size: 26,
              ),
            const Spacer(),
            Text(
              _dateText(review['created_at']),
              style: const TextStyle(fontSize: 12, color: _textMuted),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          comment.isEmpty ? '(No comment)' : comment,
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: comment.isEmpty ? _textMuted : _textDark,
          ),
        ),
        if (photos.isNotEmpty) ...[
          const SizedBox(height: 16),
          SizedBox(
            height: 80,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: photos.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  photos[i],
                  width: 80,
                  height: 80,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Your Review',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _textDark,
              ),
            ),
            const SizedBox(height: 14),
            _buildBody(),
          ],
        ),
      ),
    );
  }
}
