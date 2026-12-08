
import 'package:flutter/material.dart';
import 'package:frontend/services/hot_deal_settings_service.dart';
import 'admin_hot_deals_analytics.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_service.dart';
import '../../widgets/close_form.dart';

// Allows admins to view Hot Deals and manage weekly Hot Deal settings.
class AdminHotDealsTab extends StatefulWidget {
  const AdminHotDealsTab({super.key});

  @override
  State<AdminHotDealsTab> createState() => _AdminHotDealsTabState();
}

class _AdminHotDealsTabState extends State<AdminHotDealsTab> {
  bool _loading = true;
  List<Map<String, dynamic>> _allListings = [];
  List<Map<String, dynamic>> _hotDeals = [];
  final TextEditingController _percentController = TextEditingController();
  final TextEditingController _maxController = TextEditingController();
  bool _savingSettings = false;

  @override
  void initState() {
    super.initState();
    _loadDeals();
  }

  @override
  void dispose() {
    _percentController.dispose();
    _maxController.dispose();
    super.dispose();
  }

  // Loads listings and weekly Hot Deal settings.
  Future<void> _loadDeals() async {
    setState(() => _loading = true);
    try {
      final listings = await AdminService.getAllListings();
      _allListings = listings;
      await HotDealSettings.load();
      _percentController.text = HotDealSettings.percentText;
      _maxController.text = HotDealSettings.maxPerWeek.toString();
      _categorizeListings();
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading deals: $e')),
        );
      }
    }
  }

  // Written by Vincent Nguyen 

  // Counts the listings marked as Hot Deals.
  void _categorizeListings() {
    _hotDeals = [];
    for (final listing in _allListings) {
      if (listing['is_hot_deal'] == true) {
        _hotDeals.add(listing);
      }
    }
  }

  // Written by Vincent Nguyen 

  // Opens the Hot Deal analytics page.
  void _openAnalyticsPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const AdminHotDealsAnalytics(),
      ),
    );
  }

  // Written by Vincent Nguyen 

  // Validates, confirms, and saves the weekly Hot Deal settings.
  Future<void> _saveSettings() async {
    final percent = double.tryParse(_percentController.text.trim());
    final max = int.tryParse(_maxController.text.trim());

    if (percent == null || percent < 1 || percent > 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Extra discount must be between 1% and 50%'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (max == null || max < 1 || max > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Hot Deals per week must be between 1 and 100'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: CloseForm(
          title: 'Save Hot Deal Settings?',
          onClose: () => Navigator.pop(context, false),
        ),
        content: Text(
          'Hot Deal discount this week: $percent%\n'
          'Hot Deals allowed per business this week: $max\n\n'
          'These settings will be locked until ${HotDealSettings.unlocksOnText}. '
          'You will not be able to change them again until next week.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.deepOrange,
            ),
            child: const Text('Save & Lock'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) {
      return;
    }

    setState(() => _savingSettings = true);
    final error = await HotDealSettings.save(percent, max);
    if (!mounted) {
      return;
    }

    setState(() {
      _savingSettings = false;
      _percentController.text = HotDealSettings.percentText;
      _maxController.text = HotDealSettings.maxPerWeek.toString();
    });

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error $error'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Hot Deal Settings saved. Locked until ${HotDealSettings.unlocksOnText}',
        ),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Written by Vincent Nguyen 
  // Edited by Vincent Nguyen

  // Builds the settings card for configuring weekly Hot Deal limits.
  Widget _buildHotDealSettingsCard() {
    final locked = HotDealSettings.lock;

    IconData statusIcon = Icons.lock_open;
    Color statusColor = Colors.green;
    String statusText =
        'You can set these once this week. Saving locks them until ${HotDealSettings.unlocksOnText}.';
    if (locked) {
      statusIcon = Icons.lock;
      statusColor = Colors.deepOrange;
      statusText = 'Locked until ${HotDealSettings.unlocksOnText}.';
    }

    VoidCallback? onSave;
    if (!locked && !_savingSettings) {
      onSave = _saveSettings;
    }

    Widget saveLabel = const Text(
      'Save & Lock',
      style: TextStyle(fontSize: 13),
    );
    if (_savingSettings) {
      saveLabel = const SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: Colors.white,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.deepOrange.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_fire_department,
                color: Colors.deepOrange,
                size: 20,
              ),
              const SizedBox(width: 6),
              Text(
                'Hot Deal Settings',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.headingDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'The extra discount businesses get when they mark a listing as a Hot Deal, '
            'and how many Hot Deals each business can use per week.',
            style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _percentController,
            enabled: !locked,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            decoration: InputDecoration(
              labelText: 'Hot Deal discount for this week',
              helperText:
                  'Extra % off customers get on every Hot Deal this week (1-50%)',
              helperMaxLines: 2,
              suffixText: '%',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _maxController,
            enabled: !locked,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Hot Deals allowed per business this week',
              helperText:
                  'How many listings each business can mark as a Hot Deal this week (1-100)',
              helperMaxLines: 2,
              suffixText: 'deals',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(statusIcon, size: 16, color: statusColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 12,
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: onSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: saveLabel,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _loadDeals,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Summary Cards ──
            Row(
              children: [
                _SummaryCard(
                  icon: Icons.local_fire_department,
                  label: 'Hot Deals',
                  value: '${_hotDeals.length}',
                  color: Colors.deepOrange,
                  onTap: _openAnalyticsPage,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildHotDealSettingsCard(),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// Edited by Vincent Nguyen 

// Displays a summary statistic that can optionally be tapped.
class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final List<Widget> children = [
      Icon(icon, color: color, size: 24),
      const SizedBox(height: 6),
      Text(
        value,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppTheme.headingDark,
        ),
      ),
      Text(
        label,
        style: TextStyle(fontSize: 11, color: AppTheme.bodyGrey),
      ),
    ];

    if (onTap != null) {
      children.add(const SizedBox(height: 4));
      children.add(
        Text(
          'Tap to see businesses',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );
    }

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: 14,
            horizontal: 10,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(children: children),
        ),
      ),
    );
  }
}
