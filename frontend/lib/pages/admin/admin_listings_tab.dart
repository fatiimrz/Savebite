import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';
import '../../widgets/close_form.dart';

// Displays all business listings with search, filters, sorting, and deletion.
class AdminListingsTab extends StatefulWidget {
  const AdminListingsTab({super.key});

  @override
  State<AdminListingsTab> createState() => _AdminListingsTabState();
}

enum _SortMode { newest, oldest, priceHigh, priceLow }

class _AdminListingsTabState extends State<AdminListingsTab> {
  bool _loading = true;

  // Grouped: business name → list of listings
  Map<String, List<Map<String, dynamic>>> _grouped = {};
  int _totalCount = 0;
  int _activeCount = 0;

  String _search = '';
  bool? _statusFilter; // null=all, true=active, false=inactive
  String? _bizFilter;
  _SortMode _sort = _SortMode.newest;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Loads listings grouped by business and calculates listing totals.
  Future<void> _load() async {
    setState(() => _loading = true);

    try {
      _grouped = await AdminService.getListingsGroupedByBusiness();

      _totalCount = 0;
      _activeCount = 0;

      for (final listings in _grouped.values) {
        _totalCount += listings.length;
        _activeCount +=
            listings.where((l) => l['is_available'] == true).length;
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }

    if (!mounted) return;
    setState(() => _loading = false);
  }

  // Returns grouped data after applying search + status filter + sort
  Map<String, List<Map<String, dynamic>>> get _filteredGrouped {
    final result = <String, List<Map<String, dynamic>>>{};

    for (final entry in _grouped.entries) {
      var listings = List<Map<String, dynamic>>.from(entry.value);

      // Search filter
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();

        listings = listings.where((l) {
          final title = (l['title'] ?? '').toString().toLowerCase();
          final desc = (l['description'] ?? '').toString().toLowerCase();
          final biz = (l['_biz_name'] ?? '').toString().toLowerCase();
          final loc = (l['_biz_location'] ?? '').toString().toLowerCase();

          return title.contains(q) ||
              desc.contains(q) ||
              biz.contains(q) ||
              loc.contains(q);
        }).toList();
      }

      // Status filter
      if (_statusFilter != null) {
        listings = listings
            .where((l) => (l['is_available'] == true) == _statusFilter)
            .toList();
      }

      // Business filter
      if (_bizFilter != null && entry.key != _bizFilter) {
        continue;
      }

      // Sort
      switch (_sort) {
        case _SortMode.newest:
          listings.sort(
            (a, b) => (b['created_at'] ?? '')
                .toString()
                .compareTo((a['created_at'] ?? '').toString()),
          );
          break;

        case _SortMode.oldest:
          listings.sort(
            (a, b) => (a['created_at'] ?? '')
                .toString()
                .compareTo((b['created_at'] ?? '').toString()),
          );
          break;

        case _SortMode.priceHigh:
          listings.sort(
            (a, b) => ((b['discounted_price'] ?? 0) as num).compareTo(
              (a['discounted_price'] ?? 0) as num,
            ),
          );
          break;

        case _SortMode.priceLow:
          listings.sort(
            (a, b) => ((a['discounted_price'] ?? 0) as num).compareTo(
              (b['discounted_price'] ?? 0) as num,
            ),
          );
          break;
      }

      if (listings.isNotEmpty) {
        result[entry.key] = listings;
      }
    }

    return result;
  }

  //Returns the number of listings matching the current filters.
  int get _filteredTotal {
    int c = 0;

    for (final l in _filteredGrouped.values) {
      c += l.length;
    }

    return c;
  }

  // Explains the meaning of active and inactive listing statuses.
  void _showStatusInfo() {
    // A small colored dot with a title, same colors as the chips.
    Widget statusTitle(Color color, String text) {
      return Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      );
    }

