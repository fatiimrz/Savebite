import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../data/user_store.dart';
import '../models/app_user.dart';
import '../utils/validators.dart';
import '../widgets/app_card.dart';
import '../widgets/password_field.dart';
import 'package:google_places_flutter/google_places_flutter.dart';
import 'package:google_places_flutter/model/prediction.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

// Registration form for business accounts.
class BusinessRegistrationScreen extends StatefulWidget {
  const BusinessRegistrationScreen({super.key});

  @override
  State<BusinessRegistrationScreen> createState() =>
      _BusinessRegistrationScreenState();
}

//Edited by Vincent Nguyen 
class _BusinessRegistrationScreenState
    extends State<BusinessRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _zip = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  // Kept in State so the Places field doesn't lose focus on every rebuild
  final _addressFocus = FocusNode();
  double? _latitude;
  double? _longitude;

  final Map<String, Map<String, String>> _businessHours = {};

  static const Map<String, String> _dayNames = {
    'mon': 'Monday',
    'tue': 'Tuesday',
    'wed': 'Wednesday',
    'thu': 'Thursday',
    'fri': 'Friday',
    'sat': 'Saturday',
    'sun': 'Sunday',
  };


  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
    _confirm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _addressFocus.dispose();
    _title.dispose();
    _address.dispose();
    _city.dispose();
    _state.dispose();
    _zip.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _passwordsMatch =>
      _confirm.text.isEmpty || _password.text == _confirm.text;

    Future<void> _selectBusinessTime(
    String day,
    String timeType,
  ) async {
    final currentTime = _businessHours[day]?[timeType] ?? '09:00:00';
    final parts = currentTime.split(':');

    final initialTime = TimeOfDay(
      hour: int.parse(parts[0]),
      minute: int.parse(parts[1]),
    );

    final selectedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );

    if (selectedTime == null || !mounted) return;

    final formattedTime =
        '${selectedTime.hour.toString().padLeft(2, '0')}:'
        '${selectedTime.minute.toString().padLeft(2, '0')}:00';

    final updatedHours = Map<String, String>.from(
      _businessHours[day]!,
    );

    updatedHours[timeType] = formattedTime;

    final openParts = (timeType == 'open'
            ? formattedTime
            : updatedHours['open']!)
        .split(':');
    final closeParts = (timeType == 'close'
            ? formattedTime
            : updatedHours['close']!)
        .split(':');

    final openMinutes =
        int.parse(openParts[0]) * 60 + int.parse(openParts[1]);
    final closeMinutes =
        int.parse(closeParts[0]) * 60 + int.parse(closeParts[1]);

    if (closeMinutes <= openMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Closing time must be later than opening time.'),
        ),
      );
      return;
    }

    setState(() {
      _businessHours[day] = updatedHours;
    });
  }

  Widget _buildBusinessHoursSection() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Business Hours',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Select the days your business is open and set your hours.',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.bodyGrey,
            ),
          ),
          const SizedBox(height: 12),
          ..._dayNames.entries.map((entry) {
            final day = entry.key;
            final isOpen = _businessHours.containsKey(day);

            return Column(
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.value),
                  value: isOpen,
                  activeColor: AppTheme.seed,
                  onChanged: (value) {
                    setState(() {
                      if (value == true) {
                        _businessHours[day] = {
                          'open': '09:00:00',
                          'close': '17:00:00',
                        };
                      } else {
                        _businessHours.remove(day);
                      }
                    });
                  },
                ),
                if (isOpen)
                  Padding(
                    padding: const EdgeInsets.only(
                      left: 16,
                      right: 16,
                      bottom: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () =>
                                _selectBusinessTime(day, 'open'),
                            child: Text(
                              'Open: ${_formatBusinessTime(_businessHours[day]!['open']!)}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () =>
                                _selectBusinessTime(day, 'close'),
                            child: Text(
                              'Close: ${_formatBusinessTime(_businessHours[day]!['close']!)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }

  String _formatBusinessTime(String time) {
    final parts = time.split(':');
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);

    return TimeOfDay(hour: hour, minute: minute).format(context);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_password.text != _confirm.text) return; // inline message already visible

    try {
      final credential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );

      await credential.user?.updateDisplayName('store_owner');
      await credential.user?.sendEmailVerification();

      final fullLocation =
          '${_address.text.trim()}, ${_city.text.trim()}, ${_state.text.trim()} ${_zip.text.trim()}';

      // Save the Firebase business user in Supabase
      await supabase.from('businesses').insert({
        'firebase_uid': credential.user!.uid,
        'email': _email.text.trim(),
        'role': 'store_owner',
        'business_name': _title.text.trim(),
        'location': fullLocation,
        'phone_number': _phone.text.trim(),
        'latitude': _latitude,
        'longitude': _longitude,
        'business_hours': _businessHours,
        'is_approved': false,
      });

      final user = BusinessUser(
        title: _title.text.trim(),
        location: fullLocation,
        phone: _phone.text.trim(),
        email: _email.text.trim(),
      );

      UserStore.addBusiness(user);

      if (!mounted) return;

      context.go(
        '/confirm-email?email=${Uri.encodeComponent(user.email)}&role=business',
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message;

      switch (e.code) {
        case 'email-already-in-use':
          message = 'An account already exists with this email.';
          break;
        case 'invalid-email':
          message = 'Please enter a valid email address.';
          break;
        case 'weak-password':
          message = 'Your password is too weak.';
          break;
        case 'too-many-requests':
          message = 'Too many attempts. Please try again later.';
          break;
        default:
          message = e.message ?? 'Unable to create your account.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to create your account.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Business Sign Up')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const Text(
                    '* All fields are required',
                    style: TextStyle(
                      color: Color(0xFFB85C5C),
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Set up your business profile to start sharing surplus food.',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: AppTheme.bodyGrey),
                  ),
                  const SizedBox(height: 16),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _title,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Business title',
                            prefixIcon: Icon(Icons.storefront_outlined),
                          ),
                          validator: (v) => Validators.required(
                            v,
                            field: 'Business title',
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Provides address suggestions using Google Places by Vincent Nguyen
                        GooglePlaceAutoCompleteTextField(
                          textEditingController: _address,
                          focusNode: _addressFocus,
                          // Package draws its own outer border; the input already has one
                          boxDecoration: const BoxDecoration(),
                          googleAPIKey:
                              "AIzaSyAUxjBPwushYeag80z1uiO1FK75XzKSiOE",
                          inputDecoration: const InputDecoration(
                            labelText: '123 Main St',
                            prefixIcon: Icon(Icons.location_on_outlined),
                          ),
                          debounceTime: 500,
                          isLatLngRequired: true,
                          getPlaceDetailWithLatLng: (Prediction prediction){
                            _latitude = double.tryParse(prediction.lat ?? '');
                            _longitude = double.tryParse(prediction.lng ?? '');
                            
                          },
                          itemClick: (Prediction prediction) {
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
                              final stateZip =
                                  addressParts[stateZipIndex].trim().split(' ');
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
                                validator: (v) =>
                                    Validators.required(v, field: 'City'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _state,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: const InputDecoration(
                                  labelText: 'State',
                                ),
                                validator: (v) =>
                                    Validators.required(v, field: 'State'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _zip,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Zip code',
                          ),
                          validator: Validators.zip,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: '313-555-1234',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                          validator: Validators.phone,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'name@example.com',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                          validator: Validators.email,
                        ),
                        const SizedBox(height: 16),
                        PasswordField(
                          controller: _password,
                          label: 'Create password',
                        ),
                        const SizedBox(height: 16),
                        PasswordField(
                          controller: _confirm,
                          label: 'Confirm password',
                          showChecklist: false,
                          validator: (v) =>
                              Validators.confirmPassword(v, _password.text),
                        ),
                        if (!_passwordsMatch)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(
                              children: const [
                                Icon(Icons.error_outline, color: Colors.red, size: 16),
                                SizedBox(width: 6),
                                Text(
                                  'Passwords do not match',
                                  style: TextStyle(color: Colors.red, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildBusinessHoursSection(),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.green.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Photo Privacy Notice: Photos you submit when creating '
                            'food listings may be processed by SaveBite AI to generate '
                            'listing details, including titles, descriptions, ingredients, '
                            'and potential allergen information.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _submit,
                    child: const Text('Create Account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
