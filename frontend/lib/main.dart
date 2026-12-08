import 'package:flutter/material.dart';
import 'package:frontend/services/hot_deal_settings_service.dart';
import 'package:frontend/services/push_service.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart'; // Inserted by Jen

import 'firebase_options.dart'; // Inserted by Jen

import 'theme/app_theme.dart';
import 'pages/sign_in_screen.dart';
import 'pages/choose_role_screen.dart';
import 'pages/business_registration_screen.dart';
import 'pages/customer_registration_screen.dart';
import 'pages/confirmation_email_screen.dart';
import 'pages/forgot_password_screen.dart';
import 'pages/new_password_screen.dart';
import 'pages/success_screen.dart';
import 'pages/customer_landing_page.dart';
import 'pages/customer_profile_page.dart';
import 'pages/customer_preferences_page.dart';
import 'pages/customer_account_page.dart';
import 'pages/customer_edit_profile_page.dart';
import 'pages/customer_food_preferences_view_page.dart';
import 'pages/business_landing_page.dart';
import 'pages/admin/admin_landing_page.dart';
import 'services/admin_service.dart';
import 'package:firebase_auth/firebase_auth.dart';

//Edited by Vincent Nguyen 
//Added accessToken so Supabase doesnt treat user as unauthenticated since Firebase handles sign-in
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await Supabase.initialize(
    url: 'https://awwcfxaoyloevwtfeqwq.supabase.co',
    publishableKey: 'sb_publishable_Or21hs_Ea314AYmfkcvoRA_k3gTlHbs',
    accessToken: () async =>
        await FirebaseAuth.instance.currentUser?.getIdToken(),
  );

  await setupPushTaps();
  await HotDealSettings.load();

  final startRoute = await _startRoute();
  runApp(SaveBiteApp(router: _buildRouter(startRoute)));
}

//Written by Vincent Nguyen
//Keeps the user signed in if Android closed the app in the background
Future<String> _startRoute() async {
  final user = await FirebaseAuth.instance.authStateChanges().first;
  if (user == null) {
    return '/sign-in';
  }

  try {
    final email = user.email ?? '';
    if (email.isNotEmpty) {
      final isAdmin = await AdminService.isAdmin(email);
      if (isAdmin) {
        return '/admin';
      }
    }
  }
  catch(error) {
    print('error $error');
  }

  if (!user.emailVerified) {
    return '/sign-in';
  }
  if (user.displayName == 'customer') {
    return '/customer';
  }
  if (user.displayName == 'store_owner') {
    return '/business';
  }
  return '/sign-in';
}

// wraps a screen so it just fade little bit
CustomTransitionPage<void> _fadePage(Widget child, GoRouterState state) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 350),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
        child: child,
      );
    },
  );
}

GoRouter _buildRouter(String startRoute) => GoRouter(
  initialLocation: startRoute,
  routes: [
    GoRoute(
      path: '/sign-in',
      pageBuilder: (c, s) => _fadePage(const SignInScreen(), s),
    ),
    GoRoute(
      path: '/choose-role',
      pageBuilder: (c, s) => _fadePage(const ChooseRoleScreen(), s),
    ),
    GoRoute(
      path: '/register/business',
      pageBuilder: (c, s) => _fadePage(const BusinessRegistrationScreen(), s),
    ),
    GoRoute(
      path: '/register/customer',
      pageBuilder: (c, s) => _fadePage(const CustomerRegistrationScreen(), s),
    ),
    GoRoute(
      path: '/confirm-email',
      pageBuilder: (c, s) => _fadePage(
        ConfirmationEmailScreen(email: s.uri.queryParameters['email'] ?? ''),
        s,
      ),
    ),
    GoRoute(
      path: '/forgot-password',
      pageBuilder: (c, s) => _fadePage(const ForgotPasswordScreen(), s),
    ),
    GoRoute(
      path: '/new-password',
      pageBuilder: (c, s) => _fadePage(const NewPasswordScreen(), s),
    ),
    GoRoute(
      path: '/success',
      pageBuilder: (c, s) => _fadePage(
        SuccessScreen(name: s.uri.queryParameters['name'] ?? ''),
        s,
      ),
    ),

    // customer pages
    GoRoute(
      path: '/customer',
      pageBuilder: (c, s) => _fadePage(const CustomerLandingPage(), s),
    ),
    GoRoute(
      path: '/profile',
      pageBuilder: (c, s) => _fadePage(const CustomerProfilePage(), s),
    ),
    GoRoute(
      path: '/preferences',
      pageBuilder: (c, s) => _fadePage(const CustomerPreferencesPage(), s),
    ),
    GoRoute(
      path: '/food-preferences',
      pageBuilder: (c, s) =>
          _fadePage(const CustomerFoodPreferencesViewPage(), s),
    ),
    GoRoute(
      path: '/account',
      pageBuilder: (c, s) => _fadePage(const CustomerAccountPage(), s),
    ),
    GoRoute(
      path: '/edit-profile',
      pageBuilder: (c, s) => _fadePage(const CustomerEditProfilePage(), s),
    ),

    // business page just rough for prototype
    GoRoute(
      path: '/business',
      pageBuilder: (c, s) => _fadePage(const BusinessLandingPage(), s),
    ),

    // admin page
    GoRoute(
      path: '/admin',
      pageBuilder: (c, s) => _fadePage(const AdminLandingPage(), s),
    ),
  ],
);

//Written by Vincent Nguyen 
//Router is passed in so the app can start on the right page for a signed in user
class SaveBiteApp extends StatelessWidget {
  final GoRouter router;
  const SaveBiteApp({super.key, required this.router});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'SaveBite',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
    );
  }
}
