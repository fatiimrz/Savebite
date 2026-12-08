import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

//Written by Vincent Nguyen 
const _cancelledStatuses = ['cancelled', 'canceled', 'no_show'];


class BusinessAnalytics {
  static const busiestLabels = ['12a', '2a', '4a', '6a', '8a', '10a', '12p', '2p', '4p', '6p', '8p', '10p'];
  static const busiestRangeLabels = ['12-2 AM', '2-4 AM', '4-6 AM', '6-8 AM', '8-10 AM', '10 AM - 12 PM',
  '12-2 PM', '2-4 PM', '4-6 PM', '6-8 PM', '8-10 PM', '10 PM - 12 AM'];

  final List<int> busiestTimes;
  final List<List<int>> weeklyActivity;

  final int totalOrders;
  final double revenue;
  final int itemsSaved;
  final int repeatCustomers;
  final String peakTime;
  final String popularCategory;

  const BusinessAnalytics({
    required this.busiestTimes,
    required this.weeklyActivity,
    required this.totalOrders,
    required this.revenue,
    required this.itemsSaved,
    required this.repeatCustomers,
    required this.peakTime,
    required this.popularCategory,
  });
  
  //If theres no orders
  factory BusinessAnalytics.empty() {
    return BusinessAnalytics(
      busiestTimes: List<int>.filled(12, 0),
      weeklyActivity: List.generate(5, (_) => List<int>.filled(7,0)),
      totalOrders: 0,
      revenue: 0,
      itemsSaved: 0,
      repeatCustomers: 0,
      peakTime: 'N/A',
      popularCategory: 'N/A',
    );
  }

  bool get hasOrders => totalOrders > 0;
  //Average money per order
  double get avgOrderValue{
    if(totalOrders == 0){
      return 0;
    }
    return revenue / totalOrders;
  }
}
int _busiestSlot(int hr){
  return hr ~/2;
}

int _weeklySlot(int hr){
  if (hr < 6 || hr >= 21){
    return -1;
  }
  return (hr - 6) ~/ 3;
}

double? _toDouble(dynamic val){
  if(val is num){
    return val.toDouble();
  }
  return null;
}

//Written by Vincent Nguyen 
//Loads every order from Supabase
//The numbers tied from the order will be used in the dashboard graphics
Future<BusinessAnalytics> fetchBusinessAnalytics() async {
  final supabase = Supabase.instance.client;
  final user = FirebaseAuth.instance.currentUser;
  
  if(user == null){
    return BusinessAnalytics.empty();
  }

  try{
    final business = await supabase
      .from('businesses')
      .select('business_id')
      .eq('firebase_uid', user.uid)
      .maybeSingle();

    if(business == null || business['business_id'] == null){
      return BusinessAnalytics.empty();
    }

    final rows = await supabase
      .from('orders')
      .select('order_id, customer_id, status, created_at, '
          'order_items(quantity, price_at_time, business_listings(category))')
      .eq('business_id', business['business_id']);

    final busiest = List<int>.filled(12, 0);
    final weekly = List.generate(5, (_) => List<int>.filled(7, 0));
    final ordersPerCustomer = <String, int>{};
    final itemsPerCategory = <String, int>{};
    int totalOrders = 0;
    int itemsSaved = 0;
    double revenue = 0;

    for(final order in rows){
      final status = (order['status'] ?? '').toString().toLowerCase();
      if(_cancelledStatuses.contains(status)){
        continue;
      }
      totalOrders++;

      //Gets the created_at time to fill Busiest and Weekly
      final createdAtTemp = order['created_at'];
      if(createdAtTemp != null){
        final created = DateTime.parse(createdAtTemp.toString()).toLocal();
        busiest[_busiestSlot(created.hour)]++;

        final rowSlot = _weeklySlot(created.hour);
        if(rowSlot != -1){
          weekly[rowSlot][created.weekday - 1]++;
        }
      }
      
      //Gets repeat customers
      final customer_id = order['customer_id']?.toString();
      if(customer_id != null){
        ordersPerCustomer[customer_id] = (ordersPerCustomer[customer_id] ?? 0) + 1;
      }

      //Gets revenue, items saved, and the categories each item was ordered
      final items = order['order_items'];
      if(items is List){
        for(final item in items){
          final quantity = (item['quantity'] as num?)?.toInt() ?? 1;
          final price = _toDouble(item['price_at_time']) ?? 0;
          revenue += price * quantity;
          itemsSaved += quantity;

          final listing = item['business_listings'];
          if(listing != null){
            final category = (listing['category'] ?? '').toString();
            if(category.isNotEmpty){
              itemsPerCategory[category] = (itemsPerCategory[category] ?? 0) + quantity;
            }
          }
        }
      }
    }

    //Gets repeated customers
    int repeatCustomers = 0;
    for(final count in ordersPerCustomer.values){
      if(count >= 2){
        repeatCustomers++;
      }
    }

    //Gets peaked times
    String peakTime = 'N/A';
    int peakCount = 0;
    for(int i = 0; i < busiest.length; i++){
      if(busiest[i] > peakCount){
        peakCount = busiest[i];
        peakTime = BusinessAnalytics.busiestRangeLabels[i];
      }
    }

    //Get most popular category
    String popularCategory = 'N/A';
    int popularCount = 0;
    itemsPerCategory.forEach((category, count){
      if(count > popularCount){
        popularCount = count;
        popularCategory = category;
      }
    });

    return BusinessAnalytics(
      busiestTimes: busiest, 
      weeklyActivity: weekly, 
      totalOrders: totalOrders, 
      revenue: revenue, 
      itemsSaved: itemsSaved, 
      repeatCustomers: repeatCustomers, 
      peakTime: peakTime, 
      popularCategory: popularCategory, 
      );


  }
  catch(error){
    debugPrint('error $error');
    return BusinessAnalytics.empty();
  }
}


