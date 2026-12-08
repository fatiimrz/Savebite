import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';


// Displays customer feedback and reviews for admins.
class AdminFeedbackTab extends StatefulWidget {
  const AdminFeedbackTab({super.key});

  @override
  State<AdminFeedbackTab> createState() => _AdminFeedbackTabState();
}

class _AdminFeedbackTabState extends State<AdminFeedbackTab> {
  bool _loading = true;
  List<Map<String, dynamic>> _feedback = [];

  @override
  void initState() {
    super.initState();
    _loadFeedback();
  }

  // Loads customer feedback from the admin service.
  Future<void> _loadFeedback() async {
    setState(() => _loading = true);
    try {
      _feedback = await AdminService.getAllFeedback();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading feedback: $e')),
      );
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  // Builds the feedback list or an empty state when no feedback exists.
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_feedback.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.feedback_outlined, size: 64, color: AppTheme.bodyGrey.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(
              'No feedback yet',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.bodyGrey,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Customer reviews will appear here',
              style: TextStyle(color: AppTheme.bodyGrey),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadFeedback,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _feedback.length,
        itemBuilder: (context, i) {
          final review = _feedback[i];
          return _FeedbackCard(review: review);
        },
      ),
    );
  }
}

// Displays an individual customer review with its rating and details.
class _FeedbackCard extends StatelessWidget {
  final Map<String, dynamic> review;

  const _FeedbackCard({required this.review});

  // Builds the review card with its rating, comment, and metadata.
  @override
  Widget build(BuildContext context) {
    final rating = review['rating'];
    final comment = review['comment'] ?? review['review_text'] ?? '';
    final createdAt = review['created_at'];
    final customerId = review['customer_id']?.toString() ?? '';
    final businessId = review['business_id']?.toString() ?? '';
    final orderId = review['order_id']?.toString() ?? '';

    String timeAgo = '';
    if (createdAt != null) {
      final dt = DateTime.tryParse(createdAt.toString());
      if (dt != null) {
        final diff = DateTime.now().difference(dt);
        if (diff.inDays > 30) {
          timeAgo = '${(diff.inDays / 30).floor()}mo ago';
        } else if (diff.inDays > 0) {
          timeAgo = '${diff.inDays}d ago';
        } else if (diff.inHours > 0) {
          timeAgo = '${diff.inHours}h ago';
        } else {
          timeAgo = '${diff.inMinutes}m ago';
        }
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header: Rating + Time ──
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (rating != null)
                  Row(
                    children: List.generate(5, (i) {
                      final starValue = i + 1;
                      final ratingNum = rating is int ? rating.toDouble() : (rating as double);
                      return Icon(
                        starValue <= ratingNum ? Icons.star : Icons.star_border,
                        color: starValue <= ratingNum ? Colors.amber : Colors.grey.shade300,
                        size: 20,
                      );
                    }),
                  )
                else
                  Text('No rating', style: TextStyle(color: AppTheme.bodyGrey)),
                Text(
                  timeAgo,
                  style: TextStyle(color: AppTheme.bodyGrey, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // ── Comment ──
            if (comment.toString().isNotEmpty)
              Text(
                comment.toString(),
                style: const TextStyle(fontSize: 14, height: 1.4),
              )
            else
              Text(
                'No comment provided',
                style: TextStyle(
                  color: AppTheme.bodyGrey,
                  fontStyle: FontStyle.italic,
                  fontSize: 14,
                ),
              ),
            const SizedBox(height: 12),

            // ── Metadata ──
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (customerId.isNotEmpty)
                  _MetaChip(
                    icon: Icons.person_outline,
                    label: 'Customer: ${customerId.length > 8 ? '${customerId.substring(0, 8)}...' : customerId}',
                  ),
                if (businessId.isNotEmpty)
                  _MetaChip(
                    icon: Icons.store_outlined,
                    label: 'Business: ${businessId.length > 8 ? '${businessId.substring(0, 8)}...' : businessId}',
                  ),
                if (orderId.isNotEmpty)
                  _MetaChip(
                    icon: Icons.receipt_outlined,
                    label: 'Order: ${orderId.length > 8 ? '${orderId.substring(0, 8)}...' : orderId}',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Displays a small metadata label with an icon.
class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaChip({required this.icon, required this.label});

  // Builds the metadata chip.
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.fieldBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.bodyGrey),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: AppTheme.bodyGrey,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
