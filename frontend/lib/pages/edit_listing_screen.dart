
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import '../services/hot_deal_settings_service.dart';
import 'package:frontend/services/listing_time.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import '../services/business_profile_service.dart';
import '../services/update_business_listing.dart';
import '../services/upload_image.dart';
import '../services/delete_business_listing.dart';
import '../services/ai_listing_service.dart';
import '../widgets/close_form.dart';
import '../services/category_service.dart';
import '../services/dietary_tags.dart';
import '../services/allergen_rules.dart';
import 'package:firebase_auth/firebase_auth.dart';

//Written by Vincent Nguyen
//Shows customer details before deleting if they had ordered from the listing
//Have not tested it yet
Future<bool> confirmDeleteListing(BuildContext context, String listing_id) async {
  final orders = await fetchListingOrders(listing_id);

  if (!context.mounted) {
    return false;
  }

  String message = 'This listing will be permanently removed!';
  String deleteText = 'Delete';

  if (orders.isNotEmpty) {
    message = '${orders.length} customers still have open orders for this listing. Please contact them before you delete it';
    deleteText = 'Delete anyways';
  }

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: CloseForm(
        title: 'Delete Listing?',
        onClose: () => Navigator.pop(context, false),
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
                  itemBuilder: (_, i) => _buildOrderRow(orders[i]),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: Text(deleteText),
        ),
      ],
    ),
  );

  if (confirmed != true) {
    return false;
  }

  final success = await BusinessProfileService().deleteListing(listing_id);
  if (!context.mounted) {
    return success;
  }

  if (!success) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Failed to delete listing'),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
  return success;
}