    // One line with a dot, and an optional bold label at the front.
    Widget bulletLine(String text, {String? label}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text.rich(
          TextSpan(
            style: const TextStyle(fontSize: 14, height: 1.4),
            children: [
              const TextSpan(text: '•  '),
              if (label != null)
                TextSpan(
                  text: '$label ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              TextSpan(text: text),
            ],
          ),
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Listing Status'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              statusTitle(Colors.green, 'Active'),
              const SizedBox(height: 8),
              const Text('Customers can:'),
              const SizedBox(height: 4),
              bulletLine('View the listing and its details.'),
              bulletLine('Reserve available items for pickup.'),
              const SizedBox(height: 18),
              statusTitle(Colors.orange, 'Inactive'),
              const SizedBox(height: 8),
              const Text(
                'Reservations are unavailable for any of these reasons:',
              ),
              const SizedBox(height: 4),
              bulletLine(
                '1 hour has passed since the pickup time.',
                label: 'Expired:',
              ),
              bulletLine(
                'No items remain.',
                label: 'Sold out:',
              ),
              bulletLine(
                'The business marked the listing as inactive.',
                label: 'Turned off:',
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  // Deleted a listing after the admin provided a reason.
  void _deleteListing(Map<String, dynamic> listing) async {
    final title = listing['title'] ?? 'this listing';
    final reasonController = TextEditingController();
    String? reasonError;
    final result = await showDialog<String>(
      context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setDialogState) => AlertDialog(
        title: CloseForm(
          title: 'Delete Listing',
          onClose: () => Navigator.pop(ctx),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to delete "$title"?'),
            const SizedBox(height: 14),
            const Text(
              'Reason for deletion:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Enter reason (required)...',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade400,
                ),
                errorText: reasonError,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () {
              final reason = reasonController.text.trim();
              if (reason.isEmpty) {
                setDialogState(() {
                  reasonError = 'Please enter a reason';
                });
              } else {
                Navigator.pop(ctx, reason);
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Delete'),
          ),
        ],
      )),
    );

    if (result == null || result.isEmpty) return;

    try {
      await AdminService.deleteListing(
        listing['listing_id'].toString(),
        reason: result,
      );

      await _load();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"$title" deleted'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  // Opens a dialog for filtering listings by business.
  Future<void> _showBusinessFilter() async {
    String query = '';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final businesses = _grouped.keys
                .where(
                  (name) =>
                      name.toLowerCase().contains(query.toLowerCase()),
                )
                .toList()
              ..sort();

            return AlertDialog(
              title: CloseForm(
                title: 'Filter by Business',
                onClose: () => Navigator.pop(dialogContext),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Search businesses...',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onChanged: (value) {
                        setDialogState(() => query = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          ListTile(
                            title: const Text('All Businesses'),
                            trailing: _bizFilter == null
                                ? Icon(
                                    Icons.check,
                                    color: AppTheme.seed,
                                  )
                                : null,
                            onTap: () {
                              setState(() => _bizFilter = null);
                              Navigator.pop(dialogContext);
                            },
                          ),
                          ...businesses.map(
                            (business) => ListTile(
                              title: Text(business),
                              trailing: _bizFilter == business
                                  ? Icon(
                                      Icons.check,
                                      color: AppTheme.seed,
                                    )
                                  : null,
                              onTap: () {
                                setState(() => _bizFilter = business);
                                Navigator.pop(dialogContext);
                              },
                            ),
                          ),
                          if (businesses.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('No businesses found.'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Builds the listings page, including its filters and business groups.
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_grouped.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.restaurant_menu,
              size: 64,
              color: AppTheme.bodyGrey.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              'No listings yet',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.bodyGrey,
              ),
            ),
          ],
        ),
      );
    }

    final filtered = _filteredGrouped;
    final filteredCount = _filteredTotal;
    final bizNames = filtered.keys.toList()..sort();

    // When sorted by business, it's already alpha; for other sorts, keep alpha

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // ── Search ──
          TextField(
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Search listings, businesses, locations...',
              hintStyle: TextStyle(
                fontSize: 13,
                color: AppTheme.bodyGrey,
              ),
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _search.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () => setState(() => _search = ''),
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 10,
              ),
              filled: true,
              fillColor: Colors.grey.shade50,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppTheme.seed),
              ),
            ),
            onChanged: (v) => setState(() => _search = v),
          ),

          const SizedBox(height: 12),

          // ── Interactive Stats ──
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatChip(
                label: 'Total',
                count: _totalCount,
                color: AppTheme.seed,
                selected: _statusFilter == null,
                onTap: () => setState(() => _statusFilter = null),
              ),
              _StatChip(
                label: 'Active',
                count: _activeCount,
                color: Colors.green,
                selected: _statusFilter == true,
                onTap: () => setState(() => _statusFilter = true),
              ),
              _StatChip(
                label: 'Inactive',
                count: _totalCount - _activeCount,
                color: Colors.orange,
                selected: _statusFilter == false,
                onTap: () => setState(() => _statusFilter = false),
              ),
              IconButton(
                onPressed: _showStatusInfo,
                icon: Icon(
                  Icons.info_outline,
                  size: 20,
                  color: AppTheme.bodyGrey,
                ),
                tooltip: 'Listing status info',
              ),
            ],
          ),

          const SizedBox(height: 12),

          // ── Business Filter + Info + Sort ──
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showBusinessFilter,
                  icon: const Icon(Icons.store_outlined, size: 18),
                  label: Text(
                    _bizFilter ?? 'All Businesses',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.bodyGrey,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Written by Jen - Status information button.
              IconButton(
                onPressed: _showStatusInfo,
                icon: Icon(
                  Icons.info_outline,
                  size: 18,
                  color: AppTheme.bodyGrey,
                ),
                tooltip: 'Status info',
                visualDensity: VisualDensity.compact,
              ),

              const SizedBox(width: 8),

            
              PopupMenuButton<_SortMode>(
                tooltip: 'Sort listings',
                onSelected: (value) => setState(() => _sort = value),
                itemBuilder: (_) => [
                  _sortMenuItem(_SortMode.newest, 'Newest First'),
                  _sortMenuItem(_SortMode.oldest, 'Oldest First'),
                  _sortMenuItem(
                    _SortMode.priceHigh,
                    'Price: High → Low',
                  ),
                  _sortMenuItem(
                    _SortMode.priceLow,
                    'Price: Low → High',
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sort,
                        size: 18,
                        color: AppTheme.bodyGrey,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Sort',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.bodyGrey,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),


          if (filteredCount != _totalCount)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '$filteredCount of $_totalCount listings',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.bodyGrey,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),

          const SizedBox(height: 14),

          // ── Empty state ──
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.filter_list_off,
                      size: 48,
                      color: Colors.grey.shade300,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No listings match',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppTheme.bodyGrey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _statusFilter = null;
                          _bizFilter = null;
                          _search = '';
                        });
                      },
                      child: const Text('Clear filters'),
                    ),
                  ],
                ),
              ),
            ),

          // ── Grouped by business ──
          ...bizNames.map((bizName) {
            final listings = filtered[bizName]!;
            final first = listings.first;
            final location =
                (first['_biz_location'] ?? '').toString();

            final activeHere = listings
                .where((l) => l['is_available'] == true)
                .length;

            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Business header ──
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.seed.withValues(alpha: 0.13),
                          AppTheme.seed.withValues(alpha: 0.04),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                      border: Border(
                        bottom: BorderSide(
                          color: AppTheme.seed.withValues(alpha: 0.18),
                          width: 1.5,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Builder(
                              builder: (_) {
                                final imgUrl =
                                    (first['_biz_profile_image'] ?? '')
                                        .toString();

                                if (imgUrl.isNotEmpty) {
                                  return CircleAvatar(
                                    radius: 20,
                                    backgroundImage: NetworkImage(imgUrl),
                                    backgroundColor:
                                        AppTheme.seed.withValues(alpha: 0.12),
                                  );
                                }

                                return Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppTheme.seed.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.store,
                                    size: 20,
                                    color: AppTheme.seed,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'BUSINESS',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.2,
                                      color: AppTheme.seed,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    bizName,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.headingDark,
                                    ),
                                  ),
                                  if (location.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.location_on,
                                            size: 13,
                                            color: AppTheme.bodyGrey,
                                          ),
                                          const SizedBox(width: 3),
                                          Expanded(
                                            child: Text(
                                              location,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: AppTheme.bodyGrey,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),

                            // Listing count badge
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${listings.length} listing${listings.length == 1 ? '' : 's'}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.seed,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 6),

                        // Active / inactive mini-bar
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$activeHere active',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.bodyGrey,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Colors.orange,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${listings.length - activeHere} inactive',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.bodyGrey,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ── Listings subheader ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    color: Colors.grey.shade100,
                    child: Text(
                      'LISTINGS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: AppTheme.bodyGrey,
                      ),
                    ),
                  ),

                  // ── Listing rows ──
                  ...listings.asMap().entries.map((entry) {
                    final i = entry.key;
                    final listing = entry.value;
                    final isLast = i == listings.length - 1;

                    return _ListingRow(
                      listing: listing,
                      showDivider: !isLast,
                      onTap: () => _showDetails(listing),
                      onDelete: () => _deleteListing(listing),
                    );
                  }),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
  //Builds a sort menu option
  PopupMenuItem<_SortMode> _sortMenuItem(
    _SortMode val,
    String label,
  ) {
    return PopupMenuItem(
      value: val,
      child: Row(
        children: [
          if (_sort == val)
            Icon(Icons.check, size: 16, color: AppTheme.seed)
          else
            const SizedBox(width: 16),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ),
    );
  }

  //Collects the listing's image URLs without duplicates
  List<String> _getAllImages(Map<String, dynamic> listing) {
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

  // Builds a status or category chip for the listing details.
  Widget _detailChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }

  // Displays the selected listing's details in a bottom sheet.
  void _showDetails(Map<String, dynamic> listing) {
    final images = _getAllImages(listing);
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75, maxChildSize: 0.92, minChildSize: 0.3, expand: false,

          builder: (ctx, sc) {
            final op = listing['original_price'];
            final dp = listing['discounted_price'];

            final disc = (op != null && dp != null && (op as num) > 0)
                ? ((1 - (dp as num) / (op as num)) * 100).round()
                : null;

            final bizName = listing['_biz_name'] ?? 'Unknown';
            final location =
                (listing['_biz_location'] ?? '').toString();

            return SingleChildScrollView(
              controller: sc,
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                    _detailChip(available ? 'Active' : 'Inactive', available ? Colors.green : Colors.orange),
                    if (category.isNotEmpty) _detailChip(category, AppTheme.seed),
                    if (qty.isNotEmpty) _detailChip('Qty: $qty', Colors.blue),
                    if (isHotDeal) _detailChip('Hot Deal', Colors.red),
                    if (isDraft) _detailChip('Draft', Colors.orange),
                  ]),
                  const SizedBox(height: 16),

                  // ── Pricing ──
                  Row(children: [
                    if (dp != null)
                      Text("\$${(dp as num).toStringAsFixed(2)}", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Color(0xFF34C759))),
                    if (op != null && dp != null) ...[
                      const SizedBox(width: 8),
                      Text("\$${(op as num).toStringAsFixed(2)}", style: const TextStyle(fontSize: 14, color: AppTheme.bodyGrey, decoration: TextDecoration.lineThrough)),
                    ],
                    if (disc != null) ...[
                      const SizedBox(width: 8),
                      Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                        child: Text('$disc% off', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.red))),
                    ],
                  ]),

                  const SizedBox(height: 20),

                  // ── Business info box ──
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.seed.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.seed.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Builder(builder: (_) {
                            final imgUrl = (listing['_biz_profile_image'] ?? '').toString();
                            if (imgUrl.isNotEmpty) {
                              return CircleAvatar(radius: 14, backgroundImage: NetworkImage(imgUrl), backgroundColor: AppTheme.seed.withValues(alpha: 0.12));
                            }
                            return Icon(Icons.store, size: 18, color: AppTheme.seed);
                          }),
                          const SizedBox(width: 8),
                          Expanded(child: Text(bizName.toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.headingDark))),
                        ]),

                        if (location.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on,
                                size: 16,
                                color: AppTheme.bodyGrey,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  location,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppTheme.bodyGrey,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),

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
                      Text(_pickupWindowText(listing), style: const TextStyle(fontSize: 13, color: AppTheme.bodyGrey)),
                    ]),
                    const SizedBox(height: 16),
                  ],

                  // ── Created date ──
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

  // Formats a time string for display in 12-hour format.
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

  // Formats a date string for display.
  String _fmtDate(dynamic d) {
    if (d == null) return 'N/A';

    final dt = DateTime.tryParse(d.toString());

    if (dt == null) return 'N/A';

    return '${dt.month}/${dt.day}/${dt.year}';
  }
}

