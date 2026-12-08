import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';
import 'admin_business_detail_page.dart';
import 'dashboard/dashboard_widgets.dart';
import '../../widgets/close_form.dart';

// Displays the admin's list of businesses with search and approval filters.
class AdminBusinessesTab extends StatefulWidget {
  const AdminBusinessesTab({super.key});

  @override
  State<AdminBusinessesTab> createState() => _AdminBusinessesTabState();
}

class _AdminBusinessesTabState extends State<AdminBusinessesTab> {
  bool _loading = true;
  List<Map<String, dynamic>> _businesses = [];
  String _filter = 'all';
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadBusinesses();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // Loads all businesses from the admin service.
  Future<void> _loadBusinesses() async {
    setState(() => _loading = true);
    try {
      _businesses = await AdminService.getAllBusinesses();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading businesses: $e')),
      );
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  // Returns businesses matching the selected approval filter and search query.
  List<Map<String, dynamic>> get _filteredBusinesses {
    var list = _businesses;
    if (_filter == 'approved') {
      list = list.where((b) => b['is_approved'] == true).toList();
    } else if (_filter == 'pending') {
      list = list.where((b) => b['is_approved'] != true).toList();
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((b) {
        final name = (b['business_name'] ?? '').toString().toLowerCase();
        final loc = (b['location'] ?? '').toString().toLowerCase();
        final email = (b['email'] ?? '').toString().toLowerCase();
        return name.contains(q) || loc.contains(q) || email.contains(q);
      }).toList();
    }
    return list;
  }

  // Prompts the admin to approve or revoke approval for a business.
  void _toggleApproval(Map<String, dynamic> business) async {
    final isApproved = business['is_approved'] == true;
    final action = isApproved ? 'revoke approval for' : 'approve';
    final name = business['business_name'] ?? 'this business';
    String dialogTitle = 'Approve Business';
    if (isApproved){
      dialogTitle = 'Revoke Approval';
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: CloseForm(
          title: dialogTitle,
          onClose: () => Navigator.pop(ctx, false),
        ),
        content: Text('Are you sure you want to $action "$name"?'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: isApproved ? Colors.red : AppTheme.seed,
            ),
            child: Text(isApproved ? 'Revoke' : 'Approve'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await AdminService.updateBusinessApproval(
        business['business_id'].toString(),
        !isApproved,
      );
      if(!isApproved){
        await AdminService.createBusinessNotification(
          businessId: business['business_id'].toString(),
          type: 'approved',
          title: 'Account Approved',
          message: 'Your business has been approved. You can now post listings.',
        );
      }
      await _loadBusinesses();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isApproved ? '"$name" approval revoked' : '"$name" approved!'),
          backgroundColor: isApproved ? Colors.red : Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  // Opens the detailed page for the selected business.
  void _openBusinessDetail(Map<String, dynamic> biz) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminBusinessDetailPage(
          businessId: biz['business_id']?.toString() ?? '',
          businessName: biz['business_name']?.toString() ?? 'Business',
        ),
      ),
    );
  }

  // Calculates how many days have passed since the business registered.
  int _daysRegistered(dynamic createdAt) {
    if (createdAt == null) return 0;
    final dt = DateTime.tryParse(createdAt.toString());
    if (dt == null) return 0;
    return DateTime.now().difference(dt).inDays;
  }

  // Extracts the city from a comma-separated location.
  String _extractCity(String? location) {
    if (location == null || location.isEmpty) return '';
    final parts = location.split(',').map((s) => s.trim()).toList();
    return parts.isNotEmpty ? parts.first : '';
  }

  // Extracts the state from a comma-separated location.
  String _extractState(String? location) {
    if (location == null || location.isEmpty) return '';
    final parts = location.split(',').map((s) => s.trim()).toList();
    if (parts.length >= 2) return parts[1];
    return '';
  }

  // Builds the business list, search field, and approval filters.
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final approvedCount = _businesses.where((b) => b['is_approved'] == true).length;
    final pendingCount = _businesses.where((b) => b['is_approved'] != true).length;

    return RefreshIndicator(
      onRefresh: _loadBusinesses,
      child: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Search businesses...',
                hintStyle: TextStyle(fontSize: 13, color: AppTheme.bodyGrey),
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppTheme.seed),
                ),
              ),
            ),
          ),
          // Filter chips
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                _FilterChip(label: 'All (${_businesses.length})', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                const SizedBox(width: 8),
                _FilterChip(label: 'Approved ($approvedCount)', selected: _filter == 'approved', onTap: () => setState(() => _filter = 'approved')),
                const SizedBox(width: 8),
                _FilterChip(label: 'Pending ($pendingCount)', selected: _filter == 'pending', onTap: () => setState(() => _filter = 'pending')),
              ],
            ),
          ),
          // List
          Expanded(
            child: _filteredBusinesses.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.store, size: 64, color: AppTheme.bodyGrey.withValues(alpha: 0.5)),
                        const SizedBox(height: 16),
                        Text('No businesses found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _filteredBusinesses.length,
                    itemBuilder: (context, i) {
                      final biz = _filteredBusinesses[i];
                      final isApproved = biz['is_approved'] == true;
                      final location = biz['location']?.toString() ?? '';
                      final city = _extractCity(location);
                      final state = _extractState(location);
                      final days = _daysRegistered(biz['created_at']);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isApproved
                                ? DashColors.green.withValues(alpha: 0.15)
                                : DashColors.orange.withValues(alpha: 0.15),
                          ),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: InkWell(
                          onTap: () => _openBusinessDetail(biz),
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                // Colored avatar
                                Builder(builder: (_) {
                                  final imgUrl = (biz['profile_image_url'] ?? '').toString();
                                  if (imgUrl.isNotEmpty) {
                                    return ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.network(imgUrl, width: 44, height: 44, fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          width: 44, height: 44,
                                          decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
                                          child: Icon(Icons.storefront_outlined, size: 22, color: AppTheme.headingDark),
                                        ),
                                      ),
                                    );
                                  }
                                  return Container(
                                    width: 44, height: 44,
                                    decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
                                    child: Icon(Icons.storefront_outlined, size: 22, color: AppTheme.headingDark),
                                  );
                                }),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Business name
                                      Text(
                                        biz['business_name'] ?? 'Unknown',
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppTheme.headingDark),
                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 3),
                                      // City, State
                                      if (city.isNotEmpty || state.isNotEmpty)
                                        Row(
                                          children: [
                                            Icon(Icons.location_on_outlined, size: 12, color: AppTheme.bodyGrey),
                                            const SizedBox(width: 3),
                                            Expanded(
                                              child: Text(
                                                [city, state].where((s) => s.isNotEmpty).join(', '),
                                                style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      const SizedBox(height: 3),
                                      // Days registered + status chip
                                      Row(
                                        children: [
                                          Icon(Icons.schedule_outlined, size: 12, color: AppTheme.bodyGrey),
                                          const SizedBox(width: 3),
                                          Text(
                                            '$days day${days == 1 ? '' : 's'} registered',
                                            style: TextStyle(fontSize: 11, color: AppTheme.bodyGrey),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: isApproved
                                                  ? DashColors.green.withValues(alpha: 0.1)
                                                  : DashColors.orange.withValues(alpha: 0.1),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              isApproved ? 'Approved' : 'Pending',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: isApproved ? DashColors.green : DashColors.orange,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(Icons.chevron_right, size: 20, color: AppTheme.bodyGrey),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// Displays a selectable filter chip.
class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.headingDark : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppTheme.headingDark : Colors.grey.shade300),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppTheme.bodyGrey,
          ),
        ),
      ),
    );
  }
}
