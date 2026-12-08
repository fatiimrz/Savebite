import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/allergy_service.dart';

import '../data/business_listings.dart';
import '../theme/app_theme.dart';

class ReservationPage extends StatefulWidget {
  final BusinessListings listing;

  // Added: Receive quantity selected in the cart.
  final int initialQuantity;

  const ReservationPage({
    super.key,
    required this.listing,
    this.initialQuantity = 1,
  });

  @override
  State<ReservationPage> createState() => _ReservationPageState();
}

//Edited by Vincent Nguyen
//User friendly message for quantity = 0, instead of error log message at bottom
class _ReservationPageState extends State<ReservationPage> {
  int quantity = 1;
  bool _pickupReminder = true; // Default ON — 30-min pickup reminder
  bool isSubmitting = false;
  String? reservationError;
  bool _soldOut = false;

  List<String> _customerAllergies = [];

  // Added: Initialize quantity from the cart.
  @override
  void initState() {
    super.initState();

    quantity = widget.initialQuantity.clamp(
      1,
      widget.listing.quantity > 0 ? widget.listing.quantity : 1,
    );
    _loadCustomerAllergies(); // Edited by Jen
  }

  Future<void> _loadCustomerAllergies() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final customer = await Supabase.instance.client
          .from('customers')
          .select('customer_preferences_json')
          .eq('firebase_uid', user.uid)
          .maybeSingle();

      final rawPreferences = customer?['customer_preferences_json'];

      final preferences = rawPreferences is Map
          ? Map<String, dynamic>.from(rawPreferences)
          : <String, dynamic>{};

      final rawAllergies = preferences['allergies'];

      final allergies = rawAllergies is List
          ? rawAllergies.map((item) => item.toString()).toList()
          : <String>[];

      if (!mounted) return;

