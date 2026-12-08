import 'package:frontend/services/listing_time.dart';
import 'package:supabase_flutter/supabase_flutter.dart';



final supabase = Supabase.instance.client;

//Written by Vincent Nguyen 
//Updates the business listing based on the listing id
//Edited by Vincent Nguyen 
//Handles multiple images now
Future<bool> updateBusinessListing(
  String listing_id,{
    required String title,
    required String description,
    required double? price,
    required double? discounted_price,
    required String allergens,
    required String ingredients,
    required int quantity,
    required String category,
    required bool is_available,
    required String pickup_time,
    required List<String> image_urls,
    required bool is_draft,
    bool is_hot_deal = false,
    required String business_id,
    String? hot_deal_started_at,
    List<String>? dietary_tags, // null = leave the saved tags alone
  }
) async {
  String firstImage = '';
  if(image_urls.isNotEmpty){
    firstImage = image_urls.first;
  }

  String? pickup_end_time;
  if(pickup_time.isNotEmpty){
    pickup_end_time = pickup_time;
  }

  String? pickup_start_time;
  if(!is_draft && is_available && pickup_end_time != null){
    pickup_start_time = await businessOpenTimeToday(business_id, pickup_end_time);
  }

  String? hotDealStart = hot_deal_started_at;
  if(is_hot_deal && !is_draft){
    final allowed = await canUseHotDeal(business_id, hot_deal_started_at);
    if(!allowed){
      return false;
    }
    hotDealStart = hotDealStartFor(true, hot_deal_started_at);
  }
  
  String? expiresAt;
  if(!is_draft && is_available){
    expiresAt = calcExpiresAt(pickup_time);
  }

  try{
    final response = await supabase
      .from('business_listings')
      .update({
        'title' : title,
        'description' : description,
        'price' : price,
        'discounted_price' : discounted_price,
        'allergens' : allergens,
        'ingredients' : ingredients,
        'category' : category,
        'quantity' : quantity,
        'pickup_end_time' : pickup_end_time,
        'pickup_start_time' : pickup_start_time,
        'is_available' : is_available,
        'image_url' : firstImage,
        'image_urls' : image_urls,
        'is_draft': is_draft,
        'is_hot_deal': is_hot_deal,
        'hot_deal_started_at': hotDealStart,
        'expires_at': expiresAt,
        if (dietary_tags != null) 'dietary_tags': dietary_tags,
      })
      .eq('listing_id', listing_id)
      .select();

    return response.isNotEmpty;
  }
  catch(error){
    print('error $error');
    return false;
  }
}