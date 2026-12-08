import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/push_service.dart';
import '../theme/app_theme.dart';
import '../services/profile_image.dart';
// Written by Nahyun: UPDATE-only service for customer name and phone number.
import '../services/customer_profile_service.dart';
import 'profile_avatar.dart';
import '../widgets/close_form.dart';

// Written by Nahyun: My Reviews page navigation.
import 'customer_my_reviews_page.dart';
import '../services/customer_reviews_service.dart';


// Edited by Vincent Nguyen 
// Loads customer data and can now upload customer profile picture
//Original class only loaded customer details
class CustomerProfilePage extends StatefulWidget {
  const CustomerProfilePage({super.key});

  @override
  State<CustomerProfilePage> createState() => _CustomerProfilePageState();
}

class _CustomerProfilePageState extends State<CustomerProfilePage> {
  final ImagePicker _picker = ImagePicker();

  String? _customerId;
  String _fullName = '';
  String? _imageUrl;
  bool _loading = true;
  bool _uploadingPhoto = false;
  bool _deletingAccount = false;

  // Written by Nahyun: Additional customer information for profile display.
  String _firstName = '';
  String _lastName = '';
  String _phoneNumber = '';
  String _location = '';
  String _email = '';
  double? _rating;
  bool _dealAlerts = true;

  @override
  void initState() {
    super.initState();
    _loadCustomer();
  }

  Future<void> _loadCustomer() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      final customer = await Supabase.instance.client
          .from('customers')
          // Written by Nahyun: Added phone_number and location to Vincent's existing query.
          .select('customer_id, first_name, last_name, profile_image_url, phone_number, location, deal_alerts')
          .eq('firebase_uid', user.uid)
          .maybeSingle();

      if (!mounted) return;

