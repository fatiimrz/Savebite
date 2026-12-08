import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';

final supabase = Supabase.instance.client;
//Written by Vincent Nguyen, 10/1/2026
//Updated to use Firebase UID instead of Supabase customer_id
Future<void> updateCustomerPreferences(
  BuildContext context,
  String firebaseUid,
  String new_location,
  double? latitude,
  double? longitude,

  Map<String, dynamic> preferences,
) async {
  try {
    final Map<String, dynamic> updateData = {};

    if (new_location.isNotEmpty) {
      updateData['location'] = new_location;
    }
    if(latitude != null){
      updateData['latitude'] = latitude;
    }
    if(longitude != null){
      updateData['longitude'] = longitude;
    }


    // Try to find customer by firebase_uid or customer_id
    var response = await supabase
        .from('customers')
        .select('customer_preferences_json, customer_id')
        .eq('firebase_uid', firebaseUid)
        .maybeSingle();

  

    Map<String, dynamic> currentPreferences = {}; //empty preferences
    if (response != null && response['customer_preferences_json'] != null) {
      // if there was already preferences, go and retrieve them
      currentPreferences = Map<String, dynamic>.from(
        response['customer_preferences_json'],
      );
    }

    currentPreferences.addAll(
      preferences,
    ); //add new preferences to the existing ones
    updateData['customer_preferences_json'] = currentPreferences;

    await supabase
        .from('customers')
        .update(updateData)
        .eq('firebase_uid', firebaseUid);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Preferences saved!'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  } catch (error) {
    print('Error: $error');

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Failed to save preferences.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
