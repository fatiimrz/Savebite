import 'package:supabase_flutter/supabase_flutter.dart';

//Written by Vincent Nguyen 
Future<List<Map<String, dynamic>>> fetchingBusinessListingNearby(
  double longitude,
  double latitude,
  double miles_radius,
) async {
  try {
    final response = await Supabase.instance.client.rpc(
      'listings_near',
      params: {
        'user_longitude': longitude,
        'user_latitude': latitude,
        'miles_radius': miles_radius,
      },
    );
    return List<Map<String, dynamic>>.from(response);
  } catch (error) {
    print('error $error');
    return []; //return empty
  }
}
