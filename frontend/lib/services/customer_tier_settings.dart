import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_service.dart';

// Customer tier starting points, saved in the customer_tier_settings table.
// There is only one row (id = 1).
// Returning starts at returningMin, Frequent starts at frequentMin.
// Anything below returningMin is New.
class CustomerTierSettings {
  CustomerTierSettings._();

  // Used until the saved values load.
  static int returningMin = 2;
  static int frequentMin = 10;

  // Reads the saved row. If it fails, the defaults stay.
  static Future<void> load() async {
    try {
      final row = await Supabase.instance.client
          .from('customer_tier_settings')
          .select('returning_threshold, frequent_threshold')
          .eq('id', 1)
          .maybeSingle();

      if (row != null) {
        returningMin = (row['returning_threshold'] as num).toInt();
        frequentMin = (row['frequent_threshold'] as num).toInt();
      }
    } catch (error) {
      debugPrint('Could not load tier settings: $error');
    }
  }

  // Returns null when saved, or a message to show.
  // The values above change only after the save works.
  static Future<String?> save({
    required String adminEmail,
    required int returning,
    required int frequent,
  }) async {
    // Same admin check the app uses for sign in.
    final isAdmin = await AdminService.isAdmin(adminEmail);

    if (!isAdmin) {
      return 'Only admins can change tier settings.';
    }

    if (returning < 2 || frequent <= returning) {
      return 'Returning must be 2 or more, and Frequent must be bigger.';
    }

    try {
      final rows = await Supabase.instance.client
          .from('customer_tier_settings')
          .update({
            'returning_threshold': returning,
            'frequent_threshold': frequent,
          })
          .eq('id', 1)
          .select();

      if (rows.isEmpty) {
        return 'Tier settings row was not found.';
      }

      returningMin = returning;
      frequentMin = frequent;
      return null;
    } on PostgrestException catch (error) {
      return error.message;
    } catch (_) {
      return 'Could not save tier settings.';
    }
  }
}
