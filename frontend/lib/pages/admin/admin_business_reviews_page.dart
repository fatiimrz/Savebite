import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';

// Allows admins to view and submit business reviews.
class AdminBusinessReviewsPage extends StatefulWidget {
  const AdminBusinessReviewsPage({super.key});

  @override
  State<AdminBusinessReviewsPage> createState() => _AdminBusinessReviewsPageState();
}

class _AdminBusinessReviewsPageState extends State<AdminBusinessReviewsPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _reviews = [];
  List<Map<String, dynamic>> _businesses = [];

  static const _issueTags = [
    'Late listing updates',
    'Incorrect item descriptions',
    'Poor food quality',
    'Hygiene concern',
    'Unresponsive to customers',
    'Inconsistent availability',
    'Pricing issues',
    'Packaging concerns',
  ];

  static const _starTags = [
    'High quality food',
    'Great variety',
    'Consistent listings',
    'Responsive to feedback',
    'Popular with customers',
    'Community favorite',
    'Fast order fulfillment',
    'Well-packaged items',
  ];

  // Map of opposing tags: selecting one deselects the other
  static const Map<String, String> _opposingTags = {
    'High quality food': 'Poor food quality',
    'Poor food quality': 'High quality food',
    'Responsive to feedback': 'Unresponsive to customers',
    'Unresponsive to customers': 'Responsive to feedback',
    'Consistent listings': 'Inconsistent availability',
    'Inconsistent availability': 'Consistent listings',
    'Well-packaged items': 'Packaging concerns',
    'Packaging concerns': 'Well-packaged items',
    'Fast order fulfillment': 'Late listing updates',
    'Late listing updates': 'Fast order fulfillment',
  };

  @override
  void initState() {
    super.initState();
    _loadData();
  }
  // Loads business reviews and the available business list.
  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      _reviews = await AdminService.getBusinessReviews();
      _businesses = await AdminService.getAllBusinesses();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
    if (mounted) setState(() => _loading = false);
  }

  // Finds a business name using its business ID.
  String _bizName(String? bizId) {
    if (bizId == null) return 'Unknown';
    for (final b in _businesses) {
      if (b['business_id']?.toString() == bizId) return b['business_name']?.toString() ?? 'Unknown';
    }
    return 'Unknown';
  }

  // Formats a date for display in the review list.
  String _formatDate(dynamic date) {
    if (date == null) return '';
    final dt = DateTime.tryParse(date.toString());
    if (dt == null) return '';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  // Opens the form for creating a new business review.
  void _showNewReviewSheet() {
    Map<String, dynamic>? selectedBiz;
    final selectedIssues = <String>{};
    final selectedStarTags = <String>{};
    int manualStarRating = 3;
    final notesController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheetState) {
        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          expand: false,
          builder: (ctx, scroll) => Padding(
            padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.of(ctx).viewInsets.bottom + 16),
            child: ListView(
              controller: scroll,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 12),
                const Text('New Business Review', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                const SizedBox(height: 16),

                // Business picker
                const Text('Select Business', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () {
                    _pickBusinessForReview((biz) {
                      setSheetState(() => selectedBiz = biz);
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: selectedBiz != null ? AppTheme.seed : AppTheme.fieldBorder),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.store, size: 20, color: selectedBiz != null ? AppTheme.seed : AppTheme.iconGrey),
                        const SizedBox(width: 10),
                        Expanded(child: Text(
                          selectedBiz?['business_name'] ?? 'Tap to select a business',
                          style: TextStyle(fontSize: 14, color: selectedBiz != null ? AppTheme.headingDark : AppTheme.bodyGrey),
                        )),
                        const Icon(Icons.chevron_right, size: 20, color: AppTheme.iconGrey),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Tappable star rating
                Row(
                  children: [
                    ...List.generate(5, (i) => GestureDetector(
                      onTap: () => setSheetState(() => manualStarRating = i + 1),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          i < manualStarRating ? Icons.star : Icons.star_border,
                          size: 28,
                          color: i < manualStarRating ? Colors.amber : AppTheme.iconGrey,
                        ),
                      ),
                    )),
                    const SizedBox(width: 8),
                    Text(
                      '$manualStarRating / 5',
                      style: TextStyle(fontSize: 13, color: AppTheme.bodyGrey, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Issue checkboxes
                const Text('Issues', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _issueTags.map((issue) {
                    final selected = selectedIssues.contains(issue);
                    return FilterChip(
                      label: Text(issue, style: TextStyle(fontSize: 12, color: selected ? Colors.white : AppTheme.headingDark)),
                      selected: selected,
                      onSelected: (v) => setSheetState(() {
                        if (v) {
                          selectedIssues.add(issue);
                          // Remove opposing positive tag if selected
                          final opposite = _opposingTags[issue];
                          if (opposite != null) selectedStarTags.remove(opposite);
                        } else {
                          selectedIssues.remove(issue);
                        }
                      }),
                      selectedColor: Colors.red.shade400,
                      checkmarkColor: Colors.white,
                      backgroundColor: Colors.grey.shade100,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),

                // Positive tags
                const Text('Positive Tags', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _starTags.map((tag) {
                    final selected = selectedStarTags.contains(tag);
                    return FilterChip(
                      label: Text(tag, style: TextStyle(fontSize: 12, color: selected ? Colors.white : AppTheme.headingDark)),
                      selected: selected,
                      onSelected: (v) => setSheetState(() {
                        if (v) {
                          selectedStarTags.add(tag);
                          // Remove opposing issue tag if selected
                          final opposite = _opposingTags[tag];
                          if (opposite != null) selectedIssues.remove(opposite);
                        } else {
                          selectedStarTags.remove(tag);
                        }
                      }),
                      selectedColor: AppTheme.seed,
                      checkmarkColor: Colors.white,
                      backgroundColor: Colors.grey.shade100,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),

                // Notes
                const Text('Notes (optional)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                TextField(
                  controller: notesController,
                  maxLines: 3,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Add any additional comments...',
                    hintStyle: TextStyle(fontSize: 13, color: AppTheme.bodyGrey),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppTheme.fieldBorder)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppTheme.fieldBorder)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppTheme.seed)),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
                const SizedBox(height: 18),

                // Submit
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: selectedBiz == null
                        ? null
                        : () async {
                            Navigator.pop(ctx);
                            try {
                              await AdminService.submitBusinessReview(
                                businessId: selectedBiz!['business_id'].toString(),
                                starRating: manualStarRating,
                                tags: selectedStarTags.toList(),
                                issues: selectedIssues.toList(),
                                notes: notesController.text.trim(),
                              );
                              await _loadData();
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Review submitted!'), backgroundColor: AppTheme.seed),
                              );
                            } catch (e) {
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                            }
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.seed,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Submit Review', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      }),
    );
  }

  // Opens the form to edit an existing review.
  void _showEditReviewSheet(Map<String, dynamic> review) {
    final selectedIssues = Set<String>.from(review['issues'] ?? []);
    final selectedStarTags = Set<String>.from(review['tags'] ?? []);
    int manualStarRating = (review['star_rating'] ?? 3) as int;
    final notesController = TextEditingController(text: (review['notes'] ?? '').toString());
    final reviewId = review['id']?.toString() ?? '';
    final bizName = _bizName(review['business_id']?.toString());

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheetState) {
        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          expand: false,
          builder: (ctx, scroll) => Padding(
            padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.of(ctx).viewInsets.bottom + 16),
            child: ListView(
              controller: scroll,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 12),
                Text('Edit Review — $bizName', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                const SizedBox(height: 18),

                // Stars
                Row(
                  children: [
                    ...List.generate(5, (i) => GestureDetector(
                      onTap: () => setSheetState(() => manualStarRating = i + 1),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          i < manualStarRating ? Icons.star : Icons.star_border,
                          size: 28,
                          color: i < manualStarRating ? Colors.amber : AppTheme.iconGrey,
                        ),
                      ),
                    )),
                    const SizedBox(width: 8),
                    Text('$manualStarRating / 5', style: TextStyle(fontSize: 13, color: AppTheme.bodyGrey, fontWeight: FontWeight.w500)),
                  ],
                ),
                const SizedBox(height: 18),

                // Issues
                const Text('Issues', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6, runSpacing: 6,
                  children: _issueTags.map((issue) {
                    final selected = selectedIssues.contains(issue);
                    return FilterChip(
                      label: Text(issue, style: TextStyle(fontSize: 12, color: selected ? Colors.white : AppTheme.headingDark)),
                      selected: selected,
                      onSelected: (v) => setSheetState(() {
                        if (v) {
                          selectedIssues.add(issue);
                          final opposite = _opposingTags[issue];
                          if (opposite != null) selectedStarTags.remove(opposite);
                        } else { selectedIssues.remove(issue); }
                      }),
                      selectedColor: Colors.red.shade400,
                      checkmarkColor: Colors.white,
                      backgroundColor: Colors.grey.shade100,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),

                // Positive tags
                const Text('Positive Tags', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6, runSpacing: 6,
                  children: _starTags.map((tag) {
                    final selected = selectedStarTags.contains(tag);
                    return FilterChip(
                      label: Text(tag, style: TextStyle(fontSize: 12, color: selected ? Colors.white : AppTheme.headingDark)),
                      selected: selected,
                      onSelected: (v) => setSheetState(() {
                        if (v) {
                          selectedStarTags.add(tag);
                          final opposite = _opposingTags[tag];
                          if (opposite != null) selectedIssues.remove(opposite);
                        } else { selectedStarTags.remove(tag); }
                      }),
                      selectedColor: AppTheme.seed,
                      checkmarkColor: Colors.white,
                      backgroundColor: Colors.grey.shade100,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),

                // Notes
                const Text('Notes (optional)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                TextField(
                  controller: notesController,
                  maxLines: 3,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Add any additional comments...',
                    hintStyle: TextStyle(fontSize: 13, color: AppTheme.bodyGrey),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppTheme.fieldBorder)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppTheme.fieldBorder)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppTheme.seed)),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
                const SizedBox(height: 18),

                // Update button
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        await AdminService.updateBusinessReview(
                          reviewId: reviewId,
                          starRating: manualStarRating,
                          tags: selectedStarTags.toList(),
                          issues: selectedIssues.toList(),
                          notes: notesController.text.trim(),
                        );
                        await _loadData();
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Review updated!'), backgroundColor: AppTheme.seed),
                        );
                      } catch (e) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.seed,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Update Review', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      }),
    );
  }

  // Opens a searchable list for selecting a business to review.
  void _pickBusinessForReview(Function(Map<String, dynamic>) onSelect) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        String search = '';
        return StatefulBuilder(builder: (ctx, setSheetState) {
          final filtered = _businesses.where((b) {
            final name = (b['business_name'] ?? '').toString().toLowerCase();
            return name.contains(search.toLowerCase());
          }).toList();

          return DraggableScrollableSheet(
            initialChildSize: 0.6,
            maxChildSize: 0.9,
            minChildSize: 0.3,
            expand: false,
            builder: (ctx, scroll) => Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 12),
                  const Text('Select Business', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                  const SizedBox(height: 12),
                  TextField(
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(hintText: 'Search...', prefixIcon: Icon(Icons.search, size: 20), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 11)),
                    onChanged: (v) => setSheetState(() => search = v),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      controller: scroll,
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final biz = filtered[i];
                        return ListTile(
                          leading: CircleAvatar(radius: 18, backgroundColor: AppTheme.seed.withValues(alpha: 0.08), child: const Icon(Icons.store, size: 18, color: AppTheme.seed)),
                          title: Text(biz['business_name'] ?? 'Unknown', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                          onTap: () {
                            Navigator.pop(ctx);
                            onSelect(biz);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Business Reviews', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _reviews.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.rate_review, size: 48, color: AppTheme.bodyGrey.withValues(alpha: 0.5)),
                      const SizedBox(height: 12),
                      Text('No reviews yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey)),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _showNewReviewSheet,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Write your first review'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _reviews.length,
                    itemBuilder: (ctx, i) => _reviewCard(_reviews[i]),
                  ),
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showNewReviewSheet,
        backgroundColor: AppTheme.seed,
        child: const Icon(Icons.rate_review, color: Colors.white),
      ),
    );
  }
  // Displays a business review with its rating, positive tags, issues, and notes.
  Widget _reviewCard(Map<String, dynamic> review) {
    final bizId = review['business_id']?.toString();
    final bizName = _bizName(bizId);
    final stars = (review['star_rating'] ?? 0) as int;
    final tags = List<String>.from(review['tags'] ?? []);
    final issues = List<String>.from(review['issues'] ?? []);
    final notes = (review['notes'] ?? '').toString();
    final date = _formatDate(review['created_at']);

    return GestureDetector(
      onTap: () => _showEditReviewSheet(review),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 18, backgroundColor: AppTheme.seed.withValues(alpha: 0.12), child: const Icon(Icons.store, size: 18, color: AppTheme.seed)),
                const SizedBox(width: 10),
                Expanded(child: Text(bizName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                Text(date, style: TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
                const SizedBox(width: 8),
                Icon(Icons.edit_outlined, size: 16, color: AppTheme.bodyGrey),
              ],
            ),
            const SizedBox(height: 8),
            // Stars
            Row(
              children: List.generate(5, (i) => Icon(
                i < stars ? Icons.star : Icons.star_border,
                size: 18,
                color: i < stars ? Colors.amber : AppTheme.iconGrey,
              )),
            ),
            // Positive tags
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: tags.map((t) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppTheme.seed.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                  child: Text(t, style: TextStyle(fontSize: 11, color: AppTheme.seed, fontWeight: FontWeight.w500)),
                )).toList(),
              ),
            ],
            // Issues
            if (issues.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: issues.map((iss) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                  child: Text(iss, style: TextStyle(fontSize: 11, color: Colors.red.shade700, fontWeight: FontWeight.w500)),
                )).toList(),
              ),
            ],
            // Notes
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.fieldBorder.withValues(alpha: 0.5)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.notes, size: 14, color: AppTheme.bodyGrey),
                    const SizedBox(width: 6),
                    Expanded(child: Text(notes, style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey, height: 1.4))),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
