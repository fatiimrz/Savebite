import 'dart:async';

import 'package:flutter/material.dart';

import '../pages/notifications_page.dart';
import '../services/notifications_service.dart';
import '../services/push_service.dart';
import '../theme/app_theme.dart';

class NotificationBell extends StatefulWidget {
  final bool role;
  //Edited by Vincent Nguyen 11/06/26
  //directs user to the right screen when a notification is tapped
  final void Function(AppNotification notification)? onOpen;

  const NotificationBell({super.key, required this.role, this.onOpen});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  String? _recipientId;
  Stream<List<AppNotification>>? _stream;
  StreamSubscription<AppNotification>? _pushTapSub;
  // Last known list, so the badge does not flicker while the stream restarts.
  List<AppNotification>? _lastItems;

  @override
  void initState() {
    super.initState();
    _loadRecipient();
  }

  Future<void> _loadRecipient() async {
    final id = await fetchRecipientId(widget.role);
    if (!mounted || id == null) {
      return;
    }
    setState(() {
      _recipientId = id;
      _stream = listNotifications(widget.role, id);
    });

    registerForPush(widget.role, id);
    _openPushTap();
    _pushTapSub = pushTaps.listen((_) => _openPushTap());
  }

  // Restarts the stream so the badge re-reads the database (read status changed).
  void _refresh() {
    final id = _recipientId;
    if (!mounted || id == null) {
      return;
    }
    setState(() {
      _stream = listNotifications(widget.role, id);
    });
  }

  //Edited by Vincent Nguyen 11/06/26
  //directs user to the right screen when tapped
  Future<void> _openNotifications() async {
    final id = _recipientId;
    if (id == null) {
      return;
    }
    final tapped = await Navigator.push<AppNotification>(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsPage(role: widget.role, recipientId: id),
      ),
    );
    _refresh();

    if (tapped == null || !mounted) {
      return;
    }

    final onOpen = widget.onOpen;
    if (onOpen != null) {
      onOpen(tapped);
    }
  }

  //Written by Vincent Nguyen 11/08/26
  //Redirects user to repsective screen similar to tapping notification inside the app
  void _openPushTap() {
    final onOpen = widget.onOpen;
    if (onOpen == null || !mounted) {
      return;
    }
    final tap = takePendingPush();
    if (tap == null) {
      return;
    }
    onOpen(tap);
  }

  @override
  void dispose() {
    _pushTapSub?.cancel();
    super.dispose();
  }

  Widget _buildBell(int unread) {
    String badgeText = '$unread';
    if (unread > 9) {
      badgeText = '9+';
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: _openNotifications,
          tooltip: 'Notifications',
          icon: const Icon(
            Icons.notifications_none,
            color: AppTheme.iconGrey,
            size: 28,
          ),
        ),
        if (unread > 0)
          Positioned(
            right: 4,
            top: 2,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: AppTheme.seed,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final stream = _stream;
    if (stream == null) {
      return _buildBell(0);
    }

    return StreamBuilder<List<AppNotification>>(
      stream: stream,
      builder: (context, snapshot) {
        int unread = 0;
        if (snapshot.data != null) {
          _lastItems = snapshot.data;
        }
        final items = _lastItems;
        if (items != null) {
          for (final item in items) {
            if (!item.isRead) {
              unread++;
            }
          }
        }
        return _buildBell(unread);
      },
    );
  }
}
