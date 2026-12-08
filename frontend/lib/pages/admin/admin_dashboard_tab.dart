// Written by Nahyun

import 'package:flutter/material.dart';

import '../../services/admin_analytics_service.dart';
import '../../theme/app_theme.dart';

import 'dashboard/dashboard_business.dart';
import 'dashboard/dashboard_customer.dart';
import 'dashboard/dashboard_overview.dart';
import 'dashboard/dashboard_widgets.dart';
import 'admin_business_detail_page.dart';
import 'admin_business_comparison_page.dart';

// Displays the admin dashboard with overview, business, and customer analytics.
class AdminDashboardTab extends StatefulWidget {
  const AdminDashboardTab({super.key});

  @override
  State<AdminDashboardTab> createState() => _AdminDashboardTabState();
}

class _AdminDashboardTabState extends State<AdminDashboardTab> {
  AdminAnalyticsData? _data;
  DashboardPeriod? _period;
  DashboardPeriod? _previousPeriod;

  List<DashboardPoint> _points = [];
  List<DashboardPoint> _previousPoints = [];

  bool _loading = true;
  String? _error;

  String _range = 'month';
  String _interval = 'day';
  int _tab = 0;

  late DateTime _from;
  late DateTime _through;
  late DateTime _previousFrom;
  late DateTime _previousThrough;

  @override
  void initState() {
    super.initState();

    final now = DateTime.now();
    _from = DateTime(now.year, now.month);
    _through = DateTime(now.year, now.month, now.day);
    
    _load();
  }

  // Loads dashboard analytics and updates the displayed data.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await AdminAnalyticsService.load();

      if (!mounted) {
        return;
      }

