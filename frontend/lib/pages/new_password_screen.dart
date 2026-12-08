import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../theme/app_theme.dart';
import '../utils/validators.dart';
import '../widgets/app_card.dart';
import '../widgets/password_field.dart';

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _done = false;
  bool _loading = false;

  // Firebase password-reset code from the email link.
  String? _oobCode;

  @override
  void initState() {
    super.initState();

    // Get the reset code from the URL.
    _oobCode = Uri.base.queryParameters['oobCode'];
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_oobCode == null || _oobCode!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This password reset link is invalid or expired.'),
        ),
      );
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      await FirebaseAuth.instance.confirmPasswordReset(
        code: _oobCode!,
        newPassword: _password.text,
      );

      if (!mounted) return;

      setState(() {
        _done = true;
      });
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      String message;

      switch (e.code) {
        case 'expired-action-code':
          message =
              'This password reset link has expired. Please request a new one.';
          break;

        case 'invalid-action-code':
          message =
              'This password reset link is invalid or has already been used.';
          break;

        case 'weak-password':
          message = 'Your new password is too weak.';
          break;

        default:
          message = e.message ?? 'Unable to update your password.';
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to update your password.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('New Password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _done ? _doneView(theme, context) : _formView(theme),
            ),
          ),
        ),
      ),
    );
  }

  Widget _formView(ThemeData theme) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Set a new password',
            style: theme.textTheme.titleLarge?.copyWith(
              color: AppTheme.headingDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Choose a new password for your account.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.bodyGrey,
            ),
          ),
          const SizedBox(height: 24),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PasswordField(controller: _password, label: 'New password'),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _confirm,
                  label: 'Confirm new password',
                  showChecklist: false,
                  validator: (v) =>
                      Validators.confirmPassword(v, _password.text),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _loading ? null : _submit,
                  child: Text(_loading ? 'Updating...' : 'Update password'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _doneView(ThemeData theme, BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.check_rounded,
              size: 56,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Password updated',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          'You can now sign in with your new password.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.bodyGrey),
        ),
        const SizedBox(height: 28),
        FilledButton(
          onPressed: () => context.go('/sign-in'),
          child: const Text('Back to Sign In'),
        ),
      ],
    );
  }
}
