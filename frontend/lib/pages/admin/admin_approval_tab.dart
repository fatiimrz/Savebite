import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';
import '../../widgets/close_form.dart';
import 'dashboard/dashboard_widgets.dart';

class AdminApprovalTab extends StatefulWidget {
  final bool embedded;
  const AdminApprovalTab({super.key, this.embedded = false});

  @override
  State<AdminApprovalTab> createState() => _AdminApprovalTabState();
}

// Displays the admin panel for reviewing business applications,
// managing approval decisions, and viewing approval history.
class _AdminApprovalTabState extends State<AdminApprovalTab>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  bool _loading = true;
  List<Map<String, dynamic>> _businesses = [];
  List<Map<String, dynamic>> _history = [];
  String _searchQuery = '';
  String _sortBy = 'date_desc';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  // Loads business applications and their approval history.
  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        AdminService.getAllBusinesses(),
        AdminService.getApprovalHistory(),
      ]);
      _businesses = results[0] as List<Map<String, dynamic>>;
      _history = results[1] as List<Map<String, dynamic>>;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    }
    if (mounted) setState(() => _loading = false);
  }

  // Filters business applications by status, search query, and sort order.
  List<Map<String, dynamic>> _getFiltered(String status) {
    var list = <Map<String, dynamic>>[];
    if (status == 'pending') {
      // Get IDs of businesses that have been rejected (latest action)
      final Map<String, String> latestAction = {};
      for (final h in _history) {
        final bid = h['business_id']?.toString() ?? '';
        if (bid.isNotEmpty && !latestAction.containsKey(bid)) {
          latestAction[bid] = h['status']?.toString() ?? '';
        }
      }
      list = _businesses.where((b) {
        if (b['is_approved'] == true) return false;
        final bid = b['business_id']?.toString() ?? '';
        final latest = latestAction[bid] ?? '';
        return latest != 'rejected' && latest != 'suspended';
      }).toList();
    } else if (status == 'approved') {
      list = _businesses.where((b) => b['is_approved'] == true).toList();
    } else if (status == 'rejected') {
      final rejectedIds = _history
          .where((h) => h['status'] == 'rejected')
          .map((h) => h['business_id']?.toString())
          .toSet();
      list = _businesses
          .where((b) =>
              b['is_approved'] != true &&
              rejectedIds.contains(b['business_id']?.toString()))
          .toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((b) {
        final name = (b['business_name'] ?? '').toString().toLowerCase();
        final loc = (b['location'] ?? '').toString().toLowerCase();
        return name.contains(q) || loc.contains(q);
      }).toList();
    }

    list.sort((a, b) {
      switch (_sortBy) {
        case 'date_asc':
          return (a['created_at'] ?? '').toString().compareTo((b['created_at'] ?? '').toString());
        case 'name':
          return (a['business_name'] ?? '').toString().toLowerCase().compareTo(
              (b['business_name'] ?? '').toString().toLowerCase());
        default:
          return (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString());
      }
    });

    return list;
  }

  List<Map<String, dynamic>> get _sortedHistory {
    final list = List<Map<String, dynamic>>.from(_history);
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list.retainWhere((h) {
        final name = (h['business_name'] ?? '').toString().toLowerCase();
        return name.contains(q);
      });
    }
    list.sort((a, b) =>
        (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString()));
    return list;
  }

  // Confirms and approves a business application.
  Future<void> _approve(Map<String, dynamic> biz) async {
    final name = biz['business_name'] ?? 'Business';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
         title: CloseForm(
          title: 'Approve Business',
          onClose: () => Navigator.pop(ctx, false),
        ),
        content: Text('Approve "$name"? They will be able to list items.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: DashColors.green),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await AdminService.updateBusinessApprovalWithFeedback(
        biz['business_id'].toString(), 'approved', '',
      );
      await AdminService.createBusinessNotification(
        businessId: biz['business_id'].toString(),
        type: 'approved',
        title: 'Account Approved',
        message: 'Your business has been approved. You can now post listings.',
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"$name" approved!'), backgroundColor: DashColors.green),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // Collects feedback and rejects a business application.
  Future<void> _reject(Map<String, dynamic> biz) async {
    final name = biz['business_name'] ?? 'Business';
    final feedbackCtrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: CloseForm(
          title: 'Reject "$name"',
          onClose: () => Navigator.pop(ctx),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Provide feedback for the business owner:', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            TextField(
              controller: feedbackCtrl,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Reason for rejection...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx, feedbackCtrl.text),
            style: FilledButton.styleFrom(backgroundColor: DashColors.red),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (result == null) return;
    try {
      await AdminService.updateBusinessApprovalWithFeedback(
        biz['business_id'].toString(), 'rejected', result,
      );
      String rejectMessage = 'Your business registration was rejected.';
      if(result.trim().isNotEmpty){
        rejectMessage = 'Reason: ${result.trim()}';
      }
      await AdminService.createBusinessNotification(
        businessId: biz['business_id'].toString(),
        type: 'rejected',
        title: 'Account Rejected',
        message: rejectMessage,
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"$name" rejected'), backgroundColor: DashColors.red),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // Sends a request for additional information to a business.
  Future<void> _requestInfo(Map<String, dynamic> biz) async {
    final name = biz['business_name'] ?? 'Business';
    final msgCtrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: CloseForm(
          title: 'Request Info from "$name"',
          onClose: () => Navigator.pop(ctx),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('What information do you need?', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            TextField(
              controller: msgCtrl,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'e.g. Please provide a food handling certificate...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx, msgCtrl.text),
            style: FilledButton.styleFrom(backgroundColor: DashColors.blue),
            child: const Text('Send Request'),
          ),
        ],
      ),
    );
    if (result == null) return;
    try {
      await AdminService.updateBusinessApprovalWithFeedback(
        biz['business_id'].toString(), 'info_requested', result,
      );
      await AdminService.createBusinessNotification(
        businessId: biz['business_id'].toString(),
        type: 'info_requested',
        title: 'Additional Information Requested',
        message: result.isNotEmpty ? result : 'The admin has requested additional details for your business application.',
      );
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Info requested from "$name"'), backgroundColor: DashColors.blue),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  // Allows an admin to update a previous approval decision.
  Future<void> _editHistoryEntry(Map<String, dynamic> entry) async {
    final currentStatus = entry['status']?.toString() ?? '';
    final bizName = entry['business_name']?.toString() ?? 'Business';
    final newStatus = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
         title: CloseForm(
          title: 'Change decision for "$bizName"',
          onClose: () => Navigator.pop(ctx),
        ),
        children: [
          if (currentStatus != 'approved')
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'approved'),
              child: const ListTile(
                leading: Icon(Icons.check_circle, color: DashColors.green),
                title: Text('Approve'), dense: true,
              ),
            ),
          if (currentStatus != 'rejected')
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'rejected'),
              child: const ListTile(
                leading: Icon(Icons.cancel, color: DashColors.red),
                title: Text('Reject'), dense: true,
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'pending'),
            child: const ListTile(
              leading: Icon(Icons.hourglass_empty, color: DashColors.orange),
              title: Text('Set to Pending'), dense: true,
            ),
          ),
        ],
      ),
    );
    if (newStatus == null || newStatus == currentStatus) return;
    try {
      await AdminService.updateBusinessApprovalWithFeedback(
        entry['business_id'].toString(), newStatus, 'Changed from $currentStatus to $newStatus',
      );
      if(newStatus == 'approved'){
        await AdminService.createBusinessNotification(
          businessId: entry['business_id'].toString(),
          type: 'approved',
          title: 'Account Approved',
          message: 'Your business has been approved. You can now post listings.',
        );
      }
      await _loadData();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"$bizName" changed to $newStatus')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _showBusinessProfile(Map<String, dynamic> biz) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final location = biz['location']?.toString() ?? 'N/A';
        final email = biz['email']?.toString() ?? 'N/A';
        final phone = biz['phone_number']?.toString() ?? 'N/A';
        final desc = biz['description']?.toString() ?? '';
        final created = _formatDate(biz['created_at']);
        final days = _daysRegistered(biz['created_at']);

        return DraggableScrollableSheet(
          initialChildSize: 0.55, maxChildSize: 0.85, minChildSize: 0.3, expand: false,
          builder: (ctx, scrollCtrl) {
            return SingleChildScrollView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Builder(builder: (_) {
                        final imgUrl = (biz['profile_image_url'] ?? '').toString();
                        if (imgUrl.isNotEmpty) {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.network(imgUrl, width: 48, height: 48, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 48, height: 48,
                                decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.3), borderRadius: BorderRadius.circular(14)),
                                child: const Icon(Icons.storefront_outlined, size: 24, color: AppTheme.headingDark),
                              ),
                            ),
                          );
                        }
                        return Container(
                          width: 48, height: 48,
                          decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.3), borderRadius: BorderRadius.circular(14)),
                          child: const Icon(Icons.storefront_outlined, size: 24, color: AppTheme.headingDark),
                        );
                      }),
                      const SizedBox(width: 12),
                      Expanded(child: Text(biz['business_name'] ?? 'Unknown', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppTheme.headingDark))),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _profileRow(Icons.location_on_outlined, 'Location', location),
                  _profileRow(Icons.email_outlined, 'Email', email),
                  _profileRow(Icons.phone_outlined, 'Phone', phone),
                  _profileRow(Icons.calendar_today_outlined, 'Registered', '$created ($days days ago)'),
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text('About', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                    const SizedBox(height: 6),
                    Text(desc, style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey)),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _profileRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppTheme.bodyGrey),
          const SizedBox(width: 10),
          SizedBox(width: 80, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  int _daysRegistered(dynamic date) {
    if (date == null) return 0;
    final dt = DateTime.tryParse(date.toString());
    if (dt == null) return 0;
    return DateTime.now().difference(dt).inDays;
  }

  String _formatDate(dynamic date) {
    if (date == null) return 'N/A';
    final dt = DateTime.tryParse(date.toString());
    if (dt == null) return 'N/A';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  Color _statusTextColor(String? status) {
    switch (status) {
      case 'approved': return DashColors.green;
      case 'rejected': return DashColors.red;
      case 'info_requested': return DashColors.blue;
      case 'info_response': return Colors.teal;
      default: return DashColors.orange;
    }
  }

  String _statusLabel(String? status) {
    switch (status) {
      case 'approved': return 'Approved';
      case 'rejected': return 'Rejected';
      case 'info_requested': return 'Info Requested';
      case 'info_response': return 'Business Responded';
      default: return 'Pending';
    }
  }

  Widget _tabBar() {
    return TabBar(
      controller: _tabCtrl,
      labelColor: AppTheme.headingDark,
      unselectedLabelColor: AppTheme.bodyGrey,
      indicatorColor: AppTheme.seed,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      unselectedLabelStyle: const TextStyle(fontSize: 13),
      tabs: [
        Tab(text: 'Pending (${_getFiltered('pending').length})'),
        Tab(text: 'Approved (${_getFiltered('approved').length})'),
        Tab(text: 'Rejected (${_getFiltered('rejected').length})'),
        const Tab(text: 'History'),
      ],
    );
  }

  Widget _bodyContent() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _searchQuery = v),
                          decoration: InputDecoration(
                            hintText: 'Search...', hintStyle: TextStyle(fontSize: 13, color: AppTheme.bodyGrey),
                            prefixIcon: const Icon(Icons.search, size: 20),
                            filled: true, fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        icon: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.grey.shade300)),
                          child: const Icon(Icons.sort, size: 20),
                        ),
                        onSelected: (v) => setState(() => _sortBy = v),
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'date_desc', child: Text('Newest first', style: TextStyle(fontWeight: _sortBy == 'date_desc' ? FontWeight.w700 : FontWeight.w400))),
                          PopupMenuItem(value: 'date_asc', child: Text('Oldest first', style: TextStyle(fontWeight: _sortBy == 'date_asc' ? FontWeight.w700 : FontWeight.w400))),
                          PopupMenuItem(value: 'name', child: Text('By name', style: TextStyle(fontWeight: _sortBy == 'name' ? FontWeight.w700 : FontWeight.w400))),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabCtrl,
                    children: [_buildPendingList(), _buildApprovedList(), _buildRejectedList(), _buildHistoryList()],
                  ),
                ),
              ],
    );

  }

  Widget _buildPendingList() {
    final pending = _getFiltered('pending');
    if (pending.isEmpty) return const Center(child: DashEmpty(text: 'No pending approvals'));
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: pending.length,
        itemBuilder: (_, i) => _buildApprovalCard(pending[i], showActions: true),
      ),
    );
  }

  Widget _buildApprovedList() {
    final approved = _getFiltered('approved');
    if (approved.isEmpty) return const Center(child: DashEmpty(text: 'No approved businesses'));
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: approved.length,
        itemBuilder: (_, i) => _buildApprovalCard(approved[i]),
      ),
    );
  }

  Widget _buildRejectedList() {
    final rejected = _getFiltered('rejected');
    if (rejected.isEmpty) return const Center(child: DashEmpty(text: 'No rejected businesses'));
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: rejected.length,
        itemBuilder: (_, i) => _buildApprovalCard(rejected[i], showActions: true),
      ),
    );
  }

  Widget _buildHistoryList() {
    final hist = _sortedHistory;
    if (hist.isEmpty) return const Center(child: DashEmpty(text: 'No approval history'));
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: hist.length,
        itemBuilder: (_, i) {
          final entry = hist[i];
          final status = entry['status']?.toString() ?? 'pending';
          final feedback = entry['feedback']?.toString() ?? '';
          final date = _formatDate(entry['created_at']);
          final bizName = entry['business_name']?.toString() ?? 'Unknown';

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: _statusTextColor(status).withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _statusTextColor(status).withValues(alpha: 0.2)),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: _statusTextColor(status).withValues(alpha: 0.15),
                child: Icon(
                  status == 'approved' ? Icons.check : status == 'rejected' ? Icons.close : Icons.info_outline,
                  size: 18, color: _statusTextColor(status),
                ),
              ),
              title: Text(bizName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: _statusTextColor(status).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                      child: Text(_statusLabel(status), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: _statusTextColor(status))),
                    ),
                    const SizedBox(width: 8),
                    Text(date, style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
                  ]),
                  if (feedback.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(feedback, style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
              trailing: IconButton(
                icon: const Icon(Icons.edit_outlined, size: 18),
                tooltip: 'Edit decision',
                onPressed: () => _editHistoryEntry(entry),
              ),
            ),
          );
        },
      ),
    );
  }


  // Finds the latest information response submitted by a business.
  Map<String, dynamic>? _getLatestInfoResponse(String businessId) {
    try {
      return _history.firstWhere(
        (h) => h['business_id']?.toString() == businessId && h['status']?.toString() == 'info_response',
      );
    } catch (_) {
      return null;
    }
  }

  // Builds a business application card with its details and available actions.
  Widget _buildApprovalCard(Map<String, dynamic> biz, {bool showActions = false}) {
    final name = biz['business_name']?.toString() ?? 'Unknown';
    final location = biz['location']?.toString() ?? '';
    final days = _daysRegistered(biz['created_at']);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: DashColors.orange.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: DashColors.orange.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => _showBusinessProfile(biz),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Builder(builder: (_) {
                    final imgUrl = (biz['profile_image_url'] ?? '').toString();
                    if (imgUrl.isNotEmpty) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(imgUrl, width: 44, height: 44, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 44, height: 44,
                            decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
                            child: const Icon(Icons.storefront_outlined, size: 22, color: AppTheme.headingDark),
                          ),
                        ),
                      );
                    }
                    return Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.storefront_outlined, size: 22, color: AppTheme.headingDark),
                    );
                  }),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppTheme.headingDark)),
                        if (location.isNotEmpty) ...[const SizedBox(height: 2), Text(location, style: const TextStyle(fontSize: 12, color: AppTheme.bodyGrey))],
                        const SizedBox(height: 2),
                        Text('$days days registered', style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 20, color: AppTheme.bodyGrey),
                ],
              ),
            ),
          ),
          // Display the business's response to an information request, if available.
          Builder(builder: (_) {
            final resp = _getLatestInfoResponse(biz['business_id']?.toString() ?? '');
            if (resp == null) return const SizedBox.shrink();
            final respText = resp['feedback']?.toString() ?? '';
            if (respText.isEmpty) return const SizedBox.shrink();
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.teal.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.teal.shade300),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.reply, size: 16, color: Colors.teal.shade700),
                    const SizedBox(width: 6),
                    Text('Business Responded', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Colors.teal.shade700)),
                  ]),
                  const SizedBox(height: 6),
                  Text(respText, style: TextStyle(fontSize: 13, color: Colors.teal.shade900)),
                ],
              ),
            );
          }),
          if (showActions) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Expanded(child: _ActionBtn(label: 'Reject', icon: Icons.cancel_outlined, color: DashColors.red, onTap: () => _reject(biz))),
                  const SizedBox(width: 8),
                  Expanded(child: _ActionBtn(label: 'Request Info', icon: Icons.help_outline, color: DashColors.blue, onTap: () => _requestInfo(biz))),
                  const SizedBox(width: 8),
                  Expanded(child: _ActionBtn(label: 'Approve', icon: Icons.check_circle_outline, color: DashColors.green, onTap: () => _approve(biz), filled: true)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Column(
        children: [
          Material(
            color: AppTheme.background,
            child: _tabBar(),
          ),
          Expanded(child: _bodyContent()),
        ],
      );
    }
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Approvals', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: _tabBar(),
        ),
      ),
      body: _bodyContent(),
    );
  }

}

class _ActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool filled;

  const _ActionBtn({required this.label, required this.icon, required this.color, required this.onTap, this.filled = false});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? color : color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Icon(icon, size: 18, color: filled ? Colors.white : color),
              const SizedBox(height: 3),
              Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: filled ? Colors.white : color), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
