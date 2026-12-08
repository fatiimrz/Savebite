// Written by Nahyun
import 'package:flutter/material.dart';

import '../../../services/admin_analytics_service.dart';
import '../../../services/customer_tier_settings.dart';
import '../../../theme/app_theme.dart';
import 'customer_tier_settings_dialog.dart';
import 'dashboard_widgets.dart';

// Displays customer statistics, activity trends, registrations, and tiers
// on the Admin dashboard
class DashboardCustomer extends StatefulWidget {
  final DashboardPeriod period;
  final List<DashboardPoint> points;
  final ValueChanged<String> onDetail;
  // Called after a tier rule is saved so customer statistics can reload.
  final VoidCallback? onSettingsSaved;

  const DashboardCustomer({
    super.key,
    required this.period,
    required this.points,
    required this.onDetail,
    this.onSettingsSaved,
  });

  @override
  State<DashboardCustomer> createState() => _DashboardCustomerState();
}

class _DashboardCustomerState extends State<DashboardCustomer> {
  // Controls whether the activity chart displays all orders or completed pickups.
  String _activity = 'orders';

  // Builds a customer activity tile with an icon, value, and description.
  Widget _activityTile(
    String label,
    String value,
    String sub,
    IconData icon,
    Color background,
    Color accent,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(height: 6),
          SizedBox(
            height: 30,
            child: Center(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: AppTheme.headingDark,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 28,
            child: Text(
              sub,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 10,
                height: 1.2,
                color: AppTheme.bodyGrey,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.period;
    final values = <double>[];
    final registrations = <int>[];
    final labels = <String>[];


    // Prepares chart values, registration counts, and date labels.
    for (final point in widget.points) {
      labels.add(dashDate(point.date));
      registrations.add(point.newCustomers);
      values.add(
        _activity == 'orders'
            ? point.totalOrders.toDouble()
            : point.completedOrders.toDouble(),
      );
    }

    return Column(
      children: [
        DashGrid(
          children: [
            DashStat(
              label: 'New customers',
              value: '${p.newCustomers}',
              color: DashColors.blue,
              icon: Icons.person_add_alt,
              onTap: () => widget.onDetail('newCustomers'),
            ),
            DashStat(
              label: 'Customers served',
              value: '${p.servedCustomers}',
              color: DashColors.green,
              icon: Icons.shopping_bag_outlined,
              onTap: () => widget.onDetail('served'),
            ),
            DashStat(
              label: 'Returning customers',
              value: '${p.returningCustomers}',
              color: DashColors.purple,
              icon: Icons.repeat,
              onTap: () => widget.onDetail('returning'),
            ),
            // Displays the number of customers who qualify for the Frequent tier.
            DashStat(
              label: 'Frequent customers',
              value: '${p.vipCustomers}',
              color: DashColors.orange,
              icon: Icons.star_outline,
              onTap: () => widget.onDetail('vip'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DashCard(
          title: 'Customer activity',
          info:
              'Order volume for the selected period. '
              'Avg. items per customer is the items picked up divided by '
              'the customers who completed a pickup. '
              'Completed pickups counts completed orders. '
              'The trend shows all orders created, or completed pickups, '
              'per interval.',
          child: p.totalOrders == 0
              ? const DashEmpty()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Explains the average items per customer calculation.
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Avg. items per customer: how many items each customer '
                        'picked up during the selected period.',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppTheme.bodyGrey,
                        ),
                      ),
                    ),
                    // Keeps both activity tiles at the same height.
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _activityTile(
                              'Avg. items per customer',
                              p.servedCustomers == 0
                                  ? '—'
                                  : (p.itemsPickedUp / p.servedCustomers)
                                        .toStringAsFixed(1),
                              'items per customer, this period',
                              Icons.shopping_basket_outlined,
                              const Color(0xFFFFFBE3),
                              const Color(0xFF9A7400),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _activityTile(
                              'Completed pickups',
                              '${p.completedOrders}',
                              'orders picked up by customers',
                              Icons.check_circle_outline,
                              const Color(0xFFFFF0F0),
                              const Color(0xFFB8474F),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Customer activity trend',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.headingDark,
                            ),
                          ),
                        ),
                        DropdownButton<String>(
                          value: _activity,
                          underline: const SizedBox(),
                          isDense: true,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.headingDark,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'orders',
                              child: Text('All orders'),
                            ),
                            DropdownMenuItem(
                              value: 'pickups',
                              child: Text('Completed pickups'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _activity = value);
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    DashLineChart(
                      values: values,
                      labels: labels,
                      color: _activity == 'orders'
                          ? DashColors.blue
                          : DashColors.green,
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        _returningChart(),
        const SizedBox(height: 12),
        DashCard(
          title: 'New registrations · ${p.newCustomers}',
          info:
              'New customer accounts per interval. Tap a bar for '
              'its count. View customers shows the full selected period.',
          child: Column(
            children: [
              DashColumnChart(
                values: registrations,
                labels: labels,
                color: DashColors.blue,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => widget.onDetail('newCustomers'),
                  child: const Text(
                    'View customers →',
                    style: TextStyle(fontSize: 11, color: DashColors.blue),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Displays customer tier counts, percentages, and adjustable tier settings.
  Widget _returningChart() {
    final p = widget.period;

    // Total customers included in the three customer tiers.
    final tierTotal =
        p.firstTimeCustomers + p.returningCustomers + p.vipCustomers;

    // Calculates each tier's percentage of the total.
    String pct(int count) {
      return tierTotal == 0
          ? '0%'
          : '${(count / tierTotal * 100).toStringAsFixed(0)}%';
    }

    final returningMin = CustomerTierSettings.returningMin;
    final frequentMin = CustomerTierSettings.frequentMin;

    return DashCard(
      title: 'Customer tiers',
      // Opens the settings dialog for adjusting customer tier requirements.
      trailing: IconButton(
        tooltip: 'Tier settings',
        visualDensity: VisualDensity.compact,
        icon: const Icon(
          Icons.tune,
          size: 18,
          color: AppTheme.bodyGrey,
        ),
        onPressed: () async {
          final saved = await showCustomerTierSettings(context);

          if (saved) widget.onSettingsSaved?.call();
        },
      ),
      // Explains how customer tiers are determined.
      action: const Text(
        'Customer tiers are based on completed orders across SaveBite.',
        style: TextStyle(fontSize: 11, color: AppTheme.bodyGrey),
      ),
      info:
          'Customers who registered or completed an order in the selected '
          'period. Tiers count all completed orders up to the end of the '
          'period. Cancelled orders and no-shows are not counted. '
          'New = below $returningMin, Returning = $returningMin to '
          '${frequentMin - 1}, Frequent = $frequentMin or more.',
      child: tierTotal == 0
          ? const DashEmpty()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _summary(
                        '${p.firstTimeCustomers}',
                        'New · 0–${returningMin - 1}',
                        DashColors.green,
                        'firstTime',
                      ),
                    ),
                    Expanded(
                      child: _summary(
                        '${p.returningCustomers}',
                        'Returning · $returningMin–${frequentMin - 1}',
                        DashColors.purple,
                        'returning',
                      ),
                    ),
                    Expanded(
                      child: _summary(
                        '${p.vipCustomers}',
                        'Frequent · $frequentMin+',
                        DashColors.orange,
                        'vip',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DashStack(
                  counts: [
                    p.firstTimeCustomers,
                    p.returningCustomers,
                    p.vipCustomers,
                  ],
                  colors: const [
                    DashColors.green,
                    DashColors.purple,
                    DashColors.orange,
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 16,
                  runSpacing: 5,
                  children: [
                    DashLegend(
                      label: 'New ${pct(p.firstTimeCustomers)}',
                      color: DashColors.green,
                    ),
                    DashLegend(
                      label: 'Returning ${pct(p.returningCustomers)}',
                      color: DashColors.purple,
                    ),
                    DashLegend(
                      label: 'Frequent ${pct(p.vipCustomers)}',
                      color: DashColors.orange,
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  // Builds a selectable customer tier summary.
  Widget _summary(String value, String label, Color color, String metric) {
    return InkWell(
      onTap: () => widget.onDetail(metric),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '$label ›',
              style: const TextStyle(fontSize: 10, color: AppTheme.bodyGrey),
            ),
          ],
        ),
      ),
    );
  }

}
