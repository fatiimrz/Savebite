import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/business_listings.dart';
import '../theme/app_theme.dart';

class TrackMyOrderPage extends StatelessWidget {
  final BusinessListings listing;
  final Map<String, dynamic> reservation;

  const TrackMyOrderPage({
    super.key,
    required this.listing,
    required this.reservation,
  });

  String _formatTime(String time) {
    if (time.isEmpty) return 'Not specified';

    final parts = time.split(':');
    if (parts.length < 2) return time;

    final hour = int.tryParse(parts[0]);
    if (hour == null) return time;

    final minute = parts[1];
    final period = hour >= 12 ? 'PM' : 'AM';
    final formattedHour = hour % 12 == 0 ? 12 : hour % 12;

    return '$formattedHour:$minute $period';
  }

  //Written by Vincent Nguyen
  //Shows pickup end time if business doesn't set opening time, otherwise displays opening time and pickup end time
  String _pickupWindowText() {
    final end = _formatTime(listing.pickup_end_time);
    if(listing.pickup_start_time.isEmpty || listing.pickup_start_time == listing.pickup_end_time){
      return 'By $end';
    }
    return '${_formatTime(listing.pickup_start_time)} - $end';
  }

  Future<Map<String, dynamic>?> _fetchBusinessLocation() async {
    if (listing.business_id.isEmpty) return null;

    try {
      return await Supabase.instance.client
          .from('businesses')
          .select('location, latitude, longitude')
          .eq('business_id', listing.business_id)
          .maybeSingle();
    } catch (error) {
      debugPrint('Failed to fetch business location: $error');
      return null;
    }
  }

  Future<void> _copyAddress(BuildContext context, String address) async {
    await Clipboard.setData(ClipboardData(text: address));

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Address copied to clipboard!')),
    );
  }

  Future<void> _openMap(
    BuildContext context,
    String address,
    double? latitude,
    double? longitude,
  ) async {
    final String query;

    if (latitude != null && longitude != null) {
      query = '$latitude,$longitude';
    } else {
      query = address;
    }

    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': query,
    });

    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!opened && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Unable to open maps.')));
      }
    } catch (error) {
      debugPrint('Failed to open maps: $error');

      if (!context.mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Unable to open maps.')));
    }
  }

  Widget _pickupAddress(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _fetchBusinessLocation(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _infoRow(
            Icons.location_on_outlined,
            'Pickup Address',
            'Loading address...',
          );
        }

        final business = snapshot.data;

        final address = business?['location']?.toString().trim() ?? '';

        final latitude = (business?['latitude'] as num?)?.toDouble();

        final longitude = (business?['longitude'] as num?)?.toDouble();

        if (address.isEmpty) {
          return _infoRow(
            Icons.location_on_outlined,
            'Pickup Address',
            'Address not available',
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.location_on_outlined, color: AppTheme.seed),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pickup Address',
                    style: TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    address,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.headingDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => _copyAddress(context, address),
                        icon: const Icon(Icons.copy_outlined, size: 16),
                        label: const Text('Copy'),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            _openMap(context, address, latitude, longitude),
                        icon: const Icon(Icons.map_outlined, size: 16),
                        label: const Text('Directions'),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  //Display-only: DB value is kept as-is; unknown values are shown raw.
  String _statusDisplayName(String status) {
    switch (status.trim().toLowerCase()) {
      case 'reserved':
        return 'Reserved';
      case 'ready_for_pickup':
        return 'Ready for Pickup';
      case 'completed':
        return 'Completed';
      case 'cancelled':
      case 'canceled':
        return 'Cancelled';
      case 'no_show':
        return 'Not Picked Up';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderId = reservation['order_id']?.toString() ?? '';
    final status = _statusDisplayName(
      reservation['status']?.toString() ?? 'Confirmed',
    );

    final quantity = (reservation['quantity'] as num?)?.toInt() ?? 1;

    final total =
        (reservation['total'] as num?)?.toDouble() ??
        listing.discounted_price * quantity;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Track My Order'),
        backgroundColor: AppTheme.background,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Your Order',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.headingDark,
                    ),
                  ),

                  const SizedBox(height: 8),

                  if (orderId.isNotEmpty)
                    Text(
                      'Order #${orderId.length > 8 ? orderId.substring(0, 8) : orderId}',
                      style: const TextStyle(color: AppTheme.bodyGrey),
                    ),

                  const SizedBox(height: 24),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.fieldBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Reservation Status',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.headingDark,
                          ),
                        ),

                        const SizedBox(height: 18),

                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle,
                              color: AppTheme.seed,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                status,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.headingDark,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        const Text(
                          'This is the status returned when your reservation was created. Live status updates are not available yet.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.bodyGrey,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.fieldBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Pickup Information',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.headingDark,
                          ),
                        ),

                        const SizedBox(height: 18),

                        _infoRow(
                          Icons.storefront_outlined,
                          'Business',
                          listing.business_name,
                        ),

                        const SizedBox(height: 16),

                        _pickupAddress(context),

                        const SizedBox(height: 16),

                        _infoRow(
                          Icons.access_time,
                          'Pickup Window',
                          _pickupWindowText(),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.fieldBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Order Summary',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.headingDark,
                          ),
                        ),

                        const SizedBox(height: 18),

                        Text(
                          listing.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.headingDark,
                          ),
                        ),

                        const SizedBox(height: 10),

                        Text(
                          'Quantity: $quantity',
                          style: const TextStyle(color: AppTheme.bodyGrey),
                        ),

                        const Divider(height: 30),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.headingDark,
                              ),
                            ),
                            Text(
                              '\$${total.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.seed,
                                fontSize: 18,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String title, String value) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.seed),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 12, color: AppTheme.bodyGrey),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.headingDark,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