// ═════════════════════════════════════
// Widgets
// ═════════════════════════════════════

class _StatChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _StatChip({
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.2)
              : color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.2),
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight:
                    selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single listing row inside its business group card
class _ListingRow extends StatelessWidget {
  final Map<String, dynamic> listing;
  final bool showDivider;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _ListingRow({
    required this.listing,
    required this.showDivider,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = listing['is_available'] == true;
    final op = listing['original_price'];
    final dp = listing['discounted_price'];

    final disc = (op != null && dp != null && (op as num) > 0)
        ? ((1 - (dp as num) / (op as num)) * 100).round()
        : null;

    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            child: Row(
              children: [
                // Status dot
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: isActive ? Colors.green : Colors.orange,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                // Listing image
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: (listing['image_url'] ?? listing['image_urls']?[0]) != null
                      ? Image.network(
                          (listing['image_url'] ?? listing['image_urls'][0]).toString(),
                          width: 44, height: 44, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 44, height: 44,
                            decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                            child: const Icon(Icons.fastfood_outlined, size: 20, color: Colors.grey),
                          ),
                        )
                      : Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.fastfood_outlined, size: 20, color: Colors.grey),
                        ),
                ),
                const SizedBox(width: 10),

                // Title + price
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing['title'] ?? '',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (dp != null)
                            Text(
                              '\$${(dp as num).toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.seed,
                              ),
                            ),
                          if (op != null && dp != null) ...[
                            const SizedBox(width: 5),
                            Text(
                              '\$${(op as num).toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.bodyGrey,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ],
                          if (disc != null) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '$disc%',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.red,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Qty badge
                if (listing['quantity'] != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Qty ${listing['quantity']}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.bodyGrey,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),

                const SizedBox(width: 4),

                // Delete
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.red,
                    size: 18,
                  ),
                  onPressed: onDelete,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  tooltip: 'Delete',
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: 33,
            color: Colors.grey.shade200,
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.bodyGrey,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}