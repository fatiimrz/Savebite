// Written by Nahyun
import 'package:flutter/material.dart';

import '../../../services/admin_analytics_service.dart';
import '../../../services/admin_service.dart';
import '../../../theme/app_theme.dart';
import 'dashboard_widgets.dart';

// Displays the main admin dashboard statistics, trends, and business comparison.
class DashboardOverview extends StatefulWidget {
  final DashboardPeriod period;
  final DashboardPeriod previousPeriod;
  final List<DashboardPoint> points;
  final List<DashboardPoint> previousPoints;
  final VoidCallback onViewBusinesses;
  final ValueChanged<String> onDetail;

  const DashboardOverview({
    super.key,
    required this.period,
    required this.previousPeriod,
    required this.points,
    required this.previousPoints,
    required this.onViewBusinesses,
    required this.onDetail,
  });

  @override
  State<DashboardOverview> createState() => _DashboardOverviewState();
}

class _DashboardOverviewState extends State<DashboardOverview> {
  String _metric = 'revenue';

  // Calculates the percentage change compared with the previous period.
  String _change(num current, num previous) {
    if (previous == 0) {
      return current == 0 ? 'No change' : 'No previous activity';
    }

    final change = (current - previous) / previous * 100;
    return '${change >= 0 ? '+' : ''}'
        '${change.toStringAsFixed(1)}% vs previous';
  }

