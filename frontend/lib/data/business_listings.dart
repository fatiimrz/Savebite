//Written by Vincent Nguyen 10/10/26
import '../services/hot_deal_settings_service.dart';

class BusinessListings {
  final String listing_id;
  final String business_name;
  final String title;
  final String imageURL;
  final double price;
  final double discounted_price;
  final int quantity;
  final bool isAvailable;
  final String pickup_end_time;
  final double? distanceMiles;

  // Additional fields for Food Detail and Search Map
  final String business_id;
  final String description;
  final String ingredients;
  final String allergens;
  final String category;
  final String pickup_start_time;
  final double? latitude;
  final double? longitude;

  final DateTime? created_at;

  final bool isHotDeal;
  final double? hotdealPercent;
  final DateTime? expiresAt;

  const BusinessListings({
    required this.listing_id,
    required this.business_name,
    required this.title,
    required this.imageURL,
    required this.price,
    required this.discounted_price,
    required this.quantity,
    required this.isAvailable,
    required this.pickup_end_time,

    // Additional fields
    this.distanceMiles,
    this.business_id = '',
    this.description = '',
    this.ingredients = '',
    this.allergens = '',
    this.category = '',
    this.pickup_start_time = '',
    this.latitude,
    this.longitude,
    this.created_at,
    this.isHotDeal = false,
    this.hotdealPercent,
    this.expiresAt,
  });

  factory BusinessListings.fromJson(Map<String, dynamic> json) {
    return BusinessListings(
      listing_id: (json['listing_id'] ?? '').toString(),
      business_name: (json['business_name'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      imageURL: (json['image_url'] ?? '').toString(),
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      discounted_price:
          (json['discounted_price'] as num?)?.toDouble() ?? 0.0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      isAvailable: (json['is_available'] ?? true) == true,
      pickup_end_time:
          (json['pickup_end_time'] ?? '').toString(),
      distanceMiles:
          (json['distance_miles'] as num?)?.toDouble(),

      // Additional fields
      business_id: (json['business_id'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      ingredients: (json['ingredients'] ?? '').toString(),
      allergens: (json['allergens'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      pickup_start_time:
          (json['pickup_start_time'] ?? '').toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      created_at: DateTime.tryParse(
        (json['created_at'] ?? '').toString(),
      ),
      isHotDeal: json['is_hot_deal'] == true,
      hotdealPercent: (json['hot_deal_percent'] as num?)?.toDouble(),
      expiresAt: DateTime.tryParse(
        (json['expires_at'] ?? '').toString(),
      )
    );
  }
  //Written by Vincent Nguyen 10/28/26 Hotdeals math
  //Currently hardcoded, prototype 3 admin page will decide the math for it
  //Edited by Vincent Nguyen 11/13/26
  //Hot deal discount is now set by the admin each week
  //Edited by Vincent Nguyen 11/24/26
  //Hot deal discount gets saved so newly set hot deals doesnt conflict with old hot deal listings
  double get finalPrice{
    if(isHotDeal){
      double multiplier = HotDealSettings.multiplier;
      if(hotdealPercent != null){
        multiplier = 1 - hotdealPercent! / 100;
      }
      return (discounted_price * multiplier * 100).round() / 100;
    }
    return discounted_price;
  }

  //Written by Vincent Nguyen 11/24/26
  String get hotDealPercentText{
    final percent = hotdealPercent;
    if(percent == null){
      return HotDealSettings.percentText;
    }
    if(percent == percent.roundToDouble()){
      return percent.toStringAsFixed(0);
    }
    return percent.toString();
  }

  bool get isExpired{
    final end = expiresAt;
    if(end == null){
      return false;
    }
    return DateTime.now().isAfter(end);
  }

  int get discountPercent{
    if(price <= 0){
      return 0;
    }
    final percent = ((price - finalPrice) / price * 100).round();
    if(percent < 0){
      return 0;
    }
    return percent;
  }

  bool get canReserve{
    return isAvailable && quantity > 0 && !isExpired;
  }
}

