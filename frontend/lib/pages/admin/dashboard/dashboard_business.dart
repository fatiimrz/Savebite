// Written by Nahyun
import 'package:flutter/material.dart';

import '../../../services/admin_analytics_service.dart';
import '../../../theme/app_theme.dart';
import 'dashboard_widgets.dart';

// Displays business analytics and performance information on the Admin dashboard.
class DashboardBusiness extends StatefulWidget {
  final DashboardPeriod period;
  final ValueChanged<String> onDetail;
  final ValueChanged<String>? onViewBusiness;

  const DashboardBusiness({
    super.key,
    required this.period,
    required this.onDetail,
    this.onViewBusiness,
  });

  @override
  State<DashboardBusiness> createState() => _DashboardBusinessState();
}

class _DashboardBusinessState extends State<DashboardBusiness> {
  String _search = '';
  String _metric = 'revenue';
  bool _descending = true;
  int _minimum = 0;
  
  // Controls whether all businesses or only the first five are displayed.
  bool _showAllComparison = false;

  // Returns the numerical value used for the selected business metric.
  double _value(BusinessPerformance business) {
    switch (_metric) {
      case 'orders':
        return business.totalOrders.toDouble();
      case 'completed':
        return business.completedOrders.toDouble();
      case 'items':
        return business.itemsPickedUp.toDouble();
      case 'rate':
        return business.completionRate ?? 0;
      // Uses average rating when sorting by reviews.
      case 'reviews':
        return business.averageRating ?? 0;
      default:
        return business.revenue;
    }
  }

  // Formats the selected business metric for display.
  String _display(BusinessPerformance business) {
    if (_metric == 'revenue') {
      return dashMoney(business.revenue);
    }

    if (_metric == 'rate') {
      final rate = business.completionRate;
      return rate == null ? '—' : '${rate.toStringAsFixed(1)}%';
    }

    // Displays the average rating and total number of reviews.
    if (_metric == 'reviews') {
      final avg = business.averageRating;
      return avg == null
          ? '—'
          : '${avg.toStringAsFixed(1)} ★ (${business.reviewCount})';
    }

    return '${_value(business).toInt()} '
        '${_metric == 'items' ? 'items' : 'orders'}';
  }

