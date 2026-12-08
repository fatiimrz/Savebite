import 'package:supabase_flutter/supabase_flutter.dart';

//Written by Vincent Nguyen 
//Class lets admin choose the discount percent for hot deal listings
//Admins can choose how many hot deals are available for the week
//Admin will be save these changes and is locked per calendar week so it resets when Monday starts
class HotDealSettings{
  HotDealSettings._();
  static double extraDiscountPercent = 15;
  static int maxPerWeek = 10;
  static bool lock = false;
  static DateTime? unlocksOn;

  static double get multiplier{
    return (1 - extraDiscountPercent / 100);
  }

  static String get percentText{
    if(extraDiscountPercent == extraDiscountPercent.roundToDouble()){
      return extraDiscountPercent.toStringAsFixed(0);
    }
    return extraDiscountPercent.toString();
  }

  //Will be used to display unlock date
  static String get unlocksOnText{
    final date = unlocksOn;
    if(date == null){
      return 'Next Monday';
    }
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${days[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
  }

  static Future<void> load() async {
    try{
      final rows = await Supabase.instance.client.rpc('hot_deal_settings_now');
      if(rows is List && rows.isNotEmpty){
        final row = rows.first;
        extraDiscountPercent = double.tryParse(row['extra_discount_percent'].toString()) ?? 15;
        maxPerWeek = int.tryParse(row['max_per_week'].toString()) ?? 10;
        lock = row['locked'] == true;
        unlocksOn = DateTime.tryParse(row['unlocks_on']?.toString() ?? '');
      }
    }
    catch(error){
      print('error $error');
    }
  }

  static Future<String?> save(double percent, int max) async {
    try{
      await Supabase.instance.client.rpc('set_hot_deal_settings', params: {
        'p_extra_discount_percent': percent,
        'p_max_per_week': max,
      });
      await load();
      return null;
    }
    on PostgrestException catch(error){
      return error.message;
    }
    catch(error){
      return 'Could not save Hot Deal settings.';
    }
  }
}