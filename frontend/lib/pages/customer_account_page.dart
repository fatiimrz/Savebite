import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import 'profile_avatar.dart';

final supabase = Supabase.instance.client;

// Displays the customer's account information and profile options.
class CustomerAccountPage extends StatefulWidget {
  const CustomerAccountPage({super.key});

  @override
  State<CustomerAccountPage> createState() => _CustomerAccountPageState();
}

class _CustomerAccountPageState extends State<CustomerAccountPage> {
  bool _isLoading = true;
  String? _firstName;
  String? _lastName;
  String? _email;
  String? _phoneNumber;
  String? _location;
  String? _imageUrl;

  @override
  void initState() {
    super.initState();
    _loadCustomerInfo();
  }

  Future<void> _loadCustomerInfo() async {
    try {
      final firebaseUid = FirebaseAuth.instance.currentUser?.uid;

      if (firebaseUid == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Not logged in!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      final response = await supabase
          .from('customers')
          .select('first_name, last_name, email, phone_number, location, profile_image_url')
          .eq('firebase_uid', firebaseUid)
          .maybeSingle();

      if (!mounted) return;

      if (response != null) {
        setState(() {
          _firstName = response['first_name'] ?? '';
          _lastName = response['last_name'] ?? '';
          _email = response['email'] ?? '';
          _phoneNumber = response['phone_number'] ?? '';
          _location = response['location'] ?? '';
          _isLoading = false;
          _imageUrl = response['profile_image_url']?.toString();
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error loading profile: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('My Profile'),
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
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      // Profile Header
                      Center(
                        child: Column(
                          children: [
                            ProfileAvatar(
                              radius: 38,
                              imageUrl: _imageUrl,
                              initial: (_firstName != null && _firstName!.isNotEmpty)
                                  ? _firstName![0].toUpperCase()
                                  : '',
                            ),
                            const SizedBox(height: 16),
                            Text(
                              '$_firstName $_lastName',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.headingDark,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _email ?? '',
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppTheme.bodyGrey,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 32),

                      // Info Grid
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.fieldBorder),
                        ),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildInfoRow('Phone', _phoneNumber ?? 'Not provided'),
                            const Divider(height: 16),
                            _buildInfoRow('Location', _location ?? 'Not provided'),
                          ],
                        ),
                      ),

                      const SizedBox(height: 32),

                      // Menu Items
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.favorite_outline,
                          color: AppTheme.seed,
                        ),
                        title: const Text('Food Preferences'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          context.push('/food-preferences');
                        },
                      ),

                      const Divider(),

                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.warning_outlined,
                          color: AppTheme.seed,
                        ),
                        title: const Text('Allergies'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          context.push('/preferences');
                        },
                      ),

                      const Divider(),

                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.bookmark_outline,
                          color: AppTheme.seed,
                        ),
                        title: const Text('Saved Foods'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Coming soon'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                      ),

                      const Divider(),

                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.edit_outlined,
                          color: AppTheme.seed,
                        ),
                        title: const Text('Edit Profile'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          context.push('/edit-profile');
                        },
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.bodyGrey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            color: AppTheme.headingDark,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
