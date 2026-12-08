import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../services/customer_tier_settings.dart';
import '../../../theme/app_theme.dart';

// Opens the customer tier settings dialog
// Returns true when the updated settings are successfully saved.
Future<bool> showCustomerTierSettings(BuildContext context) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => const _TierSettingsDialog(),
  );

  return saved == true;
}

//  Displays the dialog used by admins to adjust customer tier requirements.
class _TierSettingsDialog extends StatefulWidget {
  const _TierSettingsDialog();

  @override
  State<_TierSettingsDialog> createState() => _TierSettingsDialogState();
}

class _TierSettingsDialogState extends State<_TierSettingsDialog> {
  //Current tier requirements. Changes are saved only when Save is pressed.
  int _returning = CustomerTierSettings.returningMin;
  int _frequent = CustomerTierSettings.frequentMin;

  bool _saving = false;
  String? _saveError;

  // Colors used for each customer tier in the preview.
  static const _newColor = Color(0xFF3F7D5C);
  static const _returningColor = Color(0xFF8E6BBF);
  static const _frequentColor = Color(0xFFB8895A);

  // Updates the Returning threshold and keeps Frequent above it.
  void _changeReturning(int change) {
    setState(() {
      _returning += change;

      if (_returning < 2) {
        _returning = 2;
      }

      if (_frequent <= _returning) {
        _frequent = _returning + 1;
      }
    });
  }

  // Updates the Frequent threshold while keeping it above Returning.
  void _changeFrequent(int change) {
    setState(() {
      _frequent += change;

      if (_frequent <= _returning) {
        _frequent = _returning + 1;
      }
    });
  }

  // Saves the updated tier requirements using the admins email.
  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saveError = null;
    });

    final email = FirebaseAuth.instance.currentUser?.email ?? '';

    final error = await CustomerTierSettings.save(
      adminEmail: email,
      returning: _returning,
      frequent: _frequent,
    );

    if (!mounted) return;

    // Keep the dialog open and display the error if saving fails.
    if (error != null) {
      setState(() {
        _saving = false;
        _saveError = error;
      });
      return;
    }

    Navigator.pop(context, true);
  }

  // Builds a button used to increase or decrease a tier requirement.
  Widget _stepButton(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xFFEDEBE6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: AppTheme.headingDark),
      ),
    );
  }

  // Builds a settings row with a title, description, and adjustment buttons.
  Widget _settingRow({
    required String title,
    required String subtitle,
    required int value,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.headingDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
              ),
            ],
          ),
        ),
        _stepButton(Icons.chevron_left, onMinus),
        SizedBox(
          width: 44,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppTheme.headingDark,
            ),
          ),
        ),
        _stepButton(Icons.chevron_right, onPlus),
      ],
    );
  }

  // Displays a customer tier and its completed-order range in the preview.
  Widget _previewLine(String name, String range, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Text(name, style: const TextStyle(fontSize: 14)),
          const Spacer(),
          Text(
            range,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppTheme.headingDark,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFFFFFDF8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Dialog title and close button.
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Customer tiers',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.headingDark,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: _saving ? null : () => Navigator.pop(context, false),
                  icon: const Icon(Icons.close, color: AppTheme.bodyGrey),
                ),
              ],
            ),
            const SizedBox(height: 16),

            _settingRow(
              title: 'Returning',
              subtitle: 'Becomes a repeat customer',
              value: _returning,
              onMinus: () => _changeReturning(-1),
              onPlus: () => _changeReturning(1),
            ),
            const Divider(height: 24),
            _settingRow(
              title: 'Frequent',
              subtitle: 'Becomes a regular customer',
              value: _frequent,
              onMinus: () => _changeFrequent(-1),
              onPlus: () => _changeFrequent(1),
            ),
            const SizedBox(height: 16),

            // Displays the order ranges for each customer tier.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF1EFEA),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'TIER PREVIEW · COMPLETED ORDERS',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1,
                      color: AppTheme.bodyGrey,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _previewLine(
                    'New',
                    '0–${_returning - 1}',
                    _newColor,
                  ),
                  _previewLine(
                    'Returning',
                    '$_returning–${_frequent - 1}',
                    _returningColor,
                  ),
                  _previewLine(
                    'Frequent',
                    '$_frequent+',
                    _frequentColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            const Text(
              'Counts completed orders from all businesses. '
              'Cancelled orders and no-shows are excluded.',
              style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
            ),

            if (_saveError != null) ...[
              const SizedBox(height: 10),
              Text(
                _saveError!,
                style: const TextStyle(fontSize: 12, color: Colors.red),
              ),
            ],

            const SizedBox(height: 18),
            // Save button with a loading indicator while saving.
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 52),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Save changes',
                        maxLines: 1,
                        softWrap: false,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
