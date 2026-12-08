import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
final supabase = Supabase.instance.client;


// Sign up with a new user as customer, parameters match same as customer table in supabase
// Excludes preferences, will be kept as empty for now, will edit
// Have not tested this yet
// Written by Vincent Nguyen
// Edited by Vincent Nguyen - to include alert for confirmation email
// Edited by Vincent Nguyen - added material banner for sign-up success and failure
// Edited by Vincent Nguyen - switched back to SnackBar from MaterialBanner. Handled error for already registered email
// Redirect to sign-in page after successful sign-up
Future<void> signUpCustomer(
  BuildContext context,
  String email,
  String password,
  String first_name,
  String last_name,
  String phone_number,
  String location,
  List<String> preference,
) async {
  try {
    await supabase.auth.signUp(
      email: email,
      password: password,
      data: {
        'role': 'customer',
        'first_name': first_name,
        'last_name': last_name,
        'phone_number': phone_number,
        'location': location,
        'preferences': {
          'diet': preference,
        },
      },
    );


    print('Sign-up successful'); //Display for developers


    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Sign-up successful! Please check your email for confirmation.'),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(
          bottom: MediaQuery.of(context).size.height - 100,
        ),
      ),
    );


    context.go('sign-in');
  } catch (error) {
    print('error: $error');


    if(error is AuthException && error.message.contains('already registered')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Email is already registered. Please use a different email.'),
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.only(
            bottom: MediaQuery.of(context).size.height - 100,
          ),
        ),
      );
    }
  }
}


// Sign up with a new user as business, parameters match same as business table in supabase
// Have not tested this yet
// Written by Vincent Nguyen 
// Preference edit by Jen
// Edited by Vincent Nguyen - included alert for confirmation email.
// Edited by Vincent Nguyen - added material banner for sign-up success and failure
// Edited by Vincent Nguyen - switched back to SnackBar from MaterialBanner. Handled error for already registered email
// Redirect to sign-in page after successful sign-up
Future<void> signUpBusiness(
  BuildContext context,
  String email,
  String password,
  String first_name,
  String last_name,
  String store_name,
  String description,
  String categories,
  String phone_number,
  String location,
) async {
  try {
    await supabase.auth.signUp(
      email: email,
      password: password,
      data: {
        'role': 'store_owner',
        'first_name': first_name,
        'last_name': last_name,
        'business_name': store_name,
        'description': description,
        'categories': categories,
        'phone_number': phone_number,
        'location': location,
      },
    );


    print('Sign-up successful');


    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Sign-up successful! Please check your email for confirmation.'),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(
          bottom: MediaQuery.of(context).size.height - 100,
        ),
      ),
    );


    context.go('sign-in');
  } catch (error) {
    print('error: $error');


    if(error is AuthException && error.message.contains('already registered')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Email is already registered. Please use a different email.'),
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.only(
            bottom: MediaQuery.of(context).size.height - 100,
          ),
        ),
      );
    }
  }
}


//Admin Signup Function will be added later, after I edit the database schema


//password reset - Written by Jen
Future<void> resetPassword(
  BuildContext context,
  String email,
) async {
  try {
    await supabase.auth.resetPasswordForEmail(
      email,
      redirectTo: 'http://localhost:52709/#/new-password', //jen 
    );


    print('Password reset email sent');
  } catch (error) {
    print('Error sending password reset email: $error');

  }
}


// Update password
Future<void> updatePassword(
  BuildContext context,
  String newPassword,
) async {
  try {
    await supabase.auth.updateUser(
      UserAttributes(
        password: newPassword,
      ),
    );


    print('Password updated sucessfully!!');

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Password updated successfully!'),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(
          bottom: MediaQuery.of(context).size.height - 100,
        ),
      ),
    );
  } catch (error) {
    print('Error updating password: $error');

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Unable to update password. Please try again.'),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(
          bottom: MediaQuery.of(context).size.height - 100,
        ),
      ),
    );
  }
}

