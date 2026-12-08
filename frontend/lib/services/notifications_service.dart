import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';

//Written by Vincent Nguyen 
//Used to get notifications depending on the scenario
IconData notificationIcon(String type){
  if(type == 'reservation_confirmed'){
    return Icons.check_circle_outline;
  }
  if(type == 'new_reservation'){
    return Icons.shopping_bag_outlined;
  }
  if(type == 'ready_for_pickup'){
    return Icons.storefront_outlined;
  }
  if(type == 'picked_up'){
    return Icons.eco_outlined;
  }
  if(type == 'reservation_cancelled'){
    return Icons.cancel_outlined;
  }
  if(type == 'pickup_reminder'){
    return Icons.alarm;
  }
  if(type == 'sold_out'){
    return Icons.inventory_2_outlined;
  }
  if(type == 'listing_expired'){
    return Icons.timer_off_outlined;
  }
  if(type == 'no_show'){
    return Icons.person_off_outlined;
  }
  if(type == 'new_listing'){
    return Icons.local_offer_outlined;
  }
  if(type == 'approved'){
    return Icons.verified_outlined;
  }
  if(type == 'rejected'){
    return Icons.block;
  }
  if(type == 'info_requested'){
    return Icons.help_outline;
  }
  if(type == 'listing_deleted'){
    return Icons.delete_outline;
  }
  return Icons.notifications_none;
  
}

class AppNotification{
  final String id;
  final String type;
  final String title;
  final String message;
  final bool isRead;
  final DateTime? createdAt;
  final String? listingId;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.isRead,
    required this.createdAt,
    this.listingId,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json){
    return AppNotification(
      id: (json['notification_id'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      isRead: json['is_read'] == true,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()),
      listingId: json['listing_id']?.toString(),
    );
  }
}


String _recipientCol(bool role){
  if(role){
    return 'business_id';
  }
  return 'customer_id';
}

//Written by Vincent Nguyen 
//Gets either customer id or business id
Future<String?> fetchRecipientId(bool role) async {
  final user = FirebaseAuth.instance.currentUser;
  if(user == null){
    return null;
  }

  String table = 'customers';
  if(role){
    table = 'businesses';
  }

  final col = _recipientCol(role);

  try{
    final row = await Supabase.instance.client
      .from(table)
      .select(col)
      .eq('firebase_uid', user.uid)
      .maybeSingle();

      if(row == null || row[col] == null){
        return null;
      }

    return row[col].toString();
  }
  catch(error){
    print('error $error');
    return null;
  }
}

Stream<List<AppNotification>> listNotifications(bool role, String recpieintId){
  return Supabase.instance.client
    .from('notifications')
    .stream(primaryKey: ['notification_id'])
    .eq(_recipientCol(role), recpieintId)
    .order('created_at', ascending: false)
    .limit(25)
    .map((rows) => rows.map(AppNotification.fromJson).toList());
}

//When we press the notification bell it will mark all notifications as read
Future<void> markRead(bool role, String recipientId) async {
  try{
    await Supabase.instance.client
      .from('notifications')
      .update({'is_read': true})
      .eq(_recipientCol(role), recipientId)
      .eq('is_read', false);
  }
  catch(error){
    print('error $error');
  }
}

//Marks a single notification as read (used when one notification is tapped)
Future<void> markReadOne(String notificationId) async {
  try{
    await Supabase.instance.client
      .from('notifications')
      .update({'is_read': true})
      .eq('notification_id', notificationId);
  }
  catch(error){
    print('error $error');
  }
}

//Displays time for notification
String notificationTimeAgo(DateTime? time) {
  if(time == null){
    return '';
  }
  final diff = DateTime.now().difference(time.toLocal());
  if(diff.inMinutes < 1){
    return 'Just now';
  }
  if(diff.inMinutes < 60){
    return '${diff.inMinutes} min ago';
  }
  if(diff.inHours < 24){
    return '${diff.inHours} hr ago';
  }
  if(diff.inDays == 1){
    return 'Yesterday';
  }
  return '${diff.inDays} days ago';
}

//Written by Vincent Nguyen 
//Deletes a notification
Future<bool> deleteNotification(String notification_id) async {
  try{
    await Supabase.instance.client
      .from('notifications')
      .delete()
      .eq('notification_id', notification_id);
    return true;
  }
  catch(error){
    print('error $error');
    return false;
  }
}

//Written by Vincent Nguyen 
//Deletes all notifications
Future<bool> clearNotifications(bool role, String recipientId) async {
  try{
    await Supabase.instance.client
      .from('notifications')
      .delete()
      .eq(_recipientCol(role), recipientId);
    return true;
  }
  catch(error){
    print('error $error');
    return false;
  }
}


//Written by Vincent Nguyen 
//Notifications are grouped now into Today / Earlier (Earlier implies any time other than today)
String notificationSection(DateTime? time){
  if(time == null){
    return 'Earlier';
  }
  final loc = time.toLocal();
  final now = DateTime.now();
  if(loc.year == now.year
    && loc.month == now.month
    && loc.day == now.day){
      return 'Today';
  }
  return 'Earlier';
}

