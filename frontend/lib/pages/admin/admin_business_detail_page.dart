import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';
import 'dashboard/dashboard_widgets.dart';
import 'admin_orders_detail_page.dart';
import 'admin_listings_detail_page.dart';
import 'admin_revenue_detail_page.dart';

// Displays detailed business information, performance, listings, and orders.
class AdminBusinessDetailPage extends StatefulWidget {
  final String businessId;
  final String businessName;

  const AdminBusinessDetailPage({
    super.key,
    required this.businessId,
    required this.businessName,
  });

  @override
  State<AdminBusinessDetailPage> createState() =>
      _AdminBusinessDetailPageState();
}

class _AdminBusinessDetailPageState extends State<AdminBusinessDetailPage> {
  bool _loading = true;
  Map<String, dynamic> _detail = {};
  String _chartMetric = 'revenue';

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  // Loads the selected business's details and performance data.
  Future<void> _loadDetail() async {
    setState(() => _loading = true);
    try {
      _detail = await AdminService.getBusinessDetail(widget.businessId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  // Builds a list of unique order dates, keeping the most recent 14 days.
  List<String> _buildDayKeys() {
    final orders = List<Map<String, dynamic>>.from(_detail['orders'] ?? []);
    if (orders.isEmpty) return [];

    final Set<String> seen = {};
    for (final order in orders) {
      final raw = order['created_at'];
      if (raw == null) continue;
      final dt = DateTime.tryParse(raw.toString());
      if (dt == null) continue;
      seen.add('${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}');
    }
    final allDays = seen.toList()..sort();
    return allDays.length > 14 ? allDays.sublist(allDays.length - 14) : allDays;
  }

  // Calculates daily revenue, order counts, and items sold.
  Map<String, List<double>> _buildTimeSeries(List<String> days) {
    final orders = List<Map<String, dynamic>>.from(_detail['orders'] ?? []);
    final Map<String, double> dailyRevenue = {};
    final Map<String, double> dailyOrders = {};
    final Map<String, double> dailyItems = {};

    for (final order in orders) {
      final raw = order['created_at'];
      if (raw == null) continue;
      final dt = DateTime.tryParse(raw.toString());
      if (dt == null) continue;
      final key = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

      dailyOrders[key] = (dailyOrders[key] ?? 0) + 1;

      if (order['status'] == 'completed') {
        final items = order['order_items'] as List? ?? [];
        double rev = 0;
        int itemCount = 0;
        for (final item in items) {
          final price = (item['price_at_time'] ?? item['price_at_purchase'] ?? 0).toDouble();
          final int qty = ((item['quantity'] ?? 1) as num).toInt();
          rev += price * qty;
          itemCount += qty;
        }
        dailyRevenue[key] = (dailyRevenue[key] ?? 0) + rev;
        dailyItems[key] = (dailyItems[key] ?? 0) + itemCount;
      }
    }

    return {
      'revenue': days.map((d) => dailyRevenue[d] ?? 0.0).toList(),
      'orders': days.map((d) => dailyOrders[d] ?? 0.0).toList(),
      'items': days.map((d) => dailyItems[d] ?? 0.0).toList(),
    };
  }

  // Formats date keys for display in the performance chart.
  List<String> _buildLabels(List<String> days) {
    return days.map((d) {
      final dt = DateTime.tryParse(d);
      if (dt == null) return d;
      return dashDate(dt);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(
          widget.businessName,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppTheme.headingDark,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadDetail,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildHeader(),
                  const SizedBox(height: 14),
                  _buildStatGrid(),
                  const SizedBox(height: 14),
                  _buildTrendChart(),
                  const SizedBox(height: 14),
                  _buildOrderStatusCard(),
                  const SizedBox(height: 14),
                  _buildListingsCard(),
                  const SizedBox(height: 14),
                  _buildRecentOrdersCard(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _buildHeader() {
    final isApproved = _detail['is_approved'] == true;
    final name = _detail['business_name']?.toString() ?? widget.businessName;
    final location = _detail['location']?.toString() ?? '';
    final description = _detail['description']?.toString() ?? '';
    final firstName = _detail['first_name']?.toString() ?? '';
    final lastName = _detail['last_name']?.toString() ?? '';
    final ownerName = [firstName, lastName].where((s) => s.isNotEmpty).join(' ');
    final category = _detail['category']?.toString() ?? '';
    final phone = _detail['phone_number']?.toString() ?? '';
    final createdAt = _detail['created_at'];
    final daysRegistered = _daysAgo(createdAt);
    final firebaseUid = _detail['firebase_uid']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.fieldBorder.withValues(alpha: 0.65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Builder(builder: (_) {
                final imgUrl = (_detail['profile_image_url'] ?? '').toString();
                if (imgUrl.isNotEmpty) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(imgUrl, width: 48, height: 48, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 48, height: 48,
                        decoration: BoxDecoration(color: dashBusinessColor(widget.businessId).withValues(alpha: 0.3), borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.storefront_outlined, size: 24, color: AppTheme.headingDark),
                      ),
                    ),
                  );
                }
                return Container(
                  width: 48, height: 48,
                  decoration: BoxDecoration(color: dashBusinessColor(widget.businessId).withValues(alpha: 0.3), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.storefront_outlined, size: 24, color: AppTheme.headingDark),
                );
              }),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.businessName,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.headingDark),
                    ),
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(location, style: const TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isApproved
                      ? DashColors.green.withValues(alpha: 0.1)
                      : DashColors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isApproved ? 'Approved' : 'Pending',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isApproved ? DashColors.green : DashColors.orange,
                  ),
                ),
              ),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(description, style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              if (phone.isNotEmpty) _infoChip(Icons.phone_outlined, phone),
              _infoChip(Icons.calendar_today_outlined, '$daysRegistered days registered'),
              _infoChip(Icons.access_time_outlined, 'Joined ${_formatDate(createdAt)}'),
            ],
          ),

        ],
      ),
    );
  }

  Widget _infoChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppTheme.bodyGrey),
        const SizedBox(width: 5),
        Flexible(
          child: Text(text, style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey), overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }

  Widget _buildStatGrid() {
    final totalOrders = _detail['total_orders'] ?? 0;
    final completedOrders = _detail['completed_orders'] ?? 0;
    final revenue = (_detail['total_revenue'] ?? 0).toDouble();
    final itemsSold = _detail['total_items_sold'] ?? 0;
    final activeListings = _detail['active_listings'] ?? 0;
    final completionRate = (_detail['completion_rate'] ?? 0).toDouble();

    return DashGrid(
      children: [
        DashStat(
          label: 'Total Orders',
          value: '$totalOrders',
          color: DashColors.blue,
          icon: Icons.receipt_long_outlined,
          onTap: () => _openOrdersDetail(),
        ),
        DashStat(
          label: 'Completed',
          value: '$completedOrders',
          color: DashColors.green,
          icon: Icons.check_circle_outline,
          onTap: () => _openOrdersDetail(focus: 'completed'),
        ),
        DashStat(
          label: 'Revenue',
          value: dashMoney(revenue),
          color: DashColors.green,
          icon: Icons.payments_outlined,
          onTap: () => _openRevenueDetail(),
        ),
        DashStat(
          label: 'Items Sold',
          value: '$itemsSold',
          color: DashColors.orange,
          icon: Icons.shopping_bag_outlined,
          onTap: () => _openRevenueDetail(),
        ),
        DashStat(
          label: 'Active Listings',
          value: '$activeListings',
          color: DashColors.purple,
          icon: Icons.restaurant_menu_outlined,
          onTap: () => _openListingsDetail(),
        ),
        DashStat(
          label: 'Completion Rate',
          value: '${completionRate.toStringAsFixed(1)}%',
          color: completionRate >= 70 ? DashColors.green : completionRate >= 40 ? DashColors.orange : DashColors.red,
          icon: Icons.trending_up,
          onTap: () => _openOrdersDetail(),
        ),
      ],
    );
  }

  Widget _buildTrendChart() {
    final dayKeys = _buildDayKeys();
    final series = _buildTimeSeries(dayKeys);
    final labels = _buildLabels(dayKeys);

    List<double> values;
    Color color;
    bool money = false;

    switch (_chartMetric) {
      case 'orders':
        values = series['orders'] ?? [];
        color = DashColors.blue;
        break;
      case 'items':
        values = series['items'] ?? [];
        color = DashColors.orange;
        break;
      default:
        values = series['revenue'] ?? [];
        color = DashColors.green;
        money = true;
    }

    return DashCard(
      title: 'Performance Trend',
      info: 'Daily trend based on orders for this business. '
          'Revenue counts completed orders only. '
          'Tap the chart to see daily values.',
      action: DropdownButton<String>(
        value: _chartMetric,
        underline: const SizedBox(),
        isDense: true,
        style: const TextStyle(fontSize: 12, color: AppTheme.headingDark),
        items: const [
          DropdownMenuItem(value: 'revenue', child: Text('Revenue \$')),
          DropdownMenuItem(value: 'orders', child: Text('All Orders')),
          DropdownMenuItem(value: 'items', child: Text('Items Sold')),
        ],
        onChanged: (v) {
          if (v != null) setState(() => _chartMetric = v);
        },
      ),
      child: values.isEmpty || labels.isEmpty
          ? const DashEmpty(text: 'No order data yet')
          : DashLineChart(
              values: values,
              labels: labels,
              color: color,
              money: money,
            ),
    );
  }

  Widget _buildOrderStatusCard() {
    final breakdown = Map<String, dynamic>.from(_detail['status_breakdown'] ?? {});
    final totalOrders = _detail['total_orders'] ?? 0;
    final completedOrders = _detail['completed_orders'] ?? 0;

    if (totalOrders == 0) {
      return DashCard(
        title: 'Order Status',
        child: const DashEmpty(text: 'No orders yet'),
      );
    }

    final completed = completedOrders as int;
    final other = totalOrders - completed;

    final statuses = breakdown.entries.toList()
      ..sort((a, b) => ((b.value as int?) ?? 0).compareTo((a.value as int?) ?? 0));

    return DashCard(
      title: 'Order Status',
      info: 'Breakdown of all orders for this business.',
      child: Column(
        children: [
          Row(
            children: [
              DashDonut(
                values: [completed, other],
                colors: const [DashColors.green, Color(0xFFEEEFEA)],
                center: totalOrders == 0
                    ? '0%'
                    : '${(completed / totalOrders * 100).toStringAsFixed(1)}%',
                label: 'completed',
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _statusNumber('$totalOrders', 'Total orders', DashColors.blue),
                    const SizedBox(height: 6),
                    _statusNumber('$completed', 'Completed', DashColors.green),
                    const SizedBox(height: 6),
                    _statusNumber('$other', 'Other', DashColors.grey),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final entry in statuses)
            DashBar(
              label: _statusLabel(entry.key),
              value: '${entry.value}',
              fraction: totalOrders > 0 ? ((entry.value as int?) ?? 0) / totalOrders : 0,
              color: _statusColor(entry.key),
            ),
        ],
      ),
    );
  }

  Widget _statusNumber(String value, String label, Color color) {
    return Row(
      children: [
        Container(
          width: 8, height: 8,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 8),
        Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
      ],
    );
  }

  Widget _buildListingsCard() {
    final listings = List<Map<String, dynamic>>.from(_detail['listings'] ?? []);

    return DashCard(
      title: 'Listings (${listings.length})',
      child: listings.isEmpty
          ? const DashEmpty(text: 'No listings')
          : Column(
              children: [
                for (int i = 0; i < listings.length && i < 8; i++) ...[
                  if (i > 0) const Divider(height: 1, color: AppTheme.fieldBorder),
                  _listingRow(listings[i]),
                ],
                if (listings.length > 8)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('+ ${listings.length - 8} more listings', style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
                  ),
              ],
            ),
    );
  }

  Widget _listingRow(Map<String, dynamic> listing) {
    final title = listing['title']?.toString() ?? 'Untitled';
    final original = (listing['original_price'] ?? 0).toDouble();
    final discounted = (listing['discounted_price'] ?? 0).toDouble();
    final available = listing['is_available'] == true;
    final qty = listing['quantity'] ?? 0;
    final imgUrl = (listing['image_url'] ?? (listing['image_urls'] is List && (listing['image_urls'] as List).isNotEmpty ? listing['image_urls'][0] : null))?.toString();

    return InkWell(
      onTap: () => _showListingDetail(listing),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 8, height: 8,
              decoration: BoxDecoration(
                color: available ? DashColors.green : DashColors.grey,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: imgUrl != null && imgUrl.isNotEmpty
                  ? Image.network(imgUrl, width: 40, height: 40, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(width: 40, height: 40, color: Colors.grey.shade100, child: const Icon(Icons.fastfood_outlined, size: 18, color: Colors.grey)))
                  : Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.fastfood_outlined, size: 18, color: Colors.grey)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text('${available ? "Available" : "Unavailable"} · Qty: $qty', style: const TextStyle(fontSize: 10, color: AppTheme.bodyGrey)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (original > 0 && original != discounted)
                  Text(dashMoney(original), style: const TextStyle(fontSize: 10, color: AppTheme.bodyGrey, decoration: TextDecoration.lineThrough)),
                Text(dashMoney(discounted), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: DashColors.green)),
              ],
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 18, color: AppTheme.bodyGrey),
          ],
        ),
      ),
    );
  }

  List<String> _getAllListingImages(Map<String, dynamic> listing) {
    final images = <String>[];
    if (listing['image_url'] != null && listing['image_url'].toString().isNotEmpty) {
      images.add(listing['image_url'].toString());
    }
    if (listing['image_urls'] is List) {
      for (final url in listing['image_urls']) {
        final s = url.toString();
        if (s.isNotEmpty && !images.contains(s)) images.add(s);
      }
    }
    return images;
  }

  void _showListingDetail(Map<String, dynamic> listing) {
    final images = _getAllListingImages(listing);
    final desc = listing['description']?.toString() ?? '';
    final ingredients = listing['ingredients']?.toString() ?? '';
    final allergens = listing['allergens']?.toString() ?? '';
    final category = listing['category']?.toString() ?? '';
    final available = listing['is_available'] == true;
    final isHotDeal = listing['is_hot_deal'] == true;
    final isDraft = listing['is_draft'] == true;
    final qty = listing['quantity']?.toString() ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75, maxChildSize: 0.92, minChildSize: 0.3, expand: false,
          builder: (ctx, sc) {
            return SingleChildScrollView(
              controller: sc,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 16),

                  // ── All images ──
                  if (images.isNotEmpty) ...[
                    if (images.length == 1)
                      ClipRRect(borderRadius: BorderRadius.circular(12),
                        child: Image.network(images[0], width: double.infinity, height: 200, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(height: 200, color: Colors.grey.shade100, child: const Center(child: Icon(Icons.image_not_supported, size: 40, color: Colors.grey)))))
                    else
                      SizedBox(
                        height: 200,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: images.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (_, i) => ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(images[i], width: 260, height: 200, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(width: 260, height: 200, color: Colors.grey.shade100,
                                child: const Center(child: Icon(Icons.image_not_supported, size: 40, color: Colors.grey)))),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                  ],

                  // ── Title ──
                  Text(listing['title'] ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.headingDark)),
                  const SizedBox(height: 10),

                  // ── Status chips ──
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _detailChip(available ? 'Available' : 'Unavailable', available ? Colors.green : Colors.orange),
                    if (category.isNotEmpty) _detailChip(category, AppTheme.seed),
                    if (qty.isNotEmpty) _detailChip('Qty: $qty', Colors.blue),
                    if (isHotDeal) _detailChip('Hot Deal', Colors.red),
                    if (isDraft) _detailChip('Draft', Colors.orange),
                  ]),
                  const SizedBox(height: 16),

                  // ── Pricing ──
                  Row(children: [
                    if (listing['discounted_price'] != null)
                      Text("\$${(listing['discounted_price'] as num).toStringAsFixed(2)}", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: DashColors.green)),
                    if (listing['original_price'] != null && listing['discounted_price'] != null) ...[
                      const SizedBox(width: 8),
                      Text("\$${(listing['original_price'] as num).toStringAsFixed(2)}", style: const TextStyle(fontSize: 14, color: AppTheme.bodyGrey, decoration: TextDecoration.lineThrough)),
                    ],
                  ]),
                  const SizedBox(height: 18),

                  // ── Description ──
                  if (desc.isNotEmpty) ...[
                    const Text('Description', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                    const SizedBox(height: 6),
                    Text(desc, style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey, height: 1.5)),
                    const SizedBox(height: 16),
                  ],

                  // ── Ingredients ──
                  if (ingredients.isNotEmpty) ...[
                    const Text('Ingredients', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                    const SizedBox(height: 6),
                    Text(ingredients, style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey, height: 1.5)),
                    const SizedBox(height: 16),
                  ],

                  // ── Allergens ──
                  if (allergens.isNotEmpty) ...[
                    const Text('Allergens', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.red.withValues(alpha: 0.15))),
                      child: Row(children: [
                        const Icon(Icons.warning_amber_rounded, size: 18, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(child: Text(allergens, style: const TextStyle(fontSize: 13, color: Colors.red, height: 1.4))),
                      ]),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // ── Pickup Window ──
                  if (listing['pickup_start_time'] != null || listing['pickup_end_time'] != null) ...[
                    const Text('Pickup Window', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
                    const SizedBox(height: 6),
                    Row(children: [
                      const Icon(Icons.access_time, size: 16, color: AppTheme.bodyGrey),
                      const SizedBox(width: 6),
                      Text('${_fmtTime(listing['pickup_start_time']?.toString())} - ${_fmtTime(listing['pickup_end_time']?.toString())}', style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey)),
                    ]),
                    const SizedBox(height: 16),
                  ],

                  // ── Created date ──
                  if (listing['created_at'] != null) ...[
                    Row(children: [
                      const Icon(Icons.calendar_today_outlined, size: 14, color: AppTheme.bodyGrey),
                      const SizedBox(width: 6),
                      Text('Created: ${_formatDate(listing['created_at'])}', style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
                    ]),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _detailChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }

  Widget _buildRecentOrdersCard() {
    final orders = List<Map<String, dynamic>>.from(_detail['orders'] ?? []);

    return DashCard(
      title: 'Recent Orders (${orders.length})',
      child: orders.isEmpty
          ? const DashEmpty(text: 'No orders yet')
          : Column(
              children: [
                for (int i = 0; i < orders.length && i < 10; i++) ...[
                  if (i > 0) const Divider(height: 1, color: AppTheme.fieldBorder),
                  _orderRow(orders[i]),
                ],
                if (orders.length > 10)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('+ ${orders.length - 10} more orders', style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
                  ),
              ],
            ),
    );
  }

  Widget _orderRow(Map<String, dynamic> order) {
    final status = order['status']?.toString() ?? 'unknown';
    final items = order['order_items'] as List? ?? [];
    final date = _formatDate(order['created_at']);

    double total = 0;
    int itemCount = 0;
    for (final item in items) {
      final price = (item['price_at_time'] ?? item['price_at_purchase'] ?? 0).toDouble();
      final int qty = ((item['quantity'] ?? 1) as num).toInt();
      total += price * qty;
      itemCount += qty;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$itemCount item${itemCount == 1 ? '' : 's'} · $date', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(dashMoney(total), style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _statusColor(status).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _statusLabel(status),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _statusColor(status)),
            ),
          ),
        ],
      ),
    );
  }


  void _openOrdersDetail({String focus = 'all'}) {
    final orders = List<Map<String, dynamic>>.from(_detail['orders'] ?? []);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminOrdersDetailPage(
          businessName: widget.businessName,
          orders: orders,
          focusMetric: focus,
        ),
      ),
    );
  }

  void _openRevenueDetail() {
    final orders = List<Map<String, dynamic>>.from(_detail['orders'] ?? []);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminRevenueDetailPage(
          businessName: widget.businessName,
          orders: orders,
        ),
      ),
    );
  }

  void _openListingsDetail() {
    final listings = List<Map<String, dynamic>>.from(_detail['listings'] ?? []);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminListingsDetailPage(
          businessName: widget.businessName,
          listings: listings,
        ),
      ),
    );
  }



  // ── Helpers ──

  int _daysAgo(dynamic date) {
    if (date == null) return 0;
    final dt = DateTime.tryParse(date.toString());
    if (dt == null) return 0;
    return DateTime.now().difference(dt).inDays;
  }

  String _fmtTime(String? t) {
    if (t == null || t.isEmpty) return '?';
    final parts = t.split(':');
    if (parts.isEmpty) return t;
    var h = int.tryParse(parts[0]) ?? 0;
    final m = parts.length > 1 ? parts[1] : '00';
    final ampm = h >= 12 ? 'PM' : 'AM';
    if (h == 0) h = 12;
    else if (h > 12) h -= 12;
    return '$h:$m $ampm';
  }

  String _formatDate(dynamic date) {
    if (date == null) return 'N/A';
    final dt = DateTime.tryParse(date.toString());
    if (dt == null) return 'N/A';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'completed': return 'Completed';
      case 'cancelled': return 'Cancelled';
      case 'no_show': return 'No-show';
      case 'ready_for_pickup': return 'Ready';
      default: return status.replaceAll('_', ' ');
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed': return DashColors.green;
      case 'cancelled': return DashColors.orange;
      case 'no_show': return DashColors.red;
      case 'ready_for_pickup': return DashColors.purple;
      default: return DashColors.blue;
    }
  }
}
