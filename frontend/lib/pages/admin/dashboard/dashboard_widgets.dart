// Written by Nahyun

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/admin_analytics_service.dart';
import '../../../theme/app_theme.dart';

// Defines the colors used throughout the admin dashboard.
class DashColors {
  static const green = Color(0xFF2E7D57);
  static const blue = Color(0xFF6485B0);
  static const orange = Color(0xFFC18A50);
  static const purple = Color(0xFF8C75AA);
  static const red = Color(0xFFD57070);
  static const grey = Color(0xFFA6ACA7);

  static const series = [
    green,
    blue,
    orange,
    purple,
    red,
    grey,
    Color(0xFF718B83),
  ];
}

// Formats a number as a dollar amount with two decimal places.
String dashMoney(double value) {
  return '\$${value.toStringAsFixed(2)}';
}

// Formats a date using its abbreviated month and day.
String dashDate(DateTime date) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  return '${months[date.month - 1]} ${date.day}';
}

// Returns a consistent color based on a business ID.
Color dashBusinessColor(String id) {
  int total = 0;

  for (final number in id.codeUnits) {
    total += number;
  }

  const colors = [
    Color(0xFF9BC8B0),
    Color(0xFFA9C3E3),
    Color(0xFFC9B6DE),
    Color(0xFFEBC5AB),
    Color(0xFFE4B7C6),
  ];

  return colors[total % colors.length];
}

// Builds text using the app's configured heading or body font.
Widget _text(
  String text, {
  double size = 12,
  Color color = AppTheme.headingDark,
  FontWeight weight = FontWeight.w400,
  TextAlign align = TextAlign.left,
  int? lines,
  bool heading = false,
}) {
  return Builder(
    builder: (context) {
      final theme = Theme.of(context).textTheme;
      final style = heading ? theme.titleLarge : theme.bodyMedium;

      return Text(
        text,
        textAlign: align,
        maxLines: lines,
        overflow: lines == null ? null : TextOverflow.ellipsis,
        style: style?.copyWith(
          fontSize: size,
          color: color,
          fontWeight: heading ? FontWeight.w400 : weight,
        ),
      );
    },
  );
}

// Places two widgets in a row with adjustable spacing and proportions.
Widget _pair(
  Widget left,
  Widget right, {
  int leftFlex = 3,
  int rightFlex = 2,
  double gap = 8,
}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: leftFlex, child: left),
      SizedBox(width: gap),
      Expanded(flex: rightFlex, child: right),
    ],
  );
}

// Displays an information dialog with a title and message.
void showDashInfo(
  BuildContext context,
  String title,
  String message,
) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: _text(
            'Got it',
            size: 14,
            color: DashColors.green,
          ),
        ),
      ],
    ),
  );
}

// Displays analytics details in a scrollable bottom sheet.
// The total remains visible at the bottom while the detail rows scroll.
Future<void> showDashDetail(
  BuildContext context,
  AnalyticsDetail detail,
  String dates,
) {
  final height =
      (0.38 + detail.rows.length * 0.055).clamp(0.48, 0.76).toDouble();

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: height,
      minChildSize: 0.35,
      maxChildSize: 0.95,
      builder: (context, controller) => SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 9),
            Container(
              width: 34,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.fieldBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Expanded(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _text(
                          detail.title,
                          size: 18,
                          heading: true,
                        ),
                      ),
                      IconButton(
                        tooltip: 'How this is counted',
                        onPressed: () {
                          showDashInfo(
                            context,
                            detail.title,
                            detail.description,
                          );
                        },
                        icon: const Icon(
                          Icons.info_outline,
                          size: 19,
                          color: AppTheme.bodyGrey,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  _text(dates, size: 11, color: AppTheme.bodyGrey),
                  const SizedBox(height: 14),
                  if (detail.rows.isEmpty)
                    const DashEmpty(text: 'No records in this period')
                  else
                    _DetailContent(detail: detail),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: DashColors.green.withValues(alpha: 0.05),
                border: const Border(
                  top: BorderSide(color: AppTheme.fieldBorder),
                ),
              ),
              child: _pair(
                _text(detail.totalLabel),
                _text(
                  detail.total,
                  size: 24,
                  heading: true,
                  color: DashColors.green,
                  align: TextAlign.right,
                ),
                leftFlex: 1,
                rightFlex: 1,
                gap: 10,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// Displays analytics detail rows grouped by their type or business.
class _DetailContent extends StatelessWidget {
  final AnalyticsDetail detail;

  const _DetailContent({required this.detail});

  @override
  Widget build(BuildContext context) {
    if (!['revenue', 'items', 'orders'].contains(detail.kind)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < detail.rows.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, color: AppTheme.fieldBorder),
            _ProfileRow(
              row: detail.rows[i],
              customer: detail.kind == 'customer',
            ),
          ],
        ],
      );
    }

    final groups = <String, List<AnalyticsDetailRow>>{};

    for (final row in detail.rows) {
      if (!groups.containsKey(row.groupId)) {
        groups[row.groupId] = [];
      }

      groups[row.groupId]!.add(row);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groups.entries)
          _StoreGroup(
            rows: group.value,
            kind: detail.kind,
            color: dashBusinessColor(group.key),
          ),
      ],
    );
  }
}