  // Returns the value for the currently selected chart metric.
  double _value(DashboardPoint point) {
    if (_metric == 'items') {
      return point.itemsPickedUp.toDouble();
    }
    if (_metric == 'orders') {
      return point.completedOrders.toDouble();
    }
    return point.revenue;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.period;
    final old = widget.previousPeriod;

    final values = <double>[];
    final previous = <double>[];
    final labels = <String>[];
    final customers = <int>[];
    final businesses = <int>[];

    // Prepare chart values and registration counts for each interval.
    for (final point in widget.points) {
      labels.add(dashDate(point.date));
      values.add(_value(point));
      customers.add(point.newCustomers);
      businesses.add(point.newBusinesses);
    }

    if (widget.previousPoints.length == widget.points.length) {
      for (final point in widget.previousPoints) {
        previous.add(_value(point));
      }
    }

    return Column(
      children: [
        DashGrid(
          children: [
            DashStat(
              label: 'Completed sales',
              value: dashMoney(p.revenue),
              color: DashColors.green,
              icon: Icons.payments_outlined,
              detail: _change(p.revenue, old.revenue),
              onTap: () => widget.onDetail('revenue'),
            ),
            DashStat(
              label: 'Items picked up',
              value: '${p.itemsPickedUp}',
              color: DashColors.orange,
              icon: Icons.shopping_bag_outlined,
              detail: _change(p.itemsPickedUp, old.itemsPickedUp),
              onTap: () => widget.onDetail('items'),
            ),
            DashStat(
              label: 'Completed orders',
              value: '${p.completedOrders}',
              color: DashColors.blue,
              icon: Icons.qr_code_2,
              detail: _change(p.completedOrders, old.completedOrders),
              onTap: () => widget.onDetail('orders'),
            ),
            DashStat(
              label: 'Customers served',
              value: '${p.servedCustomers}',
              color: DashColors.purple,
              icon: Icons.people_outline,
              detail: _change(p.servedCustomers, old.servedCustomers),
              onTap: () => widget.onDetail('served'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DashCard(
          title: 'Sales trend',
          info:
              'Completed orders only. Sales are item value, not '
              'platform fees. Dates use order creation dates. '
              'Tap the chart to select an interval. '
              'The details button shows the full selected period.',
          action: DropdownButton<String>(
            value: _metric,
            underline: const SizedBox(),
            isDense: true,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.headingDark,
            ),
            items: const [
              DropdownMenuItem(value: 'revenue', child: Text('Sales \$')),
              DropdownMenuItem(value: 'items', child: Text('Items')),
              DropdownMenuItem(value: 'orders', child: Text('Orders')),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() => _metric = value);
              }
            },
          ),
          child: Column(
            children: [
              if (p.completedOrders == 0 && old.completedOrders == 0)
                const DashEmpty()
              else
                DashLineChart(
                  values: values,
                  labels: labels,
                  previous: previous,
                  money: _metric == 'revenue',
                  color: _metric == 'items'
                      ? DashColors.orange
                      : _metric == 'orders'
                          ? DashColors.blue
                          : DashColors.green,
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => widget.onDetail(_metric),
                  child: const Text(
                    'Period details →',
                    style: TextStyle(
                      fontSize: 11,
                      color: DashColors.green,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const SizedBox(height: 12),
        const _EmbeddedComparison(),
        const SizedBox(height: 12),
        DashCard(
          title: 'New registrations',
          info:
              'New registrations per interval. Customer and business '
              'charts have separate scales.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => widget.onDetail('newCustomers'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      const Expanded(
                        child: DashLegend(
                          label: 'New customers',
                          color: DashColors.blue,
                        ),
                      ),
                      Text(
                        '${p.newCustomers}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: DashColors.blue,
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        size: 17,
                        color: DashColors.blue,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              DashColumnChart(
                values: customers,
                labels: labels,
                color: DashColors.blue,
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(
                    child: DashLegend(
                      label: 'New businesses',
                      color: DashColors.purple,
                    ),
                  ),
                  Text(
                    '${p.newBusinesses}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: DashColors.purple,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DashColumnChart(
                values: businesses,
                labels: labels,
                color: DashColors.purple,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// Allows admins to select and compare the performance of two businesses.
class _EmbeddedComparison extends StatefulWidget {
  const _EmbeddedComparison();

  @override
  State<_EmbeddedComparison> createState() => _EmbeddedComparisonState();
}

class _EmbeddedComparisonState extends State<_EmbeddedComparison> {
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

  // Loads the businesses available for comparison.
  Future<void> _loadBusinesses() async {
    setState(() => _loading = true);

    try {
      _businesses = await AdminService.getAllBusinesses();
    } catch (_) {}

    if (mounted) {
      setState(() => _loading = false);
    }
  }

  // Loads detailed statistics for both selected businesses.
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
    } catch (_) {}

    if (mounted) {
      setState(() => _loadingDetails = false);
    }
  }

  // Opens the business picker for the selected comparison slot.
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

    final selected = await showModalBottomSheet<Map<String, dynamic>>(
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
                    final name =
                        (b['business_name'] ?? '').toString().toLowerCase();
                    final loc =
                        (b['location'] ?? '').toString().toLowerCase();

                    return name.contains(query) || loc.contains(query);
                  }).toList();

            return DraggableScrollableSheet(
              initialChildSize: 0.55,
              maxChildSize: 0.85,
              minChildSize: 0.35,
              expand: false,
              builder: (ctx, scrollCtrl) {
                return Column(
                  children: [
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Select Business $slot',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.headingDark,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: searchCtrl,
                            onChanged: (_) => setSheetState(() {}),
                            decoration: InputDecoration(
                              hintText: 'Search businesses...',
                              prefixIcon: const Icon(Icons.search, size: 20),
                              filled: true,
                              fillColor: Colors.grey.shade50,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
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

                          return ListTile(
                            leading: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: dashBusinessColor(
                                  biz['business_id']?.toString() ?? '',
                                ).withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.storefront_outlined,
                                size: 20,
                                color: AppTheme.headingDark,
                              ),
                            ),
                            title: Text(
                              biz['business_name'] ?? 'Unknown',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              biz['location']?.toString() ?? '',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.bodyGrey,
                              ),
                            ),
                            trailing: biz['is_approved'] == true
                                ? const Icon(
                                    Icons.verified,
                                    size: 16,
                                    color: DashColors.green,
                                  )
                                : const Icon(
                                    Icons.hourglass_empty,
                                    size: 16,
                                    color: DashColors.orange,
                                  ),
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
    if (_loading) {
      return DashCard(
        title: 'Compare businesses',
        info: 'Select two businesses to compare their performance side by side.',
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }

    return DashCard(
      title: 'Compare businesses',
      info: 'Select two businesses to compare their performance side by side.',
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _selectorChip('A', _bizA)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'VS',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.headingDark,
                  ),
                ),
              ),
              Expanded(child: _selectorChip('B', _bizB)),
            ],
          ),
          if (_loadingDetails) ...[
            const SizedBox(height: 16),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_detailA != null && _detailB != null) ...[
            const SizedBox(height: 14),
            _comparisonTable(),
          ],
          if (_bizA == null || _bizB == null) ...[
            const SizedBox(height: 20),
            const DashEmpty(text: 'Pick two businesses to compare'),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  // Builds a selectable business chip for comparison.
  Widget _selectorChip(String slot, Map<String, dynamic>? biz) {
    return GestureDetector(
      onTap: () => _pickBusiness(slot),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: biz != null ? Colors.white : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: biz != null
                ? dashBusinessColor(
                    biz['business_id']?.toString() ?? '',
                  ).withValues(alpha: 0.4)
                : Colors.grey.shade300,
          ),
        ),
        child: biz == null
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_circle_outline,
                    size: 20,
                    color: AppTheme.bodyGrey,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Select $slot',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.bodyGrey,
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: dashBusinessColor(
                        biz['business_id']?.toString() ?? '',
                      ).withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.storefront_outlined,
                      size: 16,
                      color: AppTheme.headingDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      biz['business_name'] ?? 'Unknown',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.headingDark,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // Displays the selected businesses' statistics side by side.
  Widget _comparisonTable() {
    final a = _detailA!;
    final b = _detailB!;
    final nameA = _bizA?['business_name'] ?? 'A';
    final nameB = _bizB?['business_name'] ?? 'B';

    final metrics = [
      _CMetric('Total Orders', a['total_orders'] ?? 0, b['total_orders'] ?? 0),
      _CMetric('Completed', a['completed_orders'] ?? 0, b['completed_orders'] ?? 0),
      _CMetric(
        'Revenue',
        (a['total_revenue'] ?? 0).toDouble(),
        (b['total_revenue'] ?? 0).toDouble(),
        money: true,
      ),
      _CMetric('Items Sold', a['total_items_sold'] ?? 0, b['total_items_sold'] ?? 0),
      _CMetric('Active Listings', a['active_listings'] ?? 0, b['active_listings'] ?? 0),
      _CMetric(
        'Completion %',
        (a['completion_rate'] ?? 0).toDouble(),
        (b['completion_rate'] ?? 0).toDouble(),
        pct: true,
      ),
    ];

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: const BoxDecoration(
            color: AppTheme.headingDark,
            borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  nameA,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Metric',
                style: TextStyle(color: Colors.white70, fontSize: 10),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  nameB,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        for (int i = 0; i < metrics.length; i++)
          _metricRow(metrics[i], i.isEven),
      ],
    );
  }

  // Builds one row showing a comparison metric and its values.
  Widget _metricRow(_CMetric m, bool even) {
    final aStr = m.money
        ? dashMoney(m.a.toDouble())
        : m.pct
            ? '${m.a.toStringAsFixed(1)}%'
            : '${m.a}';

    final bStr = m.money
        ? dashMoney(m.b.toDouble())
        : m.pct
            ? '${m.b.toStringAsFixed(1)}%'
            : '${m.b}';

    final aWins = m.a.toDouble() > m.b.toDouble();
    final bWins = m.b.toDouble() > m.a.toDouble();
    final tie = m.a.toDouble() == m.b.toDouble();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      color: even ? Colors.white : Colors.grey.shade50,
      child: Row(
        children: [
          Expanded(
            child: Text(
              aStr,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: aWins
                    ? DashColors.green
                    : tie
                        ? AppTheme.headingDark
                        : DashColors.red,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              m.label,
              style: const TextStyle(
                fontSize: 10,
                color: AppTheme.bodyGrey,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            child: Text(
              bStr,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: bWins
                    ? DashColors.green
                    : tie
                        ? AppTheme.headingDark
                        : DashColors.red,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

// Holds the values and display settings for one comparison metric.
class _CMetric {
  final String label;
  final num a, b;
  final bool money, pct;

  _CMetric(
    this.label,
    this.a,
    this.b, {
    this.money = false,
    this.pct = false,
  });
}
