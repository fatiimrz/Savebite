import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'admin_service.dart';

void _showAutoDismissBanner(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearMaterialBanners();
  messenger.showMaterialBanner(
    MaterialBanner(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => messenger.hideCurrentMaterialBanner(),
          child: const Text('DISMISS'),
        ),
      ],
    ),
  );
  Future.delayed(const Duration(seconds: 3), () {
    messenger.hideCurrentMaterialBanner();
  });
}

Future<String?> signIn(
  BuildContext context,
  String email,
  String password,
) async {
  try {
    final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final user = credential.user;

    if (user == null) {
      throw Exception('Unable to sign in.');
    }

    await user.reload();

    final updatedUser = FirebaseAuth.instance.currentUser;

    final isAdmin = await AdminService.isAdmin(email);
    if (isAdmin) {
      return 'admin';
    }

    if (updatedUser?.emailVerified != true) {
      await FirebaseAuth.instance.signOut();

      if (!context.mounted) return null;
      _showAutoDismissBanner(
        context,
        'Please verify your email before signing in.',
      );
      return null;
    }

    final userRole = updatedUser?.displayName;

    if (userRole == 'customer') {
      return 'customer';
    }

    // Written by Jen - 24 hour delete update
    if (userRole == 'store_owner') {
      final business = await Supabase.instance.client
          .from('businesses')
          .select('deleted_at')
          .eq('firebase_uid', updatedUser!.uid)
          .maybeSingle();

      if (business == null || business['deleted_at'] != null) {
        await FirebaseAuth.instance.signOut();

        if (!context.mounted) return null;

        _showAutoDismissBanner(
          context,
          business == null
              ? 'Business account not found.'
              : 'This business account has been deleted and can no longer sign in.',
        );

        return null;
      }

      return 'store_owner';
    
    }

    await FirebaseAuth.instance.signOut();
    if (!context.mounted) {
      return null;
    }
    _showAutoDismissBanner(context, 'Unable to determine your account type.');
    return null;
  } on FirebaseAuthException catch (e) {
    if (!context.mounted) return null;

    String message;

    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        message = 'Incorrect email or password.';
        break;

      case 'invalid-email':
        message = 'Please enter a valid email address.';
        break;

      case 'user-disabled':
        message = 'This account has been disabled.';
        break;

      case 'too-many-requests':
        message = 'Too many attempts. Please try again later.';
        break;

      default:
        message = e.message ?? 'Unable to sign in.';
    }

    _showAutoDismissBanner(context, message);
    return null;
  } catch (e) {
    if (!context.mounted) return null;
    _showAutoDismissBanner(context, 'Unable to sign in.');
    return null;
  }
}
