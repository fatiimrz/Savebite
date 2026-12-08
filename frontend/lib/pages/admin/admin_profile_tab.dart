import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../../theme/app_theme.dart';
import 'admin_users_tab.dart';
import 'admin_feedback_tab.dart';
import 'admin_categories_page.dart';
import 'admin_business_reviews_page.dart';
import '../../widgets/close_form.dart';

// Displays the admin profile, account settings, and management options.
class AdminProfileTab extends StatefulWidget {
  const AdminProfileTab({super.key});

  @override
  State<AdminProfileTab> createState() => _AdminProfileTabState();
}

class _AdminProfileTabState extends State<AdminProfileTab> {

  // Confirms and signs out the current admin account.
  void _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: CloseForm(
          title: 'Sign Out',
          onClose: () => Navigator.pop(ctx, false),
        ),
        content: const Text('Are you sure you want to sign out of the admin panel?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Sign Out', style: TextStyle(color: Colors.red.shade600)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    context.go('/sign-in');
  }

  // Opens a dialog for changing the admin's password.
  void _showChangePasswordDialog() {
    final currentPw = TextEditingController();
    final newPw = TextEditingController();
    final confirmPw = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: CloseForm(
          title: 'Change Password',
          onClose: () => Navigator.pop(ctx),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: currentPw, obscureText: true, decoration: const InputDecoration(labelText: 'Current Password', isDense: true)),
            const SizedBox(height: 10),
            TextField(controller: newPw, obscureText: true, decoration: const InputDecoration(labelText: 'New Password', isDense: true)),
            const SizedBox(height: 10),
            TextField(controller: confirmPw, obscureText: true, decoration: const InputDecoration(labelText: 'Confirm New Password', isDense: true)),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              if (newPw.text != confirmPw.text) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Passwords do not match')));
                return;
              }
              if (newPw.text.length < 6) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password must be at least 6 characters')));
                return;
              }
              try {
                final user = FirebaseAuth.instance.currentUser;
                final cred = EmailAuthProvider.credential(email: user?.email ?? '', password: currentPw.text);
                await user?.reauthenticateWithCredential(cred);
                await user?.updatePassword(newPw.text);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Password updated successfully'), backgroundColor: Colors.green),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error: ${e.toString().replaceAll(RegExp(r'\[.*?\]'), '').trim()}')),
                );
              }
            },
            style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  // Displays information about the SaveBite application.
  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Close',
              onPressed: () => Navigator.pop(ctx),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 8),
            Icon(Icons.info_outline, color: AppTheme.seed, size: 24),
            const SizedBox(width: 8),
            const Text('About'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AboutRow(label: 'App Name', value: r'$aveBite'),
            _AboutRow(label: 'Version', value: '1.0.0 (Prototype 3)'),
            _AboutRow(label: 'Platform', value: 'Flutter'),
            _AboutRow(label: 'Backend', value: 'Supabase + Firebase Auth'),
            _AboutRow(label: 'AI Engine', value: 'Google Gemini 3.8 Flash'),
            const SizedBox(height: 12),
            Text('CSC 4996 Capstone Project', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
            Text('Wayne State University', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
          ],
        ),
      ),
    );
  }

  // Builds the admin profile and its settings and management sections.
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email ?? 'Unknown';
    final displayName = user?.displayName ?? 'Admin';

    return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const SizedBox(height: 10),

            // ── Profile Avatar ──
            CircleAvatar(
              radius: 44,
              backgroundColor: AppTheme.seed.withValues(alpha: 0.12),
              child: Icon(Icons.admin_panel_settings, size: 44, color: AppTheme.seed),
            ),
            const SizedBox(height: 14),
            Text(displayName, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
            const SizedBox(height: 4),
            Text(email, style: TextStyle(fontSize: 14, color: AppTheme.bodyGrey)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.seed.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('Platform Administrator', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.seed)),
            ),
            const SizedBox(height: 24),


            // ── Settings Section ──
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))],
                ),
                child: Column(
                  children: [
                  // Admin Email — verified badge, tap to copy
                  ListTile(
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: AppTheme.seed.withValues(alpha: 0.08),
                      child: Icon(Icons.shield_outlined, size: 18, color: AppTheme.seed),
                    ),
                    title: const Text('Admin Email', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(FirebaseAuth.instance.currentUser?.email ?? 'Admin', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                      child: const Text('Verified', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.green)),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  ),
                  
                  _divider(),
                  // Security — change password
                  ListTile(
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: AppTheme.seed.withValues(alpha: 0.08),
                      child: Icon(Icons.security_outlined, size: 18, color: AppTheme.seed),
                    ),
                    title: const Text('Security', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text('Change password', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
                    trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    onTap: _showChangePasswordDialog,
                  ),

                  _divider(),
                  // About
                  ListTile(
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: AppTheme.seed.withValues(alpha: 0.08),
                      child: Icon(Icons.info_outline, size: 18, color: AppTheme.seed),
                    ),
                    title: const Text('About', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(r'$aveBite v1.0.0 (Prototype 3)', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
                    trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    onTap: _showAboutDialog,
                  ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── Management Section ──
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))],
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.blue.withValues(alpha: 0.08),
                        child: const Icon(Icons.people_outlined, size: 18, color: Colors.blue),
                      ),
                      title: const Text('Users', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: Text('View all registered users', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
                      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(
                            title: const Text('Users', style: TextStyle(color: AppTheme.headingDark, fontWeight: FontWeight.w600)),
                          ),
                          body: const AdminUsersTab(),
                        ),
                      )),
                    ),
                    Divider(height: 1, indent: 56, color: Colors.grey.shade100),
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.orange.withValues(alpha: 0.08),
                        child: const Icon(Icons.feedback_outlined, size: 18, color: Colors.orange),
                      ),
                      title: const Text('Feedback', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: Text('View user feedback & reports', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
                      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(
                            title: const Text('Feedback', style: TextStyle(color: AppTheme.headingDark, fontWeight: FontWeight.w600)),
                          ),
                          body: const AdminFeedbackTab(),
                        ),
                      )),
                    ),
                    Divider(height: 1, indent: 56, color: Colors.grey.shade100),
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.purple.withValues(alpha: 0.08),
                        child: const Icon(Icons.category_outlined, size: 18, color: Colors.purple),
                      ),
                      title: const Text('Categories', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: Text('Manage listing categories', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
                      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const AdminCategoriesPage(),
                      )),
                    ),
                    Divider(height: 1, indent: 56, color: Colors.grey.shade100),
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.teal.withValues(alpha: 0.08),
                        child: const Icon(Icons.rate_review_outlined, size: 18, color: Colors.teal),
                      ),
                      title: const Text('Reviews', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      subtitle: Text('View business reviews', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
                      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const AdminBusinessReviewsPage(),
                      )),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── Sign Out Button ──
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _signOut,
                icon: Icon(Icons.logout, color: Colors.red.shade600, size: 18),
                label: Text('Sign Out', style: TextStyle(color: Colors.red.shade600, fontWeight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.red.shade200),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
    );
  }

  // Builds a divider for the profile settings sections.
  Widget _divider() => Divider(height: 1, indent: 56, color: Colors.grey.shade100);
}

// Displays a label and its corresponding application information.
class _AboutRow extends StatelessWidget {
  final String label;
  final String value;

  const _AboutRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: AppTheme.bodyGrey)),
          Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppTheme.headingDark)),
        ],
      ),
    );
  }
}
