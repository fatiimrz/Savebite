import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

//Writen by Vincent Nguyen 
//Gathers all the business listings in oldest to newest
//Returns the list for later use
Future<List<Map<String, dynamic>>> fetchBusinessListingBusiness(
  String business_id,
) async {
  try {
    final response = await supabase
        .from('business_listings')
        .select()
        .eq('business_id', business_id)
        .order('created_at', ascending: true); //older listings first

    return List<Map<String, dynamic>>.from(response);
  } catch (error) {
    print('error $error');
    return []; //returns empty listing
  }
}
