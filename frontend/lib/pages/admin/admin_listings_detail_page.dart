import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'dashboard/dashboard_widgets.dart';

// Displays all listings belonging to a selected business.
class AdminListingsDetailPage extends StatelessWidget {
  final String businessName;
  final List<Map<String, dynamic>> listings;

  const AdminListingsDetailPage({
    super.key,
    required this.businessName,
    required this.listings,
  });

  @override
  Widget build(BuildContext context) {
    final active = listings.where((l) => l['is_available'] == true).toList();
    final inactive = listings.where((l) => l['is_available'] != true).toList();
    final drafts = listings.where((l) => l['is_draft'] == true).toList();
    final hotDeals = listings.where((l) => l['is_hot_deal'] == true).toList();

    final activeKey = GlobalKey();
    final inactiveKey = GlobalKey();
    final hotDealsKey = GlobalKey();

    void scrollTo(GlobalKey key) {
      final ctx = key.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(businessName, style: const TextStyle(fontFamily: 'Fredoka', fontSize: 18)),
        backgroundColor: AppTheme.background,
        foregroundColor: AppTheme.headingDark,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DashGrid(
            children: [
              DashStat(label: 'Total Listings', value: '${listings.length}', color: DashColors.blue, icon: Icons.restaurant_menu_outlined),
              DashStat(label: 'Active', value: '${active.length}', color: DashColors.green, icon: Icons.check_circle_outline,
                  onTap: active.isNotEmpty ? () => scrollTo(activeKey) : null),
              DashStat(label: 'Inactive', value: '${inactive.length}', color: DashColors.grey, icon: Icons.pause_circle_outline,
                  onTap: inactive.isNotEmpty ? () => scrollTo(inactiveKey) : null),
              DashStat(label: 'Hot Deals', value: '${hotDeals.length}', color: DashColors.red, icon: Icons.local_fire_department_outlined,
                  onTap: hotDeals.isNotEmpty ? () => scrollTo(hotDealsKey) : null),
            ],
          ),
          const SizedBox(height: 16),

          if (active.isNotEmpty) ...[
            DashCard(
              key: activeKey,
              title: 'Active Listings (${active.length})',
              child: Column(
                children: [
                  for (int i = 0; i < active.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: AppTheme.fieldBorder),
                    _listingRow(active[i]),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (inactive.isNotEmpty) ...[
            DashCard(
              key: inactiveKey,
              title: 'Inactive Listings (${inactive.length})',
              child: Column(
                children: [
                  for (int i = 0; i < inactive.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: AppTheme.fieldBorder),
                    _listingRow(inactive[i]),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (hotDeals.isNotEmpty) ...[
            DashCard(
              key: hotDealsKey,
              title: 'Hot Deals (${hotDeals.length})',
              child: Column(
                children: [
                  for (int i = 0; i < hotDeals.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: AppTheme.fieldBorder),
                    _listingRow(hotDeals[i]),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (listings.isEmpty)
            const DashCard(title: 'Listings', child: DashEmpty(text: 'No listings')),
        ],
      ),
    );
  }

  // Builds a row displaying an individual listing.
  Widget _listingRow(Map<String, dynamic> listing) {
    final title = listing['title']?.toString() ?? 'Untitled';
    final original = (listing['original_price'] ?? listing['price'] ?? 0).toDouble();
    final discounted = (listing['discounted_price'] ?? 0).toDouble();
    final available = listing['is_available'] == true;
    final qty = listing['quantity'] ?? 0;
    final isDraft = listing['is_draft'] == true;
    final isHotDeal = listing['is_hot_deal'] == true;
    final category = listing['category']?.toString() ?? '';
    final pickupStart = listing['pickup_start_time']?.toString() ?? '';
    final pickupEnd = listing['pickup_end_time']?.toString() ?? '';
    final imgUrl = _getMainImage(listing);

    return Builder(builder: (context) {
      return InkWell(
        onTap: () => _showListingDetail(context, listing),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: available ? DashColors.green : DashColors.grey, shape: BoxShape.circle)),
              const SizedBox(width: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: imgUrl != null && imgUrl.isNotEmpty
                    ? Image.network(imgUrl, width: 40, height: 40, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _placeholderImg(40))
                    : _placeholderImg(40),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      if (isHotDeal) ...[const SizedBox(width: 6), const Icon(Icons.local_fire_department, size: 14, color: DashColors.red)],
                      if (isDraft) ...[
                        const SizedBox(width: 6),
                        Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(color: DashColors.orange.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
                          child: const Text('Draft', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: DashColors.orange))),
                      ],
                    ]),
                    const SizedBox(height: 3),
                    Text([if (category.isNotEmpty) category, 'Qty: $qty', if (pickupStart.isNotEmpty || pickupEnd.isNotEmpty) _pickupWindowText(listing)].join(' · '),
                      style: const TextStyle(fontSize: 10, color: AppTheme.bodyGrey), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (original > 0 && original != discounted)
                  Text(dashMoney(original), style: const TextStyle(fontSize: 10, color: AppTheme.bodyGrey, decoration: TextDecoration.lineThrough)),
                Text(dashMoney(discounted), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: DashColors.green)),
              ]),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 18, color: AppTheme.bodyGrey),
            ],
          ),
        ),
      );
    });
  }

