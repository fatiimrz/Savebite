import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';


final supabase = Supabase.instance.client;


// Written by Vincent Nguyen
// Signs out the user and redirects them to the sign-in page
// Edited by Vincent Nguyen - redirected to sign-in page after sucessful sign-out
// Changed from MaterialBanner to SnackBar for failure message
Future<void> signOut(BuildContext context) async {
  try {
    await supabase.auth.signOut();


    context.go('/sign-in');
  } catch (error) {
    print('Sign-out error: $error');


    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Sign-out unsuccessful!'),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(
          bottom: MediaQuery.of(context).size.height - 100,
        ),
      ),
    );
  }
}

