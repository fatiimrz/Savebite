import '../services/allergy_service.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/update_customer_preferences.dart';
import '../theme/app_theme.dart';
import '../services/category_service.dart';

import 'package:google_places_flutter/google_places_flutter.dart';
import 'package:google_places_flutter/model/prediction.dart';

import '../widgets/close_form.dart';

final supabase = Supabase.instance.client;

class CustomerPreferencesPage extends StatefulWidget {
  const CustomerPreferencesPage({super.key});

  @override
  State<CustomerPreferencesPage> createState() =>
      _CustomerPreferencesPageState();
}

// Edited by Vincent Nguyen
// added _loadPreferences() to load the saved preferences
//from supabase and display them on the customer preference page
class _CustomerPreferencesPageState extends State<CustomerPreferencesPage> {
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    CategoryService.getCategories().then((_) {
      if (mounted) setState(() {});
    });
  }

  // Edited by Vincent Nguyen , added longitude and latitude

  Future<void> _loadPreferences() async {
    try {
      final firebaseUID = FirebaseAuth.instance.currentUser?.uid;

      if (firebaseUID == null) {
        return;
      }

      final response = await supabase
          .from('customers')
          .select('location, latitude, longitude, customer_preferences_json')
          .eq('firebase_uid', firebaseUID)
          .maybeSingle();

      if (!mounted) {
        return;
      }

      if (response != null) {
        setState(() {
          if (response['location'] != null) {
            selectedLocation = response['location'].toString();
            selectedLatitude = (response['latitude'] as num?)?.toDouble();
            selectedLongitude = (response['longitude'] as num?)?.toDouble();
          }

          final preferences =
              response['customer_preferences_json'] as Map<String, dynamic>?;

          if (preferences != null) {
            distance = (preferences['distance'] as num?)?.toDouble() ?? 10;

            // Written by Nahyun: load saved budget
            if (preferences.containsKey('budget_min') ||
                preferences.containsKey('budget_max')) {
              final savedMin =
                  (preferences['budget_min'] as num?)?.toDouble() ?? 0;
              final savedMax =
                  (preferences['budget_max'] as num?)?.toDouble() ?? 50;

              budgetValues = RangeValues(savedMin, savedMax);
              budgetChip = budgetChipFor(savedMin, savedMax);

              if (preferences['budget_max_exclusive'] != true &&
                  budgetChip.startsWith('under')) {
                budgetChip = '';
              }
            }

            final savedDiets = preferences['diets'] as List<dynamic>?;
            if (savedDiets != null) {
              diets.addAll(savedDiets.map((item) => item.toString()));
            }

            final savedAllergies = preferences['allergies'] as List<dynamic>?;
            if (savedAllergies != null) {
              allergies.addAll(savedAllergies.map((item) => item.toString()));
            }

            final savedCategories = preferences['categories'] as List<dynamic>?;
            if (savedCategories != null) {
              final defaultCategories = CategoryService.categories;

              for (var item in savedCategories) {
                final categoriesStr = item.toString();
                categories.add(categoriesStr);

                if (!defaultCategories.contains(categoriesStr) &&
                    !customCategories.contains(categoriesStr)) {
                  customCategories.add(categoriesStr);
                }
              }
            }
          }
        });
      }
    } catch (error) {
      print('Error $error');
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  double distance = 10;

  // Budget preference.
  // Written by Jen: Allow customers to type their choose range of item budget.
  // Written by Nahyun: slider 0 to 50 (50 = no upper limit) and quick chips.
  RangeValues budgetValues = const RangeValues(0, 50);
  String budgetChip = 'any';

  final List<String> budgetChipIds = ['under10', 'under20', 'under30', 'any'];

  final Map<String, String> budgetChipLabels = {
    'under10': 'Under \$10',
    'under20': 'Under \$20',
    'under30': 'Under \$30',
    'any': 'Any',
  };

  final Map<String, double> budgetChipEnds = {
    'under10': 10,
    'under20': 20,
    'under30': 30,
    'any': 50,
  };

  // Returns the chip that matches the slider, or '' if none.
  String budgetChipFor(double start, double end) {
    final s = start.round();
    final e = end.round();

    if (s == 0 && e == 50) return 'any';
    if (s == 0 && e == 10) return 'under10';
    if (s == 0 && e == 20) return 'under20';
    if (s == 0 && e == 30) return 'under30';

    return '';
  }

  // Text shown next to the Budget title.
  String budgetLabel() {
    if (budgetChip.isNotEmpty) {
      return budgetChipLabels[budgetChip]!;
    }

    final start = budgetValues.start.round();
    final end = budgetValues.end.round();

    if (end >= 50) {
      return '\$$start+';
    }

    return '\$$start–\$$end';
  }

  // null means no limit when saved.
  double? budgetSaveMin() {
    if (budgetChip == 'any') return null;

    final start = budgetValues.start.round();

    return start > 0 ? start.toDouble() : null;
  }

  double? budgetSaveMax() {
    if (budgetChip == 'any') return null;

    final end = budgetValues.end.round();

    return end >= 50 ? null : end.toDouble();
  }

  // One quick chip button.
  Widget budgetChipButton(String id) {
    final picked = budgetChip == id;

    return GestureDetector(
      onTap: () {
        setState(() {
          budgetChip = id;
          budgetValues = RangeValues(0, budgetChipEnds[id]!);
        });
      },
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: picked ? const Color(0xFFEAF2EC) : const Color(0xFFF2F2F0),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          budgetChipLabels[id]!,
          style: TextStyle(
            fontSize: 13,
            fontWeight: picked ? FontWeight.w700 : FontWeight.w500,
            color: picked ? AppTheme.seed : AppTheme.bodyGrey,
          ),
        ),
      ),
    );
  }

  String selectedLocation = '';
  double? selectedLatitude;
  double? selectedLongitude;

  final Set<String> diets = <String>{};
  final Set<String> allergies = <String>{};
  final Set<String> categories = <String>{};

  final List<String> customCategories = <String>[];

  // Major food allergens used for the prototype.
  // Customers select from this predefined list instead of
  // entering custom allergy names.
  final List<String> majorAllergens = [
    'Milk',
    'Eggs',
    'Fish',
    'Crustacean Shellfish',
    'Tree Nuts',
    'Peanuts',
    'Wheat',
    'Soybeans',
    'Sesame',
  ];

  void _toggle(Set<String> values, String value) {
    setState(() {
      if (values.contains(value)) {
        values.remove(value);
      } else {
        values.add(value);
      }
    });
  }

  // Location picker
  // Edited by Vincent Nguyen
  // Formated showLocationPicker similar to Business Registration
  // Prediction will autofill the fields and we will gather their latitude and longitude
  void _showLocationPicker() async {
    final _address = TextEditingController();
    final _city = TextEditingController();
    final _state = TextEditingController();
    final _zipcode = TextEditingController();
    String pickedStreet = '';
    double? latitude;
    double? longitude;
    String? errorMessage;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialongState) {
            return AlertDialog(
              title: CloseForm(
                title: 'Your Location',
                onClose: () => Navigator.pop(dialogContext),
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GooglePlaceAutoCompleteTextField(
                        textEditingController: _address,
                        googleAPIKey: "AIzaSyAUxjBPwushYeag80z1uiO1FK75XzKSiOE",
                        boxDecoration: const BoxDecoration(),
                        inputDecoration: const InputDecoration(
                          labelText: '123 Main Street',
                          prefixIcon: Icon(Icons.location_on_outlined),
                        ),
                        debounceTime: 500,
                        isLatLngRequired: true,
                        getPlaceDetailWithLatLng: (Prediction prediction) {
                          latitude = double.tryParse(prediction.lat ?? '');
                          longitude = double.tryParse(prediction.lng ?? '');
                          pickedStreet = _address.text.trim();
                        },
                        itemClick: (Prediction prediction) {
                          // Reused from business Registration
                          final description = prediction.description ?? '';
                          final addressParts = description.split(',');
                          if (addressParts.isNotEmpty) {
                            _address.text = addressParts[0].trim();
                          }
                          if (addressParts.length >= 3) {
                            _city.text = addressParts[1].trim();
                            int stateZipIndex;
                            if (addressParts.length >= 4) {
                              stateZipIndex = addressParts.length - 2;
                            } else {
                              stateZipIndex = 2;
                            }
                            final stateZip = addressParts[stateZipIndex]
                                .trim()
                                .split(' ');
                            if (stateZip.isNotEmpty) {
                              _state.text = stateZip[0].trim();
                            }
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _city,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'City',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _state,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                labelText: 'State',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _zipcode,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Zip code',
                        ),
                      ),
                      if (errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: () {
                    if (latitude == null ||
                        longitude == null ||
                        _address.text.trim() != pickedStreet) {
                      setDialongState(
                        () => errorMessage =
                            'Please choose your address from drop down menu',
                      );
                      return;
                    }
                    if (_city.text.trim().isEmpty ||
                        _state.text.trim().isEmpty ||
                        _zipcode.text.trim().isEmpty) {
                      setDialongState(
                        () => errorMessage =
                            'Please fill in city, state, and zip',
                      );
                      return;
                    }
                    Navigator.pop(dialogContext, true);
                  },
                  child: const Text('Use this location'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }
    final fullLocation =
        '${_address.text.trim()}, ${_city.text.trim()}, ${_state.text.trim()} ${_zipcode.text.trim()}'; //Reused from business registration screen

    setState(() {
      selectedLocation = fullLocation;
      selectedLatitude = latitude;
      selectedLongitude = longitude;
    });
  }

  // ---------------------------------------------------------
  // ALLERGIES — ADD / REMOVE
  // ---------------------------------------------------------

  // Written by Nahyun: Allow custom allergy input with keyboard spell check.
  // Edited by Jen
  // ALLERGIES — ADD / REMOVE
  Future<void> _showAddAllergyDialog() async {
    String allergyInput = '';
    String? errorMessage;

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: CloseForm(
                title: 'Add Allergy',
                onClose: () => Navigator.pop(dialogContext),
              ),
              scrollable: true,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Search for an allergy or enter a custom one.',
                    style: TextStyle(fontSize: 13, color: AppTheme.bodyGrey),
                  ),
                  const SizedBox(height: 16),

                  Autocomplete<String>(
                    optionsBuilder: (textEditingValue) {
                      final query = AllergyService.normalize(
                        textEditingValue.text,
                      );

                      if (query.isEmpty) {
                        return const Iterable<String>.empty();
                      }

                      return AllergyService.suggestions.where(
                        (option) =>
                            AllergyService.normalize(option).contains(query),
                      );
                    },
                    displayStringForOption: (option) => option,
                    onSelected: (selection) {
                      allergyInput = selection;

                      setDialogState(() {
                        errorMessage = null;
                      });
                    },
                    fieldViewBuilder:
                        (
                          context,
                          textEditingController,
                          focusNode,
                          onFieldSubmitted,
                        ) {
                          return TextField(
                            controller: textEditingController,
                            focusNode: focusNode,
                            autofocus: true,
                            autocorrect: true,
                            enableSuggestions: true,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.done,
                            decoration: const InputDecoration(
                              labelText: 'Allergy',
                              hintText: 'e.g. Dairy or Strawberry',
                              prefixIcon: Icon(Icons.search),
                            ),
                            onChanged: (value) {
                              allergyInput = value;

                              if (errorMessage != null) {
                                setDialogState(() {
                                  errorMessage = null;
                                });
                              }
                            },
                            onSubmitted: (_) {
                              allergyInput = textEditingController.text;
                              onFieldSubmitted();
                            },
                          );
                        },
                  ),

                  if (errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      errorMessage!,
                      style: const TextStyle(color: Colors.red, fontSize: 13),
                    ),
                  ],
                ],
              ),
              actions: [
                FilledButton(
                  onPressed: () {
                    final input = allergyInput.trim().replaceAll(
                      RegExp(r'\s+'),
                      ' ',
                    );

                    if (input.isEmpty) {
                      setDialogState(() {
                        errorMessage = 'Please select or enter an allergy.';
                      });
                      return;
                    }

                    final normalizedInput = AllergyService.normalize(input);

                    final alreadyExists = allergies.any(
                      (item) =>
                          AllergyService.canonicalize(item) ==
                          AllergyService.canonicalize(input),
                    );

                    if (alreadyExists) {
                      setDialogState(() {
                        errorMessage = 'This allergy is already selected.';
                      });
                      return;
                    }

                    final matchingSuggestion = AllergyService.suggestions.where(
                      (item) =>
                          AllergyService.normalize(item) == normalizedInput,
                    );

                    final allergyName = matchingSuggestion.isNotEmpty
                        ? matchingSuggestion.first
                        : input;

                    Navigator.pop(dialogContext, allergyName);
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null || !mounted) {
      return;
    }

    setState(() {
      allergies.add(result);
    });
  }

  // Written by Nahyun: Remove custom allergies using the X button.
  void _removeCustomAllergy(String allergy) {
    setState(() {
      allergies.remove(allergy);
    });
  }

  // ---------------------------------------------------------
  // FAVORITE CATEGORIES
  // ---------------------------------------------------------
  // Edited by Vincent Nguyen
  // disposed of controller.dispose()
  Future<void> _showAddCategoryDialog() async {
    final controller = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: CloseForm(
            title: 'Add Favorite Category',
            onClose: () => Navigator.pop(dialogContext),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(hintText: 'Example: Asian Food'),
            onSubmitted: (_) {
              _addCustomCategory(controller.text, dialogContext);
            },
          ),
          actions: [
            FilledButton(
              onPressed: () {
                _addCustomCategory(controller.text, dialogContext);
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  void _addCustomCategory(String input, BuildContext dialogContext) {
    final category = input.trim();

    if (category.isEmpty) {
      return;
    }

    final allCategories = <String>[
      ...CategoryService.categories,
      ...customCategories,
    ];

    final alreadyExists = allCategories.any(
      (item) => item.toLowerCase() == category.toLowerCase(),
    );

    if (!alreadyExists) {
      setState(() {
        customCategories.add(category);
        categories.add(category);
      });
    }

    Navigator.pop(dialogContext);
  }

  void _removeCustomCategory(String category) {
    setState(() {
      customCategories.remove(category);
      categories.remove(category);
    });
  }

  // ---------------------------------------------------------
  // SAVE
  // ---------------------------------------------------------
  // Edited by Vincent Nguyen
  // Updated to use Firebase UID
  // Edited by Vincent Nguyen , to include longitude and latitude
  Future<void> _save() async {
    final firebaseUid = FirebaseAuth.instance.currentUser?.uid;

    if (firebaseUid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Not logged in!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final Map<String, dynamic> preferences = {
      'distance': distance,
      'budget_min': budgetSaveMin(),
      'budget_max': budgetSaveMax(),
      'budget':
          budgetSaveMax(), // Written by Nahyun: old key, food pref view uses it
      'budget_max_exclusive': budgetChip.startsWith('under'),
      'diets': diets.toList(),
      'allergies': allergies.toList(),
      'categories': categories.toList(),
    };

    await updateCustomerPreferences(
      context,
      firebaseUid,
      selectedLocation,
      selectedLatitude,
      selectedLongitude,
      preferences,
    );
  }

  @override
  Widget build(BuildContext context) {
    final distanceValue = distance.round();

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Preferences'),
        centerTitle: true,
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Personalize your experience',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.headingDark,
                    ),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'Choose your preferences so we can show you better food options.',
                    style: TextStyle(fontSize: 14, color: AppTheme.bodyGrey),
                  ),

                  const SizedBox(height: 32),

                  // ------------------------------------------------
                  // LOCATION
                  // ------------------------------------------------
                  const Text(
                    'Location',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.headingDark,
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Selected location
                  InkWell(
                    onTap: _showLocationPicker,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.fieldBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            color: AppTheme.seed,
                            size: 21,
                          ),

                          const SizedBox(width: 10),

                          Expanded(
                            child: Text(
                              selectedLocation,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.headingDark,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),

                          const Text(
                            'Change',
                            style: TextStyle(
                              color: AppTheme.seed,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),

                          const SizedBox(width: 2),

                          const Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: AppTheme.seed,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ------------------------------------------------
                  // DISTANCE
                  // ------------------------------------------------
                  Text(
                    'Show food within $distanceValue '
                    '${distanceValue == 1 ? 'mile' : 'miles'} of',
                    style: const TextStyle(
                      color: AppTheme.bodyGrey,
                      fontSize: 13,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    selectedLocation,
                    style: const TextStyle(
                      color: AppTheme.headingDark,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 10),

                  Slider(
                    value: distance,
                    min: 1,
                    max: 50,
                    divisions: 49,
                    label:
                        '$distanceValue ${distanceValue == 1 ? 'mile' : 'miles'}',
                    onChanged: (value) {
                      setState(() {
                        distance = value;
                      });
                    },
                  ),

                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '1 mile',
                          style: TextStyle(
                            color: AppTheme.bodyGrey,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          '50 miles',
                          style: TextStyle(
                            color: AppTheme.bodyGrey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  // ------------------------------------------------
                  // BUDGET
                  // ------------------------------------------------
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.fieldBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Written by Nahyun: Title on the left, current amount on the right.
                        Row(
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Budget',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.headingDark,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Per item',
                                    style: TextStyle(
                                      color: AppTheme.bodyGrey,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              budgetLabel(),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.seed,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 8),

                        // Written by Nahyun: Slider. Moving it picks a range, and the chips follow.
                        RangeSlider(
                          min: 0,
                          max: 50,
                          divisions: 50,
                          values: budgetValues,
                          onChanged: (values) {
                            setState(() {
                              budgetValues = values;
                              budgetChip = budgetChipFor(
                                values.start,
                                values.end,
                              );
                            });
                          },
                        ),

                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '\$0',
                                style: TextStyle(
                                  color: AppTheme.bodyGrey,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                '\$50+',
                                style: TextStyle(
                                  color: AppTheme.bodyGrey,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 10),

                        // Written by Nahyun: Chips in one row, same width. Narrow screens scroll sideways.
                        LayoutBuilder(
                          builder: (context, constraints) {
                            // Four chips fit if each has 72px and there are 6px gaps.
                            final fits = constraints.maxWidth >= 4 * 72 + 3 * 6;

                            if (fits) {
                              return Row(
                                children: [
                                  for (
                                    int i = 0;
                                    i < budgetChipIds.length;
                                    i++
                                  ) ...[
                                    if (i > 0) const SizedBox(width: 6),
                                    Expanded(
                                      child: budgetChipButton(budgetChipIds[i]),
                                    ),
                                  ],
                                ],
                              );
                            }

                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (
                                    int i = 0;
                                    i < budgetChipIds.length;
                                    i++
                                  ) ...[
                                    if (i > 0) const SizedBox(width: 6),
                                    SizedBox(
                                      width: 84,
                                      child: budgetChipButton(budgetChipIds[i]),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  // ------------------------------------------------

                  // DIETARY PREFERENCES
                  // ------------------------------------------------
                  const Text(
                    'Dietary Preferences',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.headingDark,
                    ),
                  ),

                  const SizedBox(height: 6),

                  const Text(
                    'Select any that apply to you.',
                    style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
                  ),

                  const SizedBox(height: 12),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ['Vegetarian', 'Vegan', 'Halal'].map((item) {
                      return FilterChip(
                        label: Text(item),
                        selected: diets.contains(item),
                        onSelected: (_) {
                          _toggle(diets, item);
                        },
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 28),

                  // ------------------------------------------------
                  // ALLERGIES
                  // ------------------------------------------------
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F6F1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppTheme.seed.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.health_and_safety_outlined,
                              color: AppTheme.seed,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Food Allergies',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.headingDark,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 8),

                        const Text(
                          'Select any ingredients you are allergic to. '
                          'We will use this information to help identify food listings '
                          'that may not be safe for you.',
                          style: TextStyle(
                            color: AppTheme.bodyGrey,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),

                        const SizedBox(height: 16),

                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ...majorAllergens.map((item) {
                              return FilterChip(
                                label: Text(item),
                                selected: allergies.contains(item),
                                onSelected: (_) {
                                  _toggle(allergies, item);
                                },
                              );
                            }),

                            ...allergies
                                .where((item) => !majorAllergens.contains(item))
                                .map((item) {
                                  return InputChip(
                                    label: Text(item),
                                    selected: true,
                                    onDeleted: () {
                                      _removeCustomAllergy(item);
                                    },
                                  );
                                }),

                            ActionChip(
                              avatar: const Icon(Icons.add, size: 18),
                              label: const Text('Add Allergy'),
                              onPressed: _showAddAllergyDialog,
                            ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: AppTheme.bodyGrey,
                            ),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'You can search for suggested allergens or enter '
                                'another food allergy using Add Allergy.',
                                style: TextStyle(
                                  color: AppTheme.bodyGrey,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ------------------------------------------------
                  // FAVORITE CATEGORIES
                  // ------------------------------------------------
                  const Text(
                    'Favorite Categories',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.headingDark,
                    ),
                  ),

                  const SizedBox(height: 6),

                  const Text(
                    'Choose food categories you are interested in.',
                    style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
                  ),

                  const SizedBox(height: 12),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ...CategoryService.categories.map((item) {
                        return FilterChip(
                          label: Text(item),
                          selected: categories.contains(item),
                          onSelected: (_) {
                            _toggle(categories, item);
                          },
                        );
                      }),
                    ],
                  ),

                  const SizedBox(height: 36),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isLoading ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.seed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Save Preferences',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
