
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/app_theme.dart';
// Written by Nahyun: Upload review photos using the existing review service.
import '../services/store_review_service.dart';

class CustomerWriteReviewPage extends StatefulWidget {
  final Map<String, dynamic> order;

  const CustomerWriteReviewPage({
    super.key,
    required this.order,
  });

  @override
  State<CustomerWriteReviewPage> createState() =>
      _CustomerWriteReviewPageState();
}

class _CustomerWriteReviewPageState
    extends State<CustomerWriteReviewPage> {
  // Written by Nahyun: Review form state.
  final TextEditingController _commentController =
      TextEditingController();

  int _rating = 0;
  bool _isSaving = false;

  // Written by Jen
  // Let customers choose whether their review is anonymous or not.
  bool _isAnonymous = false;

  // Written by Nahyun: Review photo state.
  final ImagePicker _imagePicker = ImagePicker();
  final List<XFile> _selectedPhotos = [];
  final Map<String, Uint8List> _selectedPhotoBytes = {};
  bool _isPickingPhotos = false;

  static const Color _textDark = Color(0xFF292D2A);
  static const Color _textMuted = Color(0xFF898983);
  static const Color _accent = Color(0xFF426B5B);
  static const Color _border = Color(0xFFE9E5DE);
  static const Color _softBackground = Color(0xFFF8F7F4);


  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  // ============================================================
  // ORDER HELPERS
  // ============================================================

  String get _orderId {
    return widget.order['order_id']?.toString() ?? '';
  }

  String get _businessId {
    return widget.order['business_id']?.toString() ?? '';
  }

  String get _businessName {
    return widget.order['business_name']?.toString() ??
        'Unknown Store';
  }

  String get _foodTitle {
    final items = widget.order['items'];

    if (items is List && items.isNotEmpty) {
      final firstItem = items.first;

      if (firstItem is Map) {
        final title =
            firstItem['listing_title']?.toString() ?? '';

        if (title.isNotEmpty) {
          if (items.length == 1) {
            return title;
          }

          return '$title + ${items.length - 1} more';
        }
      }
    }

    return 'Food Item';
  }

  // Written by Jen: Display the purchase date on the Write Review page.
  String get _purchaseDate {
    final dateValue = widget.order['created_at'];

    if (dateValue == null) return 'Unavailable';

    final date = DateTime.tryParse(dateValue.toString());

    if (date == null) return 'Unavailable';

    return '${_monthName(date.month)} ${date.day}, ${date.year}';
  }

  String _monthName(int month) {
    const months = [
      'January', 'February', 'March', 'April',
      'May', 'June', 'July', 'August',
      'September', 'October', 'November', 'December',
    ];

    return months[month - 1];
  }

  // Written by Jen: Calculate the total purchase price using the order items.
  double get _purchaseTotal {
    final items = widget.order['items'];

    if (items is! List) return 0;

    double total = 0;

    for (final item in items) {
      if (item is Map) {
        final quantity =
            (item['quantity'] as num?)?.toDouble() ?? 0;
        final price =
            (item['price_at_time'] as num?)?.toDouble() ?? 0;

        total += quantity * price;
      }
    }

    return total;
  }

  // ============================================================
  // REVIEW PHOTOS
  // ============================================================

  // Written by Nahyun: Select up to 3 review photos.
  Future<void> _pickReviewPhotos() async {
    if (_isPickingPhotos || _isSaving) return;

    final remaining = 3 - _selectedPhotos.length;

    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You can add up to 3 photos.'),
        ),
      );
      return;
    }

    setState(() {
      _isPickingPhotos = true;
    });

    try {
      final photos = await _imagePicker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (photos.isEmpty) return;

      int addedCount = 0;

      for (final photo in photos) {
        if (addedCount >= remaining) break;

        final extension =
            photo.name.split('.').last.toLowerCase();

        if (!['jpg', 'jpeg', 'png', 'webp']
            .contains(extension)) {
          continue;
        }

        final bytes = await photo.readAsBytes();

        if (bytes.length > 5 * 1024 * 1024) {
          continue;
        }

        if (!mounted) return;

        setState(() {
          _selectedPhotos.add(photo);
          _selectedPhotoBytes[photo.path] = bytes;
        });

        addedCount++;
      }

      if (!mounted) return;

      if (addedCount < photos.length) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Some photos were skipped. Maximum 3 photos, '
              '5 MB each, JPG/PNG/WebP only.',
            ),
          ),
        );
      }
    } catch (error) {
      debugPrint('Error selecting review photos: $error');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to select photos.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isPickingPhotos = false;
        });
      }
    }
  }

  // Written by Nahyun: Remove a newly selected photo.
  void _removeSelectedPhoto(XFile photo) {
    setState(() {
      _selectedPhotos.remove(photo);
      _selectedPhotoBytes.remove(photo.path);
    });
  }

  // Written by Nahyun: Upload selected photos and return their public URLs.
  Future<List<String>> _uploadSelectedPhotos() async {
    final uploadedUrls = <String>[];

    for (final photo in _selectedPhotos) {
      final bytes = _selectedPhotoBytes[photo.path];

      if (bytes == null) {
        throw Exception('Selected photo could not be read.');
      }

      final extension =
          photo.name.split('.').last.toLowerCase();

      final url = await uploadStoreReviewPhoto(
        orderId: _orderId,
        photoBytes: bytes,
        fileExtension: extension,
      );

      uploadedUrls.add(url);
    }

    return uploadedUrls;
  }

  // Written by Nahyun: Display existing and newly selected review photos.
  //Existing photos are not needed because customers can no longer edit reviews.
  Widget _buildReviewPhotos() {
    final photoCount = _selectedPhotos.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Add Photos',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
            ),
            Text(
              '$photoCount/3',
              style: const TextStyle(
                fontSize: 12,
                color: _textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Share photos of the food you received (optional).',
          style: TextStyle(
            fontSize: 12,
            color: _textMuted,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ..._selectedPhotos.map((photo) {
              final bytes = _selectedPhotoBytes[photo.path];

              return Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: bytes != null
                        ? Image.memory(
                            bytes,
                            width: 90,
                            height: 90,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            width: 90,
                            height: 90,
                            color: _softBackground,
                          ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: _isSaving
                          ? null
                          : () => _removeSelectedPhoto(photo),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
            if (photoCount < 3)
              InkWell(
                onTap: _isPickingPhotos || _isSaving
                    ? null
                    : _pickReviewPhotos,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 27,
                        color: _accent,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        _isPickingPhotos
                            ? 'Loading...'
                            : 'Add Photo',
                        style: const TextStyle(
                          fontSize: 11,
                          color: _accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // ============================================================
  // SAVE REVIEW
  // ============================================================

  // Written by Nahyun: Create a store review.
  // Written by Jen: The review service also checks the 5-day review deadline.
  Future<void> _saveReview() async {
    if (_isSaving) return;

    if (_rating < 1 || _rating > 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a rating.'),
        ),
      );
      return;
    }

    if (_orderId.isEmpty || _businessId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Order information is unavailable.'),
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final comment = _commentController.text.trim();

      // Upload selected photos.
      final photoUrls = await _uploadSelectedPhotos();

      // Create review through the review service.
      // This checks completion status, the 5-day deadline,
      // and duplicate reviews.
      await createStoreReview(
        orderId: _orderId,
        rating: _rating,
        comment: comment,
        isAnonymous: _isAnonymous,
        photoUrls: photoUrls,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Review submitted successfully!'),
        ),
      );

      Navigator.pop(context, true);
    } catch (error) {
      debugPrint('Error saving store review: $error');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ============================================================
  // STAR RATING
  // ============================================================

  Widget _buildStarRating() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(5, (index) {
        final starNumber = index + 1;

        return IconButton(
          onPressed: _isSaving
              ? null
              : () {
                  setState(() {
                    _rating = starNumber;
                  });
                },
          icon: Icon(
            starNumber <= _rating
                ? Icons.star_rounded
                : Icons.star_border_rounded,
            color: const Color(0xFFF2B94B),
            size: 40,
          ),
          tooltip: '$starNumber stars',
        );
      }),
    );
  }

  // ============================================================
  // STORE INFORMATION
  // ============================================================

  // Written by Jen: Display store name, food item, purchase date, and price.
  Widget _buildStoreInfo() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: _softBackground,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.storefront_outlined,
              color: _accent,
              size: 27,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _businessName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _textDark,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _foodTitle,
                  style: const TextStyle(
                    fontSize: 13,
                    color: _textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Purchased: $_purchaseDate',
                  style: const TextStyle(
                    fontSize: 12,
                    color: _textMuted,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Total: \$${_purchaseTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _textDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // REVIEW FORM
  // ============================================================

  Widget _buildReviewForm() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
      children: [
        const Text(
          'How was your experience?',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: _textDark,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Share your experience with this store.',
          style: TextStyle(
            fontSize: 13,
            color: _textMuted,
          ),
        ),
        const SizedBox(height: 24),

        _buildStoreInfo(),

        const SizedBox(height: 30),

        const Center(
          child: Text(
            'Rate your experience',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
        ),

        const SizedBox(height: 14),

        _buildStarRating(),

        const SizedBox(height: 8),

        Center(
          child: Text(
            _rating == 0
                ? 'Tap a star to rate'
                : '$_rating out of 5 stars',
            style: const TextStyle(
              fontSize: 13,
              color: _textMuted,
            ),
          ),
        ),

        const SizedBox(height: 32),

        const Text(
          'Write a Review',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _textDark,
          ),
        ),

        const SizedBox(height: 6),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.schedule_outlined,
              size: 15,
              color: _textMuted,
            ),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'Reviews can be submitted within 5 days of order completion.',
                style: TextStyle(
                  fontSize: 12,
                  color: _textMuted,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        TextField(
          controller: _commentController,
          maxLines: 6,
          maxLength: 500,
          enabled: !_isSaving,
          decoration: InputDecoration(
            hintText: 'Tell us about your experience...',
            hintStyle: const TextStyle(
              color: _textMuted,
              fontSize: 13,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _accent),
            ),
          ),
        ),

        // Written by Jen: Let customers choose whether to post anonymously.
        const SizedBox(height: 20),

        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          child: CheckboxListTile(
            value: _isAnonymous,
            onChanged: _isSaving
                ? null
                : (value) {
                    setState(() {
                      _isAnonymous = value ?? false;
                    });
                  },
            activeColor: _accent,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'Post review anonymously',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _textDark,
              ),
            ),
            subtitle: const Text(
              'Your name and profile picture will be hidden.',
              style: TextStyle(
                fontSize: 12,
                color: _textMuted,
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        _buildReviewPhotos(),

        const SizedBox(height: 26),

        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _isSaving ? null : _saveReview,
            style: FilledButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 17),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Submit Review',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'Write Review',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _buildReviewForm(),
          ),
        ),
      ),
    );
  }
}
