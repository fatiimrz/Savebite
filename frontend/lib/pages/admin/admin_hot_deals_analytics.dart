
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:frontend/services/hot_deal_settings_service.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';

// Written by Vincent Nguyen 

// Displays analytics showing how businesses use Hot Deals.
class AdminHotDealsAnalytics extends StatefulWidget {
  const AdminHotDealsAnalytics({super.key});

  @override
  State<AdminHotDealsAnalytics> createState() => _AdminHotDealsAnalytics();
}

// Written by Vincent Nguyen 

// Stores Hot Deal usage statistics for an individual business.
class _BusinessAnalytics {
  final String name;
  final int usedThisWeek;
  final int usedAllTime;
  final int providedTime;

  _BusinessAnalytics(
    this.name,
    this.usedThisWeek,
    this.usedAllTime,
    this.providedTime,
  );
}

class _AdminHotDealsAnalytics extends State<AdminHotDealsAnalytics> {
  bool _loading = true;
  String? _error;
  List<_BusinessAnalytics> _usedThisWeek = [];
  List<_BusinessAnalytics> _notUsedThisWeek = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Returns the Monday date for the week containing the given date.
  DateTime _weekStart(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return DateTime(day.year, day.month, day.day - (day.weekday - 1));
  }

  // Gets the weekly Hot Deal limit from saved settings, defaulting to 10.
  int _allowedForWeek(
    DateTime week,
    List<Map<String, dynamic>> settings,
  ) {
    int allowed = 10;
    for (final row in settings) {
      final start = DateTime.tryParse(row['week_start'].toString());
      if (start == null) {
        continue;
      }
      if (!start.isAfter(week)) {
        allowed = (row['max_per_week'] as num).toInt();
      }
    }
    return allowed;
  }

  // Calculates the total Hot Deals a business could have used since joining.
  int _providedSince(
    DateTime joined,
    List<Map<String, dynamic>> settings,
  ) {
    final thisWeek = _weekStart(DateTime.now());
    DateTime week = _weekStart(joined);
    int total = 0;
    while (!week.isAfter(thisWeek)) {
      total = total + _allowedForWeek(week, settings);
      week = DateTime(week.year, week.month, week.day + 7);
    }
    return total;
  }

  // Loads business, listing, and Hot Deal settings data for the analytics.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await HotDealSettings.load();
      final businesses = await AdminService.getAllBusinesses();
      final listings = await AdminService.getAllListings();
      final settingsRows = await Supabase.instance.client
          .from('hot_deal_settings')
          .select('week_start, max_per_week')
          .order('week_start', ascending: true);
      final settings = List<Map<String, dynamic>>.from(settingsRows);

      final thisWeek = _weekStart(DateTime.now());

      final Map<String, int> weekCount = {};
      final Map<String, int> allTimeCount = {};
      for (final listing in listings) {
        final startedRaw = listing['hot_deal_started_at'];
        if (startedRaw == null) {
          continue;
        }
        final started = DateTime.tryParse(startedRaw.toString());
        if (started == null) {
          continue;
        }

        final businessId = listing['business_id']?.toString() ?? '';
        allTimeCount[businessId] = (allTimeCount[businessId] ?? 0) + 1;

        if (!started.toLocal().isBefore(thisWeek)) {
          weekCount[businessId] = (weekCount[businessId] ?? 0) + 1;
        }
      }

      final List<_BusinessAnalytics> used = [];
      final List<_BusinessAnalytics> notUsed = [];

      for (final business in businesses) {
        final id = business['business_id']?.toString() ?? '';

        String name = (business['business_name'] ?? '').toString();
        if (name.isEmpty) {
          name = 'Unnamed business';
        }

        DateTime joined = DateTime.now();
        final created = DateTime.tryParse(
          (business['created_at'] ?? '').toString(),
        );
        if (created != null) {
          joined = created.toLocal();
        }

        final analytics = _BusinessAnalytics(
          name,
          weekCount[id] ?? 0,
          allTimeCount[id] ?? 0,
          _providedSince(joined, settings),
        );

        if (analytics.usedThisWeek > 0) {
          used.add(analytics);
        } else {
          notUsed.add(analytics);
        }
      }

      used.sort((a, b) => b.usedThisWeek.compareTo(a.usedThisWeek));
      notUsed.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      if (!mounted) {
        return;
      }
      setState(() {
        _usedThisWeek = used;
        _notUsedThisWeek = notUsed;
        _loading = false;
      });
    } catch (error) {
      print('error $error');
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Could not load Hot Deal analytics.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;

    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: AppTheme.bodyGrey)),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      );
    } else {
      final total = _usedThisWeek.length + _notUsedThisWeek.length;
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            _summary(total),
            const SizedBox(height: 20),
            _sectionTitle('Used Hot Deals this week', _usedThisWeek.length),
            const SizedBox(height: 8),
            ..._buildRows(
              _usedThisWeek,
              'No business has used a Hot Deal this week yet.',
            ),
            const SizedBox(height: 20),
            _sectionTitle(
              'Did not use Hot Deals this week',
              _notUsedThisWeek.length,
            ),
            const SizedBox(height: 8),
            ..._buildRows(
              _notUsedThisWeek,
              'Every business used a Hot Deal this week.',
            ),
            const SizedBox(height: 12),
            const Text(
              'All time = Hot Deals used / Hot Deals provided every week since the business signed up.',
              style: TextStyle(fontSize: 11, color: AppTheme.bodyGrey),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Hot Deal Analytics'),
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: body,
    );
  }

  // Displays a summary of businesses that used Hot Deals this week.
  Widget _summary(int total) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.deepOrange.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.local_fire_department,
            color: Colors.deepOrange,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_usedThisWeek.length} of $total businesses',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.headingDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'used Hot Deals this week. Each business can use ${HotDealSettings.maxPerWeek} this week.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.bodyGrey,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Builds a section heading with its business count.
  Widget _sectionTitle(String title, int count) {
    return Text(
      '$title ($count)',
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppTheme.headingDark,
      ),
    );
  }

  // Builds the business analytics rows or an empty-state message.
  List<Widget> _buildRows(List<_BusinessAnalytics> list, String emptyText) {
    if (list.isEmpty) {
      return [
        Text(
          emptyText,
          style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey),
        ),
      ];
    }

    final List<Widget> rows = [];
    for (final analytics in list) {
      rows.add(_analyticsCard(analytics));
    }
    return rows;
  }

  // Displays an individual business's Hot Deal usage statistics.
  Widget _analyticsCard(_BusinessAnalytics analytics) {
    String allTimePercent = '0%';
    if (analytics.providedTime > 0) {
      final percent = analytics.usedAllTime / analytics.providedTime * 100;
      allTimePercent = '${percent.toStringAsFixed(0)}%';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.fieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            analytics.name,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.headingDark,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _stat(
                  'This week',
                  '${analytics.usedThisWeek} / ${HotDealSettings.maxPerWeek}',
                ),
              ),
              Expanded(
                child: _stat(
                  'All time',
                  '${analytics.usedAllTime} / ${analytics.providedTime} ($allTimePercent)',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Displays a statistic label and its value.
  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.deepOrange,
          ),
        ),
      ],
    );
  }
}
