import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/signout.dart';
import '../theme/app_theme.dart';


// Displays the customer's profile and account navigation options.
class CustomerProfilePage extends StatelessWidget {
  const CustomerProfilePage({super.key});


  @override
  Widget build(BuildContext context) {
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
                // Displays a placeholder profile image.
                const CircleAvatar(
                  radius: 38,
                  backgroundColor: Color(0xFFE8F3EC),
                  child: Icon(
                    Icons.person,
                    size: 40,
                    color: AppTheme.seed,
                  ),
                ),


                const SizedBox(height: 16),


                const Text(
                  'My Profile',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.headingDark,
                  ),
                ),


                const SizedBox(height: 32),


                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.tune,
                    color: AppTheme.seed,
                  ),
                  title: const Text('My Preferences'),
                  subtitle: const Text(
                    'distance, diet, allergies and categories',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    context.push('/preferences');
                  },
                ),


                const Divider(),


                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.person_outline),
                  title: Text('Account'),
                  trailing: Icon(Icons.chevron_right),
                ),


                const Divider(),


                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign Out'),
                  onTap: () async {
                    await signOut(context);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

