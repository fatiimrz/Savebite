import 'package:supabase_flutter/supabase_flutter.dart';

// Written by Nahyun: Service for updating customer profile information only.
// Existing customer loading and profile photo services remain unchanged.
class CustomerProfileService {
  static Future<bool> updateName({
    required String customerId,
    required String firstName,
    required String lastName,
  }) async {
    try {
      final result = await Supabase.instance.client
          .from('customers')
          .update({
            'first_name': firstName.trim(),
            'last_name': lastName.trim(),
          })
          .eq('customer_id', customerId)
          .select('customer_id')
          .maybeSingle();

      return result != null;
    } catch (error) {
      return false;
    }
  }

  static Future<bool> updatePhone({
    required String customerId,
    required String phoneNumber,
  }) async {
    try {
      final result = await Supabase.instance.client
          .from('customers')
          .update({
            'phone_number': phoneNumber.trim(),
          })
          .eq('customer_id', customerId)
          .select('customer_id')
          .maybeSingle();

      return result != null;
    } catch (error) {
      return false;
    }
  }
}