      setState(() {
        _customerAllergies = allergies;
      });
    } catch (error) {
      debugPrint('Error loading customer allergies: $error');
    }
  } // Written by Jen

  // Written by Jen
  // Reservation logic 
  Future<void> confirmReservation() async {
    if (isSubmitting || _soldOut) return;

    setState(() {
      isSubmitting = true;
      reservationError = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw Exception('Please sign in before reserving food.');
      }

      final idToken = await user.getIdToken();

      if (idToken == null || idToken.isEmpty) {
        throw Exception('Could not verify your session. Please sign in again.');
      }

      final response = await Supabase.instance.client.functions.invoke(
        'create-reservation',
        headers: {'Authorization': 'Bearer $idToken'},
        body: {
          'listing_id': widget.listing.listing_id,
          'quantity': quantity,
          'pickup_reminder': _pickupReminder,
        },
      );

      if (response.status < 200 || response.status >= 300) {
        final message = response.data is Map
            ? response.data['error']?.toString()
            : null;

        throw Exception(message ?? 'Unable to create your reservation.');
      }

      if (!mounted) return;

      final result = response.data;
      final reservation = result is Map ? result['reservation'] : null;

      setState(() {
        isSubmitting = false;
      });

      // Tell the customer what to do next before leaving this page.
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Dialog(
          backgroundColor: const Color(0xFFFFFDF8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // The check badge pops in when the dialog opens.
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.4, end: 1),
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.elasticOut,
                  builder: (context, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEAF2EC),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 40,
                      color: Color(0xFF426B5B),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Reservation confirmed!',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF292D2A),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  "Your food is reserved. We'll let you know when it's ready for pickup.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Color(0xFF8A8F8C)),
                ),
                const SizedBox(height: 20),
                // What was reserved and where.
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE9E5DE)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2EC),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$quantity×',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF426B5B),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.listing.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF292D2A),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.listing.business_name,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF8A8F8C),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Tells the customer to wait for the notification.
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF2EC),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.notifications_active_outlined,
                        color: Color(0xFF426B5B),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Wait for your pickup notification',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF292D2A),
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Please head to the store only after you receive a notification that your order is ready.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: Color(0xFF5E6360),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                // Closing this sends the customer on to My Orders.
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF292D2A),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text(
                      'View My Orders',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      if (!mounted) return;

      Navigator.of(context).pop(reservation);
    } catch (error) {
      if (!mounted) return;

      final raw = error.toString();
      debugPrint('Reservation error: $raw');

      String message = 'Could not place your reservation. Please try again.';
      Color color = Colors.red.shade700;

      if (raw.contains('available quantity') ||
          raw.contains('Unable to create reservation')) {
        //Someone else reserved the last of this item first
        message = 'Sorry, this item is no longer available. Please remove the item from your cart!';
        color = Colors.orange.shade800;
        _soldOut = true;
      } else if (raw.startsWith('Exception: ')) {
        message = raw.replaceFirst('Exception: ', '');
      }

      setState(() {
        isSubmitting = false;
        reservationError = message;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          dismissDirection: DismissDirection.up,
          margin: EdgeInsets.only(
            left: 16,
            right: 16,
            bottom:
                MediaQuery.of(context).size.height -
                MediaQuery.of(context).viewInsets.bottom -
                150,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final listing = widget.listing;
    final total = listing.finalPrice * quantity;

    final allergyMatches = AllergyService.findMatches(
      customerAllergies: _customerAllergies,
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    );

    final hasAllergyInfo = AllergyService.hasFoodInformation(
      ingredients: listing.ingredients,
      allergens: listing.allergens,
    ); // Written by Jen

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Reserve Food'),
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Review Your Reservation',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.headingDark,
                          ),
                        ),

                        const SizedBox(height: 8),

                        const Text(
                          'Please review your food details before confirming.',
                          style: TextStyle(color: AppTheme.bodyGrey),
                        ),

                        const SizedBox(height: 28),

                        // Food summary
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppTheme.fieldBorder),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.network(
                                  listing.imageURL,
                                  width: 90,
                                  height: 90,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) {
                                    return Container(
                                      width: 90,
                                      height: 90,
                                      color: AppTheme.seed.withValues(
                                        alpha: 0.1,
                                      ),
                                      child: const Icon(
                                        Icons.restaurant,
                                        color: AppTheme.seed,
                                      ),
                                    );
                                  },
                                ),
                              ),

                              const SizedBox(width: 14),

                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      listing.title,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.headingDark,
                                      ),
                                    ),

                                    const SizedBox(height: 5),

                                    Text(
                                      listing.business_name,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppTheme.bodyGrey,
                                      ),
                                    ),

                                    const SizedBox(height: 8),

                                    Text(
                                      '\$${listing.finalPrice.toStringAsFixed(2)} each',
                                      style: const TextStyle(
                                        color: AppTheme.seed,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (_customerAllergies.isNotEmpty)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 16),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.orange.shade200),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  color: Colors.orange.shade800,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    allergyMatches.isNotEmpty
                                        ? 'Potential allergy match: ${allergyMatches.join(', ')}. Cross-contact is possible. Contact the business before reserving.'
                                        : !hasAllergyInfo
                                        ? 'Allergy information is unavailable. Contact the business before reserving.'
                                        : 'No selected allergy matches were found. This does not guarantee the food is safe for you. Check with the business.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.orange.shade900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 30),

                        // Quantity
                        const Text(
                          'Quantity',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.headingDark,
                          ),
                        ),

                        const SizedBox(height: 14),

                        Row(
                          children: [
                            IconButton(
                              onPressed: quantity > 1
                                  ? () {
                                      setState(() => quantity--);
                                    }
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline),
                            ),

                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Text(
                                '$quantity',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),

                            IconButton(
                              onPressed: quantity < listing.quantity
                                  ? () {
                                      setState(() => quantity++);
                                    }
                                  : null,
                              icon: const Icon(Icons.add_circle_outline),
                            ),

                            const Spacer(),

                            Text(
                              '${listing.quantity} available',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.bodyGrey,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 30),

                        const Divider(),

                        const SizedBox(height: 20),

                        // Price summary
                        const Text(
                          'Price Summary',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.headingDark,
                          ),
                        ),

                        const SizedBox(height: 18),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '\$${listing.finalPrice.toStringAsFixed(2)} × $quantity',
                              style: const TextStyle(color: AppTheme.bodyGrey),
                            ),

                            Text(
                              '\$${total.toStringAsFixed(2)}',
                              style: const TextStyle(
                                color: AppTheme.headingDark,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 18),

                        const Divider(),

                        const SizedBox(height: 12),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            Text(
                              '\$${total.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.seed,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 24),

                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.seed.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline, color: AppTheme.seed),

                              SizedBox(width: 10),

                              Expanded(
                                child: Text(
                                  'This is a pickup reservation. Payment and pickup details will be confirmed by the business.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.headingDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 24),

                        // ── Pickup Reminder Toggle ──
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _pickupReminder
                                  ? AppTheme.seed.withOpacity(0.4)
                                  : AppTheme.fieldBorder,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Written by Nahyun: Keep the switch beside the title while
                              // allowing the description to wrap.
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: AppTheme.seed.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.notifications_active_outlined,
                                      color: AppTheme.seed,
                                      size: 22,
                                    ),
                                  ),

                                  const SizedBox(width: 12),

                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Pickup Reminder',
                                          softWrap: true,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.headingDark,
                                          ),
                                        ),
                                        SizedBox(height: 2),
                                        Text(
                                          'Get notified 30 min before pickup',
                                          softWrap: true,
                                          style: TextStyle(
                                            color: AppTheme.bodyGrey,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(width: 4),

                                  // Written by Nahyun: Preserve the original CupertinoSwitch.
                                  CupertinoSwitch(
                                    value: _pickupReminder,
                                    activeTrackColor: AppTheme.seed,
                                    onChanged: (val) {
                                      setState(() => _pickupReminder = val);
                                    },
                                  ),
                                ],
                              ),

                              if (_pickupReminder) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.seed.withOpacity(0.06),
                                    borderRadius: BorderRadius.circular(8),
                                  ),

                                  // Written by Nahyun: Prevent the reminder message
                                  // from overflowing horizontally.
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.schedule,
                                        size: 16,
                                        color: AppTheme.seed,
                                      ),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          "We'll remind you 30 minutes before your pickup window",
                                          softWrap: true,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.headingDark,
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
                  ),
                ),

                // Confirm button
                Container(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    20,
                    20,
                    20 + MediaQuery.of(context).padding.bottom,
                  ),
                  color: Colors.white,
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: isSubmitting ? null : confirmReservation,
                      child: isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Confirm Reservation',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
