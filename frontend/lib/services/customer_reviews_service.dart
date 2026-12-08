import 'package:supabase_flutter/supabase_flutter.dart';

const customerTags = ['On time', 'Friendly', 'Rude'];
const noShowTag = 'No show';

final supabase = Supabase.instance.client;

//Written by Vincent Nguyen 
// Uses supabase function to save business review to customer in the database
Future<void> submitCustomerReview({
  required String order_id,
  required String business_id,
  required int rating,
  required List<String> tags,
  required String comment
}) async {
  await supabase.rpc('submit_customer_review', params: {
    'p_order_id': order_id,
    'p_business_id': business_id,
    'p_rating': rating,
    'p_tags': tags,
    'p_comment': comment
  });
}

//Written by Vincent Nguyen 
//fetches the average rating of a customer from the database using supabase function
Future<double?> fetchCustomerRating(String customer_id) async {
  if(customer_id.isEmpty){
    return null;
  }

  final result = await supabase.rpc('customer_rating',
    params: {'p_customer_id': customer_id}
  );

  if(result == null){
    return null;
  }
  return double.tryParse(result.toString());
}

//Written by Vincent Nguyen 
//Checks to see what orders have been reviewed by the business
Future<Set<String>> fetchReviewedOrders(List<String> order_ids) async {
  final reviewedOrders = <String>{};
  if(order_ids.isEmpty){
    return reviewedOrders;
  }

  try{
    final rows = await supabase
      .from('customer_reviews')
      .select('order_id')
      .inFilter('order_id', order_ids);

    for(final row in rows){
      final id = row['order_id']?.toString();
      if(id != null){
        reviewedOrders.add(id);
      }
    }
  }
  catch(error){
    print('error $error');
  }
  return reviewedOrders;
}

String ratingText(double? rating){
  if(rating == null){
    return 'Ratings not available';
  }
  return '${rating.toStringAsFixed(1)} ★';
}