  // Gets the primary image URL for a listing.
  String? _getMainImage(Map<String, dynamic> listing) {
    if (listing['image_url'] != null && listing['image_url'].toString().isNotEmpty) return listing['image_url'].toString();
    if (listing['image_urls'] is List && (listing['image_urls'] as List).isNotEmpty) return listing['image_urls'][0].toString();
    return null;
  }

  // Collects all available image URLs for a listing.
  List<String> _getAllImages(Map<String, dynamic> listing) {
    final images = <String>[];
    if (listing['image_url'] != null && listing['image_url'].toString().isNotEmpty) images.add(listing['image_url'].toString());
    if (listing['image_urls'] is List) {
      for (final url in listing['image_urls']) {
        final s = url.toString();
        if (s.isNotEmpty && !images.contains(s)) images.add(s);
      }
    }
    return images;
  }

  // Builds a placeholder image when a listing image is unavailable.
  Widget _placeholderImg(double size) {
    return Container(width: size, height: size, decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
      child: Icon(Icons.fastfood_outlined, size: size * 0.45, color: Colors.grey));
  }

  // Opens a detailed view of the selected listing.
  void _showListingDetail(BuildContext context, Map<String, dynamic> listing) {
    final images = _getAllImages(listing);
    final desc = listing['description']?.toString() ?? '';
    final ingredients = listing['ingredients']?.toString() ?? '';
    final allergens = listing['allergens']?.toString() ?? '';
    final category = listing['category']?.toString() ?? '';
    final qty = listing['quantity']?.toString() ?? '';
    final available = listing['is_available'] == true;
    final isHotDeal = listing['is_hot_deal'] == true;
    final isDraft = listing['is_draft'] == true;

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

                  // All images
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

                  // Title
                  Text(listing['title'] ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.headingDark)),
                  const SizedBox(height: 10),

                  // Status chips
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _chip(available ? 'Available' : 'Unavailable', available ? Colors.green : Colors.orange),
                    if (category.isNotEmpty) _chip(category, AppTheme.seed),
                    if (qty.isNotEmpty) _chip('Qty: $qty', Colors.blue),
                    if (isHotDeal) _chip('Hot Deal', DashColors.red),
                    if (isDraft) _chip('Draft', DashColors.orange),
                  ]),
                  const SizedBox(height: 16),

                  // Pricing
                  Row(children: [
                    if (listing['discounted_price'] != null)
                      Text("\$${(listing['discounted_price'] as num).toStringAsFixed(2)}", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: DashColors.green)),
                    if (listing['original_price'] != null && listing['discounted_price'] != null) ...[
                      const SizedBox(width: 8),
                      Text("\$${(listing['original_price'] as num).toStringAsFixed(2)}", style: const TextStyle(fontSize: 14, color: AppTheme.bodyGrey, decoration: TextDecoration.lineThrough)),
                    ],
                  ]),
                  const SizedBox(height: 18),

                  // Description
                  if (desc.isNotEmpty) ...[
                    _sectionHeader('Description'),
                    const SizedBox(height: 6),
                    Text(desc, style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey, height: 1.5)),
                    const SizedBox(height: 16),
                  ],

                  // Ingredients
                  if (ingredients.isNotEmpty) ...[
                    _sectionHeader('Ingredients'),
                    const SizedBox(height: 6),
                    Text(ingredients, style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey, height: 1.5)),
                    const SizedBox(height: 16),
                  ],

                  // Allergens
                  if (allergens.isNotEmpty) ...[
                    _sectionHeader('Allergens'),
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

                  // Pickup window
                  if (listing['pickup_start_time'] != null || listing['pickup_end_time'] != null) ...[
                    _sectionHeader('Pickup Window'),
                    const SizedBox(height: 6),
                    Row(children: [
                      const Icon(Icons.access_time, size: 16, color: AppTheme.bodyGrey),
                      const SizedBox(width: 6),
                      Text(_pickupWindowText(listing), style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey)),
                    ]),
                    const SizedBox(height: 16),
                  ],

                  // Created date
                  if (listing['created_at'] != null) ...[
                    Row(children: [
                      const Icon(Icons.calendar_today_outlined, size: 14, color: AppTheme.bodyGrey),
                      const SizedBox(width: 6),
                      Text('Created: ${_fmtDate(listing['created_at'])}', style: const TextStyle(fontSize: 11, color: AppTheme.bodyGrey)),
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

  // Builds a heading for a listing detail section.
  Widget _sectionHeader(String title) {
    return Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.headingDark));
  }

  // Builds a label chip for listing details.
  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }

  // Formats a pickup time for display.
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

  //Written by Vincent Nguyen
  //Shows pickup end time if business doesn't set opening time, otherwise displays opening time and pickup end time
  String _pickupWindowText(Map<String, dynamic> listing) {
    final start = listing['pickup_start_time']?.toString() ?? '';
    final end = listing['pickup_end_time']?.toString() ?? '';
    if(start.isEmpty || start == end){
      return 'Pickup by ${_fmtTime(end)}';
    }
    return '${_fmtTime(start)} - ${_fmtTime(end)}';
  }

  // Formats a date for display.
  String _fmtDate(dynamic d) {
    if (d == null) return 'N/A';
    final dt = DateTime.tryParse(d.toString());
    if (dt == null) return 'N/A';
    return '${dt.month}/${dt.day}/${dt.year}';
  }
}
