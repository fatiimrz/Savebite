import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../widgets/hover_scale.dart';

// Allows users to choose between creating a business or customer account.
class ChooseRoleScreen extends StatelessWidget {
  const ChooseRoleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // "SaveBite" picked out in the coral accent.
                  Text.rich(
                    TextSpan(
                      style: theme.textTheme.titleLarge
                          ?.copyWith(color: AppTheme.headingDark),
                      children: const [
                        TextSpan(text: 'How will you use '),
                        TextSpan(
                            text: 'SaveBite',
                            style: TextStyle(color: AppTheme.accent)),
                        TextSpan(text: '?'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Choose the account type that fits you.',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: AppTheme.bodyGrey)),
                  const SizedBox(height: 24),
                  HoverScale(
                    child: _RoleCard(
                      icon: Icons.storefront,
                      title: 'Business',
                      subtitle:
                          'List surplus food from your shop or restaurant',
                      onTap: () => context.push('/register/business'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  HoverScale(
                    child: _RoleCard(
                      icon: Icons.person,
                      title: 'Customer',
                      subtitle: 'Find and claim available food near you',
                      onTap: () => context.push('/register/customer'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // link back to sign in for users who already have an account
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Already have an account?'),
                      TextButton(
                        onPressed: () => context.go('/sign-in'),
                        child: const Text('Sign In'),
                      ),
                    ],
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

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE3DED5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: theme.colorScheme.primary,
                  child: Icon(icon,
                      color: theme.colorScheme.onPrimary, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(subtitle,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppTheme.bodyGrey)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