      if (customer != null) {
        setState(() {
          _customerId = customer['customer_id']?.toString();
          _fullName = '${customer['first_name'] ?? ''} ${customer['last_name'] ?? ''}'.trim();
          _imageUrl = customer['profile_image_url']?.toString();
          _loading = false;

          // Written by Nahyun: Store additional customer information for profile UI.
          _firstName = customer['first_name']?.toString() ?? '';
          _lastName = customer['last_name']?.toString() ?? '';
          _phoneNumber = customer['phone_number']?.toString() ?? '';
          _location = customer['location']?.toString() ?? '';
          _email = user.email ?? '';
          _dealAlerts = customer['deal_alerts'] != false;
        });
        _loadRating();
      }
      else {
        setState(() => _loading = false);
      }
    } catch (error) {
      debugPrint('loadCustomer error: $error');
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }
  // Written by Vincent Nguyen
  //Loads the rating for the customer
  Future<void> _loadRating() async {
    final id = _customerId;
    if(id == null){
      return;
    }
    try{
      final rating = await fetchCustomerRating(id);
      if(!mounted){
        return;
      }
      setState(() => _rating = rating);
    }
    catch(error){
      print('error $error');
    }
  }

  // Written by Vincent Nguyen 
  // saves new deals toggle for customers
  Future<void> _toggleDealAlerts(bool val) async {
    final id = _customerId;
    if(id == null){
      return;
    }

    setState(() => _dealAlerts = val);

    try{
      await Supabase.instance.client
        .from('customers')
        .update({'deal_alerts': val})
        .eq('customer_id', id);
    }
    catch(error){
      print('error $error');
      if(!mounted){
        return;
      }
      setState(() => _dealAlerts = !val);
      _showResult(false, '', 'Could not update deal alerts');
    }
  }

  String _initial() {
    if (_fullName.isNotEmpty) {
      return _fullName[0].toUpperCase();
    }
    return '';
  }

  String _title() {
    if (_fullName.isNotEmpty) {
      return _fullName;
    }
    return 'My Profile';
  }

  Future<void> _changePhoto() async {
    if (_customerId == null || _uploadingPhoto) {
      return;
    }

    bool hasPhoto = false;
    if (_imageUrl != null && _imageUrl!.isNotEmpty) {
      hasPhoto = true;
    }

    final choice = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Change Profile Photo',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.headingDark)),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: AppTheme.seed),
                title: const Text('Choose from Gallery'),
                onTap: () => Navigator.pop(context, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: AppTheme.seed),
                title: const Text('Take a Photo'),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
              if (hasPhoto)
                ListTile(
                  leading: Icon(Icons.delete_outline, color: Colors.red.shade400),
                  title: Text('Remove Photo', style: TextStyle(color: Colors.red.shade400)),
                  onTap: () => Navigator.pop(context, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );

    if (choice == null) {
      return;
    }

    if (choice == 'remove') {
      setState(() => _uploadingPhoto = true);
      final removed = await removeProfileImage(
        table: 'customers',
        idCol: 'customer_id',
        id: _customerId!,
        oldUrl: _imageUrl,
      );
      if (!mounted) return;
      setState(() {
        _uploadingPhoto = false;
        if (removed) {
          _imageUrl = null;
        }
      });
      _showResult(removed, 'Profile photo removed', 'Failed to remove photo');
      return;
    }

    ImageSource source = ImageSource.gallery;
    if (choice == 'camera') {
      source = ImageSource.camera;
    }

    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null) {
      return;
    }

    final bytes = await picked.readAsBytes();
    final extension = picked.name.split('.').last;

    setState(() => _uploadingPhoto = true);
    final newUrl = await uploadProfileImage(
      table: 'customers',
      idCol: 'customer_id',
      id: _customerId!,
      bytes: bytes,
      fileExt: extension,
      oldUrl: _imageUrl,
    );
    if (!mounted) return;

    setState(() {
      _uploadingPhoto = false;
      if (newUrl != null) {
        _imageUrl = newUrl;
      }
    });
    _showResult(newUrl != null, 'Profile photo updated', 'Failed to update photo');
  }

    Future<void> _deleteCustomerAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: CloseForm(
          title: 'Delete Account?',
          onClose: () => Navigator.pop(dialogContext, false),
        ),
        content: const Text(
          'Are you sure you want to permanently delete your account? '
          'Your profile and personal information will be deleted. '
          'This action cannot be undone.',
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deletingAccount = true);

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('No signed-in user found.');
      } 

      final idToken = await user.getIdToken(true);

      await Supabase.instance.client.functions.invoke(
        'delete-account',
        headers: {
          'Authorization': 'Bearer $idToken',
        },
        body: {
          'role': 'customer',
        },
      );

      await unregisterPush();
      await FirebaseAuth.instance.signOut();

      if (!mounted) return;
      context.go('/sign-in');
    } catch (error) {
      debugPrint('Delete customer account error: $error');

      if (!mounted) return;

      setState(() => _deletingAccount = false);

      _showResult(
        false,
        '',
        'Could not delete your account. Please try again.',
      );
    }
  }

  void _showResult(bool success, String successText, String failText) {
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successText),
          backgroundColor: AppTheme.accent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(failText),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildAvatar() {
    return Center(
      child: GestureDetector(
        onTap: _changePhoto,
        child: Stack(
          children: [
            ProfileAvatar(
              radius: 38,
              imageUrl: _imageUrl,
              initial: _initial(),
            ),
            if (_uploadingPhoto)
              const Positioned.fill(
                child: CircleAvatar(
                  backgroundColor: Colors.black38,
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              ),
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: AppTheme.seed,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Written by Nahyun: Format US phone numbers for display.
  String _formatPhoneNumber(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');

    String number = digits;

    if (number.length == 11 && number.startsWith('1')) {
      number = number.substring(1);
    }

    if (number.length == 10) {
      return '(${number.substring(0, 3)}) '
          '${number.substring(3, 6)}-'
          '${number.substring(6)}';
    }

    return phone.isEmpty ? 'Not provided' : phone;
  }

  // Written by Nahyun: Edit customer's first and last name.
  Future<void> _editName() async {
    if (_customerId == null) return;

    final firstController = TextEditingController(text: _firstName);
    final lastController = TextEditingController(text: _lastName);

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: CloseForm(
            title: 'Edit Name',
            onClose: () => Navigator.pop(dialogContext),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: firstController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'First Name',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: lastController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Last Name',
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () {
                final first = firstController.text.trim();
                final last = lastController.text.trim();

                if (first.isEmpty || last.isEmpty) return;

                Navigator.pop(dialogContext, {
                  'first': first,
                  'last': last,
                });
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    // Written by Nahyun: Do not dispose controllers immediately after dialog dismissal,
    // because Flutter may still be finishing the dialog transition.

    if (result == null) return;

    final success = await CustomerProfileService.updateName(
      customerId: _customerId!,
      firstName: result['first']!,
      lastName: result['last']!,
    );

    if (!mounted) return;

    if (success) {
      setState(() {
        _firstName = result['first']!;
        _lastName = result['last']!;
        _fullName = '$_firstName $_lastName'.trim();
      });
    }

    _showResult(
      success,
      'Name updated successfully',
      'Failed to update name',
    );
  }

  // Written by Nahyun: Edit customer's phone number.
  Future<void> _editPhone() async {
    if (_customerId == null) return;

    final controller = TextEditingController(text: _phoneNumber);

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: CloseForm(
            title: 'Edit Phone Number',
            onClose: () => Navigator.pop(dialogContext),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone Number',
              hintText: '(248) 555-1234',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () {
                final phone = controller.text.trim();
                final digits = phone.replaceAll(RegExp(r'\D'), '');

                if (digits.length != 10 &&
                    !(digits.length == 11 && digits.startsWith('1'))) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: const Text('Please enter a valid US phone number.'),
                      behavior: SnackBarBehavior.floating,
                      dismissDirection: DismissDirection.up,
                      margin: EdgeInsets.only(left: 16, right: 16, bottom: MediaQuery.of(dialogContext).size.height - MediaQuery.of(dialogContext).viewInsets.bottom - 150),
                    ),
                  );
                  return;
                }

                Navigator.pop(dialogContext, phone);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (result == null) return;

    final success = await CustomerProfileService.updatePhone(
      customerId: _customerId!,
      phoneNumber: result,
    );

    if (!mounted) return;

    if (success) {
      setState(() {
        _phoneNumber = result;
      });
    }

    _showResult(
      success,
      'Phone number updated successfully',
      'Failed to update phone number',
    );
  }

  // Written by Nahyun: Reusable profile detail row.
  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
    bool showDivider = true,
  }) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 15,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: AppTheme.seed,
                  size: 23,
                ),

                const SizedBox(width: 16),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: AppTheme.headingDark,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        value.isEmpty ? 'Not provided' : value,
                        style: const TextStyle(
                          color: AppTheme.bodyGrey,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),

                if (onTap != null)
                  const Icon(
                    Icons.chevron_right,
                    color: AppTheme.bodyGrey,
                    size: 22,
                  ),
              ],
            ),
          ),
        ),

        if (showDivider)
          const Padding(
            padding: EdgeInsets.only(left: 55),
            child: Divider(
              height: 1,
              thickness: 0.7,
              color: AppTheme.fieldBorder,
            ),
          ),
      ],
    );
  }

  // Written by Nahyun: Reusable white profile section.
  Widget _buildSection({
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.fieldBorder,
        ),
      ),
      child: Column(
        children: children,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                // Written by Nahyun: Existing Vincent avatar functionality preserved.
                _buildAvatar(),

                const SizedBox(height: 16),

                Text(
                  _title(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.headingDark,
                  ),
                ),

                const SizedBox(height: 6),

                const Text(
                  'Customer Account',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppTheme.bodyGrey,
                  ),
                ),

                // Written by Vincent Nguyen 
                // Avg rating of the customer
                const SizedBox(height: 6),
                Text(
                  ratingText(_rating),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.headingDark,
                  ),
                ),

                const SizedBox(height: 36),

                // Written by Nahyun: Personal information section.
                const Text(
                  'Personal Information',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.headingDark,
                  ),
                ),

                const SizedBox(height: 12),

                _buildSection(
                  children: [
                    _buildDetailRow(
                      icon: Icons.person_outline,
                      label: 'Full Name',
                      value: _fullName,
                      onTap: _editName,
                    ),

                    _buildDetailRow(
                      icon: Icons.email_outlined,
                      label: 'Email',
                      value: _email,
                    ),

                    _buildDetailRow(
                      icon: Icons.phone_outlined,
                      label: 'Phone Number',
                      value: _formatPhoneNumber(_phoneNumber),
                      onTap: _editPhone,
                    ),

                    _buildDetailRow(
                      icon: Icons.location_on_outlined,
                      label: 'Location',
                      value: _location,
                      showDivider: false,
                    ),
                  ],
                ),

                const SizedBox(height: 30),

                // Written by Nahyun: Preferences section.
                const Text(
                  'Preferences',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.headingDark,
                  ),
                ),

                const SizedBox(height: 12),

                _buildSection(
                  children: [
                    _buildDetailRow(
                      icon: Icons.tune,
                      label: 'My Preferences',
                      value: 'Customize your food recommendations',
                      showDivider: false,
                      onTap: () {
                        context.push('/preferences');
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 30),
                
                const Text(
                  'Notifications',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.headingDark,
                  ),
                ),

                const SizedBox(height: 12),

                _buildSection(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(
                        Icons.local_offer_outlined,
                        color: AppTheme.seed,
                        size: 23,
                      ),
                      title: const Text(
                        'New deal alerts',
                        style: TextStyle(
                          color: AppTheme.headingDark,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Get notified when a deal near you matches your budget',
                        style: TextStyle(
                          color: AppTheme.bodyGrey,
                          fontSize: 12,
                        ),
                      ),
                      value: _dealAlerts,
                      activeColor: AppTheme.seed,
                      onChanged: _toggleDealAlerts,
                    ),
                  ],
                ),

                // Written by Nahyun: My Reviews section below Preferences.
                const SizedBox(height: 30),

                const Text(
                  'Reviews',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.headingDark,
                  ),
                ),

                const SizedBox(height: 12),

                _buildSection(
                  children: [
                    _buildDetailRow(
                      icon: Icons.rate_review_outlined,
                      label: 'My Reviews',
                      value: 'View, edit, or delete your reviews',
                      showDivider: false,
                      onTap: () {
                        // Written by Nahyun: Open My Reviews without changing existing GoRouter routes.
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const CustomerMyReviewsPage(),
                          ),
                        );
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 30),

                // Written by Nahyun: Existing Firebase sign-out behavior preserved.
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: Icon(
                    Icons.logout,
                    color: Colors.red.shade600,
                  ),
                  title: Text(
                    'Sign Out',
                    style: TextStyle(
                      color: Colors.red.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () async {
                    await unregisterPush();
                    await FirebaseAuth.instance.signOut();
                    if(context.mounted){
                      context.go('/sign-in');
                    }
                  },
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: const Icon(
                    Icons.delete_forever_outlined,
                    color: Colors.red,
                  ),
                  title: const Text(
                    'Delete Account',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  trailing: _deletingAccount
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  enabled: !_deletingAccount,
                  onTap: _deletingAccount ? null : _deleteCustomerAccount,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}