  @override
  Widget build(BuildContext context) {
    // Filters businesses by name, location, and minimum order count.
    final businesses = widget.period.businesses.where((business) {
      final text =
          '${business.name} ${business.location}'.toLowerCase();

      return text.contains(_search.trim().toLowerCase()) &&
          business.totalOrders >= _minimum;
    }).toList();

    // Sorts businesses using the selected metric and sort direction.
    businesses.sort((a, b) {
      if (_metric == 'rate') {
        if (a.completionRate == null && b.completionRate != null) {
          return 1;
        }
        if (a.completionRate != null && b.completionRate == null) {
          return -1;
        }
      }

      // Places businesses without reviews after rated businesses.
      if (_metric == 'reviews') {
        if (a.averageRating == null && b.averageRating != null) {
          return 1;
        }
        if (a.averageRating != null && b.averageRating == null) {
          return -1;
        }
      }

      final result = _value(a).compareTo(_value(b));

      if (result == 0) {
        return a.name.compareTo(b.name);
      }

      return _descending ? -result : result;
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          style: const TextStyle(fontSize: 13),
          decoration: const InputDecoration(
            hintText: 'Search business or location',
            prefixIcon: Icon(Icons.search, size: 20),
            contentPadding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
          ),
          onChanged: (value) => setState(() => _search = value),
        ),
        _filters(),
        const SizedBox(height: 8),
        _ranking(businesses),
        const SizedBox(height: 12),
        // Displays the business comparison before the item pickup cards.
        _comparison(businesses),
        const SizedBox(height: 12),
        _pickupCards(businesses),
        const SizedBox(height: 12),
        _businessList(businesses),
      ],
    );
  }

  // Builds the metric, sorting, and minimum-order filters.
  Widget _filters() {
    const style = TextStyle(
      fontSize: 12,
      color: AppTheme.headingDark,
    );

    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<String>(
          value: _metric,
          underline: const SizedBox(),
          style: style,
          items: const [
            DropdownMenuItem(value: 'revenue', child: Text('Sales \$')),
            DropdownMenuItem(value: 'orders', child: Text('All orders')),
            DropdownMenuItem(value: 'completed', child: Text('Completed')),
            DropdownMenuItem(value: 'items', child: Text('Items')),
            DropdownMenuItem(value: 'rate', child: Text('Completion %')),
            // Adds reviews as a sorting metric.
            DropdownMenuItem(value: 'reviews', child: Text('Reviews')),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _metric = value);
            }
          },
        ),
        DropdownButton<bool>(
          value: _descending,
          underline: const SizedBox(),
          style: style,
          items: const [
            DropdownMenuItem(value: true, child: Text('High to low')),
            DropdownMenuItem(value: false, child: Text('Low to high')),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _descending = value);
            }
          },
        ),
        DropdownButton<int>(
          value: _minimum,
          underline: const SizedBox(),
          style: style,
          items: const [
            DropdownMenuItem(value: 0, child: Text('Any orders')),
            DropdownMenuItem(value: 5, child: Text('5+ orders')),
            DropdownMenuItem(value: 10, child: Text('10+ orders')),
            DropdownMenuItem(value: 30, child: Text('30+ orders')),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _minimum = value);
            }
          },
        ),
      ],
    );
  }

  // Displays a ranking of businesses based on the selected metric.
  Widget _ranking(List<BusinessPerformance> businesses) {
    const titles = {
      'revenue': 'Sales ranking',
      'orders': 'Order ranking',
      'completed': 'Completed order ranking',
      'items': 'Picked-up item ranking',
      'rate': 'Order completion ranking',
      'reviews': 'Review rating ranking',
    };

    double maximum = 0;

    for (final business in businesses) {
      if (_value(business) > maximum) {
        maximum = _value(business);
      }
    }

    if (_metric == 'rate') {
      maximum = 100;
    }

    final rows = <Widget>[];
    int rank = 1;

    for (int i = 0; i < businesses.length && i < 8; i++) {
      final business = businesses[i];

      if (i > 0 && _value(business) != _value(businesses[i - 1])) {
        rank = i + 1;
      }

      // Displays a dash when a business has no rating to rank.
      final noRate =
          (_metric == 'rate' && business.completionRate == null) ||
              (_metric == 'reviews' && business.averageRating == null);

      final color = dashBusinessColor(business.id);

      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                margin: const EdgeInsets.only(top: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  noRate ? '—' : '$rank',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.headingDark,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: DashBar(
                  label: business.name,
                  value: _display(business),
                  fraction:
                      maximum == 0 ? 0 : _value(business) / maximum,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return DashCard(
      title: titles[_metric]!,
      info: 'Ranks use the filtered businesses. Equal values share '
          'a rank. Bars compare with the largest value. '
          'Completion percentage uses a 0–100% scale.',
      child: businesses.isEmpty
          ? const DashEmpty(text: 'No matching businesses')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${_descending ? 'Highest first' : 'Lowest first'}'
                  ' · ${businesses.length} businesses',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.bodyGrey,
                  ),
                ),
                ...rows,
                if (businesses.length > 8)
                  const Text(
                    'First 8 results · full list below',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppTheme.bodyGrey,
                    ),
                  ),
              ],
            ),
    );
  }

  // Displays horizontally scrollable item pickup rate cards for businesses.
  Widget _pickupCards(List<BusinessPerformance> businesses) {
    final largeText =
        MediaQuery.textScalerOf(context).scale(14) > 20;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Item pickup rate',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.headingDark,
                ),
              ),
            ),
            const Icon(
              Icons.swipe,
              size: 17,
              color: AppTheme.bodyGrey,
            ),
            IconButton(
              tooltip: 'About item pickup rate',
              onPressed: () {
                showDashInfo(
                  context,
                  'Item pickup rate',
                  'Completed item quantity ÷ quantity across all '
                  'orders created in the selected period. '
                  'Cancelled and no-show orders are included. '
                  'This is not a percentage of published stock. '
                  'Listings now is the current listing count.',
                );
              },
              icon: const Icon(
                Icons.info_outline,
                size: 18,
                color: AppTheme.bodyGrey,
              ),
            ),
          ],
        ),
        if (businesses.isEmpty)
          const DashEmpty(text: 'No matching businesses')
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < businesses.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  SizedBox(
                    width: largeText ? 205 : 165,
                    child: _pickupCard(businesses[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  // Builds an individual business item pickup rate card.
  Widget _pickupCard(BusinessPerformance business) {
    final total = business.orderedItems;
    final picked = business.itemsPickedUp;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.fieldBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onDetail('pickup:${business.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: business.name,
                child: Text(
                  business.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.headingDark,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DashDonut(
                values: [picked, total - picked],
                colors: [
                  dashBusinessColor(business.id),
                  const Color(0xFFEEEFEA),
                ],
                center: total == 0
                    ? '—'
                    : '${(picked / total * 100).toStringAsFixed(1)}%',
                label: 'picked up',
              ),
              const SizedBox(height: 8),
              Text(
                '$picked / $total ordered items',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.headingDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${business.currentListings} listings now',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10,
                  color: AppTheme.bodyGrey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Displays a compact business comparison with an option to show all businesses.
  Widget _comparison(List<BusinessPerformance> businesses) {
    final shown = _showAllComparison
        ? businesses
        : businesses.take(5).toList();

    final rows = <Widget>[];

    for (int i = 0; i < shown.length; i++) {
      final business = shown[i];
      final avg = business.customerIds.isEmpty
          ? '—'
          : (business.itemsPickedUp / business.customerIds.length)
              .toStringAsFixed(1);

      if (i > 0) {
        rows.add(const Divider(height: 1, color: AppTheme.fieldBorder));
      }

      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              _businessAvatar(business),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      business.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.headingDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        _small('${business.currentListings}', 'listings'),
                        _small('${business.totalOrders}', 'orders'),
                        _small('${business.itemsPickedUp}', 'sold'),
                        _small('${business.customerIds.length}', 'customers'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Highlights the average items per customer.
              Container(
                width: 68,
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: DashColors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      avg,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: DashColors.orange,
                      ),
                    ),
                    const Text(
                      'items / customer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        color: DashColors.orange,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return DashCard(
      title: 'Business Comparison',
      info: 'One row per business, for the selected period.\n\n'
          'Active listings: published listings right now (drafts not counted).\n\n'
          'Orders: all orders placed in the period, including cancelled and no-show.\n\n'
          'Items sold: items actually picked up (completed orders only).\n\n'
          'Customers: unique customers who picked up an order from this business.\n\n'
          'Items / customer: items sold divided by customers.',
      child: businesses.isEmpty
          ? const DashEmpty(text: 'No matching businesses')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Explains how the average items per customer is calculated.
                const Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: Text(
                    'AVG is how many items each customer picked up at '
                    'this business on average. It is the items picked up '
                    'divided by the number of unique customers.',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppTheme.bodyGrey,
                    ),
                  ),
                ),
                ...rows,
                if (businesses.length > 5)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(
                        () => _showAllComparison = !_showAllComparison,
                      ),
                      child: Text(
                        _showAllComparison
                            ? 'Show less'
                            : 'Show all (${businesses.length})',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  // Displays the business profile image or its first initial.
  Widget _businessAvatar(BusinessPerformance business) {
    final url = business.imageUrl ?? '';
    final color = dashBusinessColor(business.id);

    final fallback = Center(
      child: Text(
        business.name.isEmpty ? '?' : business.name[0].toUpperCase(),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppTheme.headingDark,
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Container(
        width: 24,
        height: 24,
        color: color.withValues(alpha: 0.3),
        child: url.isEmpty
            ? fallback
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => fallback,
              ),
      ),
    );
  }

  // Displays the complete list of businesses and their performance metrics.
  Widget _businessList(List<BusinessPerformance> businesses) {
    return DashCard(
      title: 'Businesses · ${businesses.length}',
      info: 'Sales include completed orders only. '
          'Dates use order creation dates. '
          'Rate means completed orders divided by all orders.',
      child: businesses.isEmpty
          ? const DashEmpty(text: 'No matching businesses')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < businesses.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 20,
                      color: AppTheme.fieldBorder,
                    ),
                  _businessRow(businesses[i]),
                ],
              ],
            ),
    );
  }

  // Displays a business with its sales, location, and performance metrics.
  Widget _businessRow(BusinessPerformance business) {
    final rate = business.completionRate;

    return SizedBox(
      width: double.infinity,
      child: InkWell(
        onTap: widget.onViewBusiness == null
            ? null
            : () => widget.onViewBusiness!(business.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              business.profileImageUrl.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(business.profileImageUrl, width: 38, height: 38, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 38, height: 38,
                          decoration: BoxDecoration(color: AppTheme.seed.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                          child: Icon(Icons.storefront_outlined, size: 20, color: AppTheme.seed),
                        ),
                      ),
                    )
                  : Container(
                      width: 38, height: 38,
                      decoration: BoxDecoration(color: AppTheme.seed.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                      child: Icon(Icons.storefront_outlined, size: 20, color: AppTheme.seed),
                    ),
              const SizedBox(width: 12),
              Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          business.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.headingDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * 0.45,
                        ),
                        child: Text(
                          dashMoney(business.revenue),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: DashColors.green,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (business.location.isNotEmpty) ...[
                const SizedBox(height: 4),
                Tooltip(
                  message: business.location,
                  child: Text(
                    business.location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppTheme.bodyGrey,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  _small('${business.totalOrders}', 'orders'),
                  _small('${business.completedOrders}', 'completed'),
                  _small(
                    rate == null ? '—' : '${rate.toStringAsFixed(1)}%',
                    'rate',
                  ),
                  _small('${business.itemsPickedUp}', 'items'),
                  _small(
                    '${business.customerIds.length}',
                    business.customerIds.length == 1
                        ? 'customer'
                        : 'customers',
                  ),
                ],
              ),
            ],
          )),
            ],
          ),
        ),
      ),
    );
  }

  // Builds a small text label showing a value and its description.
  Widget _small(String value, String label) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$value ',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppTheme.headingDark,
            ),
          ),
          TextSpan(text: label),
        ],
      ),
      style: const TextStyle(
        fontSize: 10,
        color: AppTheme.bodyGrey,
      ),
    );
  }
}