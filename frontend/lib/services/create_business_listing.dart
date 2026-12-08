import 'package:flutter/material.dart';
import 'package:frontend/services/listing_time.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


final supabase = Supabase.instance.client;

// Written by Vincent Nguyen
// Modified by Fatima Raza 
// Populates the business listing in business_listing table in Supabase.
// Edited by Vincent Nguyen - Handles multiple images now instead of one
Future<bool> createBusinessListing(
  BuildContext context,
  String business_id,
  List<String> image_urls,
  String title,
  String description,
  double price,
  double discounted_price,
  String allergens,
  String ingredients,
  int quantity,
  String category,
  String? pickup_start_time,
  String pickup_end_time,
  bool is_hot_deal, {
  List<String>? dietary_tags,
}) async {

  if(is_hot_deal){
    final allowed = await canUseHotDeal(business_id, null);
    if (!allowed) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('You have used all $maxHotDealsPerWeek Hot Deals this week. They reset on Monday.')),
        );
      }
      return false;
    }
  }
  

  // Check if business is approved before allowing listing creation
  try {
    final biz = await supabase.from('businesses').select('is_approved').eq('business_id', business_id).maybeSingle();
    if (biz == null || biz['is_approved'] != true) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your account is pending approval. You cannot create listings yet.')),
        );
      }
      return false;
    }
  } catch (e) {
    // Log the error but don't block — the UI already checks approval status
    debugPrint('Approval check error (non-blocking): \$e');
  }

  String firstImage = '';//Using the first uploaded image as first display image
  if(image_urls.isNotEmpty){
    firstImage = image_urls.first;
  }

  final response = await supabase.from('business_listings').insert({
    'business_id': business_id,
    'image_url': firstImage,
    'image_urls': image_urls,
    'title': title,
    'description': description,
    'price': price,
    'discounted_price': discounted_price,
    'allergens': allergens,
    'ingredients': ingredients,
    'quantity': quantity,
    'category': category,
    'pickup_start_time': pickup_start_time,
    'pickup_end_time': pickup_end_time,
    'is_available': true,
    'is_hot_deal': is_hot_deal,
    'hot_deal_started_at': hotDealStartFor(is_hot_deal, null),
    'expires_at': calcExpiresAt(pickup_end_time),
    'dietary_tags': dietary_tags ?? [],
  }).select();

  debugPrint('Supabase insert response: $response');
  return true;
}

//Written by Vincent Nguyen 
//Business can now create listings as drafts
Future<bool> createDraftListing({
  required String business_id,
  required String title,
  required List<String> image_urls,
  String description = '',
  double? price,
  double? discounted_price,
  String allergens = '',
  String ingredients = '',
  int? quantity,
  String category = 'Other',
  String pickup_time = '',
  bool is_hot_deal = false,
  List<String> dietary_tags = const [],
}) async {
  String firstImage = '';
  if(image_urls.isNotEmpty){
    firstImage = image_urls.first;
  }

  String? pickup_end_time;
  if(pickup_time.isNotEmpty){
    pickup_end_time = pickup_time;
  }
  
  int tempQuantity = 0;
  if(quantity != null){
    tempQuantity = quantity;
  }

  try{
    final res = await supabase.from('business_listings').insert({
      'business_id': business_id,
      'image_url': firstImage,
      'image_urls': image_urls,
      'title': title,
      'description': description,
      'price': price,
      'discounted_price': discounted_price,
      'allergens': allergens,
      'ingredients': ingredients,
      'quantity': tempQuantity,
      'category': category,
      'pickup_start_time': null,
      'pickup_end_time': pickup_end_time,
      'is_available': false,
      'is_draft': true,
      'is_hot_deal': is_hot_deal,
      'dietary_tags': dietary_tags,
    }).select();

    return res.isNotEmpty;
  }
  catch(error){
    print('error $error');
    return false;
  }
}
