import 'dart:typed_data';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';

import '../services/admin_service.dart';

import 'package:firebase_auth/firebase_auth.dart';

import '../utils/validators.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

import 'customer_store_reviews_page.dart';
import '../services/hot_deal_settings_service.dart';

import 'package:google_places_flutter/google_places_flutter.dart';
import 'package:google_places_flutter/model/prediction.dart';

import '../theme/app_theme.dart';
import '../services/business_profile_service.dart';
import '../services/category_service.dart';
import '../services/business_analytics.dart';
import 'add_listing_screen.dart';
import 'edit_listing_screen.dart';
import '../services/delete_business_listing.dart';
import 'profile_avatar.dart';
import 'qr_scanner_screen.dart';
import '../widgets/notification_bell.dart';
import '../widgets/customer_review_dialog.dart';
import '../services/notifications_service.dart';
import '../services/push_service.dart';
import '../widgets/close_form.dart';

//Written by Vincent Nguyen 10/17/26
String _convertTime(TimeOfDay time) {
  return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';
}

TimeOfDay _parseTime(String time) {
  final delimTime = time.split(':');
  return TimeOfDay(
    hour: int.parse(delimTime[0]),
    minute: int.parse(delimTime[1]),
  );
}

int _convertMinutes(String time) {
  final parts = time.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

const _nameOfDays = {
  'mon': 'Monday',
  'tue': 'Tuesday',
  'wed': 'Wednesday',
  'thu': 'Thursday',
  'fri': 'Friday',
  'sat': 'Saturday',
  'sun': 'Sunday',
};

/// Format "21:00:00" or "21:00" → "9:00 PM", pass-through if unparseable.
String _formatPickupTime(String raw) {
  final parts = raw.split(':');
  if (parts.length >= 2) {
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h != null && m != null && h < 24 && m < 60) {
      final period = h >= 12 ? 'PM' : 'AM';
      final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
      return '$h12:${m.toString().padLeft(2, '0')} $period';
    }
  }
  return raw;
}

class BusinessLandingPage extends StatefulWidget {
  const BusinessLandingPage({super.key});

  @override
  State<BusinessLandingPage> createState() => _BusinessLandingPageState();
}

class _BusinessLandingPageState extends State<BusinessLandingPage> {
  int _currentIndex = 0;
  final _svc = BusinessProfileService();
  final ScrollController _ordersScrollController = ScrollController();
  // Keys removed — orders/listings now shown on detail pages
  Uint8List? _profileImageBytes;
  final GlobalKey _pendingKey = GlobalKey();
  final GlobalKey _completedKey = GlobalKey();
  bool _uploadingPhoto = false;
  final ImagePicker _picker = ImagePicker();
  BusinessAnalytics _analytics = BusinessAnalytics.empty();
  Map<String, int> _locationData = {};
  List<AppNotification> _adminNotifications = [];

  String get _userEmail =>
      FirebaseAuth.instance.currentUser?.email ?? 'business@savebite.com';
  String get _userInitial =>
      _userEmail.isNotEmpty ? _userEmail[0].toUpperCase() : 'B';

  //returns first character of the business name
  String _businessInitial() {
    final name = (_svc.profile['business_name'] ?? '').toString();
    if (name.isNotEmpty) {
      return name[0].toUpperCase();
    }
    return _userInitial;
  }

  @override
  void initState() {
    super.initState();
    _svc.addListener(_onDataChanged);
    HotDealSettings.load().then((_) {
      if (mounted) {
        setState(() {});
      }
    });
    // Load listings, orders, and order distribution
    _svc.loadListings().then((_) async {
      await _svc.loadOrders();

      final distribution = await _svc.loadOrderDistributionByArea();

      if (mounted) {
        setState(() {
          _locationData = distribution;
        });
      }
    });

    // Keep the existing analytics feature from main.
    _loadAnalytics();
    _loadAdminNotifications();
  }

  @override
  void dispose() {
    _ordersScrollController.dispose();
    _svc.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() {
    if (mounted) setState(() {});
  }

  //Written by Vincent Nguyen 10/27/26
  Future<void> _loadAnalytics() async {
    final result = await fetchBusinessAnalytics();
    if (!mounted) {
      return;
    }
    setState(() {
      _analytics = result;
    });
  }

  Future<void> _loadAdminNotifications() async {
    try {
      final recipientId = await fetchRecipientId(true);
      if (recipientId == null || !mounted) return;
      final rows = await Supabase.instance.client
          .from('notifications')
          .select()
          .eq('business_id', recipientId)
          .inFilter('type', ['listing_deleted', 'info_requested'])
          .eq('is_read', false)
          .order('created_at', ascending: false)
          .limit(10);
      if (!mounted) return;
      setState(() {
        _adminNotifications = (rows as List)
            .map((r) => AppNotification.fromJson(Map<String, dynamic>.from(r)))
            .toList();
      });
      print(
        '[BizLanding] Loaded ${_adminNotifications.length} admin notifications',
      );
    } catch (e) {
      print('[BizLanding] Failed to load admin notifications: $e');
    }
  }

  Future<void> _dismissAdminNotification(AppNotification notif) async {
    try {
      await Supabase.instance.client
          .from('notifications')
          .update({'is_read': true})
          .eq('notification_id', notif.id);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _adminNotifications.removeWhere((n) => n.id == notif.id);
    });
  }

