import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';

final supabase = Supabase.instance.client;

// Displays the customer's saved food preferences.
class CustomerFoodPreferencesViewPage extends StatefulWidget {
  const CustomerFoodPreferencesViewPage({super.key});

  @override
  State<CustomerFoodPreferencesViewPage> createState() =>
      _CustomerFoodPreferencesViewPageState();
}

class _CustomerFoodPreferencesViewPageState
    extends State<CustomerFoodPreferencesViewPage> {
  bool _isLoading = true;

  double? _distance;
  double? _budget;
  List<String> _diets = [];
  List<String> _allergies = [];
  List<String> _categories = [];
  String? _location;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final firebaseUid = FirebaseAuth.instance.currentUser?.uid;

      if (firebaseUid == null) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        return;
      }

      final response = await supabase
          .from('customers')
          .select('customer_preferences_json, location')
          .eq('firebase_uid', firebaseUid)
          .maybeSingle();

      if (!mounted) return;

      if (response != null) {
        final preferencesJson =
            response['customer_preferences_json'] as Map<String, dynamic>?;

        setState(() {
          if (preferencesJson != null) {
            _distance = (preferencesJson['distance'] as num?)?.toDouble();
            _budget = (preferencesJson['budget'] as num?)?.toDouble();
            _diets = List<String>.from(
              (preferencesJson['diets'] as List<dynamic>?) ?? [],
            );
            _allergies = List<String>.from(
              (preferencesJson['allergies'] as List<dynamic>?) ?? [],
            );
            _categories = List<String>.from(
              (preferencesJson['categories'] as List<dynamic>?) ?? [],
            );
          }

          _location = response['location'] ?? '';
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading preferences: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final distanceValue = _distance?.round() ?? 0;
    final budgetValue = _budget?.round() ?? 0;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Food Preferences'),
        centerTitle: true,
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Your Preferences',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.headingDark,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Location
                        _buildSection('Location', _location ?? 'Not set'),

                        const SizedBox(height: 24),

                        // Distance
                        _buildSection(
                          'Distance',
                          _distance != null
                              ? '$distanceValue ${distanceValue == 1 ? 'mile' : 'miles'}'
                              : 'Not set',
                        ),

                        const SizedBox(height: 24),

                        // Budget
                        _buildSection(
                          'Max Budget',
                          _budget != null ? '\$$budgetValue' : 'Not set',
                        ),

                        const SizedBox(height: 24),

                        // Diets
                        _buildChipsSection('Dietary Preferences', _diets),

                        const SizedBox(height: 24),

                        // Allergies
                        _buildChipsSection('Allergies', _allergies),

                        const SizedBox(height: 24),

                        // Categories
                        _buildChipsSection('Favorite Categories', _categories),

                        const SizedBox(height: 36),

                        // Edit Button
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: FilledButton(
                            onPressed: () {
                              context.push('/preferences');
                              if (!mounted) return;

                              _loadPreferences();
                            },
                            child: const Text(
                              'Edit Preferences',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildSection(String title, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.headingDark,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.fieldBorder),
          ),
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              color: AppTheme.headingDark,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChipsSection(String title, List<String> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.headingDark,
          ),
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.fieldBorder),
            ),
            child: const Text(
              'Not set',
              style: TextStyle(fontSize: 14, color: AppTheme.bodyGrey),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items
                .map(
                  (item) => Chip(
                    label: Text(item),
                    backgroundColor: const Color(0xFFE8F3EC),
                    side: const BorderSide(color: AppTheme.seed),
                    labelStyle: const TextStyle(
                      color: AppTheme.seed,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                )
                .toList(),
          ),
      ],
    );
  }
}
