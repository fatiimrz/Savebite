import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/business_listings.dart';

final supabase = Supabase.instance.client;

// sent every time a save/unsave succeeds so other pages can update right away
class SavedChange {
  final String listingId;
  final bool saved;
  final BusinessListings? listing;

  SavedChange(this.listingId, this.saved, this.listing);
}

final ValueNotifier<SavedChange?> savedListingsChanged =
    ValueNotifier<SavedChange?>(null);

//Written by Vincent Nguyen
//Gets the saved_listing id
Future<Set<String>> fetchSavedListingsId(String customer_id) async {
  try {
    final response = await supabase
        .from('customer_saved_listings')
        .select('listing_id')
        .eq('customer_id', customer_id);

    return List<Map<String, dynamic>>.from(response)
        .map((row) => row['listing_id'] as String)
        .toSet();
  } catch (error) {
    print('error $error');
    return {};
  }
}

//Written by Vincent Nguyen
//Deletes the row entry in customer_saved_listings
Future<bool> unSaveListing(String customer_id, String listing_id) async {
  try {
    await supabase
        .from('customer_saved_listings')
        .delete()
        .eq('customer_id', customer_id) //Need both since if we just do customer_id it would delete all saved listings
        .eq('listing_id', listing_id);

    savedListingsChanged.value = SavedChange(listing_id, false, null);
    return true;
  } catch (error) {
    print('error $error');
    return false;
  }
}

//Written by Vincent Nguyen 
//Takes all the listings the user has saved
//Returns the row of information from the business listing
//To be used in the card information
Future<List<Map<String, dynamic>>> fetchBusinessListingDetails(
  List<String> listing_ids,
) async {
  if (listing_ids.isEmpty) {
    return [];
  }
  try {
    final response = await supabase
        .from('business_listings')
        .select('*, businesses(business_name)')
        .inFilter('listing_id', listing_ids);

    return List<Map<String, dynamic>>.from(response).map((row) {
      final business = row['businesses'] as Map<String, dynamic>?;
      final copy = Map<String, dynamic>.from(row)..remove('businesses');
      copy['business_name'] = business?['business_name'];
      return copy;
    }).toList();
  } catch (error) {
    print('error $error');
    return [];
  }
}

//Written by Vincent Nguyen 
//Populates an entry in customer_saved_listings
Future<bool> saveListing(
  String customer_id,
  String listing_id, {
  BusinessListings? listing,
}) async {
  try {
    await supabase.from('customer_saved_listings').insert({
      'customer_id': customer_id,
      'listing_id': listing_id,
    });

    savedListingsChanged.value = SavedChange(listing_id, true, listing);
    return true;
  } catch (error) {
    // already saved (23505) -> just true
    if (error is PostgrestException && error.code == '23505') {
      savedListingsChanged.value = SavedChange(listing_id, true, listing);
      return true;
    }
    print('error $error');
    return false;
  }
}
