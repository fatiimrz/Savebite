import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:frontend/services/notifications_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

StreamSubscription<String>? _tokenRefreshSubscription;

//Written by Vincent Nguyen 
//Gets phone push token and saves it to the database
Future<void> registerForPush(bool role, String recipientId) async {
  try{
    final message = FirebaseMessaging.instance;
    final settings = await message.requestPermission();

    if(settings.authorizationStatus == AuthorizationStatus.denied){
      print('Push: permission denied');
      return;
    }

    final token = await message.getToken();
    if(token == null){
      print('Push: no token');
      return;
    }

    await _saveToken(token, role, recipientId);

    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
      await _saveToken(newToken, role, recipientId);
    });
  }
  catch(error){
    print('error $error');
  }
}

//Written by Vincent Nguyen 
Future<void> _saveToken(String token, bool role, String recipientId) async {
  final row = <String, dynamic>{
    'token': token,
    'platform': 'android',
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  };

  if(role){
    row['business_id'] = recipientId;
    row['customer_id'] = null;
  }
  else{
    row['customer_id'] = recipientId;
    row['business_id'] = null;
  }

  try{
    await Supabase.instance.client
      .from('device_tokens')
      .upsert(row, onConflict: 'token');
  }
  catch(error){
    print('error $error');
  }
}

//Written by Vincent Nguyen 
Future<void> unregisterPush() async {
  try{
    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = null;
    final token = await FirebaseMessaging.instance.getToken();

    if(token == null){
      return;
    }

    await Supabase.instance.client
      .from('device_tokens')
      .delete()
      .eq('token', token);
  }
  catch(error){
    print('error $error');
  }
}

AppNotification? _pendingPush;

final StreamController<AppNotification> _pushTapController = StreamController<AppNotification>.broadcast();

Stream<AppNotification> get pushTaps => _pushTapController.stream;

//Written by Vincent Nguyen 
AppNotification _notificationFromPush(RemoteMessage push){
  String? listing_id = push.data['listing_id']?.toString();
  if(listing_id != null && listing_id.isEmpty){
    listing_id = null;
  }

  return AppNotification(
    id: (push.data['notification_id'] ?? '').toString(), 
    type: (push.data['type'] ?? '').toString(), 
    title: push.notification?.title ?? '', 
    message: push.notification?.body ?? '', 
    isRead: false, 
    createdAt: DateTime.now(),
    listingId: listing_id,
    );
}

//Written by Vincent Nguyen 
Future<void> setupPushTaps() async {
  try{
    final first = await FirebaseMessaging.instance.getInitialMessage();
    if(first != null){
      _pendingPush = _notificationFromPush(first);
    }

    FirebaseMessaging.onMessageOpenedApp.listen((push){
      final tap = _notificationFromPush(push);
      _pendingPush = tap;
      _pushTapController.add(tap);
    });
  }
  catch(error){
    print('error $error');
  }
}

AppNotification? takePendingPush(){
  final tap = _pendingPush;
  _pendingPush = null;
  return tap;
}