// Displays the title, subtitle, and optional note for an analytics row.
class _DetailText extends StatelessWidget {
  final AnalyticsDetailRow row;
  final bool profile;

  const _DetailText({
    required this.row,
    this.profile = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _text(
          row.title,
          size: profile ? 13 : 12,
          weight: FontWeight.w600,
        ),
        if (row.subtitle.isNotEmpty) ...[
          const SizedBox(height: 3),
          if (profile)
            SelectableText(
              row.subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: AppTheme.bodyGrey,
                  ),
            )
          else
            _text(row.subtitle, size: 10, color: AppTheme.bodyGrey),
        ],
        if (row.note != null && row.note!.isNotEmpty) ...[
          const SizedBox(height: 3),
          _text(row.note!, size: 10, color: AppTheme.bodyGrey),
        ],
      ],
    );
  }
}

// Groups analytics rows under their corresponding business.
class _StoreGroup extends StatelessWidget {
  final List<AnalyticsDetailRow> rows;
  final String kind;
  final Color color;

  const _StoreGroup({
    required this.rows,
    required this.kind,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    double total = 0;

    for (final row in rows) {
      total += row.amount;
    }

    final totalText = kind == 'revenue'
        ? dashMoney(total)
        : '${total.toInt()} ${kind == 'items' ? 'items' : 'orders'}';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: color.withValues(alpha: 0.25),
            child: Row(
              children: [
                const Icon(
                  Icons.storefront_outlined,
                  size: 17,
                  color: AppTheme.headingDark,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _pair(
                    _text(
                      rows.first.group,
                      size: 13,
                      weight: FontWeight.w700,
                    ),
                    _text(
                      totalText,
                      size: 14,
                      weight: FontWeight.w700,
                      align: TextAlign.right,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                indent: 12,
                endIndent: 12,
                color: AppTheme.fieldBorder,
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _pair(
                _DetailText(row: rows[i]),
                _text(
                  rows[i].value,
                  size: 13,
                  weight: FontWeight.w700,
                  align: TextAlign.right,
                ),
                gap: 10,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// Displays a customer or business profile row in analytics details.
class _ProfileRow extends StatelessWidget {
  final AnalyticsDetailRow row;
  final bool customer;

  const _ProfileRow({
    required this.row,
    required this.customer,
  });

  @override
  Widget build(BuildContext context) {
    final color = dashBusinessColor(row.identity);
    final letter =
        row.title.isEmpty ? '?' : row.title.substring(0, 1).toUpperCase();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(9),
            ),
            child: customer
                ? _text(letter, size: 14, weight: FontWeight.w700)
                : const Icon(
                    Icons.storefront_outlined,
                    size: 18,
                    color: AppTheme.headingDark,
                  ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: _pair(
              _DetailText(row: row, profile: true),
              _text(
                row.value,
                weight: FontWeight.w600,
                align: TextAlign.right,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Displays a reusable dashboard card with an optional action and information button.
class DashCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? action;
  final String? info;

  // Optional icon button shown next to the info button.
  final Widget? trailing;

  const DashCard({
    super.key,
    required this.title,
    required this.child,
    this.action,
    this.info,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppTheme.fieldBorder.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _text(
                  title,
                  size: 22,
                  heading: true,
                ),
              ),
              ?trailing,
              if (info != null)
                IconButton(
                  tooltip: 'About $title',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showDashInfo(context, title, info!),
                  icon: const Icon(
                    Icons.info_outline,
                    size: 18,
                    color: AppTheme.bodyGrey,
                  ),
                ),
            ],
          ),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: action,
            ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

// Displays a dashboard statistic with an optional tap action.
class DashStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final String? detail;
  final VoidCallback? onTap;

  const DashStat({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    this.detail,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: AppTheme.fieldBorder.withValues(alpha: 0.65),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 17, color: color),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _text(
                      label,
                      size: 11,
                      color: AppTheme.bodyGrey,
                    ),
                  ),
                  if (onTap != null)
                    const Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: AppTheme.bodyGrey,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Tooltip(
                message: value,
                child: _text(
                  value,
                  size: 25,
                  heading: true,
                  lines: 2,
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 3),
                _text(detail!, size: 10, color: AppTheme.bodyGrey),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Arranges dashboard statistic cards into responsive columns.
class DashGrid extends StatelessWidget {
  final List<Widget> children;

  const DashGrid({
    super.key,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int columns = constraints.maxWidth >= 750 ? 4 : 2;

        if (constraints.maxWidth < 290 ||
            MediaQuery.textScalerOf(context).scale(14) > 22) {
          columns = 1;
        }

        final rows = <Widget>[];

        for (int i = 0; i < children.length; i += columns) {
          if (i > 0) {
            rows.add(const SizedBox(height: 10));
          }

          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int j = 0; j < columns; j++) ...[
                    if (j > 0) const SizedBox(width: 10),
                    Expanded(
                      child: i + j < children.length
                          ? children[i + j]
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        return Column(children: rows);
      },
    );
  }
}

// Displays an empty-state message when no dashboard data is available.
class DashEmpty extends StatelessWidget {
  final String text;

  const DashEmpty({
    super.key,
    this.text = 'No activity in this period',
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: _text(text, color: AppTheme.bodyGrey),
      ),
    );
  }
}

// Displays a colored legend marker and its label.
class DashLegend extends StatelessWidget {
  final String label;
  final Color color;

  const DashLegend({
    super.key,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: _text(label, size: 11, color: AppTheme.bodyGrey),
        ),
      ],
    );
  }
}

// Displays a labeled progress bar.
class DashBar extends StatelessWidget {
  final String label;
  final String value;
  final double fraction;
  final Color color;

  const DashBar({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        children: [
          _pair(
            _text(label),
            _text(
              value,
              weight: FontWeight.w600,
              align: TextAlign.right,
            ),
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: fraction.clamp(0.0, 1.0).toDouble(),
              minHeight: 10,
              color: color,
              backgroundColor: color.withValues(alpha: 0.10),
            ),
          ),
        ],
      ),
    );
  }
}

// Displays multiple colored values as one horizontal bar.
class DashStack extends StatelessWidget {
  final List<int> counts;
  final List<Color> colors;

  const DashStack({
    super.key,
    required this.counts,
    required this.colors,
  }) : assert(counts.length == colors.length);

  @override
  Widget build(BuildContext context) {
    int total = 0;

    for (final count in counts) {
      total += count;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 20,
        child: total == 0
            ? ColoredBox(
                color: AppTheme.fieldBorder.withValues(alpha: 0.4),
                child: const SizedBox.expand(),
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < counts.length; i++)
                    if (counts[i] > 0)
                      Expanded(
                        flex: counts[i],
                        child: ColoredBox(
                          color: colors[i],
                          child: const SizedBox.expand(),
                        ),
                      ),
                ],
              ),
      ),
    );
  }
}

// Displays values as a donut chart with a centered label.
class DashDonut extends StatelessWidget {
  final List<int> values;
  final List<Color> colors;
  final String center;
  final String label;
  final double size;

  const DashDonut({
    super.key,
    required this.values,
    required this.colors,
    required this.center,
    required this.label,
    this.size = 108,
  }) : assert(values.length == colors.length);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$center $label',
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _DonutPainter(values, colors),
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _text(
                        center,
                        size: 19,
                        heading: true,
                        lines: 1,
                      ),
                      const SizedBox(height: 3),
                      _text(
                        label,
                        size: 9,
                        color: AppTheme.bodyGrey,
                        align: TextAlign.center,
                        lines: 2,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Draws the segments of a donut chart.
class _DonutPainter extends CustomPainter {
  final List<int> values;
  final List<Color> colors;

  _DonutPainter(this.values, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final middle = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 8;
    final rect = Rect.fromCircle(center: middle, radius: radius);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12;

    canvas.drawCircle(
      middle,
      radius,
      paint..color = const Color(0xFFEEEFEA),
    );

    int total = 0;

    for (final value in values) {
      if (value > 0) {
        total += value;
      }
    }

    if (total == 0) {
      return;
    }

    double start = -math.pi / 2;

    for (int i = 0; i < values.length; i++) {
      if (values[i] <= 0) {
        continue;
      }

      final angle = values[i] / total * math.pi * 2;

      canvas.drawArc(
        rect,
        start,
        angle,
        false,
        paint..color = colors[i],
      );

      start += angle;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return true;
  }
}

// Displays a selectable line chart with an optional previous-period comparison.
class DashLineChart extends StatefulWidget {
  final List<double> values;
  final List<String> labels;
  final List<double> previous;
  final Color color;
  final bool money;

  const DashLineChart({
    super.key,
    required this.values,
    required this.labels,
    this.previous = const [],
    this.color = DashColors.green,
    this.money = false,
  })  : assert(values.length == labels.length),
        assert(previous.length == 0 || previous.length == values.length);

  @override
  State<DashLineChart> createState() => _DashLineChartState();
}

class _DashLineChartState extends State<DashLineChart> {
  int? _selected;

  @override
  void didUpdateWidget(covariant DashLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selected = null;
  }

  String _format(double value) {
    return widget.money ? dashMoney(value) : value.toStringAsFixed(0);
  }

  Widget _label(String text) {
    return _text(text, size: 10, color: AppTheme.bodyGrey);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.values.isEmpty) {
      return const DashEmpty();
    }

    double maximum = 0;

    for (final value in [...widget.values, ...widget.previous]) {
      if (value > maximum) {
        maximum = value;
      }
    }

    final top = maximum == 0 ? 1.0 : (maximum * 1.15).ceilToDouble();
    final selected = _selected ?? widget.values.length - 1;
    final axisWidth = widget.money ? 72.0 : 35.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _text(
              _format(widget.values[selected]),
              size: 24,
              heading: true,
              color: widget.color,
            ),
            _label(widget.labels[selected]),
          ],
        ),
        if (widget.previous.isNotEmpty)
          _label('Previous interval: ${_format(widget.previous[selected])}'),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: axisWidth,
              height: 150,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label(_format(top)),
                  _label(_format(top / 2)),
                  _label('0'),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Semantics(
                    label: '${widget.labels[selected]}: '
                        '${_format(widget.values[selected])}',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (details) {
                        final width =
                            math.max(1.0, constraints.maxWidth - 12);

                        final position =
                            ((details.localPosition.dx - 6) / width)
                                .clamp(0.0, 1.0);

                        setState(() {
                          _selected =
                              (position * (widget.values.length - 1))
                                  .round();
                        });
                      },
                      child: SizedBox(
                        height: 150,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _DashLinePainter(
                            values: widget.values,
                            previous: widget.previous,
                            maximum: top,
                            color: widget.color,
                            selected: selected,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Padding(
          padding: EdgeInsets.only(left: axisWidth),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _label(widget.labels.first),
              if (widget.labels.length > 4)
                _label(widget.labels[widget.labels.length ~/ 2]),
              if (widget.labels.length > 1)
                _label(widget.labels.last),
            ],
          ),
        ),
        if (widget.previous.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 5,
            children: [
              DashLegend(
                label: 'Selected period',
                color: widget.color,
              ),
              const DashLegend(
                label: 'Previous · dashed',
                color: DashColors.grey,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// Draws the current and previous-period lines on the chart.
class _DashLinePainter extends CustomPainter {
  final List<double> values;
  final List<double> previous;
  final double maximum;
  final Color color;
  final int selected;

  _DashLinePainter({
    required this.values,
    required this.previous,
    required this.maximum,
    required this.color,
    required this.selected,
  });

  Offset _point(int index, List<double> data, Size size) {
    final width = math.max(0.0, size.width - 12);
    final height = math.max(0.0, size.height - 12);

    final x = data.length == 1
        ? size.width / 2
        : 6 + width * index / (data.length - 1);

    return Offset(
      x,
      size.height - 6 - data[index] / maximum * height,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = AppTheme.fieldBorder.withValues(alpha: 0.65)
      ..strokeWidth = 1;

    for (int i = 0; i < 3; i++) {
      final y = 6 + (size.height - 12) * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final oldPaint = Paint()
      ..color = DashColors.grey
      ..strokeWidth = 2;

    if (previous.length == 1) {
      canvas.drawCircle(_point(0, previous, size), 3, oldPaint);
    }

    for (int i = 0; i < previous.length - 1; i++) {
      final a = _point(i, previous, size);
      final b = _point(i + 1, previous, size);
      final distance = (b - a).distance;

      if (distance == 0) {
        continue;
      }

      for (double start = 0; start < distance; start += 10) {
        final end = math.min(start + 5, distance);

        canvas.drawLine(
          Offset.lerp(a, b, start / distance)!,
          Offset.lerp(a, b, end / distance)!,
          oldPaint,
        );
      }
    }

    if (values.isEmpty) {
      return;
    }

    final first = _point(0, values, size);
    final line = Path()..moveTo(first.dx, first.dy);

    for (int i = 1; i < values.length; i++) {
      final point = _point(i, values, size);
      line.lineTo(point.dx, point.dy);
    }

    final last = _point(values.length - 1, values, size);
    final area = Path.from(line)
      ..lineTo(last.dx, size.height - 6)
      ..lineTo(first.dx, size.height - 6)
      ..close();

    canvas.drawPath(
      area,
      Paint()..color = color.withValues(alpha: 0.09),
    );

    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    final point = _point(selected, values, size);
    canvas.drawCircle(point, 6, Paint()..color = Colors.white);
    canvas.drawCircle(point, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _DashLinePainter oldDelegate) {
    return true;
  }
}

// Displays registration or activity values as vertical columns.
class DashColumnChart extends StatelessWidget {
  final List<int> values;
  final List<String> labels;
  final Color color;

  const DashColumnChart({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
  }) : assert(values.length == labels.length);

  @override
  Widget build(BuildContext context) {
    int maximum = 0;

    for (final value in values) {
      if (value > maximum) {
        maximum = value;
      }
    }

    if (values.isEmpty || maximum == 0) {
      return const DashEmpty();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('$maximum / interval'),
        const SizedBox(height: 8),
        SizedBox(
          height: 105,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (int i = 0; i < values.length; i++)
                Expanded(
                  child: Tooltip(
                    triggerMode: TooltipTriggerMode.tap,
                    message: '${labels[i]}: ${values[i]}',
                    child: Semantics(
                      label: '${labels[i]}: ${values[i]}',
                      child: Container(
                        height: 105,
                        margin: EdgeInsets.symmetric(
                          horizontal: values.length > 20 ? 1 : 3,
                        ),
                        alignment: Alignment.bottomCenter,
                        color: Colors.transparent,
                        child: Container(
                          height: 105 * values[i] / maximum,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _label(labels.first),
            if (labels.length > 1) _label(labels.last),
          ],
        ),
      ],
    );
  }

  Widget _label(String text) {
    return _text(text, size: 10, color: AppTheme.bodyGrey);
  }
}
