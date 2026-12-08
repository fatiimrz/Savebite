import 'hot_deal_settings_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

int get maxHotDealsPerWeek => HotDealSettings.maxPerWeek;

//Written by Vincent Nguyen - converts time into fomrat HH:MM
List<int>? _parsePickupTime(String raw) {
  final text = raw.trim().toUpperCase();
  final match = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM)?$').firstMatch(text);
  if (match == null) {
    return null;
  }

  int hr = int.parse(match.group(1)!);
  final min = int.parse(match.group(2)!);
  final period = match.group(3);

  if (period != null) {
    if (hr == 12) {
      hr = 0;
    }
    if (period == 'PM') {
      hr = hr + 12;
    }
  }

  if (hr > 23 || min > 59) {
    return null;
  }
  return [hr, min];
}

//Written by Vincent Nguyen 
//Calculates the expiration for listing
//Giving some time after, believed 1 hour after pickup time was approproate
String? calcExpiresAt(String pickupEnd){
  final parts = _parsePickupTime(pickupEnd);
  if(parts == null){
    return null;
  }

  final now = DateTime.now();
  DateTime expires = DateTime(now.year, now.month, now.day, parts[0], parts[1]).add(const Duration(hours: 1));

  if(!expires.isAfter(now)){
    expires = expires.add(const Duration(days: 1));
  }
  return expires.toUtc().toIso8601String();
}

//Calendar Week
DateTime startCalendarWeek(){
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return today.subtract(Duration(days: now.weekday - 1));
}

//Checks if hot deals started this calendar week
bool _startedThisWeek(String? startedAt){
  if(startedAt == null || startedAt.isEmpty){
    return false;
  }
  final started = DateTime.tryParse(startedAt);
  if(started == null){
    return false;
  }
  return !started.toLocal().isBefore(startCalendarWeek());
}

//Written by Vincent Nguyen 
//Reads hot deals log in Supbase, so deleting hot deals listing wont regain back hot deal
Future<int> hotDealsUsedThisWeek(String business_id) async {
  try{
    final used = await Supabase.instance.client.rpc(
      'hot_deals_used_this_week',
      params: {'p_business_id': business_id},
    );
    return (used as num).toInt();
  }
  catch(error){
    print('error $error');
    return 0;
  }
}

//If it was toggled off but wanted to be toggled back on again for hot deals
Future<bool> canUseHotDeal(String business_id, String? currentStartedAt) async {
  if(_startedThisWeek(currentStartedAt)) {
    return true;
  }
  final used = await hotDealsUsedThisWeek(business_id);
  return used < maxHotDealsPerWeek;
}

//Finds the time when the hot deal was turned on
String? hotDealStartFor(bool isHotDeal, String? currentStartedAt) {
  if(!isHotDeal){
    return currentStartedAt;
  }

  if(_startedThisWeek(currentStartedAt)) {
    return currentStartedAt;
  }
  return DateTime.now().toUtc().toIso8601String();
}

//Written by Vincent Nguyen 
//Uses business opening time for listing for pick up start time
//will return null if the business never set hours
Future<String?> businessOpenTimeToday(String business_id, String pickupEnd) async {
  try{
    final row = await Supabase.instance.client
      .from('businesses')
      .select('business_hours')
      .eq('business_id', business_id)
      .maybeSingle();

    final hours = row?['business_hours'];
    if(hours is! Map || hours.isEmpty){
      return null;
    }

    const days = ['mon','tue','wed','thu','fri','sat','sun'];
    final today = hours[days[DateTime.now().weekday - 1]];
    if(today is! Map){
      return null;
    }

    final open = today['open']?.toString() ?? '';
    final openParts = _parsePickupTime(open);
    final endParts = _parsePickupTime(pickupEnd);
    if(openParts == null || endParts == null){
      return null;
    }

    final openMinutes = openParts[0] * 60 + openParts[1];
    final endMinutes = endParts[0] * 60 + endParts[1];
    if(openMinutes >= endMinutes){
      return null;
    }
    return open;
  }
  catch(error){
    print('error $error');
    return null;
  }
}