import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../theme/app_theme.dart';

// Displays the email verification instructions and resend option.
class ConfirmationEmailScreen extends StatefulWidget {
  final String email;

  const ConfirmationEmailScreen({
    super.key,
    required this.email,
  });

  @override
  State<ConfirmationEmailScreen> createState() =>
      _ConfirmationEmailScreenState();
}

class _ConfirmationEmailScreenState
    extends State<ConfirmationEmailScreen> {
  bool _resending = false;

  Future<void> _resendEmail() async {
    setState(() {
      _resending = true;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('No signed-in user found.');
      }

      await user.sendEmailVerification();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Verification email sent again.'),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.message ?? 'Unable to resend verification email.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _resending = false;
        });
      }
    }
  }

  Future<void> _checkVerification() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      if (!mounted) return;

      context.go('/sign-in');
      return;
    }

    // Refresh Firebase user information.
    await user.reload();

    final updatedUser = FirebaseAuth.instance.currentUser;

    if (!mounted) return;

    if (updatedUser?.emailVerified == true) {
      context.go('/sign-in');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Your email has not been verified yet. '
            'Please check your inbox and click the verification link.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Confirm Email'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary
                            .withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.mark_email_unread_outlined,
                        size: 56,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  Text(
                    'Confirm your email',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),

                  const SizedBox(height: 8),

                  Text(
                    "We've sent a confirmation link to the address below. "
                    "Please confirm it before you sign in.",
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.bodyGrey,
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Email shown read-only.
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1EDE6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFE3DED5),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.email_outlined,
                          size: 20,
                          color: AppTheme.iconGrey,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.email.isEmpty
                                ? 'your email'
                                : widget.email,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        const Icon(
                          Icons.lock_outline,
                          size: 16,
                          color: AppTheme.iconGrey,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    "This is your login email and can't be changed.",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.bodyGrey,
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Check whether the Firebase email was verified.
                  FilledButton(
                    onPressed: _checkVerification,
                    child: const Text("I've confirmed — Sign In"),
                  ),

                  const SizedBox(height: 4),

                  // Resend the Firebase verification email.
                  TextButton(
                    onPressed: _resending ? null : _resendEmail,
                    child: Text(
                      _resending ? 'Sending...' : 'Resend email',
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
}
