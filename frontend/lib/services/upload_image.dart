import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:typed_data';

final supabase = Supabase.instance.client;
//Written by Vincent Nguyen . Uploads business image to supabase storage buckets
// imageURL is based on time of submit
// returns imageURL for business_listings to recall for later
// Updated for web compatibility — accepts bytes + extension instead of dart:io File
Future<String?> upLoadListingImage(Uint8List imageBytes, String business_id, {String fileExt = 'jpg'}) async {
  try {
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$fileExt';
    final filePath = '$business_id/$fileName';

    await supabase.storage.from('listing_images').uploadBinary(filePath, imageBytes);

    final imageURL = supabase.storage.from('listing_images').getPublicUrl(filePath);

    return imageURL;
  } catch (e) {
    print('Exception during image upload: $e');
    return null;
  }
}