//Written by Vincent Nguyen
//Customer row display in the delete dialog
Widget _buildOrderRow(Map<String, dynamic> order) {
  final quantity = order['quantity'];
  String itemWord = 'items';
  if (quantity == 1) {
    itemWord = 'item';
  }

  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(Icons.person_outline, color: AppTheme.seed, size: 20),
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
              style: const TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
            ),
            const SizedBox(height: 2),
            SelectableText(
              order['phone_number'].toString(),
              style: const TextStyle(fontSize: 12, color: AppTheme.seed),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Full-screen editor for an existing listing.
/// Pass the listing map via constructor; returns `true` on save, `'deleted'`
/// on delete, or `null` on back/cancel.
class EditListingScreen extends StatefulWidget {
  final Map<String, dynamic> listing;
  const EditListingScreen({super.key, required this.listing});

  @override
  State<EditListingScreen> createState() => _EditListingScreenState();
}

//Edited by Vincent Nguyen
//Removed status
//Removed pickup_start_time
//Inside initState added allergens and ingredients controller
//Inside _save() correctly calls updateBusinessListing
class _EditListingScreenState extends State<EditListingScreen> {
  late TextEditingController _titleCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _origPriceCtrl;
  late TextEditingController _discPriceCtrl;
  late TextEditingController _qtyCtrl;
  String _selectedCategory = 'Other';
  List<String> _categories = CategoryService.categories;
  final Map<String, bool> _dietaryTags = emptyDietaryTags();
  late TextEditingController _allergensCtrl;
  late TextEditingController _ingredientsCtrl;
  TimeOfDay? _pickupEnd;
  late bool is_available;
  late bool _isDraft;
  bool _saving = false;
  bool _isHotDeal = false;
  int _hotDealCount = 0; // current active hot deals for this business
  bool _isApproved = false; // whether this business is admin-approved
  bool _isAnalyzing = false;
  bool _aiCompleted = false;

  // ── Validation getter for publish button state ──
  bool get _canPublish {
    if (!_isApproved) return false; // Block publish for unapproved businesses
    final hasImages = _existingImageUrls.isNotEmpty || _newImages.isNotEmpty;
    final hasTitle = _titleCtrl.text.trim().isNotEmpty;
    final hasDesc = _descCtrl.text.trim().isNotEmpty;
    final hasOrigPrice = _origPriceCtrl.text.trim().isNotEmpty;
    final hasSalePrice = _discPriceCtrl.text.trim().isNotEmpty;
    final hasQuantity = _qtyCtrl.text.trim().isNotEmpty;
    final hasPickup = _pickupEnd != null;
    return hasImages && hasTitle && hasDesc && hasOrigPrice && hasSalePrice && hasQuantity && hasPickup && _salePriceError == null;
  }

  // Sale price can't be higher than original price
  String? get _salePriceError {
    final sale = double.tryParse(_discPriceCtrl.text.trim());
    final orig = double.tryParse(_origPriceCtrl.text.trim());
    if (sale != null && orig != null && sale > orig) return "Can't exceed original";
    return null;
  }

  void _onFieldChanged() => setState(() {});

  Future<void> _checkApprovalStatus() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final biz = await Supabase.instance.client
          .from('businesses')
          .select('is_approved')
          .eq('firebase_uid', user.uid)
          .maybeSingle();
      if (biz != null && biz['is_approved'] == true) {
        setState(() => _isApproved = true);
      }
    } catch (_) {}
  }

  // ── Chip-based ingredients & allergens ──
  List<String> _ingredientChips = [];
  List<String> _allergenChips = [];
  final _ingredientInputCtl = TextEditingController();
  final _allergenInputCtl = TextEditingController();

  // ── Image editing ──
  List<String> _originalImageUrls = [];
  final _picker = ImagePicker();
  List<String> _existingImageUrls = []; // URLs from DB
  List<XFile> _newImages = []; // newly picked local files
  List<Uint8List> _newImageBytes = []; // bytes for web-compatible display

  static const _commonAllergens = kCommonAllergens;

  final _svc = BusinessProfileService();

  /// Parse various time string formats into TimeOfDay.
  TimeOfDay? _parseTimeString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    raw = raw.trim();

    // 24-hour with seconds: "21:00:00"
    final hms = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$').firstMatch(raw);
    if (hms != null) {
      final h = int.parse(hms.group(1)!);
      final m = int.parse(hms.group(2)!);
      if (h < 24 && m < 60) return TimeOfDay(hour: h, minute: m);
    }

    // 12-hour: "4:00 PM", "11:30 am"
    final ampm = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM|am|pm)$').firstMatch(raw);
    if (ampm != null) {
      var h = int.parse(ampm.group(1)!);
      final m = int.parse(ampm.group(2)!);
      final pm = ampm.group(3)!.toUpperCase() == 'PM';
      if (h == 12) h = 0;
      if (pm) h += 12;
      if (h < 24 && m < 60) return TimeOfDay(hour: h, minute: m);
    }

    return null;
  }

  /// Format TimeOfDay → "4:00 PM"
  String _formatTod(TimeOfDay t) {
    final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    final p = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$h:$m $p';
  }

  int _todMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  // Warn the provider when editing a listing with existing reservations.
  Future<void> _checkExistingReservations() async {
    final orders = await fetchListingOrders(
      widget.listing['id'].toString(),
    );

    if (!mounted || orders.isEmpty) return;

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Existing Reservations'),
        content: const Text(
          'This listing already has reserved orders. '
          'Any changes you make will apply only to future purchases. '
          'Existing reservations will keep their original order details.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    final l = widget.listing;
    _titleCtrl = TextEditingController(text: l['title'] ?? '');
    _descCtrl = TextEditingController(text: l['description'] ?? '');
    _origPriceCtrl = TextEditingController(
        text: l['original_price']?.toString() ?? '');
    _discPriceCtrl = TextEditingController(
        text: l['discount_price']?.toString() ?? '');
    _qtyCtrl =
        TextEditingController(text: (l['quantity'] ?? 1).toString());

    // Add listeners for publish button state updates
    _titleCtrl.addListener(_onFieldChanged);
    _descCtrl.addListener(_onFieldChanged);
    _origPriceCtrl.addListener(_onFieldChanged);
    _discPriceCtrl.addListener(_onFieldChanged);
    _qtyCtrl.addListener(_onFieldChanged);
    _checkApprovalStatus();
    final savedCategory = l['category'];
    if (savedCategory is String && savedCategory.isNotEmpty) _selectedCategory = savedCategory;
    final savedTags = l['dietary_tags'];
    if (savedTags is List) {
      for (final t in savedTags) {
        setDietaryTag(_dietaryTags, t.toString(), true);
      }
    }
    CategoryService.getCategories().then((cats) {
      if (mounted) setState(() => _categories = cats);
    });
    _allergensCtrl = TextEditingController(text: l['allergens'] ?? '');
    _ingredientsCtrl = TextEditingController(text: l['ingredients'] ?? '');
    _pickupEnd = _parseTimeString(l['pickup_end']);
    is_available = l['status'] == 'active';
    _isHotDeal = l['is_hot_deal'] == true;
    _isDraft = l['is_draft'] == true;

    // Parse existing chips from comma-separated strings
    final ingStr = l['ingredients'] ?? '';
    if ((ingStr as String).isNotEmpty) {
      _ingredientChips = ingStr.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    }
    final allStr = l['allergens'] ?? '';
    if ((allStr as String).isNotEmpty) {
      _allergenChips = normalizeAllergens(allStr.split(','));
    }

    // Load existing image URL if present
    final urls = l['image_urls'];
    if (urls is List) {
      for (final url in urls) {
        _existingImageUrls.add(url.toString());
      }
    }
    _originalImageUrls = List<String>.from(_existingImageUrls);

    // Load draft image bytes (in-memory drafts that haven't been uploaded yet)
    final draftBytes = l['draft_image_bytes'];
    if (draftBytes is List) {
      for (final b in draftBytes) {
        if (b is Uint8List) {
          _newImageBytes.add(b);
          // XFile placeholder — only bytes are used for display (Image.memory)
          _newImages.add(XFile('draft_${_newImages.length}.jpg'));
        }
      }
    }

    _loadHotDealCount();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _checkExistingReservations();
      }
    });
  }

  //Written by Vincent Nguyen
  //Gets the business id from the profile
  //or looks it up with Firebase if the profile has not loaded yet
  Future<String> _getBusinessId() async {
    final fromProfile = (_svc.profile['business_id'] ?? '').toString();
    if (fromProfile.isNotEmpty) {
      return fromProfile;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return '';
    }

    final business = await Supabase.instance.client
        .from('businesses')
        .select('business_id')
        .eq('firebase_uid', user.uid)
        .maybeSingle();

    return (business?['business_id'] ?? '').toString();
  }

  //Edited by Vincent Nguyen
  // Uses _getBusinessId so the count is never stuck at 0
  Future<void> _loadHotDealCount() async {
    try {
      await HotDealSettings.load();
      final businessId = await _getBusinessId();
      if (businessId.isEmpty) {
        return;
      }
      final used = await hotDealsUsedThisWeek(businessId);
      if (mounted) {
        setState(() => _hotDealCount = used);
      }
    } catch (error) {
      debugPrint('error $error');
    }
  }

  //Written by Vincent Nguyen
  //Drafts use their hot deal when published so it says that
  String _hotDealsLeftText() {
    String text = '$_hotDealsLeft of $maxHotDealsPerWeek remaining this week';
    if (_isDraft && _isHotDeal) {
      text = '$text (used when you publish)';
    }
    return text;
  }

  //Written by Vincent Nguyen
  //True if this listing's hot deal already counts toward this week
  bool _alreadyCountedThisWeek() {
    final started = widget.listing['hot_deal_started_at'];
    if (started == null) {
      return false;
    }
    final start = DateTime.tryParse(started.toString());
    if (start == null) {
      return false;
    }
    return !start.toLocal().isBefore(startCalendarWeek());
  }

  //Written by Vincent Nguyen
  //Gets the remaining hot deals the business has left this week
  //Edited by Vincent Nguyen
  //Deincrements the counter with this listing as well
  int get _hotDealsLeft {
    int used = _hotDealCount;
    if (_isHotDeal && !_isDraft && !_alreadyCountedThisWeek()) {
      used = used + 1;
    }
    final left = maxHotDealsPerWeek - used;
    if (left < 0) {
      return 0;
    }
    return left;
  }

  //Written by Vincent Nguyen
  //Decides what color hot deals is displayed, orange or red
  Color _hotDealsLeftColor() {
    if (_hotDealsLeft > 0) {
      return Colors.orange.shade600;
    }
    return Colors.red;
  }

  @override
  void dispose() {
    _titleCtrl.removeListener(_onFieldChanged);
    _descCtrl.removeListener(_onFieldChanged);
    _origPriceCtrl.removeListener(_onFieldChanged);
    _discPriceCtrl.removeListener(_onFieldChanged);
    _qtyCtrl.removeListener(_onFieldChanged);
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _origPriceCtrl.dispose();
    _discPriceCtrl.dispose();
    _qtyCtrl.dispose();
    _allergensCtrl.dispose();
    _ingredientsCtrl.dispose();
    _ingredientInputCtl.dispose();
    _allergenInputCtl.dispose();
    super.dispose();
  }

  /// Sync chip lists back to text controllers before saving
  void _syncChipsToControllers() {
    _ingredientsCtrl.text = _ingredientChips.join(', ');
    _allergensCtrl.text = _allergenChips.join(', ');
  }

  //Edited by Vincent Nguyen
  //Added draft feature
  //Draft feature only requires the title to be checked
  Future<void> _save({bool publish = false}) async {
    final title = _titleCtrl.text.trim();
    final price = double.tryParse(_origPriceCtrl.text.trim());
    final discount = double.tryParse(_discPriceCtrl.text.trim());
    final quantity = int.tryParse(_qtyCtrl.text.trim());

    bool stayDraft = false;
    if (_isDraft && !publish) {
      stayDraft = true;
    }

    if (title.isEmpty) {
      _showWarning('Title is required');
      return;
    }

    if (!stayDraft) {
      if (price == null || discount == null) {
        _showWarning('Enter valid prices');
        return;
      }

      if (_salePriceError != null) {
        _showWarning(_salePriceError!);
        return;
      }
      if (quantity == null || quantity <= 0) {
        _showWarning('Enter a quantity of at least 1');
        return;
      }

      if (_pickupEnd == null) {
        _showWarning('Set a pickup time');
        return;
      }
      if (_existingImageUrls.isEmpty && _newImages.isEmpty) {
        _showWarning('Add at least 1 photo');
        return;
      }
    }

    _syncChipsToControllers();

    setState(() => _saving = true);

    final businessId = await _getBusinessId();
    if (businessId.isEmpty) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      _showWarning('Could not find your business. Please try again.');
      return;
    }

    if (_isHotDeal && !stayDraft) {
      final allowed = await canUseHotDeal(
        businessId,
        widget.listing['hot_deal_started_at']?.toString(),
      );
      if (!allowed) {
        if (!mounted) {
          return;
        }
        setState(() => _saving = false);
        _showWarning('You have used all $maxHotDealsPerWeek Hot Deals this week!');
        return;
      }
    }

    final List<String> uploadedUrls = [];

    for (int i = 0; i < _newImages.length; i++) {
      final extension = _newImages[i].name.split('.').last;
      final url = await upLoadListingImage(
        _newImageBytes[i],
        businessId,
        fileExt: extension,
      );

      if (url != null) {
        uploadedUrls.add(url);
      }
    }

    final List<String> finalUrls = [..._existingImageUrls, ...uploadedUrls];

    String pickup_end_time = '';
    if (_pickupEnd != null) {
      pickup_end_time = _formatTod(_pickupEnd!);
    }

    int savedQuantity = 0;
    if (quantity != null) {
      savedQuantity = quantity;
    }

    //Publishing makes the listing available to customers
    bool available = is_available;
    if (publish) {
      available = true;
    }
    if (stayDraft) {
      available = false;
    }

    final res = await updateBusinessListing(
      widget.listing['id'].toString(),
      title: title,
      description: _descCtrl.text.trim(),
      price: price,
      discounted_price: discount,
      allergens: _allergensCtrl.text.trim(),
      ingredients: _ingredientsCtrl.text.trim(),
      quantity: savedQuantity,
      category: _selectedCategory,
      is_available: available,
      pickup_time: pickup_end_time,
      image_urls: finalUrls,
      is_draft: stayDraft,
      is_hot_deal: _isHotDeal,
      business_id: businessId,
      hot_deal_started_at: widget.listing['hot_deal_started_at']?.toString(),
      dietary_tags: _dietaryTags.entries.where((e) => e.value).map((e) => e.key).toList(),
    );

    if (res) {
      final List<String> removedUrls = [];
      for (final url in _originalImageUrls) {
        if (!finalUrls.contains(url)) {
          removedUrls.add(url);
        }
      }
      await deleteListingImages(removedUrls);

      await _svc.loadListings();
      if (!mounted) {
        return;
      }

      if (publish) {
        Navigator.pop(context, 'published');
      } else {
        Navigator.pop(context, true);
      }
    } else {
      await deleteListingImages(uploadedUrls);
      if (!mounted) {
        return;
      }

      setState(() => _saving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Fail to update listing'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showWarning(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ── Image picking ──
  Future<void> _pickImage(ImageSource source) async {
    final totalImages = _existingImageUrls.length + _newImages.length;
    if (totalImages >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 3 photos allowed'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 70,
    );
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() {
        _newImages.add(picked);
        _newImageBytes.add(bytes);
      });
    }
  }

  Future<void> _analyzeWithAI() async {
    Uint8List? imageData;
    String fileName = 'photo.jpg';
    if (_newImageBytes.isNotEmpty) {
      imageData = _newImageBytes.first;
      fileName = _newImages.first.name;
    } else if (_existingImageUrls.isNotEmpty) {
      // Download existing image for AI analysis
      try {
        final response = await Supabase.instance.client.storage
            .from('listing_images')
            .download(_existingImageUrls.first.replaceFirst(
              RegExp(r'https?://[^/]+/storage/v1/object/public/listing_images/'),
              '',
            ));
        imageData = response;
      } catch (e) {
        debugPrint('Failed to download image for AI: $e');
      }
    }
    if (imageData == null) return;

    setState(() => _isAnalyzing = true);
    final result = await AiListingService.analyzeFood(imageData, fileName: fileName);
    if (result != null && mounted) {
      setState(() {
        _titleCtrl.text = result['title'] ?? '';
        _descCtrl.text = result['description'] ?? '';
        if (result['ingredients'] != null && (result['ingredients'] as String).isNotEmpty) {
          _ingredientChips = (result['ingredients'] as String)
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
        }
        
        if (result['allergens'] != null && (result['allergens'] as String).isNotEmpty) {
          _allergenChips = normalizeAllergens(
            (result['allergens'] as String).split(','),
          );
        }
        
        _origPriceCtrl.text = (result['originalPrice'] ?? '').toString();
        _discPriceCtrl.text = (result['salePrice'] ?? '').toString();
        _qtyCtrl.text = (result['quantity'] ?? '').toString();
        final aiPickup = result['pickupBy'] as String?;
        if (aiPickup != null && aiPickup.isNotEmpty) {
          final ampm = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM|am|pm)$')
              .firstMatch(aiPickup.trim());
          if (ampm != null) {
            var h = int.parse(ampm.group(1)!);
            final m = int.parse(ampm.group(2)!);
            final pm = ampm.group(3)!.toUpperCase() == 'PM';
            if (h == 12) h = 0;
            if (pm) h += 12;
            if (h < 24 && m < 60) {
              _pickupEnd = TimeOfDay(hour: h, minute: m);
            }
          }
        }
        if (result['category'] != null) _selectedCategory = result['category'];
        _aiCompleted = true;
        _isAnalyzing = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('AI filled in the details — review and edit')),
              ],
            ),
            backgroundColor: AppTheme.seed,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } else if (mounted) {
      setState(() => _isAnalyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('AI analysis failed — please fill in manually'),
          backgroundColor: Colors.orange.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  void _showImagePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.fieldBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Add Photo',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.headingDark),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.seed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.camera_alt, color: AppTheme.seed),
                ),
                title: const Text('Take a Photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.camera);
                },
              ),
              Material(
                color: Colors.transparent,
                child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.photo_library, color: AppTheme.accent),
                ),
                title: const Text('Choose from Gallery'),
                onTap: () {

                  Navigator.pop(ctx);
                  _pickImage(ImageSource.gallery);
                },
              ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  // ── Chip helpers ──
  void _addIngredientChip(String value) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty && !_ingredientChips.contains(trimmed)) {
      setState(() => _ingredientChips.add(trimmed));
    }
    _ingredientInputCtl.clear();
  }

  void _addAllergenChip(String value) {
    final trimmed = canonicalAllergen(value);
    if (trimmed.isNotEmpty && !_allergenChips.contains(trimmed)) {
      setState(() => _allergenChips.add(trimmed));
    }
    _allergenInputCtl.clear();
  }

  /// Open a Cupertino-style time picker bottom sheet.
  void _pickTime() {
    // Only allow times later than now. Default is 30 minutes from now.
    final now = DateTime.now();
    final nowMinutes = now.hour * 60 + now.minute;
    final earliestMinutes = (nowMinutes + 1) % (24 * 60);
    int initialMinutes = _pickupEnd != null
        ? _todMinutes(_pickupEnd!)
        : (nowMinutes + 30) % (24 * 60);
    if (initialMinutes < earliestMinutes) initialMinutes = earliestMinutes;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        int tempMinutes = initialMinutes;
        return SizedBox(
          height: 300,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close, color: AppTheme.bodyGrey),
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(ctx),
                    ),
                    const Text(
                      'Pickup End Time',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                    ),
                    TextButton(
                      onPressed: () {
                        final picked = TimeOfDay(
                          hour: tempMinutes ~/ 60,
                          minute: tempMinutes % 60,
                        );
                        setState(() => _pickupEnd = picked);
                        Navigator.pop(ctx);
                      },
                      child: const Text(
                        'Done',
                        style: TextStyle(color: AppTheme.seed, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
                Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  minimumDate: DateTime(
                    2024,
                    1,
                    1,
                    earliestMinutes ~/ 60,
                    earliestMinutes % 60,
                  ),
                  initialDateTime: DateTime(
                    2024,
                    1,
                    1,
                    initialMinutes ~/ 60,
                    initialMinutes % 60,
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
  }

  Widget _buildTimePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Pickup By',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: _pickTime,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.fieldBorder),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.access_time,
                  size: 20,
                  color: _pickupEnd != null ? AppTheme.seed : AppTheme.hintGrey,
                ),
                const SizedBox(width: 10),
                Text(
                  _pickupEnd != null ? _formatTod(_pickupEnd!) : 'Tap to set time',
                  style: TextStyle(
                    fontSize: 15,
                    color: _pickupEnd != null ? AppTheme.headingDark : AppTheme.hintGrey,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  //Edited by Vincent Nguyen
  Future<void> _confirmDelete() async {
    final delete = await confirmDeleteListing(
      context,
      widget.listing['id'].toString(),
    );
    if (!mounted) {
      return;
    }
    if (delete) {
      Navigator.pop(context, 'deleted');
    }
  }

  //Edited by Vincent Nguyen
  //Either deleted or commented out anything involving status
  //Reformated form to include allergens and ingredients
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
          _screenTitle(),
          style: const TextStyle(
            color: AppTheme.headingDark,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: _confirmDelete,
            icon: Icon(Icons.delete_outline, color: Colors.red.shade400),
            tooltip: 'Delete listing',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          // ── Edit Images section ──
          _buildImageSection(),
          const SizedBox(height: 24),

          // ── Title ──
          _buildField('Title', _titleCtrl, hint: 'e.g. Fresh Croissants'),
          const SizedBox(height: 16),

          // ── Description with 500 char limit ──
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Description',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _descCtrl,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(
                  hintText: 'What\'s included?',
                  counterText: '',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppTheme.fieldBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppTheme.fieldBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppTheme.seed, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _descCtrl,
                    builder: (_, value, __) => Text(
                      '${value.text.length}/500',
                      style: TextStyle(
                        fontSize: 12,
                        color: value.text.length > 450 ? Colors.orange : AppTheme.hintGrey,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Prices row ──
          Row(
            children: [
              Expanded(
                child: _buildField(
                  'Original Price',
                  _origPriceCtrl,
                  hint: '12.99',
                  keyboard: TextInputType.number,
                  prefix: '\$ ',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildField(
                  'Sale Price',
                  _discPriceCtrl,
                  hint: '6.99',
                  keyboard: TextInputType.number,
                  prefix: '\$ ',
                  error: _salePriceError,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Quantity + Pickup By row ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 100,
                child: _buildField(
                  'Qty',
                  _qtyCtrl,
                  hint: '1',
                  keyboard: TextInputType.number,
                  suffix: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      GestureDetector(
                        onTap: () { final q = int.tryParse(_qtyCtrl.text.trim()) ?? 0; _qtyCtrl.text = '${q + 1}'; },
                        child: const Icon(Icons.keyboard_arrow_up, size: 20, color: AppTheme.iconGrey),
                      ),
                      GestureDetector(
                        onTap: () { final q = int.tryParse(_qtyCtrl.text.trim()) ?? 0; if (q > 1) _qtyCtrl.text = '${q - 1}'; },
                        child: const Icon(Icons.keyboard_arrow_down, size: 20, color: AppTheme.iconGrey),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 12),

            Expanded(child: _buildTimePicker(),
            ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Ingredients chip input ──
          const Text(
            'Ingredients',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey),
          ),
          const SizedBox(height: 6),
          _buildChipInput(
            chips: _ingredientChips,
            controller: _ingredientInputCtl,
            hint: 'Type ingredient and press +',
            onAdd: _addIngredientChip,
            onRemove: (i) => setState(() => _ingredientChips.removeAt(i)),
          ),
          const SizedBox(height: 16),

          // ── Allergens chip selector ──
          const Text(
            'Allergens',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _commonAllergens.map((a) => FilterChip(
              label: Text(a),
              selected: _allergenChips.contains(a),
              onSelected: (v) => setState(() {
                if (v) {
                  _allergenChips.add(a);
                } else {
                  _allergenChips.remove(a);
                }
              }),
              selectedColor: AppTheme.seed.withValues(alpha: 0.15),
              checkmarkColor: AppTheme.seed,
              labelStyle: TextStyle(
                color: _allergenChips.contains(a) ? AppTheme.seed : AppTheme.bodyGrey,
                fontWeight: _allergenChips.contains(a) ? FontWeight.w600 : FontWeight.normal,
                fontSize: 13,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: _allergenChips.contains(a) ? AppTheme.seed : AppTheme.fieldBorder,
                ),
              ),
            )).toList(),
          ),
          // Custom allergen input
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _allergenInputCtl,
                  decoration: InputDecoration(
                    hintText: 'Add custom allergen',
                    hintStyle: const TextStyle(fontSize: 13, color: AppTheme.hintGrey),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppTheme.fieldBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppTheme.fieldBorder),
                    ),
                  ),
                  style: const TextStyle(fontSize: 13),
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) _addAllergenChip(v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () {
                  if (_allergenInputCtl.text.trim().isNotEmpty) {
                    _addAllergenChip(_allergenInputCtl.text);
                  }
                },
                icon: const Icon(Icons.add_circle, color: AppTheme.seed),
                tooltip: 'Add allergen',
              ),
            ],
          ),
          if (_allergenChips.where((a) => !_commonAllergens.contains(a)).isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _allergenChips.where((a) => !_commonAllergens.contains(a)).map((a) => Chip(
                label: Text(a, style: const TextStyle(fontSize: 12)),
                deleteIcon: const Icon(Icons.close, size: 16),
                onDeleted: () => setState(() => _allergenChips.remove(a)),
                backgroundColor: AppTheme.seed.withValues(alpha: 0.08),
                side: BorderSide.none,
              )).toList(),
            ),
          ],
          const SizedBox(height: 16),

          const SizedBox(height: 16),

          // ── Category (same layout as listing create) ──
          const Text('Category',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            value: _selectedCategory,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.category)),
            items: (_categories.contains(_selectedCategory) ? _categories : [..._categories, _selectedCategory])
                .map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
            onChanged: (v) => setState(() => _selectedCategory = v ?? 'Other'),
          ),
          const SizedBox(height: 16),

          // ── Dietary tags (same layout as listing create) ──
          const Text('Dietary Tags',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: _dietaryTags.entries.map((e) => FilterChip(
              label: Text(e.key),
              selected: e.value,
              onSelected: (v) => setState(() => setDietaryTag(_dietaryTags, e.key, v)),
              selectedColor: AppTheme.seed.withValues(alpha: 0.15),
              checkmarkColor: AppTheme.seed,
              labelStyle: TextStyle(
                  color: e.value ? AppTheme.seed : AppTheme.bodyGrey,
                  fontWeight: e.value ? FontWeight.w600 : FontWeight.normal,
                  fontSize: 13),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: e.value ? AppTheme.seed : AppTheme.fieldBorder)),
            )).toList(),
          ),
          const SizedBox(height: 16),

          // ── Active / Inactive Toggle ──
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: is_available
                    ? AppTheme.seed.withOpacity(0.4)
                    : Colors.grey.withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: (is_available ? AppTheme.seed : Colors.grey).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    is_available ? Icons.visibility : Icons.visibility_off,
                    color: is_available ? AppTheme.seed : Colors.grey,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        is_available ? 'Active' : 'Inactive',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.headingDark,
                        ),
                      ),
                      Text(
                        is_available
                            ? 'Listing is visible to customers'
                            : 'Listing is hidden from customers',
                        style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                CupertinoSwitch(
                  value: is_available,
                  activeTrackColor: AppTheme.seed,
                  onChanged: (val) {
                    setState(() => is_available = val);
                    final Map<String, dynamic> changes = {'is_available': val};
                    if (val && _pickupEnd != null) {
                      changes['expires_at'] = calcExpiresAt(_formatTod(_pickupEnd!));
                    }
                    Supabase.instance.client
                        .from('business_listings')
                        .update(changes)
                        .eq('listing_id', widget.listing['id'].toString())
                        .then((_) => debugPrint('is_available updated'))
                        .catchError((e) => debugPrint('Error updating is_available: $e'));
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Hot Deal Switch ──
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isHotDeal ? Colors.orange.withOpacity(0.5) : AppTheme.fieldBorder,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text('🔥', style: TextStyle(fontSize: 20)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hot Deal',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.headingDark,
                        ),
                      ),
                      Text(
                        '+${HotDealSettings.percentText}% extra discount to attract more customers',
                        style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _hotDealsLeftText(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _hotDealsLeftColor(),
                        ),
                      ),
                    ],
                  ),
                ),
                CupertinoSwitch(
                  value: _isHotDeal,
                  activeTrackColor: Colors.orange,
                  onChanged: (val) {
                    if (val) {
                      if (_hotDealsLeft <= 0 && !_alreadyCountedThisWeek()) {
                        _showWarning('You have used all $maxHotDealsPerWeek Hot Deals this week!');
                        return;
                      }
                      // Show confirmation popup when enabling Hot Deal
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
                              const Text('🔥 ', style: TextStyle(fontSize: 22)),
                              const Expanded(child: Text('Enable Hot Deal?')),
                            ],
                          ),
                          content: Text(
                            'This listing will receive an extra ${HotDealSettings.percentText}% admin discount to attract more customers. '
                            'Hot Deals are limited to $maxHotDealsPerWeek per week.\n\n'
                            'Are you sure you want to mark this as a Hot Deal?',
                          ),
                          actions: [
                            FilledButton(
                              onPressed: () {
                                Navigator.pop(ctx);
                                setState(() => _isHotDeal = true);
                              },
                              style: FilledButton.styleFrom(backgroundColor: Colors.orange),
                              child: const Text('Confirm'),
                            ),
                          ],
                        ),
                      );
                    } else {
                      setState(() => _isHotDeal = false);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ── Save button ──
          _buildSaveButton(),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  //Written by Vincent Nguyen
  String _screenTitle() {
    if (_isDraft) {
      return 'Edit Draft';
    }
    return 'Edit Listing';
  }

  //Written by Vincent Nguyen
  Widget _buildSaveButton() {
    Widget spinner = const SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
    );

    VoidCallback? onSave;
    VoidCallback? onPublish;

    if (!_saving) {
      onSave = () => _save();
      if (_canPublish) {
        onPublish = () => _save(publish: true);
      }
    }

    //Live listing: just the Save Changes button
    if (!_isDraft) {
      Widget label = const Text(
        'Save Changes',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      );
      if (_saving) {
        label = spinner;
      }

      return SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: onSave,
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.seed,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: label,
        ),
      );
    }

    Widget publishedLabel = const Text(
      'Publish',
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    );
    if (_saving) {
      publishedLabel = spinner;
    }

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: onSave,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.seed,
                side: const BorderSide(color: AppTheme.seed),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                'Save Draft',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AnimatedOpacity(
            opacity: _canPublish ? 1.0 : 0.4,
            duration: const Duration(milliseconds: 200),
            child: SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: onPublish,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.seed,
                  disabledBackgroundColor: AppTheme.seed.withOpacity(0.4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: publishedLabel,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Image editing section ──
  Widget _buildImageSection() {
    final totalImages = _existingImageUrls.length + _newImages.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Photos',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.bodyGrey),
            ),
            Text('$totalImages/3', style: const TextStyle(fontSize: 12, color: AppTheme.hintGrey)),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 136,
          child: RawScrollbar(thumbVisibility: true, padding: EdgeInsets.zero, thumbColor: Colors.grey.shade500, radius: const Radius.circular(4), thickness: 4, child: Column(children: [
            SizedBox(
              height: 120,
              child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: totalImages + (totalImages < 3 ? 1 : 0),
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              // Add button at the end
              if (i == totalImages) {
                return GestureDetector(
                  onTap: _showImagePicker,
                  child: Container(
                    width: 100,
                    height: 120,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.fieldBorder, width: 1.5),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate, size: 28, color: AppTheme.seed.withValues(alpha: 0.6)),
                        const SizedBox(height: 4),
                        Text(
                          'Add',
                          style: TextStyle(
                            color: AppTheme.seed.withValues(alpha: 0.8),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              // Existing URL image
              if (i < _existingImageUrls.length) {
                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        _existingImageUrls[i],
                        width: 120,
                        height: 120,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            color: AppTheme.fieldBorder,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.broken_image, color: AppTheme.hintGrey, size: 32),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () => setState(() => _existingImageUrls.removeAt(i)),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close, color: Colors.white, size: 14),
                        ),
                      ),
                    ),
                    if (i == 0)
                      Positioned(
                        bottom: 4,
                        left: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.seed,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Main',
                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                  ],
                );
              }
              // New local image
              final newIdx = i - _existingImageUrls.length;
              return Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _newImageBytes[newIdx],
                      width: 120,
                      height: 120,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _newImages.removeAt(newIdx);
                        _newImageBytes.removeAt(newIdx);
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close, color: Colors.white, size: 14),
                      ),
                    ),
                  ),
                  if (i == 0 && _existingImageUrls.isEmpty)
                    Positioned(
                      bottom: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.seed,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Main',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          ),
          const SizedBox(height: 16),
          ])),
        ),
        // ── AI Analysis button (for drafts with photos) ──
        if (_isDraft && (_existingImageUrls.isNotEmpty || _newImageBytes.isNotEmpty) && !_aiCompleted)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isAnalyzing ? null : _analyzeWithAI,
                icon: _isAnalyzing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(_isAnalyzing ? 'Analyzing...' : 'Use AI to Fill Details'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.seed,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ),
        if (_aiCompleted)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.seed.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.auto_awesome, size: 16, color: AppTheme.seed),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'AI filled — review before saving',
                      style: TextStyle(fontSize: 12, color: AppTheme.seed),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildChipInput({
    required List<String> chips,
    required TextEditingController controller,
    required String hint,
    required Function(String) onAdd,
    required Function(int) onRemove,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chips.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List.generate(chips.length, (i) => Chip(
                label: Text(chips[i], style: const TextStyle(fontSize: 12)),
                deleteIcon: const Icon(Icons.close, size: 16),
                onDeleted: () => onRemove(i),
                backgroundColor: AppTheme.seed.withValues(alpha: 0.08),
                side: BorderSide.none,
              )),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: const TextStyle(fontSize: 13, color: AppTheme.hintGrey),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppTheme.fieldBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppTheme.fieldBorder),
                  ),
                ),
                style: const TextStyle(fontSize: 13),
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty) onAdd(v);
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: () {
                if (controller.text.trim().isNotEmpty) onAdd(controller.text);
              },
              icon: const Icon(Icons.add_circle, color: AppTheme.seed),
              tooltip: 'Add',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildField(
    String label,
    TextEditingController ctrl, {
    String? hint,
    int maxLines = 1,
    TextInputType? keyboard,
    String? prefix,
    String? error,
    Widget? suffix,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.bodyGrey,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          maxLines: maxLines,
          keyboardType: keyboard,
          inputFormatters: keyboard == TextInputType.number
              ? [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))]
              : null,
          decoration: InputDecoration(
            hintText: hint,
            prefixText: prefix,
            suffixIcon: suffix,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.fieldBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.fieldBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.seed, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 4),
          Text(error, style: const TextStyle(color: Colors.red, fontSize: 12)),
        ],
      ],
    );
  }
}
