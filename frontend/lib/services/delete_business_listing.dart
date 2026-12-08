import 'package:supabase_flutter/supabase_flutter.dart';

const _statuses = ['picked_up','completed','canceled'];

//Written by Vincent Nguyen 
//Returns customer name, phone number, status, and quantity
//Have no tested yet
Future<List<Map<String, dynamic>>> fetchListingOrders(String listing_id) async {
  try{
    final rows = await Supabase.instance.client
      .from('order_items')
      .select('quantity, orders(order_id, status, customers(first_name, last_name, phone_number))')
      .eq('listing_id', listing_id);

      final Map<String, Map<String, dynamic>> byOrder = {};

      for(final row in rows) {
        final order = row['orders'];
        if(order == null){
          continue;
        }

        final status = (order['status'] ?? '').toString().toLowerCase();
        if(_statuses.contains(status)){
          continue;
        }

        final orderId = order['order_id'].toString();
        final quantity = (row['quantity'] as num?)?.toInt() ?? 1;

        if(byOrder.containsKey(orderId)) {
          byOrder[orderId]!['quantity'] = byOrder[orderId]!['quantity'] + quantity;
          continue;
        }

        final customer = order['customers'];
        String name = 'guest';
        String phone = 'no phone number';

        if(customer != null){
          name = '${customer['first_name'] ?? ''} ${customer['last_name'] ?? ''}'.trim();
          phone = (customer['phone_number'] ?? phone).toString();
        }
        if(name.isEmpty){
          name = 'unknown customer';
        }

        byOrder[orderId] = {
          'order_id': orderId,
          'status': order['status'],
          'quantity': quantity,
          'customer_name': name,
          'phone_number': phone,
        };
      }

      return byOrder.values.toList();
  }
  catch(error){
    print('error $error');
    return [];
  }
}

//Written by Vincent Nguyen 
//Makes true if we use the image previously
Future<bool> _imageStillUsed(String url) async {
  try{
    final inListing = await Supabase.instance.client
      .from('business_listings')
      .select('listing_id')
      .contains('image_urls', [url])
      .limit(1);

    if(inListing.isNotEmpty){
      return true;
    }

    final asMain = await Supabase.instance.client
      .from('business_listings')
      .select('listing_id')
      .eq('image_url', url)
      .limit(1);

    return asMain.isNotEmpty;
  }
  catch(error){
    print('error $error');
    return true;
  }
}

//Written by Vincent Nguyen 
//Deleting images from Supabase Storage bucket
Future<void> deleteListingImages(List<String> image_urls) async {
  const marker = '/storage/v1/object/public/';
  final Map<String, List<String>> pathsByBucket = {};

  for(final url in image_urls){
    if(await _imageStillUsed(url)){
    continue;
    }
    final idx = url.indexOf(marker);
    if(idx == -1){
      continue;
    }

    String fullPath = url.substring(idx + marker.length);
    final queryStart = fullPath.indexOf('?');
    if(queryStart != -1){
      fullPath = fullPath.substring(0, queryStart);
    }
    fullPath = Uri.decodeComponent(fullPath);

    final slash = fullPath.indexOf('/');
    if(slash == -1){
      continue;
    }

    final bucket = fullPath.substring(0, slash);
    final path = fullPath.substring(slash + 1);

    pathsByBucket.putIfAbsent(bucket, () => []);
    pathsByBucket[bucket]!.add(path);
  }

  for(final bucket in pathsByBucket.keys){
    try{
      await Supabase.instance.client.storage.from(bucket).remove(pathsByBucket[bucket]!);
    }
    catch(error){
      print('error $error');
    }
  }
}
//Written by Vincent Nguyen 
//Deletes the row in business listing, deletes its images from Supabase Storage bucket
Future<bool> deleteBusinessListing(String listing_id, String title, List<String> image_urls) async {
  try{
    await Supabase.instance.client
      .from('order_items')
      .update({'listing_title': title})
      .eq('listing_id', listing_id);

    final res = await Supabase.instance.client
      .from('business_listings')
      .delete()
      .eq('listing_id', listing_id)
      .select();

    if(res.isEmpty){
      return false;
    }

    await deleteListingImages(image_urls);
    return true;
  }
  catch(error){
    print('error $error');
    return false;
  }
}