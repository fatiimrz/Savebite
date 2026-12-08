import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';
import 'dashboard/dashboard_widgets.dart';

// Allows admins to compare the performance of two businesses.
class AdminBusinessComparisonPage extends StatefulWidget {
  const AdminBusinessComparisonPage({super.key});

  @override
  State<AdminBusinessComparisonPage> createState() =>
      _AdminBusinessComparisonPageState();
}

class _AdminBusinessComparisonPageState
    extends State<AdminBusinessComparisonPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _businesses = [];
  Map<String, dynamic>? _bizA;
  Map<String, dynamic>? _bizB;
  Map<String, dynamic>? _detailA;
  Map<String, dynamic>? _detailB;
  bool _loadingDetails = false;

  @override
  void initState() {
    super.initState();
    _loadBusinesses();
  }
  // Loads the available businesses for comparison.
  Future<void> _loadBusinesses() async {
    setState(() => _loading = true);
    try {
      _businesses = await AdminService.getAllBusinesses();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
    if (mounted) setState(() => _loading = false);
  }

  // Loads performance details for both selected businesses.
  Future<void> _loadDetails() async {
    if (_bizA == null || _bizB == null) return;
    setState(() => _loadingDetails = true);
    try {
      final results = await Future.wait([
        AdminService.getBusinessDetail(_bizA!['business_id'].toString()),
        AdminService.getBusinessDetail(_bizB!['business_id'].toString()),
      ]);
      _detailA = results[0];
      _detailB = results[1];
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
    if (mounted) setState(() => _loadingDetails = false);
  }

  // Opens a business selector and updates the selected comparison slot.
  void _pickBusiness(String slot) async {
    final String? excludeId;
    if (slot == 'A') {
      excludeId = _bizB?['business_id']?.toString();
    } else {
      excludeId = _bizA?['business_id']?.toString();
    }

    final available = _businesses
        .where((b) => b['business_id']?.toString() != excludeId)
        .toList();

    final searchCtrl = TextEditingController();
    Map<String, dynamic>? selected;

    selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final query = searchCtrl.text.toLowerCase();
            final filtered = query.isEmpty
                ? available
                : available.where((b) {
                    final name = (b['business_name'] ?? '').toString().toLowerCase();
                    final loc = (b['location'] ?? '').toString().toLowerCase();
                    return name.contains(query) || loc.contains(query);
                  }).toList();

            return DraggableScrollableSheet(
              initialChildSize: 0.65,
              maxChildSize: 0.9,
              minChildSize: 0.4,
              expand: false,
              builder: (ctx, scrollCtrl) {
                return Column(
                  children: [
                    const SizedBox(height: 12),
                    Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Select Business $slot',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                          const SizedBox(height: 10),
                          TextField(
                            controller: searchCtrl,
                            onChanged: (_) => setSheetState(() {}),
                            decoration: InputDecoration(
                              hintText: 'Search businesses...',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              filled: true, fillColor: Colors.grey.shade50,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: scrollCtrl,
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final biz = filtered[i];
                          final location = biz['location']?.toString() ?? '';
                          return ListTile(
                            leading: Builder(builder: (_) {
                              final imgUrl = (biz['profile_image_url'] ?? '').toString();
                              if (imgUrl.isNotEmpty) {
                                return ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(imgUrl, width: 40, height: 40, fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 40, height: 40,
                                      decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.25), borderRadius: BorderRadius.circular(10)),
                                      child: const Icon(Icons.storefront_outlined, size: 20, color: AppTheme.headingDark),
                                    ),
                                  ),
                                );
                              }
                              return Container(
                                width: 40, height: 40,
                                decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.25), borderRadius: BorderRadius.circular(10)),
                                child: const Icon(Icons.storefront_outlined, size: 20, color: AppTheme.headingDark),
                              );
                            }),
                            title: Text(biz['business_name'] ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                            subtitle: location.isNotEmpty ? Text(location, style: const TextStyle(fontSize: 12, color: AppTheme.bodyGrey)) : null,
                            trailing: biz['is_approved'] == true
                                ? const Icon(Icons.verified, size: 16, color: DashColors.green)
                                : const Icon(Icons.hourglass_empty, size: 16, color: DashColors.orange),
                            onTap: () => Navigator.pop(ctx, biz),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );

    if (selected == null) return;

    setState(() {
      if (slot == 'A') {
        _bizA = selected;
        _detailA = null;
      } else {
        _bizB = selected;
        _detailB = null;
      }
    });

    if (_bizA != null && _bizB != null) {
      await _loadDetails();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Compare Businesses',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Business selection cards.
                Row(
                  children: [
                    Expanded(child: _selectorCard('A', _bizA)),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('VS', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.headingDark)),
                    ),
                    Expanded(child: _selectorCard('B', _bizB)),
                  ],
                ),
                const SizedBox(height: 16),
                if (_loadingDetails) const Center(child: CircularProgressIndicator()),
                if (_detailA != null && _detailB != null) ...[
                  _buildComparisonSection(),
                ] else if (_bizA == null || _bizB == null) ...[
                  const SizedBox(height: 40),
                  const Center(child: DashEmpty(text: 'Pick two businesses to compare')),
                ],
              ],
            ),
    );
  }
  // Builds a selectable card for one of the two businesses.
  Widget _selectorCard(String slot, Map<String, dynamic>? biz) {
    return GestureDetector(
      onTap: () => _pickBusiness(slot),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: biz != null
                ? dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.4)
                : Colors.grey.shade300,
          ),
        ),
        child: biz == null
            ? Column(
                children: [
                  Icon(Icons.add_circle_outline, size: 32, color: AppTheme.bodyGrey),
                  const SizedBox(height: 6),
                  Text('Select $slot', style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey)),
                ],
              )
            : Column(
                children: [
                  Builder(builder: (_) {
                    final imgUrl = (biz['profile_image_url'] ?? '').toString();
                    if (imgUrl.isNotEmpty) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(imgUrl, width: 40, height: 40, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 40, height: 40,
                            decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.25), borderRadius: BorderRadius.circular(10)),
                            child: const Icon(Icons.storefront_outlined, size: 20, color: AppTheme.headingDark),
                          ),
                        ),
                      );
                    }
                    return Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: dashBusinessColor(biz['business_id']?.toString() ?? '').withValues(alpha: 0.25), borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.storefront_outlined, size: 20, color: AppTheme.headingDark),
                    );
                  }),
                  const SizedBox(height: 6),
                  Text(
                    biz['business_name'] ?? 'Unknown',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.headingDark),
                    textAlign: TextAlign.center,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text('Tap to change', style: TextStyle(fontSize: 10, color: AppTheme.bodyGrey)),
                ],
              ),
      ),
    );
  }

  // Displays a side-by-side comparison of the selected businesses.
  Widget _buildComparisonSection() {
    final a = _detailA!;
    final b = _detailB!;
    final nameA = _bizA?['business_name'] ?? 'A';
    final nameB = _bizB?['business_name'] ?? 'B';

    final metrics = <_CompareMetric>[
      _CompareMetric('Total Orders', a['total_orders'] ?? 0, b['total_orders'] ?? 0, higher: true),
      _CompareMetric('Completed Orders', a['completed_orders'] ?? 0, b['completed_orders'] ?? 0, higher: true),
      _CompareMetric('Revenue', (a['total_revenue'] ?? 0).toDouble(), (b['total_revenue'] ?? 0).toDouble(), higher: true, money: true),
      _CompareMetric('Items Sold', a['total_items_sold'] ?? 0, b['total_items_sold'] ?? 0, higher: true),
      _CompareMetric('Active Listings', a['active_listings'] ?? 0, b['active_listings'] ?? 0, higher: true),
      _CompareMetric('Completion Rate', (a['completion_rate'] ?? 0).toDouble(), (b['completion_rate'] ?? 0).toDouble(), higher: true, percent: true),
    ];

    return Column(
      children: [
        // Displays the names of both businesses and the metric column.
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
          decoration: BoxDecoration(
            color: AppTheme.headingDark,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
          ),
          child: Row(
            children: [
              Expanded(child: Text(nameA, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13), textAlign: TextAlign.center)),
              const SizedBox(width: 10),
              const Text('Metric', style: TextStyle(color: Colors.white70, fontSize: 11)),
              const SizedBox(width: 10),
              Expanded(child: Text(nameB, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13), textAlign: TextAlign.center)),
            ],
          ),
        ),
        // Displays each business performance metric.
        for (int i = 0; i < metrics.length; i++)
          _metricRow(metrics[i], i.isEven),
        const SizedBox(height: 4),
      ],
    );
  }
  // Displays one comparison metric and highlights the better result.
  Widget _metricRow(_CompareMetric m, bool even) {
    final aVal = m.money ? dashMoney(m.valA.toDouble()) : m.percent ? '${m.valA.toStringAsFixed(1)}%' : '${m.valA}';
    final bVal = m.money ? dashMoney(m.valB.toDouble()) : m.percent ? '${m.valB.toStringAsFixed(1)}%' : '${m.valB}';

    final aWins = m.higher
        ? m.valA.toDouble() > m.valB.toDouble()
        : m.valA.toDouble() < m.valB.toDouble();
    final bWins = m.higher
        ? m.valB.toDouble() > m.valA.toDouble()
        : m.valB.toDouble() < m.valA.toDouble();
    final tie = m.valA.toDouble() == m.valB.toDouble();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      color: even ? Colors.white : Colors.grey.shade50,
      child: Row(
        children: [
          Expanded(
            child: Text(
              aVal,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: aWins ? DashColors.green : tie ? AppTheme.headingDark : DashColors.red,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 100,
            child: Text(m.label, style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey), textAlign: TextAlign.center),
          ),
          Expanded(
            child: Text(
              bVal,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: bWins ? DashColors.green : tie ? AppTheme.headingDark : DashColors.red,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompareMetric {
  final String label;
  final num valA;
  final num valB;
  final bool higher;
  final bool money;
  final bool percent;

  _CompareMetric(this.label, this.valA, this.valB, {this.higher = true, this.money = false, this.percent = false});
}
