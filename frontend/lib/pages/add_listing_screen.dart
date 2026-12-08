import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import '../services/hot_deal_settings_service.dart';
import 'package:frontend/services/listing_time.dart';
import 'package:image_picker/image_picker.dart';
import '../services/ai_listing_service.dart';

import '../theme/app_theme.dart';
import '../services/category_service.dart';
import '../services/dietary_tags.dart';
import '../services/allergen_rules.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/create_business_listing.dart';
import '../services/upload_image.dart';
import "../services/business_profile_service.dart";
import 'package:firebase_auth/firebase_auth.dart';

// Allows business owners to create new food listings or edit saved drafts.
class AddListingScreen extends StatefulWidget {
  final Map<String, dynamic>? draft;
  const AddListingScreen({super.key, this.draft});
  @override
  State<AddListingScreen> createState() => _AddListingScreenState();
}

// Manages listing information, photos, AI analysis, and publishing.
class _AddListingScreenState extends State<AddListingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  List<XFile> _images = [];
  List<Uint8List> _imageBytes = [];
  bool _isAnalyzing = false;
  bool _aiCompleted = false;
  bool _isHotDeal = false;
  int _hotDealCount = 0; // current active hot deals for this business
  bool _isApproved = false; // whether this business is admin-approved

  final _titleCtl = TextEditingController();
  final _descCtl = TextEditingController();
  final _origPriceCtl = TextEditingController();
  final _salePriceCtl = TextEditingController();
  final _quantityCtl = TextEditingController(text: '1');
  TimeOfDay? _pickupEnd;

  // Chip-based ingredients & allergens
  List<String> _ingredientChips = [];
  List<String> _allergenChips = [];
  final _ingredientInputCtl = TextEditingController();
  final _allergenInputCtl = TextEditingController();

  String _selectedCategory = 'Other';
  List<String> _categories = CategoryService.categories;

  final Map<String, bool> _dietaryTags = emptyDietaryTags();

  static const _commonAllergens = kCommonAllergens;

  String? _editingDraftId;

  // ── Validation getters for button states ──
  bool get _canPublish {
    if (!_isApproved) return false; // Block publish for unapproved businesses
    final hasImages = _images.isNotEmpty || _imageBytes.isNotEmpty;
    final hasTitle = _titleCtl.text.trim().isNotEmpty;
    final hasDesc = _descCtl.text.trim().isNotEmpty;
    final hasOrigPrice = _origPriceCtl.text.trim().isNotEmpty;
    final hasSalePrice = _salePriceCtl.text.trim().isNotEmpty;
    final hasQuantity = _quantityCtl.text.trim().isNotEmpty;
    final hasPickup = _pickupEnd != null;
    return hasImages && hasTitle && hasDesc && hasOrigPrice && hasSalePrice && hasQuantity && hasPickup;
  }

  bool get _canSaveDraft {
    return _titleCtl.text.trim().isNotEmpty ||
        _descCtl.text.trim().isNotEmpty ||
        _origPriceCtl.text.trim().isNotEmpty ||
        _salePriceCtl.text.trim().isNotEmpty ||
        _quantityCtl.text.trim().isNotEmpty ||
        _images.isNotEmpty ||
        _imageBytes.isNotEmpty;
  }

  void _onFieldChanged() => setState(() {});

  // Checks whether the current business has been approved by an admin.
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
    } catch (_) {
      // If column doesn't exist yet, default stays false — safe fallback
    }
  }

  @override
  void initState() {
    super.initState();
    // Add listeners for button state updates
    _titleCtl.addListener(_onFieldChanged);
    _descCtl.addListener(_onFieldChanged);
    _origPriceCtl.addListener(_onFieldChanged);
    _salePriceCtl.addListener(_onFieldChanged);
    _quantityCtl.addListener(_onFieldChanged);
    _checkApprovalStatus();
    CategoryService.getCategories().then((cats) {
      if (mounted) setState(() => _categories = cats);
    });

    final draft = widget.draft;
    if (draft != null) {
      _editingDraftId = draft['id']?.toString();
      _titleCtl.text = draft['title'] ?? '';
      _descCtl.text = draft['description'] ?? '';
      if (draft['original_price'] != null) {
        _origPriceCtl.text = (draft['original_price'] as num).toString();
      }
      if (draft['discount_price'] != null) {
        _salePriceCtl.text = (draft['discount_price'] as num).toString();
      }
      if (draft['quantity'] != null) {
        _quantityCtl.text = (draft['quantity'] as num).toString();
      }
      if (draft['category'] != null && draft['category'].toString().isNotEmpty) {
        _selectedCategory = draft['category'];
      }
      if (draft['ingredients'] != null && draft['ingredients'].toString().isNotEmpty) {
        _ingredientChips = draft['ingredients'].toString().split(', ').where((s) => s.isNotEmpty).toList();
      }
      if (draft['allergens'] != null && draft['allergens'].toString().isNotEmpty) {
        _allergenChips = normalizeAllergens(draft['allergens'].toString().split(','));
      }
      if (draft['is_hot_deal'] == true) {
        _isHotDeal = true;
      }
      // Restore draft image bytes
      final draftBytes = draft['draft_image_bytes'];
      if (draftBytes is List) {
        for (final b in draftBytes) {
          if (b is Uint8List) {
            _imageBytes.add(b);
          }
        }
      }
      // Restore dietary tags
      final tags = draft['dietary_tags'];
      if (tags is List) {
        for (final t in tags) {
          setDietaryTag(_dietaryTags, t.toString(), true);
        }
      }
    }

    _loadHotDealCount();
    BusinessProfileService().addListener(_onListingsChanged);
  }

  // Loads the number of Hot Deals used by the current business this week.
  Future<void> _loadHotDealCount() async {
    try {
      await HotDealSettings.load();
      final fireBaseUser = FirebaseAuth.instance.currentUser;
      if (fireBaseUser == null) return;
      final business = await Supabase.instance.client
          .from('businesses')
          .select('business_id')
          .eq('firebase_uid', fireBaseUser.uid)
          .maybeSingle();
      if (business == null || business['business_id'] == null) return;
      final used = await hotDealsUsedThisWeek(business['business_id']);
      if(mounted){
        setState(() => _hotDealCount = used);
      }
    } catch (_) {}
  }
  
  // Refreshes the Hot Deal count when business listings change.
  void _onListingsChanged(){
    _loadHotDealCount();
  }

  //Written by Vincent Nguyen 11/13/26
  // Returns the number of Hot Deals remaining for this business this week.
  int get _hotDealsLeft{
    final left = maxHotDealsPerWeek - _hotDealCount;
    if(left < 0){
      return 0;
    }
    return left;
  }

  //Written by Vincent Nguyen 11/13/26
  // Returns the display color based on the remaining Hot Deal allowance.
  Color _hotDealsLeftColor(){
    if(_hotDealsLeft > 0){
      return Colors.orange.shade600;
    }
    return Colors.red;
  }

  @override
  void dispose() {
    BusinessProfileService().removeListener(_onListingsChanged);
    _titleCtl.removeListener(_onFieldChanged);
    _descCtl.removeListener(_onFieldChanged);
    _origPriceCtl.removeListener(_onFieldChanged);
    _salePriceCtl.removeListener(_onFieldChanged);
    _quantityCtl.removeListener(_onFieldChanged);
    _titleCtl.dispose(); _descCtl.dispose();
    _origPriceCtl.dispose(); _salePriceCtl.dispose();
    _quantityCtl.dispose();
    _ingredientInputCtl.dispose(); _allergenInputCtl.dispose();
    super.dispose();
  }

  // Formats a TimeOfDay value for display. ex: → "4:00 PM"
  String _formatTod(TimeOfDay t) {
    final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    final p = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$h:$m $p';
  }

  // Converts a TimeOfDay value into minutes since midnight.
  int _todMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  // Opens the pickup end-time picker.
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
                    const Text('Pickup End Time',
                        style: TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 16)),
                    TextButton(
                      onPressed: () {
                        final picked = TimeOfDay(
                            hour: tempMinutes ~/ 60,
                            minute: tempMinutes % 60);
                        setState(() => _pickupEnd = picked);
                        Navigator.pop(ctx);
                      },
                      child: const Text('Done',
                          style: TextStyle(
                              color: AppTheme.seed,
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  minimumDate: DateTime(2024, 1, 1, earliestMinutes ~/ 60, earliestMinutes % 60),
                  initialDateTime: DateTime(2024, 1, 1, initialMinutes ~/ 60, initialMinutes % 60),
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

  // Selects an image from the camera or gallery.
  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, maxWidth: 512, maxHeight: 512, imageQuality: 70);
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() {
        if (_images.length < 3) {
          _images.add(picked);
          _imageBytes.add(bytes);
        }
        _aiCompleted = false;
      });
    }
  }

  // Removes an image at the specified index.
  void _removeImage(int index) {
    setState(() {
      _images.removeAt(index);
      _imageBytes.removeAt(index);
      if (_images.isEmpty) _aiCompleted = false;
    });
  }

  // Displays the camera and gallery image selection options.
  void _showImagePicker() {
    showModalBottomSheet(
      context: context, backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: AppTheme.fieldBorder, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 20),
          const Text('Add Food Photo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
          const SizedBox(height: 4),
          Text('${_images.length}/3 photos added', style: const TextStyle(color: AppTheme.bodyGrey, fontSize: 13)),
          const SizedBox(height: 20),
          ListTile(
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppTheme.seed.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.camera_alt, color: AppTheme.seed)),
            title: const Text('Take a Photo'), subtitle: const Text('Use your camera', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
            onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.camera); },
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.photo_library, color: AppTheme.accent)),
            title: const Text('Choose from Gallery'), subtitle: const Text('Select an existing photo', style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey)),
            onTap: () { Navigator.pop(ctx); _pickImage(ImageSource.gallery); },
          ),
          const SizedBox(height: 12),
        ]),
      )),
    );
  }

  // Uses AI to generate listing details from the selected food photo.
  Future<void> _analyzeWithAI() async {
    if (_images.isEmpty) return;
    setState(() => _isAnalyzing = true);
    final result = await AiListingService.analyzeFood(_imageBytes.first, fileName: _images.first.name);
    if (result != null && mounted) {
      setState(() {
        _titleCtl.text = result['title'] ?? '';
        _descCtl.text = result['description'] ?? '';
        if (result['ingredients'] != null && (result['ingredients'] as String).isNotEmpty) {
          _ingredientChips = (result['ingredients'] as String).split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
        }
        if (result['allergens'] != null && (result['allergens'] as String).isNotEmpty) {
          _allergenChips = normalizeAllergens((result['allergens'] as String).split(','));
        }
        _origPriceCtl.text = (result['originalPrice'] ?? '').toString();
        _salePriceCtl.text = (result['salePrice'] ?? '').toString();
        _quantityCtl.text = (result['quantity'] ?? '').toString();
        // Parse pickup time from AI result
        final _aiPickup = result['pickupBy'] as String?;
        if (_aiPickup != null && _aiPickup.isNotEmpty) {
          final ampm = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM|am|pm)$').firstMatch(_aiPickup.trim());
          if (ampm != null) {
            var h = int.parse(ampm.group(1)!);
            final m = int.parse(ampm.group(2)!);
            final pm = ampm.group(3)!.toUpperCase() == 'PM';
            if (h == 12) h = 0;
            if (pm) h += 12;
            if (h < 24 && m < 60) _pickupEnd = TimeOfDay(hour: h, minute: m);
          }
        }
        if (result['category'] != null && _categories.contains(result['category'])) _selectedCategory = result['category'];
        if (result['dietaryTags'] != null) { for (final tag in result['dietaryTags']) { setDietaryTag(_dietaryTags, tag.toString(), true); } }
        _aiCompleted = true; _isAnalyzing = false;
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Row(children: [Icon(Icons.auto_awesome, color: Colors.white, size: 18), SizedBox(width: 8), Expanded(child: Text('AI filled in the details — review and edit before publishing'))]),
        backgroundColor: AppTheme.seed, behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), duration: const Duration(seconds: 4),
      ));
    } else if (mounted) {
      setState(() => _isAnalyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('AI analysis failed — please fill in manually'), backgroundColor: Colors.orange.shade700, behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    }
  }

  // Adds an ingredient to the listing if it is not already present.
  void _addIngredientChip(String value) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty && !_ingredientChips.contains(trimmed)) {
      setState(() => _ingredientChips.add(trimmed));
    }
    _ingredientInputCtl.clear();
  }

  // Adds an allergen to the listing if it is not already present.
  void _addAllergenChip(String value) {
    final trimmed = canonicalAllergen(value);
    if (trimmed.isNotEmpty && !_allergenChips.contains(trimmed)) {
      setState(() => _allergenChips.add(trimmed));
    }
    _allergenInputCtl.clear();
  }

  // Validates and publishes the listing to Supabase.
  void _publishListing() async {
    if (!_formKey.currentState!.validate()) return;
    if (_images.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Add at least 1 photo'),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    if (_pickupEnd == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Please set a pickup time'),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }

    try {
      final fireBaseUser = FirebaseAuth.instance.currentUser;
      if(fireBaseUser == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please sign in first'), backgroundColor: Colors.red));
        return;
      }

      debugPrint('Publishing listing — looking up business for uid: ${fireBaseUser.uid}');

      final business = await Supabase.instance.client
        .from('businesses')
        .select('business_id')
        .eq('firebase_uid', fireBaseUser.uid)
        .maybeSingle();

      debugPrint('Business lookup result: $business');

      if (business == null || business['business_id'] == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Business profile not found. Please complete your profile first.'), backgroundColor: Colors.orange));
        return;
      }

      final businessId = business['business_id'] as String;
      debugPrint('Found businessId: $businessId');

      //Written by Vincent Nguyen 10/21/26
      //Gets the list of image urls
      final List<String> imageUrls = [];//empty at first
      for(int i = 0; i < _images.length; i++){
        final extension = _images[i].name.split('.').last;
        final uploadedURL = await upLoadListingImage(_imageBytes[i], businessId, fileExt: extension);

        if(uploadedURL != null){
          imageUrls.add(uploadedURL);
        }
      }

      final ingredientsStr = _ingredientChips.join(', ');
      final allergensStr = _allergenChips.join(', ');
      final pickupEnd = _formatTod(_pickupEnd!);
      final startTime = await businessOpenTimeToday(businessId, pickupEnd);

      debugPrint('Calling createBusinessListing...');
      final created = await createBusinessListing(
        context,
        businessId,
        imageUrls,
        _titleCtl.text.trim(),
        _descCtl.text.trim(),
        double.parse(_origPriceCtl.text.trim()),
        double.parse(_salePriceCtl.text.trim()),
        allergensStr,
        ingredientsStr,
        int.parse(_quantityCtl.text.trim()),
        _selectedCategory,
        startTime,
        pickupEnd,
        _isHotDeal,
        dietary_tags: _dietaryTags.entries.where((e) => e.value).map((e) => e.key).toList(),
      );
      if(!created){
        return;
      }
      debugPrint('createBusinessListing completed successfully');


      BusinessProfileService().addListing({
        'title': _titleCtl.text.trim(),
        'description': _descCtl.text.trim(),
        'original_price': double.parse(_origPriceCtl.text.trim()),
        'discount_price': double.parse(_salePriceCtl.text.trim()),
        'allergens': allergensStr,
        'ingredients': ingredientsStr,
        'quantity': int.parse(_quantityCtl.text.trim()),
        'category': _selectedCategory,
        'pickup_end': _pickupEnd != null ? _formatTod(_pickupEnd!) : '',
        'image_url': imageUrls.isNotEmpty ? imageUrls.first : '',
        'status': 'active',
        'is_hot_deal': _isHotDeal,
      });

      // Reload from Supabase to sync
      await BusinessProfileService().loadListings();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Row(children: [Icon(Icons.check_circle, color: Colors.white, size: 18), SizedBox(width: 8), Expanded(child: Text('Listing published successfully!'))]),
        backgroundColor: AppTheme.seed, behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
      setState(() { _images.clear(); _imageBytes.clear(); _aiCompleted = false; _titleCtl.clear(); _descCtl.clear(); _ingredientChips.clear(); _allergenChips.clear(); _origPriceCtl.clear(); _salePriceCtl.clear(); _quantityCtl.text = '1'; _pickupEnd = null; _isHotDeal = false; _selectedCategory = 'Other'; _dietaryTags.updateAll((k, v) => false); });
      _loadHotDealCount();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error publishing: $e'), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 5),
      ));
    }
  }

  // Saves the current listing information as a draft.
  void _saveDraft() {
    // At minimum need a title or photo to save a draft
    if (_titleCtl.text.trim().isEmpty && _images.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(children: [
            Icon(Icons.warning_amber, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Expanded(child: Text('Add a title or photo to save a draft')),
          ]),
          backgroundColor: Colors.orange.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }

    final svc = BusinessProfileService();
    final activeTags = _dietaryTags.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    svc.saveDraft({
      if (_editingDraftId != null) 'id': _editingDraftId,
      'title': _titleCtl.text.trim(),
      'description': _descCtl.text.trim(),
      'original_price': double.tryParse(_origPriceCtl.text),
      'discount_price': double.tryParse(_salePriceCtl.text),
      'quantity': int.tryParse(_quantityCtl.text),
      'pickup_end': _pickupEnd != null ? _formatTod(_pickupEnd!) : '',
      'category': _selectedCategory,
      'ingredients': _ingredientChips.join(', '),
      'allergens': _allergenChips.join(', '),
      'dietary_tags': activeTags,
      'is_hot_deal': _isHotDeal,
      // Store raw bytes in memory so EditListingScreen can display them
      'draft_image_bytes': List<Uint8List>.from(_imageBytes),
    });

    // Clear the form after saving
    _titleCtl.clear();
    _descCtl.clear();
    _origPriceCtl.clear();
    _salePriceCtl.clear();
    _quantityCtl.text = '1';
    _pickupEnd = null;
    _ingredientChips.clear();
    _allergenChips.clear();
    _selectedCategory = 'Other';
    _dietaryTags.updateAll((key, value) => false);
    _images.clear();
    _imageBytes.clear();
    _aiCompleted = false;
    setState(() {});

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(children: [
          Icon(Icons.drafts, color: Colors.white, size: 18),
          SizedBox(width: 8),
          Expanded(child: Text('Draft saved! View it from the Drafts card on Home.')),
        ]),
        backgroundColor: AppTheme.seed,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // Builds the listing form and its publishing controls.
  @override
  Widget build(BuildContext context) {
    return Scaffold(backgroundColor: AppTheme.background, body: SafeArea(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(key: _formKey, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_editingDraftId != null ? 'Edit Draft' : 'Add New Listing', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AppTheme.headingDark)),
        const SizedBox(height: 4),
        const Text('Take a photo and let AI help fill in the details', style: TextStyle(color: AppTheme.bodyGrey, fontSize: 14)),
        const SizedBox(height: 24),
        _buildPhotoSection(),
        const SizedBox(height: 24),
        if (_images.isNotEmpty) ...[
          if (_aiCompleted) Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(color: AppTheme.seed.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppTheme.seed.withValues(alpha: 0.2))),
            child: const Row(children: [Icon(Icons.auto_awesome, color: AppTheme.seed, size: 16), SizedBox(width: 8), Expanded(child: Text('AI-generated — review and edit all fields before publishing', style: TextStyle(color: AppTheme.seed, fontSize: 12, fontWeight: FontWeight.w500)))]),
          ),
          _buildLabel('Title'),
          TextFormField(controller: _titleCtl, decoration: const InputDecoration(labelText: 'e.g., Fresh Pastry Box', prefixIcon: Icon(Icons.fastfood)), validator: (v) => (v == null || v.trim().isEmpty) ? 'Title is required' : null),
          const SizedBox(height: 16),
          _buildLabel('Description'),
          TextFormField(
            controller: _descCtl, maxLines: 3, maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Describe the food item',
              prefixIcon: Padding(padding: EdgeInsets.only(bottom: 40), child: Icon(Icons.description)),
              alignLabelWithHint: true,
              counterText: '',
            ),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Description is required' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _descCtl,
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
          const SizedBox(height: 16),

          // ── Ingredients chip input ──
          _buildLabel('Ingredients'),
          _buildChipInput(
            chips: _ingredientChips,
            controller: _ingredientInputCtl,
            hint: 'Type ingredient and press +',
            onAdd: _addIngredientChip,
            onRemove: (i) => setState(() => _ingredientChips.removeAt(i)),
          ),
          const SizedBox(height: 16),

          // ── Allergens chip selector ──
          _buildLabel('Allergens'),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: _commonAllergens.map((a) => FilterChip(
              label: Text(a),
              selected: _allergenChips.contains(a),
              onSelected: (v) => setState(() {
                if (v) { _allergenChips.add(a); } else { _allergenChips.remove(a); }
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
                side: BorderSide(color: _allergenChips.contains(a) ? AppTheme.seed : AppTheme.fieldBorder),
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
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppTheme.fieldBorder)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppTheme.fieldBorder)),
                  ),
                  style: const TextStyle(fontSize: 13),
                  onSubmitted: (v) { if (v.trim().isNotEmpty) _addAllergenChip(v); },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () { if (_allergenInputCtl.text.trim().isNotEmpty) _addAllergenChip(_allergenInputCtl.text); },
                icon: const Icon(Icons.add_circle, color: AppTheme.seed),
                tooltip: 'Add allergen',
              ),
            ],
          ),
          if (_allergenChips.where((a) => !_commonAllergens.contains(a)).isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6, runSpacing: 6,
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
          _buildLabel('Category'),
          DropdownButtonFormField<String>(value: _selectedCategory, decoration: const InputDecoration(prefixIcon: Icon(Icons.category)),
            items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
            onChanged: (v) => setState(() => _selectedCategory = v ?? 'Other')),
          const SizedBox(height: 16),
          _buildLabel('Dietary Tags'),
          Wrap(spacing: 8, runSpacing: 8, children: _dietaryTags.entries.map((e) => FilterChip(
            label: Text(e.key), selected: e.value, onSelected: (v) => setState(() => setDietaryTag(_dietaryTags, e.key, v)),
            selectedColor: AppTheme.seed.withValues(alpha: 0.15), checkmarkColor: AppTheme.seed,
            labelStyle: TextStyle(color: e.value ? AppTheme.seed : AppTheme.bodyGrey, fontWeight: e.value ? FontWeight.w600 : FontWeight.normal, fontSize: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: e.value ? AppTheme.seed : AppTheme.fieldBorder)),
          )).toList()),
          const SizedBox(height: 24),
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.fieldBorder)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Pricing & Availability', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _buildLabel('Original price'),
                  TextFormField(controller: _origPriceCtl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Original price', prefixIcon: Icon(Icons.attach_money)),
                    validator: (v) { if (v == null || v.trim().isEmpty) return 'Required'; if (double.tryParse(v) == null) return 'Invalid'; return null; }),
                ])),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _buildLabel('Sale price'),
                  TextFormField(controller: _salePriceCtl, keyboardType: TextInputType.number, autovalidateMode: AutovalidateMode.onUserInteraction, decoration: const InputDecoration(labelText: 'Sale price', prefixIcon: Icon(Icons.local_offer)),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Required';
                      final sale = double.tryParse(v);
                      if (sale == null) return 'Invalid';
                      final orig = double.tryParse(_origPriceCtl.text.trim());
                      if (orig != null && sale > orig) return "Can't exceed original";
                      return null;
                    }),
                ])),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _buildLabel('Quantity'),
                  TextFormField(controller: _quantityCtl, keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Quantity',
                      prefixIcon: const Icon(Icons.inventory_2),
                      suffixIcon: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          GestureDetector(
                            onTap: () { final q = int.tryParse(_quantityCtl.text.trim()) ?? 0; _quantityCtl.text = '${q + 1}'; },
                            child: const Icon(Icons.keyboard_arrow_up, size: 20, color: AppTheme.iconGrey),
                          ),
                          GestureDetector(
                            onTap: () { final q = int.tryParse(_quantityCtl.text.trim()) ?? 0; if (q > 1) _quantityCtl.text = '${q - 1}'; },
                            child: const Icon(Icons.keyboard_arrow_down, size: 20, color: AppTheme.iconGrey),
                          ),
                        ]),
                      ),
                    ),
                    validator: (v) { if (v == null || v.trim().isEmpty) return 'Required'; if (int.tryParse(v) == null) return 'Invalid'; return null; }),
                ])),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _buildLabel('Pickup by'),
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
                          Icon(Icons.access_time,
                              size: 20,
                              color: _pickupEnd != null
                                  ? AppTheme.seed
                                  : AppTheme.hintGrey),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _pickupEnd != null
                                  ? _formatTod(_pickupEnd!)
                                  : 'Select time',
                              style: TextStyle(
                                fontSize: 15,
                                color: _pickupEnd != null
                                    ? AppTheme.headingDark
                                    : AppTheme.hintGrey,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ]),
                ),
              ]),
            ])),
          const SizedBox(height: 20),

          // ── Hot Deal switch ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _isHotDeal ? Colors.orange.withValues(alpha: 0.08) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _isHotDeal ? Colors.orange : AppTheme.fieldBorder,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                const Text('🔥', style: TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Hot Deal',
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: AppTheme.headingDark)),
                      Text('+${HotDealSettings.percentText}% admin discount to attract more customers',
                          style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.bodyGrey)),
                      const SizedBox(height: 4),
                      Text('$_hotDealsLeft of $maxHotDealsPerWeek remaining this week',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _hotDealsLeftColor())),
                    ],
                  ),
                ),
                CupertinoSwitch(
                  value: _isHotDeal,
                  activeTrackColor: Colors.orange,
                  onChanged: (val) {
                    if (val) {
                      _loadHotDealCount();
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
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
                              style: FilledButton.styleFrom(
                                  backgroundColor: Colors.orange),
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
          const SizedBox(height: 32),

          // ── Approval warning on listing page ──
          if (!_isApproved)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade300),
              ),
              child: Row(
                children: [
                  Icon(Icons.lock_outline, color: Colors.orange.shade700, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Publishing is disabled until your account is approved. You can save as a draft.',
                      style: TextStyle(color: Colors.orange.shade700, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),

          // ── Publish + Save as Draft buttons ──
          Row(
            children: [
              Expanded(
                child: AnimatedOpacity(
                  opacity: _canSaveDraft ? 1.0 : 0.4,
                  duration: const Duration(milliseconds: 200),
                  child: OutlinedButton.icon(
                    onPressed: _canSaveDraft ? _saveDraft : null,
                    icon: const Icon(Icons.drafts_outlined, size: 18),
                    label: const Text('Save as Draft'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.seed,
                      side: BorderSide(color: _canSaveDraft ? AppTheme.seed : Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      minimumSize: const Size.fromHeight(50),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedOpacity(
                  opacity: _canPublish ? 1.0 : 0.4,
                  duration: const Duration(milliseconds: 200),
                  child: FilledButton.icon(
                    onPressed: _canPublish ? _publishListing : null,
                    icon: const Icon(Icons.publish, size: 18),
                    label: const Text('Publish'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.seed,
                      disabledBackgroundColor: AppTheme.seed.withOpacity(0.4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      minimumSize: const Size.fromHeight(50),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 40),
        ],
      ])),
    )));
  }

  Widget _buildPhotoSection() {
    if (_images.isEmpty) {
      return GestureDetector(onTap: _showImagePicker, child: Container(
        height: 220, width: double.infinity,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.fieldBorder, width: 1.5)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: AppTheme.seed.withValues(alpha: 0.08), shape: BoxShape.circle), child: const Icon(Icons.add_a_photo, size: 40, color: AppTheme.seed)),
          const SizedBox(height: 12),
          const Text('Tap to add food photos', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.headingDark)),
          const SizedBox(height: 4),
          const Text('Add up to 3 photos', style: TextStyle(color: AppTheme.bodyGrey, fontSize: 13)),
        ]),
      ));
    }
    return Column(children: [
      // ── Image grid ──
      SizedBox(
        height: 196,
        child: Scrollbar(thumbVisibility: true, child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _images.length + ((_images.length < 3 && !_aiCompleted && !_isAnalyzing) ? 1 : 0),
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            if (i == _images.length) {
              // Add more button (disabled after AI analysis)
              return GestureDetector(
                onTap: (_aiCompleted || _isAnalyzing) ? null : _showImagePicker,
                child: Container(
                  width: 120, height: 180,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.fieldBorder, width: 1.5, style: BorderStyle.solid),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.add_photo_alternate, size: 32, color: AppTheme.seed.withValues(alpha: 0.6)),
                    const SizedBox(height: 8),
                    Text('Add', style: TextStyle(color: AppTheme.seed.withValues(alpha: 0.8), fontSize: 13, fontWeight: FontWeight.w500)),
                  ]),
                ),
              );
            }
            return Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.memory(_imageBytes[i], width: 160, height: 180, fit: BoxFit.cover),
              ),
              if (!_aiCompleted && !_isAnalyzing)
              Positioned(top: 6, right: 6, child: GestureDetector(
                onTap: () => _removeImage(i),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), shape: BoxShape.circle),
                  child: const Icon(Icons.close, color: Colors.white, size: 16),
                ),
              )),
              if (_aiCompleted)
              Positioned(top: 6, right: 6, child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.85), shape: BoxShape.circle),
                child: const Icon(Icons.lock, color: Colors.white, size: 14),
              )),
              if (i == 0) Positioned(bottom: 6, left: 6, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: AppTheme.seed, borderRadius: BorderRadius.circular(8)),
                child: const Text('Main', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
              )),
            ]);
          },
        ),
        )),
      ),
      const SizedBox(height: 16),
      if (!_aiCompleted) SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: _isAnalyzing ? null : _analyzeWithAI,
        icon: _isAnalyzing ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.auto_awesome),
        label: Text(_isAnalyzing ? 'Analyzing...' : 'Use AI'),
        style: FilledButton.styleFrom(backgroundColor: AppTheme.headingDark, minimumSize: const Size.fromHeight(50)),
      )),
    ]);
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
              spacing: 6, runSpacing: 6,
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
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppTheme.fieldBorder)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppTheme.fieldBorder)),
                ),
                style: const TextStyle(fontSize: 13),
                onSubmitted: (v) { if (v.trim().isNotEmpty) onAdd(v); },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: () { if (controller.text.trim().isNotEmpty) onAdd(controller.text); },
              icon: const Icon(Icons.add_circle, color: AppTheme.seed),
              tooltip: 'Add',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLabel(String text) => Padding(padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.headingDark)));
}