  void _showAdminNotificationDetail(AppNotification notif) {
    if (notif.type == 'info_requested') {
      _showInfoResponseDialog(notif);
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              notif.type == 'listing_deleted'
                  ? Icons.delete_outline
                  : Icons.info_outline,
              color: notif.type == 'listing_deleted' ? Colors.red : Colors.blue,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(notif.title, style: const TextStyle(fontSize: 16)),
            ),
          ],
        ),
        content: Text(notif.message, style: const TextStyle(fontSize: 14)),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _dismissAdminNotification(notif);
            },
            style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _showInfoResponseDialog(AppNotification notif) {
    final responseCtrl = TextEditingController();
    bool _sending = false;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Close',
                onPressed: () => Navigator.pop(ctx),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 8),
              const Icon(Icons.info_outline, color: Colors.blue),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Admin Request', style: TextStyle(fontSize: 16)),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'The admin has requested:',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Text(
                    notif.message,
                    style: TextStyle(fontSize: 14, color: Colors.blue.shade900),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Your Response:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: responseCtrl,
                  maxLines: 5,
                  decoration: InputDecoration(
                    hintText: 'Provide the requested information...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: Colors.blue,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton.icon(
              onPressed: _sending
                  ? null
                  : () async {
                      final response = responseCtrl.text.trim();
                      if (response.isEmpty) return;
                      setDlgState(() => _sending = true);
                      try {
                        final bizId = await fetchRecipientId(true);
                        if (bizId != null) {
                          await AdminService.submitInfoResponse(
                            businessId: bizId,
                            response: response,
                          );
                          await _dismissAdminNotification(notif);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Response submitted successfully! The admin will review your information.',
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );
                          }
                        }
                      } catch (e) {
                        setDlgState(() => _sending = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Failed to submit: \$e'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      }
                    },
              style: FilledButton.styleFrom(backgroundColor: Colors.blue),
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send),
              label: Text(_sending ? 'Sending...' : 'Submit Response'),
            ),
          ],
        ),
      ),
    );
  }

  //Shown instead of a chart when the business has no orders yet
  Widget _noOrderDataCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.fieldBorder),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Column(
        children: [
          Icon(Icons.bar_chart, color: AppTheme.bodyGrey, size: 32),
          SizedBox(height: 8),
          Text(
            'No orders yet',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: AppTheme.headingDark,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'No customer orders yet',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
          ),
        ],
      ),
    );
  }

  // ─────────────────── NAVIGATION HELPERS ───────────────────

  void _openComingSoon(String title) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _ComingSoonPage(title: title)),
    );
  }

  void _goToOrdersSection(GlobalKey? sectionKey) {
    setState(() => _currentIndex = 0);
    if (sectionKey != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final keyContext = sectionKey.currentContext;
        if (keyContext != null) {
          Scrollable.ensureVisible(
            keyContext,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeInOut,
          );
        }
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_ordersScrollController.hasClients) {
          _ordersScrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeInOut,
          );
        }
      });
    }
  }

  /// Open QR scanner and handle result
  Future<void> _openQrScanner() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (code != null && mounted) {
      final order = await _svc.verifyPickup(code);
      if (order != null) {
        final confirmed = await _showPickupConfirmation(order);
        if (confirmed == true && mounted) {
          await showCustomerReviewDialog(context, order);
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Order not found or already completed: $code'),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Show pickup confirmation dialog with payment method selection
  Future<bool?> _showPickupConfirmation(Map<String, dynamic> order) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        String? selectedPayment;
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final title = order['listing_title']?.toString() ?? 'Order';
            final customerName =
                order['customer_name']?.toString() ?? 'Customer';
            final quantity = order['quantity']?.toString() ?? '1';
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(ctx, false),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.check_circle_outline,
                    color: AppTheme.seed,
                    size: 28,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Confirm Pickup',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.seed.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Customer: $customerName',
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            'Qty: $quantity',
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Payment Method',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...['Cash', 'Credit/Debit Card'].map((method) {
                      return RadioListTile<String>(
                        value: method,
                        groupValue: selectedPayment,
                        title: Text(
                          method,
                          style: const TextStyle(fontSize: 14),
                        ),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        activeColor: AppTheme.seed,
                        onChanged: (val) =>
                            setDialogState(() => selectedPayment = val),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: selectedPayment != null
                      ? () => Navigator.pop(ctx, true)
                      : null,
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
                  child: const Text('Confirm Pickup'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  //Written by Vincent Nguyen 11/07/26
  //Redirects business to correct screen after clicking on notification
  //Listing notifications will send business to inactive listings, while order notifications will go to order history
  //Opens admin notification for more details
  
  Future<void> _openFromNotification(AppNotification notification) async {
    if (notification.type == 'info_requested' ||
        notification.type == 'listing_deleted' ||
        notification.type == 'rejected' ||
       notification.type == 'approved') {
     if (notification.type == 'approved' ||
          notification.type == 'rejected') {
       await _svc.loadListings();

        if (!mounted) {
          return;
        }

       setState(() {});
     }

      _showAdminNotificationDetail(notification);
     return;
   }

    if (notification.type == 'sold_out' ||
        notification.type == 'listing_expired') {
      await _svc.loadListings();
      if (!mounted) {

        return;
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _ListingsDetailPage(
            title: 'Inactive Listings',
            listings: _svc.listings
                .where((l) => l['status'] != 'active')
                .toList(),
            onEdit: _openEditListing,
            onDelete: (id) {
              _confirmDeleteListing(id);
            },
            onDuplicate: (listing) => _duplicateListing(listing),
            onRefresh: () async {
              await _svc.loadListings();
              if (mounted) {
                setState(() {});
              }
            },
          ),
        ),
      );
      return;
    }
    await _svc.loadOrders();
    if (!mounted) {
      return;
    }
    setState(() {});
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _OrderHistoryPage(orders: _svc.orders)),
    );
  }

  //Edited by Vincent Nguyen 10/24/26
  //Businesses can upload their profile image
  Future<void> _pickProfileImage() async {
    final hasPhoto = (_svc.profile['profile_image_url'] ?? '')
        .toString()
        .isNotEmpty;

    final choice = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Change Profile Photo',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.headingDark,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppTheme.seed,
                ),
                title: const Text('Choose from Gallery'),
                onTap: () => Navigator.pop(context, 'gallery'),
              ),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_outlined,
                  color: AppTheme.seed,
                ),
                title: const Text('Take a Photo'),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
              if (hasPhoto)
                ListTile(
                  leading: Icon(
                    Icons.delete_outline,
                    color: Colors.red.shade400,
                  ),
                  title: Text(
                    'Remove Photo',
                    style: TextStyle(color: Colors.red.shade400),
                  ),
                  onTap: () => Navigator.pop(context, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );

    if (choice == null) {
      return;
    }

    if (choice == 'remove') {
      setState(() => _uploadingPhoto = true);
      final removed = await _svc.deleteProfileImage();
      if (!mounted) return;
      setState(() => _uploadingPhoto = false);
      _showPhotoResult(
        removed,
        'Profile photo removed',
        'Failed to remove photo',
      );
      return;
    }

    ImageSource source = ImageSource.gallery;
    if (choice == 'camera') {
      source = ImageSource.camera;
    }

    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null) {
      return;
    }

    final bytes = await picked.readAsBytes();
    final extension = picked.name.split('.').last;

    setState(() => _uploadingPhoto = true);
    final saved = await _svc.updateProfileImage(bytes, extension);
    if (!mounted) return;
    setState(() => _uploadingPhoto = false);
    _showPhotoResult(saved, 'Profile photo updated', 'Failed to update photo');
  }

  void _showPhotoResult(bool success, String successText, String failText) {
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successText),
          backgroundColor: AppTheme.accent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(failText),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ─────────────────── EDIT HELPERS ───────────────────

  //Edit by Vincent Nguyen 11/30/26
  //Changed edit field so uses dismiss "x" instead of cancel button
  Future<void> _editField(
    String field,
    String label, {
    String? hint,
    int maxLines = 1,
  }) async {
    final controller = TextEditingController(
      text: _svc.profile[field]?.toString() ?? '',
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: CloseForm(
          title: 'Edit $label',
          onClose: () => Navigator.pop(ctx),
        ),
        contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: maxLines,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: hint ?? 'Enter $label',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    //Edited by Vincent Nguyen 10/17/26
    if (result != null &&
        result.isNotEmpty &&
        result != (_svc.profile[field]?.toString() ?? '')) {
      final response = await _svc.updateField(field, result);
      if (!mounted) return;
      if (response == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$label updated'),
            backgroundColor: AppTheme.accent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$label update failed'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Edit phone with validation.
  Future<void> _editPhone() async {
    final controller = TextEditingController(
      text: _svc.profile['phone']?.toString() ?? '',
    );
    String? errorText;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: CloseForm(
            title: 'Edit Phone',
            onClose: () => Navigator.pop(ctx),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: 'e.g. (313) 555-0123',
              errorText: errorText,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
              onPressed: () {
                final validationResult = Validators.phone(
                  controller.text.trim(),
                );
                if (validationResult != null) {
                  setDialogState(() => errorText = validationResult);
                  return;
                }
                Navigator.pop(ctx, controller.text.trim());
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result != null &&
        result.isNotEmpty &&
        result != (_svc.profile['phone']?.toString() ?? '')) {
      final response = await _svc.updateField('phone', result);
      if (!mounted) return;
      if (response == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Phone updated'),
            backgroundColor: AppTheme.accent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Phone update failed'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Edit address using Google Places autocomplete.
  //Edited by Vincent Nguyen 11/30/26
  //Changed edit address to use dismiss "x" instead of cancel button
  Future<void> _editAddress() async {
    final _addressCtrl = TextEditingController(
      text: _svc.profile['address']?.toString() ?? '',
    );
    final _cityCtrl = TextEditingController();
    final _stateCtrl = TextEditingController();
    final _zipCtrl = TextEditingController();
    String? selectedAddress;
    String pickedStreet = '';
    double? latitude;
    double? longitude;
    String? errorMessage;

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: CloseForm(
                title: 'Edit Address',
                onClose: () => Navigator.pop(dialogContext),
              ),
              contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GooglePlaceAutoCompleteTextField(
                        textEditingController: _addressCtrl,
                        googleAPIKey: "AIzaSyAUxjBPwushYeag80z1uiO1FK75XzKSiOE",
                        boxDecoration: const BoxDecoration(),
                        inputDecoration: const InputDecoration(
                          labelText: '123 Main Street',
                          prefixIcon: Icon(Icons.location_on_outlined),
                        ),
                        debounceTime: 500,
                        isLatLngRequired: true,
                        getPlaceDetailWithLatLng: (Prediction prediction) {
                          latitude = double.tryParse(prediction.lat ?? '');
                          longitude = double.tryParse(prediction.lng ?? '');
                          pickedStreet = _addressCtrl.text.trim();
                          selectedAddress = _addressCtrl.text.trim();
                        },
                        itemClick: (Prediction prediction) {
                          final description = prediction.description ?? '';
                          final addressParts = description.split(',');
                          if (addressParts.isNotEmpty) {
                            _addressCtrl.text = addressParts[0].trim();
                          }
                          if (addressParts.length >= 3) {
                            setDialogState(() {
                              _cityCtrl.text = addressParts[1].trim();
                              int stateZipIndex;
                              if (addressParts.length >= 4) {
                                stateZipIndex = addressParts.length - 2;
                              } else {
                                stateZipIndex = 2;
                              }
                              final stateZip = addressParts[stateZipIndex]
                                  .trim()
                                  .split(' ');
                              if (stateZip.isNotEmpty) {
                                _stateCtrl.text = stateZip[0].trim();
                              }
                            });
                          }
                          selectedAddress = description;
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _cityCtrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'City',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _stateCtrl,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                labelText: 'State',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _zipCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Zip code',
                        ),
                      ),
                      if (errorMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
                  onPressed: () {
                    if (latitude == null ||
                        longitude == null ||
                        _addressCtrl.text.trim() != pickedStreet) {
                      setDialogState(() {
                        errorMessage = 'Please choose your address from the drop down menu';
                      });
                      return;
                    }

                    // Build full address from parts
                    final street = _addressCtrl.text.trim();
                    final city = _cityCtrl.text.trim();
                    final state = _stateCtrl.text.trim();
                    final zip = _zipCtrl.text.trim();
                    String addr;
                    if (city.isNotEmpty || state.isNotEmpty || zip.isNotEmpty) {
                      addr = '$street, $city, $state $zip'.trim();
                    } else {
                      addr = selectedAddress ?? street;
                    }
                    Navigator.pop(dialogContext, addr);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    if (result != null &&
        result.isNotEmpty &&
        result != (_svc.profile['address']?.toString() ?? '')) {
      if (latitude == null || longitude == null) {
        return;
      }
      final response = await _svc.updateAddress(result, latitude!, longitude!);
      if (!mounted) return;
      if (response == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Address updated'),
            backgroundColor: AppTheme.accent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Address update failed'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Edit category using a dropdown picker (matches add-listing categories).
  Future<void> _editCategory() async {
    final categories = await CategoryService.getCategories();
    String current = _svc.profile['category']?.toString() ?? 'Other';
    if (!categories.contains(current)) current = 'Other';
    String selected = current;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: CloseForm(
            title: 'Edit Category',
            onClose: () => Navigator.pop(ctx),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          content: DropdownButtonFormField<String>(
            value: selected,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.category_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            items: categories
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (v) => setDialogState(() => selected = v ?? 'Other'),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
              onPressed: () => Navigator.pop(ctx, selected),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result != null && result != current) {
      final response = await _svc.updateField('category', result);
      if (!mounted) return;
      if (response == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Category updated to $result'),
            backgroundColor: AppTheme.accent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Category update failed'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Confirm before deleting a listing — warns if it has active orders.
  Future<void> _confirmDeleteListing(String id) async {
    final listing = _svc.getListingById(id);
    final title = listing?['title'] ?? 'this listing';
    final imageUrls = List<String>.from(listing?['image_urls'] ?? []);

    // Fetch active orders from Supabase (same as edit listing screen)
    final orders = await fetchListingOrders(id);
    if (!mounted) return;

    String message = 'This will permanently remove this listing.';
    String deleteText = 'Delete';
    if (orders.isNotEmpty) {
      message =
          '${orders.length} customers still have open orders for this listing. Please contact them before you delete it';
      deleteText = 'Delete anyways';
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: CloseForm(
          title: 'Delete Listing?',
          onClose: () => Navigator.pop(ctx, false),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              if (orders.isNotEmpty) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: orders.length,
                    separatorBuilder: (_, __) => const Divider(height: 16),
                    itemBuilder: (_, i) {
                      final order = orders[i];
                      final quantity = order['quantity'];
                      final itemWord = quantity == 1 ? 'item' : 'items';
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.person_outline,
                            color: AppTheme.seed,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  order['customer_name'].toString(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.headingDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Ordered $quantity $itemWord',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                SelectableText(
                                  order['phone_number'].toString(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.seed,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(deleteText),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final success = await deleteBusinessListing(id, title, imageUrls);
      if (!mounted) return;
      if (success) {
        await _svc.loadListings();
        if (mounted) setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Listing deleted'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to delete listing'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Show a Cupertino-style time picker bottom sheet matching edit listing style.
  Future<TimeOfDay?> _showCupertinoTimePicker(
    TimeOfDay initial,
    String title,
  ) async {
    TimeOfDay? result;
    int tempMinutes = initial.hour * 60 + initial.minute;
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SizedBox(
          height: 300,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close, color: AppTheme.bodyGrey),
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(ctx),
                    ),
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        result = TimeOfDay(
                          hour: tempMinutes ~/ 60,
                          minute: tempMinutes % 60,
                        );
                        Navigator.pop(ctx);
                      },
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          color: AppTheme.seed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  initialDateTime: DateTime(
                    2024,
                    1,
                    1,
                    initial.hour,
                    initial.minute,
                  ),
                  onDateTimeChanged: (dt) =>
                      tempMinutes = dt.hour * 60 + dt.minute,
                ),
              ),
            ],
          ),
        );
      },
    );
    return result;
  }

  //Edited by Vincent Nguyen 10/17/26
  //Included time picker for user to enter time
  //Ensures closing time is always 1 hour ahead of opening time if business opening time equals closing time
  //Edited by Vincent Nguyen 11/30/26
  //Now uses dismiss "x" top left corner instead of red cancel button
  Future<void> _editHours() async {
    final existing = (_svc.profile['business_hours'] as Map?) ?? {};

    final draft = <String, Map<String, String>>{};
    existing.forEach((day, v) {
      draft[day as String] = {
        'open': (v['open'] ?? '09:00:00') as String,
        'close': (v['close'] ?? '17:00:00') as String,
      };
    });

    final save = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: CloseForm(
            title: 'Business Hours',
            onClose: () => Navigator.pop(context, false),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: _nameOfDays.entries.map((e) {
                final key = e.key;
                final isOpen = draft.containsKey(key);
                return Row(
                  children: [
                    Checkbox(
                      value: isOpen,
                      onChanged: (v) => setLocal(() {
                        if (v == true) {
                          draft[key] = {
                            'open': '09:00:00',
                            'close': '17:00:00',
                          };
                        } else {
                          draft.remove(key);
                        }
                      }),
                    ),
                    SizedBox(width: 44, child: Text(e.value.substring(0, 3))),
                    if (isOpen) ...[
                      TextButton(
                        onPressed: () async {
                          final time = await _showCupertinoTimePicker(
                            _parseTime(draft[key]!['open']!),
                            'Opening Time',
                          );

                          if (time != null) {
                            setLocal(
                              () => draft[key]!['open'] = _convertTime(time),
                            );
                            final openMins = time.hour * 60 + time.minute;
                            final closeParts = draft[key]!['close']!.split(':');
                            final closeMins =
                                int.parse(closeParts[0]) * 60 +
                                int.parse(closeParts[1]);

                            if (closeMins <= openMins) {
                              final newCloseHour = (time.hour + 1).clamp(0, 23);
                              draft[key]!['close'] =
                                  '${newCloseHour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';
                            }
                          }
                        },
                        child: Text(
                          _parseTime(draft[key]!['open']!).format(context),
                        ),
                      ),
                      const Text('-'),
                      TextButton(
                        onPressed: () async {
                          final time = await _showCupertinoTimePicker(
                            _parseTime(draft[key]!['close']!),
                            'Closing Time',
                          );
                          if (time != null) {
                            final closeMins = time.hour * 60 + time.minute;
                            final openParts = draft[key]!['open']!.split(':');
                            final openMins =
                                int.parse(openParts[0]) * 60 +
                                int.parse(openParts[1]);

                            if (closeMins > openMins) {
                              setLocal(
                                () => draft[key]!['close'] = _convertTime(time),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Closing time must be set after opening time',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                        child: Text(
                          _parseTime(draft[key]!['close']!).format(context),
                        ),
                      ),
                    ] else ...[
                      const Text(
                        'Closed',
                        style: TextStyle(color: AppTheme.bodyGrey),
                      ),
                    ],
                  ],
                );
              }).toList(),
            ),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (save != true) {
      return;
    }

    final response = await _svc.updateHours(draft);
    if (!mounted) return;
    if (response == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hours updated'),
          backgroundColor: AppTheme.accent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hours failed to update'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  //Written by Vincent Nguyen 10/17/26
  //Displays hours
  String _displayHours(Map? hours) {
    if (hours == null || hours.isEmpty) {
      return 'Hours not setup yet!';
    }
    final keys = _nameOfDays.keys.toList();
    final td = hours[keys[DateTime.now().weekday - 1]];
    if (td == null) {
      return 'Closed for Today!';
    }
    final open = _parseTime(td['open']).format(context);
    final close = _parseTime(td['close']).format(context);
    return 'Today: $open - $close';
  }

  // ─────────────────── BUILD ───────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _currentIndex,
          children: [
            _buildHomePage(),
            const AddListingScreen(),
            _buildScanPage(),
            _buildProfilePage(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) {
          setState(() => _currentIndex = i);
          // When Scan tab is tapped, immediately open QR scanner
          if (i == 2) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _openQrScanner();
            });
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle),
            label: 'Add',
          ),
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner_outlined),
            selectedIcon: Icon(Icons.qr_code_scanner),
            label: 'Scan',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  // ══════════════════════ HOME TAB (DASHBOARD) ══════════════════════

  Widget _buildHomePage() {
    final listings = _svc.listings;
    final orders = _svc.orders;
    final profile = _svc.profile;

    // Counts using new terminology

    final completedCount = orders
        .where((o) => o['status'] == 'picked_up' || o['status'] == 'completed')
        .length;
    final noShowCount = orders.where((o) => o['status'] == 'no_show').length;
    final reservedTodayCount = orders
        .where(
          (o) =>
              o['status'] == 'pending' ||
              o['status'] == 'confirmed' ||
              o['status'] == 'ready_for_pickup' ||
              o['status'] == 'reserved',
        )
        .length;
    final totalPickedUp = completedCount;
    final activeListings = listings
        .where((l) => l['status'] == 'active')
        .length;
    final totalItems = listings.fold<int>(
      0,
      (sum, l) => sum + ((l['quantity'] as num?)?.toInt() ?? 0),
    );

    // Revenue calculations from real listing data
    final activeListingsList = listings
        .where((l) => l['status'] == 'active')
        .toList();
    final inactiveListings = listings
        .where((l) => l['status'] != 'active')
        .length;
    final potentialActiveRevenue = activeListingsList.fold<double>(
      0,
      (sum, l) =>
          sum +
          ((l['discount_price'] as num?)?.toDouble() ?? 0) *
              ((l['quantity'] as num?)?.toInt() ?? 0),
    );

    double completedRevenue = 0;
    double reservedRevenue = 0;
    for (final o in orders) {
      final status = o['status'];
      final paid = (o['total_price'] as num?)?.toDouble() ?? 0;
      if (status == 'picked_up' || status == 'completed') {
        completedRevenue += paid;
      } else if (status == 'pending' ||
          status == 'confirmed' ||
          status == 'ready_for_pickup' ||
          status == 'reserved') {
        reservedRevenue += paid;
      }
    }
    final totalRevenue =
        completedRevenue + reservedRevenue + potentialActiveRevenue;

    // DEBUG
    for (final o in orders) {
      debugPrint(
        "ORDER STATUS: '${o['status']}' - ${o['listing_title']} - id:${o['id']}",
      );
    }
    debugPrint(
      "COUNTS: total=${orders.length} reserved=$reservedTodayCount completed=$completedCount",
    );

    // Category distribution from actual listings
    final categoryMap = <String, int>{};
    for (final l in listings) {
      final cat = (l['category']?.toString() ?? 'Other');
      if (cat.isNotEmpty) {
        categoryMap[cat] = (categoryMap[cat] ?? 0) + 1;
      }
    }

    return RefreshIndicator(
      color: AppTheme.seed,
      onRefresh: () async {
        await _svc.loadListings();
        await _svc.loadOrders();
        await _loadAnalytics();
        if (mounted) setState(() {});
      },
      child: ListView(
        controller: _ordersScrollController,
        padding: const EdgeInsets.all(24),
        children: [
          // ── Header ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'SaveBite',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.headingDark,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NotificationBell(role: true, onOpen: _openFromNotification),
                  const SizedBox(width: 4),
                  ProfileAvatar(
                    radius: 20,
                    imageUrl: profile['profile_image_url']?.toString(),
                    initial: _businessInitial(),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Builder(
            builder: (_) {
              final user = FirebaseAuth.instance.currentUser;
              final creation = user?.metadata.creationTime;
              final isNew =
                  (creation != null &&
                  DateTime.now().difference(creation).inMinutes.abs() < 5);
              final greeting = isNew ? 'Welcome' : 'Welcome back';
              return Text(
                '$greeting${profile['business_name'] != null ? ', ${profile['business_name']}' : ''}',
                style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 14),
                overflow: TextOverflow.ellipsis,
              );
            },
          ),
          const SizedBox(height: 24),

          // ═══════ APPROVAL BANNER ═══════
          if (profile['is_approved'] != true)
            Builder(
              builder: (_) {
                final isRejected = profile['approval_status'] == 'rejected';
                final feedback = profile['approval_feedback']?.toString() ?? '';
                final bannerColor = isRejected ? Colors.red : Colors.orange;
                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isRejected
                        ? Colors.red.shade50
                        : Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: bannerColor.shade300),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isRejected ? Icons.cancel_outlined : Icons.info_outline,
                        color: bannerColor.shade700,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isRejected
                                  ? 'Account Rejected'
                                  : 'Account Under Review',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: bannerColor.shade800,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isRejected
                                  ? 'Your business registration has been rejected. You cannot publish listings. Your account will be deactivated in 24 hours.'
                                  : 'Your business is pending admin approval. You can save drafts but cannot publish listings yet.',
                              style: TextStyle(
                                color: bannerColor.shade700,
                                fontSize: 12,
                              ),
                            ),
                            if (isRejected && feedback.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.red.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.feedback_outlined,
                                      size: 16,
                                      color: Colors.red.shade700,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Reason: $feedback',
                                        style: TextStyle(
                                          color: Colors.red.shade800,
                                          fontSize: 12,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

          // ═══════ ADMIN NOTIFICATION BANNERS ═══════
          ..._adminNotifications.map(
            (notif) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: notif.type == 'listing_deleted'
                    ? Colors.red.shade50
                    : Colors.blue.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: notif.type == 'listing_deleted'
                      ? Colors.red.shade300
                      : Colors.blue.shade300,
                ),
              ),
              child: InkWell(
                onTap: () => _showAdminNotificationDetail(notif),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        notif.type == 'listing_deleted'
                            ? Icons.delete_outline
                            : Icons.info_outline,
                        color: notif.type == 'listing_deleted'
                            ? Colors.red.shade700
                            : Colors.blue.shade700,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              notif.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: notif.type == 'listing_deleted'
                                    ? Colors.red.shade800
                                    : Colors.blue.shade800,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              notif.message,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: notif.type == 'listing_deleted'
                                    ? Colors.red.shade700
                                    : Colors.blue.shade700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tap to view details',
                              style: TextStyle(
                                color: notif.type == 'listing_deleted'
                                    ? Colors.red.shade600
                                    : Colors.blue.shade600,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close,
                          size: 18,
                          color: Colors.grey.shade500,
                        ),
                        onPressed: () => _dismissAdminNotification(notif),
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ═══════ REVENUE SUMMARY ═══════
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTheme.seed, AppTheme.seed.withOpacity(0.8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Revenue Overview",
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Text(
                  '\$${totalRevenue.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Total Revenue',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _RevenueMiniStat(
                        label: 'Completed',
                        value: '\$${completedRevenue.toStringAsFixed(2)}',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RevenueMiniStat(
                        label: 'Reserved',
                        value: '\$${reservedRevenue.toStringAsFixed(2)}',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RevenueMiniStat(
                        label: 'Active',
                        value: '\$${potentialActiveRevenue.toStringAsFixed(2)}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.receipt_long,
                        size: 18,
                        color: Colors.white70,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Total Orders',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const Spacer(),
                      Text(
                        orders.length.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ═══════ STATS GRID — each card navigates to its own screen ═══════
          // Row 1: Awaiting Pickup | Completed
          Row(
            children: [
              _StatCard(
                label: 'Awaiting Pickup',
                value: reservedTodayCount.toString(),
                color: Colors.orange,
                emoji: '\u{1F504}',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _OrdersDetailPage(
                      title: 'Awaiting Pickup',
                      orders: orders
                          .where(
                            (o) =>
                                o['status'] == 'pending' ||
                                o['status'] == 'confirmed' ||
                                o['status'] == 'reserved' ||
                                o['status'] == 'ready_for_pickup',
                          )
                          .toList(),
                      emptyIcon: Icons.pending_actions,
                      emptyTitle: 'No orders awaiting pickup',
                      emptySubtitle:
                          'When customers reserve items, they\'ll appear here',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _StatCard(
                label: 'Completed',
                value: completedCount.toString(),
                color: AppTheme.accent,
                emoji: '✅',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _OrdersDetailPage(
                      title: 'Completed Orders',
                      orders: orders
                          .where(
                            (o) =>
                                o['status'] == 'picked_up' ||
                                o['status'] == 'completed',
                          )
                          .toList(),
                      emptyIcon: Icons.check_circle_outline,
                      emptyTitle: 'No completed orders yet',
                      emptySubtitle: 'Completed pickups will show here',
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          //Written by Vincent Nguyen 11/04/26
          //Handles no show orders
          Row(
            children: [
              _StatCard(
                label: 'No-shows',
                value: noShowCount.toString(),
                color: Colors.red,
                emoji: '🚷',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _OrdersDetailPage(
                      title: 'No-shows',
                      orders: orders
                          .where((o) => o['status'] == 'no_show')
                          .toList(),
                      emptyIcon: Icons.person_off_outlined,
                      emptyTitle: 'No no-shows',
                      emptySubtitle:
                          'Orders not picked up by the end of pickup show here',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              _StatCard(
                label: 'Order History',
                value: orders.length.toString(),
                color: const Color.fromARGB(255, 8, 39, 102),
                emoji: '🧾',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _OrderHistoryPage(orders: orders),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Row 2: Active Listings | Inactive Listings
          Row(
            children: [
              _StatCard(
                label: 'Active Listings',
                value: activeListings.toString(),
                color: const Color(0xFF5B8DEF),
                emoji: '\u{1F3F7}️',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _ListingsDetailPage(
                      title: 'Active Listings',
                      listings: listings
                          .where((l) => l['status'] == 'active')
                          .toList(),
                      onEdit: _openEditListing,
                      onDelete: (id) {
                        _confirmDeleteListing(id);
                      },
                      onDuplicate: (listing) => _duplicateListing(listing),
                      onRefresh: () async {
                        await _svc.loadListings();
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _StatCard(
                label: 'Inactive Listings',
                value: inactiveListings.toString(),
                color: Colors.red,
                emoji: '\u{1F6AB}',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _ListingsDetailPage(
                      title: 'Inactive Listings',
                      listings: listings
                          .where((l) => l['status'] != 'active')
                          .toList(),
                      onEdit: _openEditListing,
                      onDelete: (id) {
                        _confirmDeleteListing(id);
                      },
                      onDuplicate: (listing) => _duplicateListing(listing),
                      onRefresh: () async {
                        await _svc.loadListings();
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Row 3: All Listings | Drafts (always visible)
          Row(
            children: [
              _StatCard(
                label: 'All Listings',
                value: listings.length.toString(),
                color: AppTheme.headingDark,
                emoji: '\u{1F4E6}',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _ListingsDetailPage(
                      title: 'All Listings',
                      listings: listings,
                      onEdit: _openEditListing,
                      onDelete: (id) {
                        _confirmDeleteListing(id);
                      },
                      onDuplicate: (listing) => _duplicateListing(listing),
                      onRefresh: () async {
                        await _svc.loadListings();
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _StatCard(
                label: 'Drafts',
                value: _svc.drafts.length.toString(),
                color: _svc.drafts.isEmpty
                    ? Colors.grey
                    : const Color(0xFFE67E22),
                emoji: '📝',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _DraftsPage(
                      drafts: _svc.drafts,
                      onEdit: (draft) async {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EditListingScreen(listing: draft),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                      onDelete: (id) {
                        _svc.deleteDraft(id);
                        setState(() {});
                      },
                      onPublish: (id) async {
                        final savedDraft = _svc.drafts.firstWhere(
                          (d) => d['id'] == id,
                          orElse: () => <String, dynamic>{},
                        );
                        _svc.removeDraftLocal(id);
                        final success = await _svc.publishDraft(
                          id,
                          savedDraft: savedDraft,
                        );
                        if (!mounted) return;
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              success
                                  ? 'Draft published as listing!'
                                  : 'Failed to publish draft',
                            ),
                            backgroundColor: success
                                ? AppTheme.accent
                                : Colors.red,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),

          // ═══════ LISTING STATUS BREAKDOWN ═══════
          if (listings.isNotEmpty) ...[
            const Text(
              'Listing Status',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.headingDark,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Active vs unavailable listings',
              style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: AppTheme.fieldBorder),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  // Stacked bar
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Bar
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: SizedBox(
                            height: 32,
                            child: Row(
                              children: [
                                if (activeListings > 0)
                                  Flexible(
                                    flex: activeListings,
                                    child: Container(color: AppTheme.accent),
                                  ),
                                if (listings.length - activeListings > 0)
                                  Flexible(
                                    flex: listings.length - activeListings,
                                    child: Container(
                                      color: Colors.grey.shade300,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Legend
                        Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: AppTheme.accent,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Active  $activeListings',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.bodyGrey,
                              ),
                            ),
                            const SizedBox(width: 20),
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade300,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Unavailable  ${listings.length - activeListings}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.bodyGrey,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  // Total count
                  Column(
                    children: [
                      Text(
                        '${listings.length}',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.headingDark,
                        ),
                      ),
                      const Text(
                        'Total',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.bodyGrey,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
          ],

          // ═══════ CATEGORY DISTRIBUTION (Pie Chart) ═══════
          if (categoryMap.isNotEmpty) ...[
            const Text(
              'Category Distribution',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.headingDark,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Breakdown of your listings by category',
              style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: AppTheme.fieldBorder),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: 180,
                    child: _HoverableChart(
                      size: const Size(180, 180),
                      painterBuilder: (hp) =>
                          _PieChartPainter(categoryMap, hoverPos: hp),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: categoryMap.entries.toList().asMap().entries.map((
                      e,
                    ) {
                      final color = _pieColors[e.key % _pieColors.length];
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${e.value.value} ${e.value.key}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.bodyGrey,
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
          ],

          // ═══════ ORDER ACTIVITY ═══════
          if (!_analytics.hasOrders) ...[
            const Text(
              'Order Activity',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.headingDark,
              ),
            ),
            const SizedBox(height: 16),
            _noOrderDataCard(),
          ] else
            _OrderActivityCard(analytics: _analytics),
          const SizedBox(height: 28),

          // ═══════ REVENUE BY CATEGORY (Horizontal Bar Chart) ═══════
          if (categoryMap.isNotEmpty) ...[
            const Text(
              'Revenue by Category',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.headingDark,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Estimated earnings breakdown',
              style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: AppTheme.fieldBorder),
                borderRadius: BorderRadius.circular(16),
              ),
              child: SizedBox(
                height: (categoryMap.length * 44.0).clamp(88, 264),
                child: LayoutBuilder(
                  builder: (context, constraints) => _HoverableChart(
                    size: Size(
                      constraints.maxWidth,
                      (categoryMap.length * 44.0).clamp(88, 264),
                    ),
                    painterBuilder: (hp) => _HorizontalBarPainter(
                      data: categoryMap.map((k, v) => MapEntry(k, v * 8.50)),
                      hoverPos: hp,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
          ],

          // ═══════ ORDER SUMMARY CARDS ROW ═══════
          const Text(
            'Order Summary',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppTheme.headingDark,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Quick overview of order metrics',
            style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MiniMetricCard(
                  label: 'Total Orders',
                  value: '${_analytics.totalOrders}',
                  color: AppTheme.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniMetricCard(
                  label: 'Avg Order',
                  value: '\$${_analytics.avgOrderValue.toStringAsFixed(2)}',
                  color: AppTheme.seed,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniMetricCard(
                  label: 'Items Saved',
                  value: '${_analytics.itemsSaved}',
                  color: const Color(0xFF1ABC9C),
                ),
              ),
            ],
          ),


          // ═══════ CUSTOMER BEHAVIOR PATTERNS ═══════
          const Text(
            'Customer Behavior',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppTheme.headingDark,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.fieldBorder),
            ),
            child: Column(
              children: [
                //Edited by Vincent Nguyen 10/27/26
                _BehaviorRow(
                  label: 'Repeat Customers',
                  value: '${_analytics.repeatCustomers}',
                  icon: Icons.people_outline,
                  color: AppTheme.seed,
                ),
                const Divider(height: 20),
                _BehaviorRow(
                  label: 'Avg. Order Value',
                  value: '\$${_analytics.avgOrderValue.toStringAsFixed(2)}',
                  icon: Icons.attach_money,
                  color: AppTheme.accent,
                ),
                const Divider(height: 20),
                _BehaviorRow(
                  label: 'Peak Ordering Time',
                  value: _analytics.peakTime,
                  icon: Icons.schedule,
                  color: const Color(0xFF5B8DEF),
                ),
                const Divider(height: 20),
                _BehaviorRow(
                  label: 'Most Popular Category',
                  value: _analytics.popularCategory,
                  icon: Icons.category_outlined,
                  color: Colors.orange,
                ),
              ],
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  /// Shows admin reviews for this business in a bottom sheet.
  void _showAdminReviewsSheet(String businessId) async {
    // Show loading
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return FutureBuilder<List<Map<String, dynamic>>>(
          future: Supabase.instance.client
              .from('admin_business_reviews')
              .select()
              .eq('business_id', businessId)
              .order('created_at', ascending: false)
              .then((res) => List<Map<String, dynamic>>.from(res)),
          builder: (ctx, snapshot) {
            return DraggableScrollableSheet(
              initialChildSize: 0.6,
              maxChildSize: 0.9,
              minChildSize: 0.3,
              expand: false,
              builder: (ctx, scroll) => Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Admin Reviews',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.headingDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Feedback from SaveBite administrators',
                      style: TextStyle(fontSize: 13, color: AppTheme.bodyGrey),
                    ),
                    const SizedBox(height: 16),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const Expanded(
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (snapshot.hasError)
                      Expanded(
                        child: Center(
                          child: Text(
                            'Could not load reviews',
                            style: TextStyle(color: AppTheme.bodyGrey),
                          ),
                        ),
                      )
                    else if (!snapshot.hasData || snapshot.data!.isEmpty)
                      Expanded(
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.rate_review_outlined, size: 48,
                                color: AppTheme.bodyGrey.withOpacity(0.4)),
                              const SizedBox(height: 12),
                              Text('No admin reviews yet',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.bodyGrey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          controller: scroll,
                          itemCount: snapshot.data!.length,
                          itemBuilder: (ctx, i) {
                            final review = snapshot.data![i];
                            final stars = (review['star_rating'] ?? 0) as int;
                            final tags = List<String>.from(review['tags'] ?? []);
                            final issues = List<String>.from(review['issues'] ?? []);
                            final date = _formatAdminReviewDate(review['created_at']);

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppTheme.fieldBorder.withOpacity(0.5),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      ...List.generate(5, (s) => Icon(
                                        s < stars ? Icons.star : Icons.star_border,
                                        size: 18,
                                        color: s < stars ? Colors.amber : AppTheme.iconGrey,
                                      )),
                                      const Spacer(),
                                      Text(date, style: TextStyle(
                                        fontSize: 11, color: AppTheme.bodyGrey)),
                                    ],
                                  ),
                                  if (tags.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 6, runSpacing: 6,
                                      children: tags.map((t) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: AppTheme.seed.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(t, style: TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.seed,
                                          fontWeight: FontWeight.w500,
                                        )),
                                      )).toList(),
                                    ),
                                  ],
                                  if (issues.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6, runSpacing: 6,
                                      children: issues.map((iss) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.red.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(iss, style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.red.shade700,
                                          fontWeight: FontWeight.w500,
                                        )),
                                      )).toList(),
                                    ),
                                  ],
                                  if ((review['notes'] ?? '').toString().isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade50,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Icon(Icons.notes, size: 14, color: AppTheme.bodyGrey),
                                          const SizedBox(width: 6),
                                          Expanded(child: Text(
                                            (review['notes'] ?? '').toString(),
                                            style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey, height: 1.4),
                                          )),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _formatAdminReviewDate(dynamic date) {
    if (date == null) return '';
    final dt = DateTime.tryParse(date.toString());
    if (dt == null) return '';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  /// Navigate to the edit screen for a listing.
  Future<void> _openEditListing(Map<String, dynamic> listing) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EditListingScreen(listing: listing)),
    );
    if (!mounted) return;
    // Always reload listings after returning from edit so data is fresh
    await _svc.loadListings();
    if (!mounted) return;
    setState(() {});
    if (result == 'deleted') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Listing deleted'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else if (result == 'published' && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Listing published!'),
          backgroundColor: AppTheme.accent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Listing updated'),
          backgroundColor: AppTheme.accent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Duplicate a listing — creates a draft copy for editing before publishing.
  //Edited by Vincent Nguyen 11/30/26
  //Duplicate listing now uses dismiss button "x" top left corner instead of cancel
  void _duplicateListing(Map<String, dynamic> listing) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: CloseForm(
          title: 'Duplicate Listing?',
          onClose: () => Navigator.pop(ctx),
        ),
        content: Text(
          'This will create a draft copy of "${listing['title']}" for you to edit and publish.',
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              // Create a draft copy of the listing
              final draftData = <String, dynamic>{
                'title': listing['title'] ?? '',
                'description': listing['description'] ?? '',
                'original_price': listing['original_price'],
                'discount_price': listing['discount_price'],
                'quantity': listing['quantity'],
                'category': listing['category'] ?? '',
                'pickup_start': listing['pickup_start'] ?? '',
                'pickup_end': listing['pickup_end'] ?? '',
                'is_hot_deal': listing['is_hot_deal'] ?? false,
                'image_urls': listing['image_urls'] ?? [],
              };
              await _svc.saveDraft(draftData);
              if (mounted) {
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Draft copy created! Redirecting to Drafts...',
                    ),
                    backgroundColor: AppTheme.accent,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                // Navigate to Drafts page for editing
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _DraftsPage(
                      drafts: _svc.drafts,
                      onEdit: (draft) async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EditListingScreen(listing: draft),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                      onDelete: (id) {
                        _svc.deleteDraft(id);
                        setState(() {});
                      },
                      onPublish: (id) async {
                        final savedDraft = _svc.drafts.firstWhere(
                          (d) => d['id'] == id,
                          orElse: () => <String, dynamic>{},
                        );
                        _svc.removeDraftLocal(id);
                        final success = await _svc.publishDraft(
                          id,
                          savedDraft: savedDraft,
                        );
                        if (!mounted) return;
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              success
                                  ? 'Draft published as listing!'
                                  : 'Failed to publish draft',
                            ),
                            backgroundColor: success
                                ? AppTheme.accent
                                : Colors.red,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  ),
                );
              }
            },
            child: const Text('Duplicate'),
          ),
        ],
      ),
    );
  }

  // ══════════════════════ SCAN TAB ══════════════════════

  Widget _buildScanPage() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppTheme.seed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.qr_code_scanner,
                size: 64,
                color: AppTheme.seed,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Scan to Verify Pickup',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppTheme.headingDark,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Scan a customer\'s QR code to confirm\ntheir order pickup',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.bodyGrey, fontSize: 15),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: 200,
              height: 50,
              child: FilledButton.icon(
                onPressed: () => _openQrScanner(),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text(
                  'Open Scanner',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.seed,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => _showManualEntryDialog(),
              icon: const Icon(Icons.keyboard, size: 18),
              label: const Text('Enter code manually'),
              style: TextButton.styleFrom(foregroundColor: AppTheme.bodyGrey),
            ),
          ],
        ),
      ),
    );
  }

  void _showManualEntryDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: CloseForm(
          title: 'Enter Pickup Code',
          onClose: () => Navigator.pop(ctx),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'e.g. DBA1E2A4',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
            onPressed: () async {
              final code = controller.text.trim();
              Navigator.pop(ctx);
              if (code.isNotEmpty) {
                final order = await _svc.verifyPickup(code);
                if (order != null) {
                  final confirmed = await _showPickupConfirmation(order);
                  if (confirmed == true && mounted) {
                    await showCustomerReviewDialog(context, order);
                  }
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Order not found or already completed: $code',
                      ),
                      backgroundColor: Colors.orange,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            child: const Text('Verify'),
          ),
        ],
      ),
    );
  }

  // ══════════════════════ PROFILE TAB ══════════════════════
  //Edited by Vincent Nguyen changed how hours is displayed
  //Edited by Vincent Nguyen 11/30/26
  //Delete account, and signout now has dismiss button "x" top left corner instead of cancel
  Widget _buildProfilePage() {
    final profile = _svc.profile;
    final hoursMap = profile['business_hours'] as Map?;
    final hoursDisplay = _displayHours(hoursMap);

    return RefreshIndicator(
      color: AppTheme.seed,
      onRefresh: () async {
        await _svc.loadListings();
        if (mounted) setState(() {});
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 8),

          // ── Avatar + name ──
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickProfileImage,
                  child: Stack(
                    children: [
                      ProfileAvatar(
                        radius: 48,
                        imageUrl: profile['profile_image_url']?.toString(),
                        initial: _businessInitial(),
                      ),
                      if (_uploadingPhoto)
                        const Positioned.fill(
                          child: CircleAvatar(
                            backgroundColor: Colors.black38,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppTheme.seed,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  profile['business_name']?.toString() ?? _userEmail,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.headingDark,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Business Account',
                  style: TextStyle(color: AppTheme.bodyGrey, fontSize: 14),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Written by Jen: AI photo privacy notice for business owners.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.seed.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.seed.withOpacity(0.3)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: AppTheme.seed, size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'AI Photo Privacy Notice: Photos you upload for food listings may be processed by SaveBite AI to generate listing details, including titles, descriptions, ingredients, and potential allergen information. Please review and verify all AI-generated information before publishing.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.headingDark,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          //Edited by Vincent Nguyen, 10/17/26
          //Added business first name and last name
          // ── Shop Details ──
          _ProfileSection(
            title: 'Shop Details',
            children: [
              _ProfileRow(
                icon: Icons.storefront,
                label: 'Business Name',
                value: profile['business_name']?.toString() ?? 'Not set',
                onTap: () => _editField(
                  'business_name',
                  'Business Name',
                  hint: 'e.g. Fresh Bakes Co.',
                ),
              ),
              _ProfileRow(
                icon: Icons.person_outline,
                label: 'Owner First Name',
                value: profile['first_name']?.toString() ?? 'Not set',
                onTap: () =>
                    _editField('first_name', 'First Name', hint: 'e.g. John'),
              ),
              _ProfileRow(
                icon: Icons.person_outline,
                label: 'Owner Last Name',
                value: profile['last_name']?.toString() ?? 'Not set',
                onTap: () =>
                    _editField('last_name', 'Last Name', hint: 'e.g. Doe'),
              ),
              _ProfileRow(
                icon: Icons.location_on_outlined,
                label: 'Address',
                value: profile['address']?.toString() ?? 'Not set',
                onTap: () => _editAddress(),
              ),
              _ProfileRow(
                icon: Icons.phone_outlined,
                label: 'Phone',
                value: profile['phone']?.toString() ?? 'Not set',
                onTap: _editPhone,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Business Hours ──
          _ProfileSection(
            title: 'Business Hours',
            children: [
              _ProfileRow(
                icon: Icons.access_time,
                label: 'Hours',
                value: hoursDisplay,
                onTap: _editHours,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── About ──
          _ProfileSection(
            title: 'About',
            children: [
              _ProfileRow(
                icon: Icons.description_outlined,
                label: 'Description',
                value:
                    profile['description']?.toString() ??
                    'Tell customers about your business',
                onTap: () => _editField(
                  'description',
                  'Description',
                  hint: 'What makes your business special?',
                  maxLines: 3,
                ),
              ),
              _ProfileRow(
                icon: Icons.category_outlined,
                label: 'Category',
                value: profile['category']?.toString() ?? 'Not set',
                onTap: _editCategory,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Reviews ──
          _ProfileSection(
            title: 'Reviews',
            children: [
              _ProfileRow(
                icon: Icons.thumb_up_outlined,
                label: 'Customer Reviews',
                value: 'See ratings and comments from customers',
                onTap: () {
                  final businessId = (profile['business_id'] ?? '').toString();
                  if (businessId.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Your profile is still loading. Try again.',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }

                  String businessName = (profile['business_name'] ?? '')
                      .toString();
                  if (businessName.isEmpty) {
                    businessName = 'My Store';
                  }

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CustomerStoreReviewsPage(
                        businessId: businessId,
                        businessName: businessName,
                      ),
                    ),
                  );
                },
              ),
              _ProfileRow(
                icon: Icons.admin_panel_settings_outlined,
                label: 'Admin Reviews',
                value: 'See feedback from SaveBite admins',
                onTap: () {
                  final businessId = (profile['business_id'] ?? '').toString();
                  if (businessId.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Your profile is still loading. Try again.'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }
                  _showAdminReviewsSheet(businessId);
                },
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Settings ──
          _ProfileSection(title: 'Settings', children: []),
          const SizedBox(height: 24),

          // ── Sign Out ──
          _ProfileAction(
            icon: Icons.logout,
            label: 'Sign Out',
            color: Colors.red.shade600,
            onTap: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: CloseForm(
                    title: 'Sign Out?',
                    onClose: () => Navigator.pop(ctx),
                  ),
                  content: const Text(
                    'Are you sure you want to sign out of your account?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await unregisterPush();
                        await FirebaseAuth.instance.signOut();
                        if (context.mounted) context.go('/sign-in');
                      },
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: const Text('Sign Out'),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          _ProfileAction(
            icon: Icons.delete_outline,
            label: 'Delete Account',
            color: Colors.red.shade400,
            onTap: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: CloseForm(
                    title: 'Delete Account?',
                    onClose: () => Navigator.pop(ctx),
                  ),
                  content: const Text(
                    'This action is permanent and cannot be undone. All your data will be deleted.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _deleteBusinessAccount(); // new handler for deleting the user data - jen
                      },
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Future<void> _deleteBusinessAccount() async {
    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('You are not logged in.');
      }

      final idToken = await user.getIdToken(true);

      final response = await Supabase.instance.client.functions.invoke(
        'delete-account',
        headers: {'Authorization': 'Bearer $idToken'},
        body: {'role': 'business'},
      );

      if (response.status != 200) {
        throw Exception('Account deletion failed.');
      }

      await unregisterPush();
      await FirebaseAuth.instance.signOut();

      if (!mounted) return;

      context.go(
        '/sign-in',
      ); // matching to sign out behavior in profile pages - jen
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete account: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

// ══════════════════════ REUSABLE WIDGETS ══════════════════════

class _RevenueMiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _RevenueMiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Icon(icon, size: 48, color: AppTheme.fieldBorder),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(color: AppTheme.hintGrey, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final String? emoji;
  final VoidCallback? onTap;
  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    this.emoji,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              if (emoji != null) ...[
                Text(emoji!, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: const TextStyle(
                        color: AppTheme.bodyGrey,
                        fontSize: 11,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  final Map<String, dynamic> listing;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final VoidCallback? onDuplicate;
  const _ListingCard({
    required this.listing,
    required this.onTap,
    this.onDelete,
    this.onDuplicate,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = listing['status'] == 'active';
    final imageUrl = listing['image_url']?.toString() ?? '';
    final isDraft = listing['is_draft'] == true;

    Color badgeColor;
    Color badgeColorText;
    String badgeText;
    final status = listing['status']?.toString() ?? '';

    //Edited by Vincent Nguyen 10/24/26 — expanded by Fatima
    if (isDraft) {
      badgeColor = Colors.orange.withOpacity(0.15);
      badgeColorText = Colors.orange.shade800;
      badgeText = 'Draft';
    } else if (status == 'active') {
      badgeColor = AppTheme.accent.withOpacity(0.15);
      badgeColorText = AppTheme.accent;
      badgeText = 'Active';
    } else if (status == 'picked_up' || status == 'completed') {
      badgeColor = const Color(0xFF5B8DEF).withOpacity(0.15);
      badgeColorText = const Color(0xFF5B8DEF);
      badgeText = 'Completed';
    } else if (status == 'pending' ||
        status == 'confirmed' ||
        status == 'reserved') {
      badgeColor = Colors.purple.withOpacity(0.15);
      badgeColorText = Colors.purple;
      badgeText = 'Awaiting Pickup';
    } else {
      badgeColor = Colors.grey.shade200;
      badgeColorText = Colors.grey;
      badgeText = 'Inactive';
    }
    double cardOpacity = 1.0;
    if (isDraft || !isActive) {
      cardOpacity = 0.5;
    }

    // Calculate discount percentage
    //Edited by Vincent Nguyen 10/28/26. Included hot deals discount
    final origPrice = listing['original_price'] as num?;
    final discPrice = listing['discount_price'] as num?;
    final isHotDeal = listing['is_hot_deal'] == true;

    double? finalPrice;
    if (discPrice != null) {
      finalPrice = discPrice.toDouble();
      if (isHotDeal) {
        double multiplier = HotDealSettings.multiplier;
        final savedPercent = listing['hot_deal_percent'] as num?;
        if (savedPercent != null) {
          multiplier = 1 - savedPercent / 100;
        }
        finalPrice = (discPrice * multiplier * 100).round() / 100;
      }
    }
    int? discountPercent;
    if (origPrice != null &&
        finalPrice != null &&
        origPrice > 0 &&
        finalPrice < origPrice) {
      discountPercent = ((origPrice - finalPrice) / origPrice * 100).round();
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.white.withOpacity(0.85),
          border: Border.all(color: AppTheme.fieldBorder),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Wrap card content in opacity for inactive listings
            Opacity(
              opacity: isActive ? 1.0 : 0.55,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Image with discount badge overlay ──
                  if (imageUrl.isNotEmpty)
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(12),
                          ),
                          child: Image.network(
                            imageUrl,
                            height: 140,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Container(
                                  height: 140,
                                  color: AppTheme.seed.withOpacity(0.08),
                                  child: const Center(
                                    child: Icon(
                                      Icons.restaurant,
                                      size: 40,
                                      color: AppTheme.seed,
                                    ),
                                  ),
                                ),
                          ),
                        ),
                        if (discountPercent != null && discountPercent > 0)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$discountPercent% OFF',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        if (isHotDeal)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.local_fire_department,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                  SizedBox(width: 2),
                                  Text(
                                    'Hot Deal',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    )
                  else if (discountPercent != null && discountPercent > 0 ||
                      isHotDeal)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 12),
                      child: Row(
                        children: [
                          if (discountPercent != null && discountPercent > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$discountPercent% OFF',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          if (isHotDeal) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.local_fire_department,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                  SizedBox(width: 2),
                                  Text(
                                    'Hot Deal',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                listing['title'] ?? '',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.headingDark,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: badgeColor,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                badgeText,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: badgeColorText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (listing['description'] != null &&
                            (listing['description'] as String).isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            listing['description'],
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 14,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            if (listing['original_price'] != null) ...[
                              Text(
                                '\$${(listing['original_price'] as num).toStringAsFixed(2)}',
                                style: const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                  color: AppTheme.bodyGrey,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (discPrice != null && isHotDeal) ...[
                              Text(
                                '\$${discPrice.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                  color: AppTheme.bodyGrey,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (finalPrice != null)
                              Text(
                                '\$${finalPrice.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.accent,
                                ),
                              ),
                            const Spacer(),
                            if (listing['quantity'] != null)
                              Text(
                                '${listing['quantity']} left',
                                style: const TextStyle(
                                  color: AppTheme.bodyGrey,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                        if (listing['pickup_end'] != null &&
                            (listing['pickup_end'] as String).isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(
                                Icons.access_time,
                                size: 16,
                                color: AppTheme.bodyGrey,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Pickup by ${_formatPickupTime(listing['pickup_end'])}',
                                style: const TextStyle(
                                  color: AppTheme.bodyGrey,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ), // end Opacity wrapper
            // ── Action row — always full opacity ──
            Padding(
              padding: const EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: 12,
                top: 8,
              ),
              child: Row(
                children: [
                  if (onDelete != null)
                    GestureDetector(
                      onTap: onDelete,
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 16,
                            color: Colors.red.shade400,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Delete',
                            style: TextStyle(
                              color: Colors.red.shade400,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (onDuplicate != null) ...[
                    const SizedBox(width: 12),
                    Material(
                      color: const Color(0xFF2E7D57),
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        onTap: onDuplicate,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(
                                Icons.content_copy,
                                size: 15,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Duplicate',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  const Icon(
                    Icons.edit_outlined,
                    size: 14,
                    color: AppTheme.hintGrey,
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Tap to edit',
                    style: TextStyle(color: AppTheme.hintGrey, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final VoidCallback? onCompleteOrder;
  const _OrderCard({required this.order, this.onCompleteOrder});

  //Written by Vincent Nguyen 11/02/26
  String _badgeText() {
    final status = order['status'];
    if (status == 'pending' || status == 'confirmed' || status == 'reserved')
      return 'Reserved';
    if (status == 'ready_for_pickup') return 'Ready for Pickup';
    if (status == 'no_show') return 'No-show';
    if (status == 'cancelled' || status == 'canceled') return 'Cancelled';
    return 'Completed';
  }

  Color _badgeColor() {
    final status = order['status'];
    if (status == 'pending' || status == 'confirmed' || status == 'reserved')
      return Colors.orange;
    if (status == 'ready_for_pickup') return Colors.blue;
    if (status == 'no_show') return Colors.red;
    if (status == 'cancelled' || status == 'canceled') return AppTheme.bodyGrey;
    return AppTheme.accent;
  }

  bool _canRate() {
    final status = order['status'];
    return status == 'completed' ||
        status == 'picked_up' ||
        status == 'no_show';
  }

  @override
  Widget build(BuildContext context) {
    final isPending =
        order['status'] == 'pending' ||
        order['status'] == 'confirmed' ||
        order['status'] == 'reserved';
    final isReady = order['status'] == 'ready_for_pickup';
    return GestureDetector(
      onTap: () => _showOrderDetail(context),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(
            color: isPending
                ? AppTheme.accent.withOpacity(0.3)
                : isReady
                ? Colors.blue.withOpacity(0.3)
                : AppTheme.fieldBorder,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    order['customer_name'] ?? 'Customer',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.headingDark,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _badgeColor().withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _badgeText(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _badgeColor(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              order['listing_title'] ?? order['order_number'] ?? '',
              style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.access_time,
                  size: 16,
                  color: AppTheme.bodyGrey,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    order['pickup_time'] ?? 'TBD',
                    style: const TextStyle(
                      color: AppTheme.bodyGrey,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Spacer(),
                if (order['total_price'] != null)
                  Text(
                    '\$${(order['total_price'] as num).toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.headingDark,
                      fontSize: 14,
                    ),
                  ),
                if (isPending || isReady) ...[
                  const SizedBox(width: 8),
                  Icon(
                    Icons.qr_code,
                    size: 16,
                    color: isReady ? Colors.blue : AppTheme.seed,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      isReady ? 'Awaiting Pickup' : 'QR Ready',
                      style: TextStyle(
                        color: isReady ? Colors.blue : AppTheme.seed,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
            if ((order['qr_code'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.confirmation_number_outlined,
                    size: 14,
                    color: AppTheme.bodyGrey,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Pickup Code: ${order['qr_code']}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.bodyGrey,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ],
              ),
            ],
            //Written by Vincent Nguyen 11/04/26
            //Rate Customers when its completed or didn't show up
            if (_canRate()) ...[
              const SizedBox(height: 12),
              StatefulBuilder(
                builder: (context, setCardState) {
                  if (order['reviewed'] == true) {
                    return const Text(
                      '✓ Customer rated',
                      style: TextStyle(color: AppTheme.bodyGrey, fontSize: 12),
                    );
                  }
                  return SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final saved = await showCustomerReviewDialog(
                          context,
                          order,
                        );
                        if (saved) {
                          setCardState(() {});
                        }
                      },
                      icon: const Icon(Icons.star_outline_rounded, size: 16),
                      label: const Text('Rate Customer'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.seed,
                        side: BorderSide(color: AppTheme.seed.withOpacity(0.4)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Order detail dialog with status actions — Fatima Raza 10/26/2026
  void _showOrderDetail(BuildContext context) {
    final isPending =
        order['status'] == 'pending' ||
        order['status'] == 'confirmed' ||
        order['status'] == 'reserved';
    final isReady = order['status'] == 'ready_for_pickup';
    final svc = BusinessProfileService();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
              IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Close',
              onPressed: () => Navigator.pop(ctx),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 8),
            const Icon(Icons.receipt_long, color: AppTheme.seed),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                order['listing_title'] ?? 'Order',
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Customer info
            Row(
              children: [
                const Icon(
                  Icons.person_outline,
                  size: 18,
                  color: AppTheme.bodyGrey,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    order['customer_name'] ?? 'Customer',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if ((order['customer_phone'] ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.phone_outlined,
                    size: 18,
                    color: AppTheme.bodyGrey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order['customer_phone'],
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTheme.bodyGrey,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
            if ((order['customer_email'] ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.email_outlined,
                    size: 18,
                    color: AppTheme.bodyGrey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order['customer_email'],
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTheme.bodyGrey,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            // Order info
            Row(
              children: [
                const Icon(
                  Icons.shopping_bag_outlined,
                  size: 18,
                  color: AppTheme.bodyGrey,
                ),
                const SizedBox(width: 8),
                Text(
                  'Qty: ${order['quantity'] ?? 1}',
                  style: const TextStyle(fontSize: 14),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.access_time,
                  size: 18,
                  color: AppTheme.bodyGrey,
                ),
                const SizedBox(width: 8),
                Text(
                  'Ordered: ${_formatDate(order['created_at'])}',
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppTheme.bodyGrey,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Status badge
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: _badgeColor().withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Status: ${_badgeText()}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _badgeColor(),
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (isPending)
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                final success = await svc.updateOrderStatus(
                  order['id'],
                  'ready_for_pickup',
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? 'Marked as Ready for Pickup!'
                            : 'Failed to update order',
                      ),
                      backgroundColor: success ? AppTheme.accent : Colors.red,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  if (success) Navigator.pop(context);
                }
              },
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Ready for Pickup'),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.seed),
            ),
          if (isReady)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                if (onCompleteOrder != null) onCompleteOrder!();
              },
              icon: const Icon(Icons.qr_code_scanner, size: 18),
              label: const Text('Complete Order'),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
            ),
        ],
      ),
    );
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return 'Unknown';
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      return '${dt.month}/${dt.day}/${dt.year} at ${dt.hour % 12 == 0 ? 12 : dt.hour % 12}:${dt.minute.toString().padLeft(2, '0')} ${dt.hour >= 12 ? 'PM' : 'AM'}';
    } catch (_) {
      return dateStr;
    }
  }
}

class _ProfileSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _ProfileSection({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppTheme.headingDark,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppTheme.fieldBorder),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              for (int i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1)
                  const Divider(height: 1, indent: 52),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  const _ProfileRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 22, color: AppTheme.seed),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.headingDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.bodyGrey,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 20, color: AppTheme.hintGrey),
          ],
        ),
      ),
    );
  }
}

class _ProfileAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ProfileAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.05),
          border: Border.all(color: color.withOpacity(0.2)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════ COMING SOON PAGE ══════════════════════

class _ComingSoonPage extends StatelessWidget {
  final String title;
  const _ComingSoonPage({required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, color: AppTheme.headingDark),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: AppTheme.headingDark,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.construction_rounded,
              size: 64,
              color: AppTheme.seed.withOpacity(0.5),
            ),
            const SizedBox(height: 20),
            const Text(
              'Coming Soon',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppTheme.headingDark,
              ),
            ),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                'This feature is under development and will be available in a future update.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.bodyGrey, fontSize: 14),
              ),
            ),
            const SizedBox(height: 32),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.seed,
                side: const BorderSide(color: AppTheme.seed),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 14,
                ),
              ),
              child: const Text('Go Back'),
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════ CHART PAINTERS ══════════════════════

const _pieColors = [
  Color(0xFF2E7D57),
  Color(0xFF5B8DEF),
  Color(0xFFFF6B6B),
  Color(0xFFFFBE0B),
  Color(0xFF9B59B6),
  Color(0xFFE67E22),
  Color(0xFF1ABC9C),
  Color(0xFFE74C3C),
];

// ══════════════════════ HOVERABLE CHART WRAPPER ══════════════════════

class _HoverableChart extends StatefulWidget {
  final Size size;
  final CustomPainter Function(Offset? hoverPos) painterBuilder;
  const _HoverableChart({required this.size, required this.painterBuilder});

  @override
  State<_HoverableChart> createState() => _HoverableChartState();
}

class _HoverableChartState extends State<_HoverableChart> {
  Offset? _hoverPos;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onHover: (e) => setState(() => _hoverPos = e.localPosition),
      onExit: (_) => setState(() => _hoverPos = null),
      child: CustomPaint(
        size: widget.size,
        painter: widget.painterBuilder(_hoverPos),
      ),
    );
  }
}

// ══════════════════════ TOOLTIP HELPER ══════════════════════

void _drawTooltip(
  Canvas canvas,
  Size canvasSize,
  Offset anchor,
  List<String> lines,
) {
  final textStyle = const TextStyle(
    fontSize: 12,
    color: Colors.white,
    fontWeight: FontWeight.w500,
  );
  final painters = lines
      .map(
        (l) => TextPainter(
          text: TextSpan(text: l, style: textStyle),
          textDirection: TextDirection.ltr,
        )..layout(),
      )
      .toList();

  final maxW = painters.map((p) => p.width).reduce(max);
  final totalH = painters.fold<double>(0, (s, p) => s + p.height + 2) - 2;
  final padH = 10.0;
  final padV = 8.0;
  final boxW = maxW + padH * 2;
  final boxH = totalH + padV * 2;

  // Position: prefer above the anchor, shift left/right if off-canvas
  var dx = anchor.dx - boxW / 2;
  var dy = anchor.dy - boxH - 10;
  if (dx < 4) dx = 4;
  if (dx + boxW > canvasSize.width - 4) dx = canvasSize.width - boxW - 4;
  if (dy < 4) dy = anchor.dy + 16; // flip below if no room

  final rrect = RRect.fromRectAndRadius(
    Rect.fromLTWH(dx, dy, boxW, boxH),
    const Radius.circular(8),
  );
  canvas.drawRRect(rrect, Paint()..color = const Color(0xEE1E1E1E));
  // Small triangle pointer
  final triPath = Path();
  final triX = anchor.dx.clamp(dx + 10, dx + boxW - 10);
  if (dy < anchor.dy) {
    // tooltip above
    triPath.moveTo(triX - 5, dy + boxH);
    triPath.lineTo(triX, dy + boxH + 5);
    triPath.lineTo(triX + 5, dy + boxH);
  } else {
    // tooltip below
    triPath.moveTo(triX - 5, dy);
    triPath.lineTo(triX, dy - 5);
    triPath.lineTo(triX + 5, dy);
  }
  triPath.close();
  canvas.drawPath(triPath, Paint()..color = const Color(0xEE1E1E1E));

  var textY = dy + padV;
  for (final p in painters) {
    p.paint(canvas, Offset(dx + padH, textY));
    textY += p.height + 2;
  }
}

// ══════════════════════ PIE CHART PAINTER ══════════════════════

class _PieChartPainter extends CustomPainter {
  final Map<String, int> data;
  final Offset? hoverPos;
  _PieChartPainter(this.data, {this.hoverPos});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final total = data.values.fold<int>(0, (a, b) => a + b);
    if (total == 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 8;
    final rect = Rect.fromCircle(center: center, radius: radius);

    double startAngle = -pi / 2;
    int i = 0;
    for (final entry in data.entries) {
      final sweepAngle = (entry.value / total) * 2 * pi;
      final paint = Paint()
        ..color = _pieColors[i % _pieColors.length]
        ..style = PaintingStyle.fill;

      canvas.drawArc(rect, startAngle, sweepAngle, true, paint);

      // Draw white separator line
      final sepPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawArc(rect, startAngle, sweepAngle, true, sepPaint);

      startAngle += sweepAngle;
      i++;
    }

    // Draw center circle for donut effect
    final centerPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.55, centerPaint);

    // Draw total in center
    final textPainter = TextPainter(
      text: TextSpan(
        text: '$total',
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: AppTheme.headingDark,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2,
        center.dy - textPainter.height / 2 - 6,
      ),
    );

    final labelPainter = TextPainter(
      text: const TextSpan(
        text: 'items',
        style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
      ),
      textDirection: TextDirection.ltr,
    );
    labelPainter.layout();
    labelPainter.paint(
      canvas,
      Offset(center.dx - labelPainter.width / 2, center.dy + 8),
    );

    // ── Hover tooltip ──
    if (hoverPos != null) {
      final dx = hoverPos!.dx - center.dx;
      final dy = hoverPos!.dy - center.dy;
      final dist = sqrt(dx * dx + dy * dy);
      if (dist > radius * 0.55 && dist < radius) {
        var angle = atan2(dy, dx) + pi / 2; // adjust for -pi/2 start
        if (angle < 0) angle += 2 * pi;
        double cumAngle = 0;
        int idx = 0;
        for (final entry in data.entries) {
          final sweep = (entry.value / total) * 2 * pi;
          if (angle >= cumAngle && angle < cumAngle + sweep) {
            final pct = (entry.value / total * 100).toStringAsFixed(1);
            _drawTooltip(canvas, size, hoverPos!, [
              entry.key,
              '${entry.value} items  ·  $pct%',
            ]);
            break;
          }
          cumAngle += sweep;
          idx++;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ══════════════════════ ORDER ACTIVITY CARD ══════════════════════

class _OrderActivityCard extends StatelessWidget {
  final BusinessAnalytics analytics;
  const _OrderActivityCard({required this.analytics});

  static const _dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _timeLabels = ['6–9a', '9–12p', '12–3p', '3–6p', '6–9p'];

  @override
  Widget build(BuildContext context) {
    final data = analytics.weeklyActivity; // 5 rows × 7 cols
    final maxVal = data.expand((r) => r).reduce(max).toDouble();
    final totalOrders = analytics.totalOrders;
    final peak = analytics.peakTime;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.fieldBorder),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header row ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Order Activity',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.headingDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'When customers place the most orders',
                      style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
                    ),
                  ],
                ),
              ),
              // Peak badge
              if (peak.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.seed.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 14,
                        color: AppTheme.seed,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Peak: $peak',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.seed,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Heatmap grid ──
          Row(
            children: [
              // Time labels column
              SizedBox(
                width: 44,
                child: Column(
                  children: [
                    const SizedBox(height: 28), // align with day headers
                    ...List.generate(
                      5,
                      (t) => SizedBox(
                        height: 40,
                        child: Center(
                          child: Text(
                            _timeLabels[t],
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppTheme.bodyGrey,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Grid
              Expanded(
                child: Column(
                  children: [
                    // Day headers
                    SizedBox(
                      height: 28,
                      child: Row(
                        children: List.generate(
                          7,
                          (d) => Expanded(
                            child: Center(
                              child: Text(
                                _dayLabels[d],
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppTheme.bodyGrey,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Cells
                    ...List.generate(
                      5,
                      (t) => SizedBox(
                        height: 40,
                        child: Row(
                          children: List.generate(7, (d) {
                            final val = data[t][d];
                            final intensity = maxVal > 0 ? val / maxVal : 0.0;
                            final cellColor = Color.lerp(
                              const Color(0xFFECF5EE),
                              const Color(0xFF1B5E20),
                              intensity,
                            )!;
                            final textColor = intensity > 0.45
                                ? Colors.white
                                : const Color(0xFF1B5E20);

                            return Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  decoration: BoxDecoration(
                                    color: cellColor,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: val > 0
                                        ? Text(
                                            '$val',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: textColor,
                                            ),
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Legend ──
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Less',
                style: TextStyle(fontSize: 10, color: AppTheme.bodyGrey),
              ),
              const SizedBox(width: 6),
              ...List.generate(5, (i) {
                final t = i / 4.0;
                return Container(
                  width: 16,
                  height: 16,
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(
                    color: Color.lerp(
                      const Color(0xFFECF5EE),
                      const Color(0xFF1B5E20),
                      t,
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
              const SizedBox(width: 6),
              Text(
                'More',
                style: TextStyle(fontSize: 10, color: AppTheme.bodyGrey),
              ),
              const SizedBox(width: 20),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: AppTheme.bodyGrey,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$totalOrders total orders',
                style: TextStyle(
                  fontSize: 10,
                  color: AppTheme.bodyGrey,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ══════════════════════ INSIGHT CARD ══════════════════════

// ══════════════════════ HORIZONTAL BAR PAINTER ══════════════════════

class _HorizontalBarPainter extends CustomPainter {
  final Map<String, double> data;
  final Offset? hoverPos;
  _HorizontalBarPainter({required this.data, this.hoverPos});

  static const _colors = [
    Color(0xFF2E7D57),
    Color(0xFF34C759),
    Color(0xFF1ABC9C),
    Color(0xFF3498DB),
    Color(0xFFF39C12),
    Color(0xFFE74C3C),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    final maxVal = data.values.reduce((a, b) => a > b ? a : b);
    if (maxVal == 0) return;

    final entries = data.entries.toList();
    final rowH = size.height / entries.length;
    final barH = (rowH * 0.5).clamp(12.0, 24.0);
    final labelW = size.width * 0.32;
    final barAreaW = size.width - labelW - 60;

    int? hoveredIdx;
    final totalVal = data.values.fold<double>(0, (a, b) => a + b);

    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      final y = i * rowH;
      final barY = y + (rowH - barH) / 2;

      // Check hover (full row)
      if (hoverPos != null && hoverPos!.dy >= y && hoverPos!.dy < y + rowH) {
        hoveredIdx = i;
      }

      // Category label
      final labelPainter = TextPainter(
        text: TextSpan(
          text: e.key.length > 12 ? '${e.key.substring(0, 12)}…' : e.key,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: hoveredIdx == i ? AppTheme.headingDark : AppTheme.bodyGrey,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: labelW - 8);
      labelPainter.paint(
        canvas,
        Offset(0, barY + (barH - labelPainter.height) / 2),
      );

      // Bar
      final barW = (e.value / maxVal) * barAreaW;
      final barRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(labelW, barY, barW, barH),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        barRect,
        Paint()
          ..color = _colors[i % _colors.length].withOpacity(
            hoveredIdx == i ? 1.0 : 0.7,
          ),
      );

      // Value
      final valPainter = TextPainter(
        text: TextSpan(
          text: '\$${e.value.toStringAsFixed(0)}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: hoveredIdx == i
                ? _colors[i % _colors.length]
                : AppTheme.headingDark,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      valPainter.paint(
        canvas,
        Offset(labelW + barW + 8, barY + (barH - valPainter.height) / 2),
      );
    }

    // Tooltip
    if (hoveredIdx != null) {
      final e = entries[hoveredIdx!];
      final pct = totalVal > 0
          ? (e.value / totalVal * 100).toStringAsFixed(1)
          : '0';
      final rowY = hoveredIdx! * rowH + rowH / 2;
      final barW = (e.value / maxVal) * barAreaW;
      _drawTooltip(canvas, size, Offset(labelW + barW / 2, rowY - 4), [
        e.key,
        '\$${e.value.toStringAsFixed(2)}  ·  $pct%',
      ]);
    }
  }

  @override
  bool shouldRepaint(covariant _HorizontalBarPainter old) => true;
}

// ══════════════════════ MINI METRIC CARD ══════════════════════

class _MiniMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MiniMetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.fieldBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              color: AppTheme.bodyGrey,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// (Heatmap merged into _OrderActivityCard widget)

// ══════════════════════ ORDERS DETAIL PAGE ══════════════════════

// ═══════════════════════════════════════════════════════════
// ORDER HISTORY PAGE — full order history with date filters
// ═══════════════════════════════════════════════════════════
// ══════════════════════ DRAFTS PAGE ══════════════════════

//Edited by Vincent Nguyen 11/30/26
//Changed the cancel button to "x" to the top left for confirm pickup, draft, and delete draft
class _DraftsPage extends StatefulWidget {
  final List<Map<String, dynamic>> drafts;
  final Function(Map<String, dynamic>) onEdit;
  final Function(String) onDelete;
  final Future<void> Function(String) onPublish;

  const _DraftsPage({
    required this.drafts,
    required this.onEdit,
    required this.onDelete,
    required this.onPublish,
  });

  @override
  State<_DraftsPage> createState() => _DraftsPageState();
}

class _DraftsPageState extends State<_DraftsPage> {
  final _svc = BusinessProfileService();

  @override
  void initState() {
    super.initState();
    _svc.addListener(_refresh);
  }

  @override
  void dispose() {
    _svc.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
  }

  List<Map<String, dynamic>> get _drafts => _svc.drafts;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, color: AppTheme.headingDark),
        ),
        title: const Text(
          'Drafts',
          style: TextStyle(
            color: AppTheme.headingDark,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: _drafts.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.drafts_outlined,
                    size: 56,
                    color: AppTheme.seed.withOpacity(0.4),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'No drafts',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.headingDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      'When you save a listing as a draft, it\'ll appear here',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.bodyGrey, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Back to Dashboard'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.seed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              itemCount: _drafts.length,
              itemBuilder: (context, index) {
                final draft = _drafts[index];
                final title = (draft['title'] ?? '').toString();
                final desc = (draft['description'] ?? '').toString();
                final category = (draft['category'] ?? '').toString();
                final price = draft['discount_price'];
                final createdAt = DateTime.tryParse(
                  draft['created_at']?.toString() ?? '',
                )?.toLocal();
                final dateStr = createdAt != null
                    ? '${createdAt.month}/${createdAt.day}/${createdAt.year}'
                    : '';

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFE67E22).withOpacity(0.3),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Draft header ──
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE67E22).withOpacity(0.08),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(16),
                            topRight: Radius.circular(16),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.drafts_outlined,
                              size: 16,
                              color: Color(0xFFE67E22),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'DRAFT',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFE67E22),
                                letterSpacing: 1,
                              ),
                            ),
                            const Spacer(),
                            if (dateStr.isNotEmpty)
                              Text(
                                dateStr,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.bodyGrey,
                                ),
                              ),
                          ],
                        ),
                      ),
                      // ── Image preview ──
                      Builder(
                        builder: (_) {
                          final draftBytes = draft['draft_image_bytes'];
                          final imageUrls = draft['image_urls'];
                          Widget? imageWidget;
                          if (draftBytes is List &&
                              draftBytes.isNotEmpty &&
                              draftBytes.first is Uint8List) {
                            imageWidget = Image.memory(
                              draftBytes.first as Uint8List,
                              width: double.infinity,
                              height: 140,
                              fit: BoxFit.cover,
                            );
                          } else if (imageUrls is List &&
                              imageUrls.isNotEmpty &&
                              imageUrls.first.toString().isNotEmpty) {
                            imageWidget = Image.network(
                              imageUrls.first.toString(),
                              width: double.infinity,
                              height: 140,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            );
                          }
                          if (imageWidget == null)
                            return const SizedBox.shrink();
                          return ClipRRect(child: imageWidget);
                        },
                      ),
                      // ── Content ──
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title.isNotEmpty ? title : 'Untitled Draft',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: title.isNotEmpty
                                    ? AppTheme.headingDark
                                    : AppTheme.bodyGrey,
                                fontStyle: title.isEmpty
                                    ? FontStyle.italic
                                    : FontStyle.normal,
                              ),
                            ),
                            if (desc.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                desc,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.bodyGrey,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                if (category.isNotEmpty && category != 'Other')
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.seed.withOpacity(0.08),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      category,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.seed,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                if (category.isNotEmpty && category != 'Other')
                                  const SizedBox(width: 8),
                                if (price != null)
                                  Text(
                                    '\$${(price as num).toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.seed,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      // ── Action buttons ──
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: AppTheme.fieldBorder,
                              width: 0.5,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            // Delete
                            TextButton.icon(
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    title: CloseForm(
                                      title: 'Delete Draft?',
                                      onClose: () => Navigator.pop(ctx),
                                    ),
                                    content: const Text(
                                      'This draft will be permanently removed.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          widget.onDelete(draft['id']);
                                          setState(() {});
                                        },
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.red,
                                        ),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                              icon: Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: Colors.red.shade400,
                              ),
                              label: Text(
                                'Delete',
                                style: TextStyle(
                                  color: Colors.red.shade400,
                                  fontSize: 13,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                            ),
                            const Spacer(),
                            // Edit
                            OutlinedButton.icon(
                              onPressed: () => widget.onEdit(draft),
                              icon: const Icon(
                                Icons.edit_outlined,
                                size: 16,
                                color: AppTheme.seed,
                              ),
                              label: const Text(
                                'Edit',
                                style: TextStyle(
                                  color: AppTheme.seed,
                                  fontSize: 13,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: AppTheme.seed,
                                  width: 1,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                minimumSize: const Size(0, 36),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Publish — greyed out if draft is missing required fields
                            Builder(
                              builder: (_) {
                                final hasTitle = title.isNotEmpty;
                                final hasDesc = desc.isNotEmpty;
                                final hasPrice =
                                    draft['discount_price'] != null;
                                final hasOrigPrice =
                                    draft['original_price'] != null;
                                final hasQuantity = draft['quantity'] != null;
                                final hasPickup =
                                    draft['pickup_end'] != null &&
                                    draft['pickup_end'].toString().isNotEmpty;
                                final draftBytes = draft['draft_image_bytes'];
                                final imageUrls = draft['image_urls'];
                                final hasImages =
                                    (draftBytes is List &&
                                        draftBytes.isNotEmpty) ||
                                    (imageUrls is List && imageUrls.isNotEmpty);
                                final canPublish =
                                    hasTitle &&
                                    hasDesc &&
                                    hasPrice &&
                                    hasOrigPrice &&
                                    hasQuantity &&
                                    hasPickup &&
                                    hasImages;

                                return AnimatedOpacity(
                                  opacity: canPublish ? 1.0 : 0.4,
                                  duration: const Duration(milliseconds: 200),
                                  child: FilledButton.icon(
                                    onPressed: canPublish
                                        ? () {
                                            showDialog(
                                              context: context,
                                              builder: (ctx) => AlertDialog(
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                ),
                                                title: CloseForm(
                                                  title: 'Publish Draft?',
                                                  onClose: () =>
                                                      Navigator.pop(ctx),
                                                ),
                                                content: Text(
                                                  'This will publish "${title.isNotEmpty ? title : 'this draft'}" as a live listing.',
                                                ),
                                                actions: [
                                                  FilledButton(
                                                    onPressed: () {
                                                      Navigator.pop(ctx);
                                                      widget.onPublish(
                                                        draft['id'],
                                                      );
                                                    },
                                                    style:
                                                        FilledButton.styleFrom(
                                                          backgroundColor:
                                                              AppTheme.seed,
                                                        ),
                                                    child: const Text(
                                                      'Publish',
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }
                                        : null,
                                    icon: const Icon(Icons.publish, size: 16),
                                    label: const Text(
                                      'Publish',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppTheme.seed,
                                      disabledBackgroundColor: AppTheme.seed
                                          .withOpacity(0.4),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      minimumSize: const Size(0, 36),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _OrderHistoryPage extends StatefulWidget {
  final List<Map<String, dynamic>> orders;
  const _OrderHistoryPage({required this.orders});

  @override
  State<_OrderHistoryPage> createState() => _OrderHistoryPageState();
}

class _OrderHistoryPageState extends State<_OrderHistoryPage> {
  String _periodFilter = 'all'; // all, week, month, custom
  DateTime? _customStart;
  DateTime? _customEnd;

  List<Map<String, dynamic>> get _filteredOrders {
    final now = DateTime.now();
    var result = List<Map<String, dynamic>>.from(widget.orders);

    if (_periodFilter == 'week') {
      final weekAgo = now.subtract(const Duration(days: 7));
      result = result.where((o) {
        final created = DateTime.tryParse(o['created_at']?.toString() ?? '');
        return created != null && created.isAfter(weekAgo);
      }).toList();
    } else if (_periodFilter == 'month') {
      final monthAgo = now.subtract(const Duration(days: 30));
      result = result.where((o) {
        final created = DateTime.tryParse(o['created_at']?.toString() ?? '');
        return created != null && created.isAfter(monthAgo);
      }).toList();
    } else if (_periodFilter == 'custom' &&
        _customStart != null &&
        _customEnd != null) {
      result = result.where((o) {
        final created = DateTime.tryParse(o['created_at']?.toString() ?? '');
        if (created == null) return false;
        return created.isAfter(
              _customStart!.subtract(const Duration(days: 1)),
            ) &&
            created.isBefore(_customEnd!.add(const Duration(days: 1)));
      }).toList();
    }

    return result;
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppTheme.seed,
              onPrimary: Colors.white,
              surface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _periodFilter = 'custom';
        _customStart = picked.start;
        _customEnd = picked.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredOrders;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, color: AppTheme.headingDark),
        ),
        title: const Text(
          'Order History',
          style: TextStyle(
            color: AppTheme.headingDark,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined, color: AppTheme.headingDark),
            onPressed: () =>
                Navigator.popUntil(context, (route) => route.isFirst),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Period filter chips ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterChip(
                          label: 'All Time',
                          selected: _periodFilter == 'all',
                          onTap: () => setState(() => _periodFilter = 'all'),
                        ),
                        const SizedBox(width: 8),
                        _FilterChip(
                          label: 'This Week',
                          selected: _periodFilter == 'week',
                          onTap: () => setState(() => _periodFilter = 'week'),
                        ),
                        const SizedBox(width: 8),
                        _FilterChip(
                          label: 'This Month',
                          selected: _periodFilter == 'month',
                          onTap: () => setState(() => _periodFilter = 'month'),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _pickDateRange,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _periodFilter == 'custom'
                                  ? AppTheme.seed
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _periodFilter == 'custom'
                                    ? AppTheme.seed
                                    : AppTheme.fieldBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.date_range,
                                  size: 14,
                                  color: _periodFilter == 'custom'
                                      ? Colors.white
                                      : AppTheme.headingDark,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _periodFilter == 'custom' &&
                                          _customStart != null
                                      ? '${_customStart!.day}/${_customStart!.month} – ${_customEnd!.day}/${_customEnd!.month}'
                                      : 'Pick Dates',
                                  style: TextStyle(
                                    color: _periodFilter == 'custom'
                                        ? Colors.white
                                        : AppTheme.headingDark,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${filtered.length} order${filtered.length == 1 ? '' : 's'}',
                style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          size: 56,
                          color: AppTheme.seed.withOpacity(0.4),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'No orders found',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.headingDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 40),
                          child: Text(
                            'Try a different time period',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) => _OrderCard(
                      order: filtered[index],
                      onCompleteOrder: () async {
                        final code = await Navigator.push<String>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const QrScannerScreen(),
                          ),
                        );
                        if (code != null && code.isNotEmpty) {
                          final svc = BusinessProfileService();
                          final order = await svc.verifyPickup(code);
                          if (context.mounted) {
                            if (order != null) {
                              String? selPayment;
                              final confirmed = await showDialog<bool>(
                                context: context,
                                barrierDismissible: false,
                                builder: (ctx) {
                                  return StatefulBuilder(
                                    builder: (ctx, setDState) {
                                      final oTitle =
                                          order['listing_title']?.toString() ??
                                          'Order';
                                      final cName =
                                          order['customer_name']?.toString() ??
                                          'Customer';
                                      return AlertDialog(
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        title: Row(
                                          children: [
                                            IconButton(
                                              icon: const Icon(Icons.close),
                                              tooltip: 'Close',
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              padding: EdgeInsets.zero,
                                              constraints:
                                                  const BoxConstraints(),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            const SizedBox(width: 8),
                                            Icon(
                                              Icons.check_circle_outline,
                                              color: const Color(0xFF2E7D57),
                                              size: 28,
                                            ),
                                            const SizedBox(width: 10),
                                            const Expanded(
                                              child: Text(
                                                'Confirm Pickup',
                                                style: TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        content: SingleChildScrollView(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(
                                                  12,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF2E7D57)
                                                      .withOpacity(0.06),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      oTitle,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      'Customer: $cName',
                                                      style: const TextStyle(
                                                        color: Color(
                                                          0xFF6B6B6B,
                                                        ),
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              const Text(
                                                'Payment Method',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              ...[
                                                'Cash',
                                                'Credit/Debit Card',
                                              ].map(
                                                (m) => RadioListTile<String>(
                                                  value: m,
                                                  groupValue: selPayment,
                                                  title: Text(
                                                    m,
                                                    style: const TextStyle(
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                  dense: true,
                                                  contentPadding:
                                                      EdgeInsets.zero,
                                                  activeColor: const Color(
                                                    0xFF2E7D57,
                                                  ),
                                                  onChanged: (v) => setDState(
                                                    () => selPayment = v,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        actions: [
                                          FilledButton(
                                            onPressed: selPayment != null
                                                ? () => Navigator.pop(ctx, true)
                                                : null,
                                            style: FilledButton.styleFrom(
                                              backgroundColor: const Color(
                                                0xFF2E7D57,
                                              ),
                                            ),
                                            child: const Text('Confirm Pickup'),
                                          ),
                                        ],
                                      );
                                    },
                                  );
                                },
                              );
                              if (confirmed == true && context.mounted) {
                                await showCustomerReviewDialog(context, order);
                                if (context.mounted) {
                                  Navigator.pop(context);
                                }
                              }
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('Verification failed'),
                                  backgroundColor: Colors.red,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          }
                        }
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _OrdersDetailPage extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> orders;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptySubtitle;

  const _OrdersDetailPage({
    required this.title,
    required this.orders,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptySubtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, color: AppTheme.headingDark),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: AppTheme.headingDark,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${orders.length} order${orders.length == 1 ? '' : 's'}',
                style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
              ),
            ),
          ),
          Expanded(
            child: orders.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          emptyIcon,
                          size: 56,
                          color: AppTheme.seed.withOpacity(0.4),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          emptyTitle,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.headingDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 40),
                          child: Text(
                            emptySubtitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: orders.length,
                    itemBuilder: (context, index) => _OrderCard(
                      order: orders[index],
                      onCompleteOrder: () async {
                        final code = await Navigator.push<String>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const QrScannerScreen(),
                          ),
                        );
                        if (code != null && code.isNotEmpty) {
                          final svc = BusinessProfileService();
                          final order = await svc.verifyPickup(code);
                          if (context.mounted) {
                            if (order != null) {
                              String? selPayment;
                              final confirmed = await showDialog<bool>(
                                context: context,
                                barrierDismissible: false,
                                builder: (ctx) {
                                  return StatefulBuilder(
                                    builder: (ctx, setDState) {
                                      final oTitle =
                                          order['listing_title']?.toString() ??
                                          'Order';
                                      final cName =
                                          order['customer_name']?.toString() ??
                                          'Customer';
                                      return AlertDialog(
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        title: Row(
                                          children: [
                                            IconButton(
                                              icon: const Icon(Icons.close),
                                              tooltip: 'Close',
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              padding: EdgeInsets.zero,
                                              constraints:
                                                  const BoxConstraints(),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            const SizedBox(width: 8),
                                            Icon(
                                              Icons.check_circle_outline,
                                              color: const Color(0xFF2E7D57),
                                              size: 28,
                                            ),
                                            const SizedBox(width: 10),
                                            const Expanded(
                                              child: Text(
                                                'Confirm Pickup',
                                                style: TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        content: SingleChildScrollView(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(
                                                  12,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF2E7D57)
                                                      .withOpacity(0.06),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      oTitle,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      'Customer: $cName',
                                                      style: const TextStyle(
                                                        color: Color(
                                                          0xFF6B6B6B,
                                                        ),
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 16),
                                              const Text(
                                                'Payment Method',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              ...[
                                                'Cash',
                                                'Credit/Debit Card',
                                              ].map(
                                                (m) => RadioListTile<String>(
                                                  value: m,
                                                  groupValue: selPayment,
                                                  title: Text(
                                                    m,
                                                    style: const TextStyle(
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                  dense: true,
                                                  contentPadding:
                                                      EdgeInsets.zero,
                                                  activeColor: const Color(
                                                    0xFF2E7D57,
                                                  ),
                                                  onChanged: (v) => setDState(
                                                    () => selPayment = v,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        actions: [
                                          FilledButton(
                                            onPressed: selPayment != null
                                                ? () => Navigator.pop(ctx, true)
                                                : null,
                                            style: FilledButton.styleFrom(
                                              backgroundColor: const Color(
                                                0xFF2E7D57,
                                              ),
                                            ),
                                            child: const Text('Confirm Pickup'),
                                          ),
                                        ],
                                      );
                                    },
                                  );
                                },
                              );
                              if (confirmed == true && context.mounted) {
                                await showCustomerReviewDialog(context, order);
                                if (context.mounted) {
                                  Navigator.pop(context);
                                }
                              }
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('Verification failed'),
                                  backgroundColor: Colors.red,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          }
                        }
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════ LISTINGS DETAIL PAGE ══════════════════════

// Displays listings with sorting, status filtering, and date filtering.
class _ListingsDetailPage extends StatefulWidget {
  final String title;
  final List<Map<String, dynamic>> listings;
  final Function(Map<String, dynamic>) onEdit;
  final Function(String) onDelete;
  final Function(Map<String, dynamic>)? onDuplicate;
  final Future<void> Function()? onRefresh;

  const _ListingsDetailPage({
    required this.title,
    required this.listings,
    required this.onEdit,
    required this.onDelete,
    this.onDuplicate,
    this.onRefresh,
  });

  @override
  State<_ListingsDetailPage> createState() => _ListingsDetailPageState();
}

class _ListingsDetailPageState extends State<_ListingsDetailPage> {
  final _svc = BusinessProfileService();
  String _sortBy = 'newest'; // newest, price_low, price_high, name
  String _filterBy = 'all'; // all, active, unavailable
  String _periodFilter = 'all'; // all, week, month, custom
  DateTime? _customStart;
  DateTime? _customEnd;

  @override
  void initState() {
    super.initState();
    _svc.addListener(_refresh);
  }

  @override
  void dispose() {
    _svc.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  bool get _showStatusFilter => widget.title == 'All Listings';

  /// Live listings based on the page title filter
  List<Map<String, dynamic>> get _liveListings {
    final all = _svc.listings;
    if (widget.title == 'Active Listings') {
      return all.where((l) => l['status'] == 'active').toList();
    } else if (widget.title == 'Inactive Listings') {
      return all.where((l) => l['status'] != 'active').toList();
    }
    return all;
  }

  // Returns listings matching the selected status, date range, and sort order.
  List<Map<String, dynamic>> get _filteredListings {
    var result = List<Map<String, dynamic>>.from(_liveListings);

    // Apply status filter
    if (_filterBy == 'active') {
      result = result.where((l) => l['status'] == 'active').toList();
    } else if (_filterBy == 'unavailable') {
      result = result.where((l) => l['status'] != 'active').toList();
    }

    // Apply period filter
    final now = DateTime.now();
    if (_periodFilter == 'week') {
      final weekAgo = now.subtract(const Duration(days: 7));
      result = result.where((l) {
        final created = DateTime.tryParse(l['created_at']?.toString() ?? '');
        return created != null && created.isAfter(weekAgo);
      }).toList();
    } else if (_periodFilter == 'month') {
      final monthAgo = now.subtract(const Duration(days: 30));
      result = result.where((l) {
        final created = DateTime.tryParse(l['created_at']?.toString() ?? '');
        return created != null && created.isAfter(monthAgo);
      }).toList();
    } else if (_periodFilter == 'custom' &&
        _customStart != null &&
        _customEnd != null) {
      result = result.where((l) {
        final created = DateTime.tryParse(l['created_at']?.toString() ?? '');
        if (created == null) return false;
        return created.isAfter(
              _customStart!.subtract(const Duration(days: 1)),
            ) &&
            created.isBefore(_customEnd!.add(const Duration(days: 1)));
      }).toList();
    }

    // Apply sort
    switch (_sortBy) {
      case 'price_low':
        result.sort(
          (a, b) => ((a['discount_price'] as num?) ?? 0).compareTo(
            (b['discount_price'] as num?) ?? 0,
          ),
        );
        break;
      case 'price_high':
        result.sort(
          (a, b) => ((b['discount_price'] as num?) ?? 0).compareTo(
            (a['discount_price'] as num?) ?? 0,
          ),
        );
        break;
      case 'name':
        result.sort(
          (a, b) => (a['title'] ?? '').toString().compareTo(
            (b['title'] ?? '').toString(),
          ),
        );
        break;
      case 'newest':
      default:
        // Keep original order (newest first from backend)
        break;
    }
    return result;
  }

  // Opens a date-range picker to filter listings by creation date.
  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppTheme.seed,
              onPrimary: Colors.white,
              surface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _periodFilter = 'custom';
        _customStart = picked.start;
        _customEnd = picked.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredListings;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, color: AppTheme.headingDark),
        ),
        title: Text(
          widget.title,
          style: const TextStyle(
            color: AppTheme.headingDark,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined, color: AppTheme.headingDark),
            onPressed: () =>
                Navigator.popUntil(context, (route) => route.isFirst),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Sort & Filter bar (all listing pages) ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                // Filter chips (only on All Listings page)
                if (_showStatusFilter)
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FilterChip(
                            label: 'All',
                            selected: _filterBy == 'all',
                            onTap: () => setState(() => _filterBy = 'all'),
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'Active',
                            selected: _filterBy == 'active',
                            onTap: () => setState(() => _filterBy = 'active'),
                          ),
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: 'Inactive',
                            selected: _filterBy == 'unavailable',
                            onTap: () =>
                                setState(() => _filterBy = 'unavailable'),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (!_showStatusFilter) const Spacer(),
                const SizedBox(width: 8),
                // Sort dropdown
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.sort,
                    color: AppTheme.headingDark,
                    size: 22,
                  ),
                  onSelected: (val) => setState(() => _sortBy = val),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'newest',
                      child: Row(
                        children: [
                          if (_sortBy == 'newest')
                            const Icon(
                              Icons.check,
                              size: 16,
                              color: AppTheme.seed,
                            )
                          else
                            const SizedBox(width: 16),
                          const SizedBox(width: 8),
                          const Text('Newest First'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'price_low',
                      child: Row(
                        children: [
                          if (_sortBy == 'price_low')
                            const Icon(
                              Icons.check,
                              size: 16,
                              color: AppTheme.seed,
                            )
                          else
                            const SizedBox(width: 16),
                          const SizedBox(width: 8),
                          const Text('Price: Low → High'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'price_high',
                      child: Row(
                        children: [
                          if (_sortBy == 'price_high')
                            const Icon(
                              Icons.check,
                              size: 16,
                              color: AppTheme.seed,
                            )
                          else
                            const SizedBox(width: 16),
                          const SizedBox(width: 8),
                          const Text('Price: High → Low'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'name',
                      child: Row(
                        children: [
                          if (_sortBy == 'name')
                            const Icon(
                              Icons.check,
                              size: 16,
                              color: AppTheme.seed,
                            )
                          else
                            const SizedBox(width: 16),
                          const SizedBox(width: 8),
                          const Text('Name A–Z'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // ── Date filter row ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: 'All Time',
                    selected: _periodFilter == 'all',
                    onTap: () => setState(() => _periodFilter = 'all'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'This Week',
                    selected: _periodFilter == 'week',
                    onTap: () => setState(() => _periodFilter = 'week'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'This Month',
                    selected: _periodFilter == 'month',
                    onTap: () => setState(() => _periodFilter = 'month'),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _pickDateRange,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _periodFilter == 'custom'
                            ? AppTheme.seed
                            : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _periodFilter == 'custom'
                              ? AppTheme.seed
                              : AppTheme.fieldBorder,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.date_range,
                            size: 14,
                            color: _periodFilter == 'custom'
                                ? Colors.white
                                : AppTheme.headingDark,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _periodFilter == 'custom' && _customStart != null
                                ? '${_customStart!.day}/${_customStart!.month} – ${_customEnd!.day}/${_customEnd!.month}'
                                : 'Pick Dates',
                            style: TextStyle(
                              color: _periodFilter == 'custom'
                                  ? Colors.white
                                  : AppTheme.headingDark,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${filtered.length} listing${filtered.length == 1 ? '' : 's'}',
                style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: RefreshIndicator(
              color: AppTheme.seed,
              onRefresh: () async {
                if (widget.onRefresh != null) await widget.onRefresh!();
              },
              child: filtered.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 120),
                        Icon(
                          Icons.storefront_outlined,
                          size: 56,
                          color: AppTheme.seed.withOpacity(0.4),
                        ),
                        const SizedBox(height: 16),
                        const Center(
                          child: Text(
                            'No listings',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.headingDark,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 40),
                          child: Text(
                            'Tap the Add tab to create your first food listing',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.bodyGrey,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final listing = filtered[index];
                        return _ListingCard(
                          listing: listing,
                          onTap: () => widget.onEdit(listing),
                          onDuplicate: widget.onDuplicate != null
                              ? () => widget.onDuplicate!(listing)
                              : null,
                          onDelete: () => widget.onDelete(listing['id']),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// Reusable filter chip used throughout the listings page.
class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.seed : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppTheme.seed : AppTheme.fieldBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: selected ? Colors.white : AppTheme.bodyGrey,
          ),
        ),
      ),
    );
  }
}

class _BehaviorRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _BehaviorRow({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, color: AppTheme.bodyGrey),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppTheme.headingDark,
          ),
          textAlign: TextAlign.right,
        ),
      ],
    );
  }
}
