import 'package:flutter/material.dart';

import '../widgets/close_form.dart';
import '../services/notifications_service.dart';
import '../theme/app_theme.dart';

//Edited by Vincent Nguyen
//No longer hardcoded, uses actual data from notifications table from supabase
//Edited by Vincent Nguyen 11/06/26
//Can now tap on notification, can now delete all notifications
class NotificationsPage extends StatefulWidget {
  final bool role;
  final String recipientId;

  const NotificationsPage({
    super.key,
    required this.role,
    required this.recipientId,
  });

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late Stream<List<AppNotification>> _stream;

  final Set<String> _hiddenIds = {};

  List<AppNotification> _visible = [];

  List<AppNotification>? _lastItems;

  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _stream = listNotifications(widget.role, widget.recipientId);
  }

  //Only the tapped notification is marked read (see onTap in _notificationCard)
  Future<void> _openNotification(AppNotification notification) async {
    if (!notification.isRead) {
      await markReadOne(notification.id);
    }
    if (!mounted) {
      return;
    }
    Navigator.pop(context, notification);
  }

  void _retryStream() {
    if (_retrying) {
      return;
    }
    _retrying = true;
    Future.delayed(const Duration(seconds: 2), () {
      _retrying = false;
      if (!mounted) {
        return;
      }
      setState(() {
        _stream = listNotifications(widget.role, widget.recipientId);
      });
    });
  }

  Future<void> _confirmClearAll() async {
    if (_visible.isEmpty) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: CloseForm(
          title: 'Clear all notifications?',
          onClose: () => Navigator.pop(dialogContext, false),
        ),
        content: const Text('This removes every notification on this page.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) {
      return;
    }

    final ids = _visible.map((n) => n.id).toList();
    setState(() => _hiddenIds.addAll(ids));

    final success = await clearNotifications(widget.role, widget.recipientId);
    if (!success && mounted) {
      setState(() => _hiddenIds.removeAll(ids));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not clear notifications. Try again.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _deleteOne(AppNotification notification) async {
    setState(() => _hiddenIds.add(notification.id));

    final success = await deleteNotification(notification.id);
    if (!success && mounted) {
      setState(() => _hiddenIds.remove(notification.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete notification.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _emptyState() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notifications_none, size: 52, color: AppTheme.iconGrey),
            SizedBox(height: 12),
            Text(
              'No notifications yet',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.headingDark,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Updates about your orders will show up here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.bodyGrey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8, left: 2),
      child: Text(
        text,
        style: const TextStyle(
          color: AppTheme.headingDark,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _notificationCard(AppNotification notification) {
    Color background = Colors.white;
    if (!notification.isRead) {
      background = AppTheme.seed.withValues(alpha: 0.07);
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.fieldBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppTheme.seed.withValues(alpha: 0.10),
            child: Icon(
              notificationIcon(notification.type),
              color: AppTheme.seed,
              size: 20,
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        notification.title,
                        style: const TextStyle(
                          color: AppTheme.headingDark,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!notification.isRead)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.seed,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text(
                          'NEW',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),

                if (notification.message.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    notification.message,
                    style: const TextStyle(
                      color: AppTheme.bodyGrey,
                      fontSize: 12,
                    ),
                  ),
                ],

                const SizedBox(height: 4),

                Text(
                  notificationTimeAgo(notification.createdAt),
                  style: const TextStyle(
                    color: AppTheme.bodyGrey,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  //Written by Vincent Nguyen 11/06/26
  //Interactive cards, also can be deleted by swiping left
  Widget _swipeableCard(AppNotification notification) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey(notification.id),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: Colors.red.shade400,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.delete_outline, color: Colors.white),
        ),
        onDismissed: (_) => _deleteOne(notification),
        child: GestureDetector(
          onTap: () => _openNotification(notification),
          child: _notificationCard(notification),
        ),
      ),
    );
  }

  //Written by Vincent Nguyen 11/06/26
  //Splits into sections based on date Today / Earlier
  List<Widget> _buildRows(List<AppNotification> items) {
    final rows = <Widget>[];
    String lastSection = '';

    for (final notification in items) {
      final section = notificationSection(notification.createdAt);
      if (section != lastSection) {
        rows.add(_sectionHeader(section));
        lastSection = section;
      }
      rows.add(_swipeableCard(notification));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Notifications'),
        centerTitle: true,
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
        actions: [
          TextButton(
            onPressed: _confirmClearAll,
            child: const Text('Clear all'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: StreamBuilder<List<AppNotification>>(
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  debugPrint('error ${snapshot.error}');
                  _retryStream();
                }

                List<AppNotification>? items = snapshot.data;

                if (items != null) {
                  _lastItems = items;
                } else {
                  items = _lastItems;
                }

                if (items == null) {
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text(
                        'Could not load notifications.',
                        style: TextStyle(color: AppTheme.bodyGrey),
                      ),
                    );
                  }
                  return const Center(child: CircularProgressIndicator());
                }

                final visible = <AppNotification>[];
                for (final item in items) {
                  if (!_hiddenIds.contains(item.id)) {
                    visible.add(item);
                  }
                }
                _visible = visible;

                if (visible.isEmpty) {
                  return _emptyState();
                }

                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: _buildRows(visible),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