      setState(() {
        _data = data;
        _calculate();
        _loading = false;
      });
    } catch (error) {
      debugPrint('Dashboard error: $error');

      if (!mounted) {
        return;
      }

      setState(() {
        _loading = false;
        _error = 'Could not load dashboard.';
      });
    }
  }

  // Calculates the selected and previous reporting periods and chart data.
  void _calculate() {
    final data = _data;

    if (data == null) {
      return;
    }

    final start = DateTime.utc(_from.year, _from.month, _from.day);
    final end = DateTime.utc(
      _through.year,
      _through.month,
      _through.day,
    );

    final days = end.difference(start).inDays + 1;

    _previousFrom = DateTime(
      _from.year,
      _from.month,
      _from.day - days,
    );

    _previousThrough = DateTime(
      _from.year,
      _from.month,
      _from.day - 1,
    );

    if (days <= 31) {
      _interval = 'day';
    } else if (days <= 120) {
      _interval = 'week';
    } else {
      _interval = 'month';
    }

    _period = data.calculate(_from, _through);
    _previousPeriod = data.calculate(
      _previousFrom,
      _previousThrough,
    );

    _points = data.buildPoints(_from, _through, _interval);

    // Monthly charts compare summary cards instead of different month lengths.
    _previousPoints = _interval == 'month'
        ? []
        : data.buildPoints(
            _previousFrom,
            _previousThrough,
            _interval,
          );

  }

  // Opens detailed records for the selected dashboard metric.
  void _openDetail(String metric) {
    final data = _data;

    if (data == null) {
      return;
    }

    try {
      final detail = data.getDetail(metric, _from, _through);
      showDashDetail(context, detail, _dateRange);
    } catch (error) {
      debugPrint('Dashboard detail error: $error');

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open these details.'),
        ),
      );
    }
  }

  // Returns the selected date range as formatted text.
  String get _dateRange {
    if (_from.year != _through.year) {
      return '${dashDate(_from)}, ${_from.year} – '
          '${dashDate(_through)}, ${_through.year}';
    }

    return '${dashDate(_from)} – ${dashDate(_through)}, '
        '${_through.year}';
  }

  // Updates the dashboard date range and recalculates its data.
  Future<void> _changeRange(String value) async {
    if (value == 'custom') {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final dates = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: today,
        initialDateRange: DateTimeRange(
          start: _from,
          end: _through,
        ),
        helpText: 'Dashboard dates',
        saveText: 'Apply',
      );

      if (!mounted || dates == null) {
        return;
      }

      setState(() {
        _range = 'custom';
        _from = dates.start;
        _through = dates.end;
        _calculate();
      });

      return;
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    setState(() {
      _range = value;
      _through = today;

      if (value == 'today') {
        _from = today;
      } else if (value == 'week') {
        _from = DateTime(
          today.year,
          today.month,
          today.day - today.weekday + 1,
        );
      } else if (value == 'year') {
        _from = DateTime(today.year);
      } else {
        _from = DateTime(today.year, today.month);
      }

      _calculate();
    });
  }

  // Displays information about dashboard calculations and date comparisons.
  void _showInfo() {
    final group = _interval == 'day'
        ? 'daily'
        : _interval == 'week'
            ? '7-day'
            : 'monthly';

    showDashInfo(
      context,
      'About these numbers',
      'Tap a number card to see its records and calculation.\n\n'
      'Order results use creation dates and current status. '
      'Actual pickup dates are not recorded yet. '
      'Registration charts use signup dates.\n\n'
      'Dates use this device’s local time. '
      'Charts use $group groups labelled by start date.\n\n'
      'Previous period: ${dashDate(_previousFrom)}, '
      '${_previousFrom.year} – '
      '${dashDate(_previousThrough)}, ${_previousThrough.year}. '
      'The comparison uses the same number of calendar days. '
      'Today is not adjusted for elapsed hours.\n\n'
      'Monthly charts compare summary cards only. '
      'Business detail pages will be connected separately.',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null || _period == null || _previousPeriod == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: AppTheme.bodyGrey,
              size: 36,
            ),
            const SizedBox(height: 10),
            Text(
              _error ?? 'Data unavailable',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppTheme.bodyGrey,
                  ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _load,
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(),
                _dateControls(),
                const SizedBox(height: 12),
                _tabs(),
                const SizedBox(height: 14),
                if (_tab == 0)
                  DashboardOverview(
                    key: const ValueKey('overview'),
                    period: _period!,
                    previousPeriod: _previousPeriod!,
                    points: _points,
                    previousPoints: _previousPoints,
                    onDetail: _openDetail,
                    onViewBusinesses: () {
                      setState(() => _tab = 1);
                    },
                  ),
                if (_tab == 1)
                  DashboardBusiness(
                    key: const ValueKey('business'),
                    period: _period!,
                    onDetail: _openDetail,
                    onViewBusiness: (id) {
                      final biz = _period!.businesses.where((b) => b.id == id).firstOrNull;
                      if (biz != null) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AdminBusinessDetailPage(
                              businessId: biz.id,
                              businessName: biz.name,
                            ),
                          ),
                        );
                      }
                    },
                  ),
                if (_tab == 2)
                  DashboardCustomer(
                    key: const ValueKey('customer'),
                    period: _period!,
                    points: _points,
                    onDetail: _openDetail,
                    onSettingsSaved: _load,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Navigates to the selected admin page.
  void _pushPage(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  // Builds the dashboard's quick action buttons.
  Widget _quickActions() {
    final actions = <_QA>[
      _QA('Compare', Icons.compare_arrows, DashColors.blue, () => _pushPage(const AdminBusinessComparisonPage())),
    ];

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: actions.map((a) => _quickActionChip(a)).toList(),
    );
  }

  // Builds an individual quick action button.
  Widget _quickActionChip(_QA a) {
    return InkWell(
      onTap: a.onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: a.color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: a.color.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(a.icon, size: 16, color: a.color),
            const SizedBox(width: 6),
            Text(a.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: a.color)),
          ],
        ),
      ),
    );
  }

  // Builds the dashboard title and action buttons.
  Widget _header() {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Dashboard',
            // title font comes from app_theme.
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.headingDark,
                ),
          ),
        ),
        IconButton(
          tooltip: 'About dashboard data',
          onPressed: _showInfo,
          icon: const Icon(
            Icons.info_outline,
            size: 20,
            color: AppTheme.bodyGrey,
          ),
        ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: _load,
          icon: const Icon(
            Icons.refresh,
            color: DashColors.green,
          ),
        ),
      ],
    );
  }

  // Builds the date range selector and date display.
  Widget _dateControls() {
    return Wrap(
      spacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<String>(
          value: _range,
          underline: const SizedBox(),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.headingDark,
              ),
          items: const [
            DropdownMenuItem(value: 'today', child: Text('Today')),
            DropdownMenuItem(value: 'week', child: Text('This week')),
            DropdownMenuItem(value: 'month', child: Text('This month')),
            DropdownMenuItem(value: 'year', child: Text('This year')),
            DropdownMenuItem(value: 'custom', child: Text('Custom')),
          ],
          onChanged: (value) {
            if (value != null) {
              _changeRange(value);
            }
          },
        ),
        Text(
          _dateRange,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: AppTheme.bodyGrey,
              ),
        ),
        IconButton(
          tooltip: 'Choose dates',
          visualDensity: VisualDensity.compact,
          onPressed: () => _changeRange('custom'),
          icon: const Icon(
            Icons.calendar_month_outlined,
            size: 18,
            color: AppTheme.bodyGrey,
          ),
        ),
      ],
    );
  }

  // Builds the dashboard navigation tabs.
  Widget _tabs() {
    const labels = ['Overview', 'Business', 'Customer'];

    return Row(
      children: [
        for (int i = 0; i < labels.length; i++)
          Expanded(
            child: InkWell(
              onTap: () {
                setState(() => _tab = i);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: _tab == i
                          ? DashColors.green
                          : AppTheme.fieldBorder,
                      width: _tab == i ? 2.5 : 1,
                    ),
                  ),
                ),
                child: Center(
                  child: Text(
                    labels[i],
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontSize: 12,
                          fontWeight: _tab == i
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _tab == i
                              ? DashColors.green
                              : AppTheme.bodyGrey,
                        ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// Stores the information and callback for a dashboard quick action.
class _QA {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _QA(this.label, this.icon, this.color, this.onTap);
}
