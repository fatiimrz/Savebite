import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'delete_business_listing.dart';

const _bucket = 'profile_images';

//Written by Vincent Nguyen 
//Uploads a profile pic
//Saves it to the database, using table as general term to use for both business and customer
Future<String?> uploadProfileImage({
  required String table,
  required String idCol,
  required String id,
  required Uint8List bytes,
  required String fileExt,
  String? oldUrl
}) async {
  final supabase = Supabase.instance.client;
  final filePath = '$id/avatar_${DateTime.now().millisecondsSinceEpoch}.$fileExt';

  String newUrl;

  try{
    await supabase.storage.from(_bucket).uploadBinary(filePath, bytes);
    newUrl = supabase.storage.from(_bucket).getPublicUrl(filePath);
  }
  catch(error){
    print('error $error');
    return null;
  }

  try{
    final res = await supabase
      .from(table)
      .update({'profile_image_url': newUrl})
      .eq(idCol, id)
      .select();

      if(res.isEmpty){
        await deleteListingImages([newUrl]);
        return null;
      }
  }
  catch(error){
    print('error $error');
    await deleteListingImages([newUrl]);
    return null;
  }

  if(oldUrl != null && oldUrl.isNotEmpty){
    await deleteListingImages([oldUrl]);
  }

  return newUrl;
}

//Deletes the profile image of the account and will go back to default letter profile picture
Future<bool> removeProfileImage({
  required String table,
  required String idCol,
  required String id,
  String? oldUrl
}) async {
  try{
    final supabase = Supabase.instance.client;
    final res = await supabase
      .from(table)
      .update({'profile_image_url': null})
      .eq(idCol, id)
      .select();

    if(res.isEmpty){
      return false;
    }
  }
  catch(error){
    print('error $error');
    return false;
  }

  if(oldUrl != null && oldUrl.isNotEmpty){
    await deleteListingImages([oldUrl]);
  }
  return true;
}