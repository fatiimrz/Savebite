// Written by Nahyun
import 'package:supabase_flutter/supabase_flutter.dart';

import 'customer_tier_settings.dart';

class AdminAnalyticsService {
  static final _supabase = Supabase.instance.client;

  // read all rows, not only the first page.
  static Future<List<Map<String, dynamic>>> _readRows(
    String table,
    String columns,
    String idColumn,
  ) async {
    final result = <Map<String, dynamic>>[];
    int start = 0;
    const pageSize = 500;

    while (true) {
      final rows = await _supabase
          .from(table)
          .select(columns)
          .order(idColumn)
          .range(start, start + pageSize - 1);

      result.addAll(List<Map<String, dynamic>>.from(rows));

      if (rows.length < pageSize) {
        break;
      }

      start += pageSize;
    }

    return result;
  }

  static Future<AdminAnalyticsData> load() async {
    // Load the saved tier rule first, so the counts below use it.
    await CustomerTierSettings.load();

    final businesses = await _readRows(
      'businesses',
      'business_id, business_name, location, profile_image_url, created_at',
      'business_id',
    );

    final customers = await _readRows(
      'customers',
      'customer_id, first_name, last_name, email, created_at',
      'customer_id',
    );

    final orders = await _readRows(
      'orders',
      'order_id, business_id, customer_id, status, created_at, '
          'order_items(listing_id, listing_title, quantity, price_at_time)',
      'order_id',
    );

    final listings = await _readRows(
      'business_listings',
      'listing_id, business_id, title, is_draft',
      'listing_id',
    );

    // Written by Nahyun : also load store reviews (store_reviews)
    final reviews = await _readRows(
      'store_reviews',
      'review_id, business_id, rating, created_at',
      'review_id',
    );

    final titles = <String, String>{};

    for (final listing in listings) {
      final id = listing['listing_id']?.toString() ?? '';
      titles[id] = listing['title']?.toString() ?? '';
    }

    // older orders may have no saved item name.
    for (final order in orders) {
      final items = order['order_items'];

      if (items is List) {
        for (final item in items) {
          final saved =
              item['listing_title']?.toString().trim() ?? '';
          final listingId = item['listing_id']?.toString() ?? '';

          item['display_title'] =
              saved.isEmpty ? titles[listingId] ?? 'Item' : saved;
        }
      }
    }

    return AdminAnalyticsData(
      businesses: businesses,
      customers: customers,
      orders: orders,
      listings: listings,
      reviews: reviews,
    );
  }
}

class AdminAnalyticsData {
  final List<Map<String, dynamic>> businesses;
  final List<Map<String, dynamic>> customers;
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> listings;
  // Written by Nahyun : review list
  final List<Map<String, dynamic>> reviews;

  AdminAnalyticsData({
    required this.businesses,
    required this.customers,
    required this.orders,
    this.listings = const [],
    this.reviews = const [],
  });

  DateTime? _date(dynamic value) {
    return DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  }

  DateTime _start(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  DateTime _end(DateTime date) {
    return DateTime(date.year, date.month, date.day + 1);
  }

  bool _inside(DateTime date, DateTime start, DateTime end) {
    return !date.isBefore(start) && date.isBefore(end);
  }

  double _number(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _status(dynamic value) {
    final status = value?.toString().trim().toLowerCase() ?? '';

    if (status == 'canceled') {
      return 'cancelled';
    }

    if (status == 'picked_up' || status == 'picked up') {
      return 'completed';
    }

    if (status == 'ready' || status == 'ready for pickup') {
      return 'ready_for_pickup';
    }

    return status.isEmpty ? 'unknown' : status;
  }

  List<Map<String, dynamic>> _items(Map<String, dynamic> order) {
    final items = order['order_items'];

    if (items is List) {
      return List<Map<String, dynamic>>.from(items);
    }

    return [];
  }

  double _revenue(Map<String, dynamic> order) {
    double total = 0;

    for (final item in _items(order)) {
      total +=
          _number(item['price_at_time']) * _number(item['quantity']);
    }

    return total;
  }

  int _quantity(Map<String, dynamic> order) {
    int total = 0;

    for (final item in _items(order)) {
      total += _number(item['quantity']).toInt();
    }

    return total;
  }

  String _money(double value) {
    return '\$${value.toStringAsFixed(2)}';
  }

  String _shortId(dynamic value) {
    final id = value?.toString() ?? '';

    if (id.isEmpty) {
      return 'Unknown';
    }

    return id.length > 8
        ? id.substring(0, 8).toUpperCase()
        : id.toUpperCase();
  }

  String _dateText(dynamic value) {
    final date = _date(value);

    if (date == null) {
      return '';
    }

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return '${months[date.month - 1]} ${date.day}';
  }

  List<Map<String, dynamic>> _periodOrders(
    DateTime from,
    DateTime through,
  ) {
    final start = _start(from);
    final end = _end(through);
    final result = <Map<String, dynamic>>[];

    if (!start.isBefore(end)) {
      throw ArgumentError('End date is before start date.');
    }

    for (final order in orders) {
      final date = _date(order['created_at']);

      if (date != null && _inside(date, start, end)) {
        result.add(order);
      }
    }

    result.sort((a, b) {
      return _date(b['created_at'])!
          .compareTo(_date(a['created_at'])!);
    });

    return result;
  }

  //Written by Nahyun : completed orders per customer, across all businesses
  // (orders created before end)
  Map<String, int> _completedCountsBefore(DateTime end) {
    final result = <String, int>{};

    for (final order in orders) {
      final date = _date(order['created_at']);
      final id = order['customer_id']?.toString() ?? '';

      if (date != null &&
          date.isBefore(end) &&
          id.isNotEmpty &&
          _status(order['status']) == 'completed') {
        // one order = one count, quantity does not matter
        result[id] = (result[id] ?? 0) + 1;
      }
    }

    return result;
  }

  // Written by Nahyun : frequent / returning / new from the total completed orders
  String _tierOf(String customerId, Map<String, int> counts) {
    final total = counts[customerId] ?? 0;

    if (total >= CustomerTierSettings.frequentMin) {
      return 'frequent';
    }

    if (total >= CustomerTierSettings.returningMin) {
      return 'returning';
    }

    return 'new';
  }

  DashboardPeriod calculate(DateTime from, DateTime through) {
    final start = _start(from);
    final end = _end(through);
    final selected = _periodOrders(from, through);

    final result = DashboardPeriod();
    final byBusiness = <String, BusinessPerformance>{};
    final ordering = <String>{};
    final served = <String>{};
    // Written by Nahyun : completed pickups per business up to the end of this period
    final lifetime = _completedCountsBefore(_end(through));

    for (final business in businesses) {
      final date = _date(business['created_at']);
      final id = business['business_id']?.toString() ?? '';

      if (date == null || !date.isBefore(end) || id.isEmpty) {
        continue;
      }

      byBusiness[id] = BusinessPerformance(
        id: id,
        name: business['business_name']?.toString() ?? 'Business',
        location: business['location']?.toString() ?? '',
        // Written by Nahyun : business profile image for the comparison table
        imageUrl: business['profile_image_url']?.toString(),
        profileImageUrl: business['profile_image_url']?.toString() ?? '',
      );

      if (_inside(date, start, end)) {
        result.newBusinesses++;
      }
    }

    result.businesses.addAll(byBusiness.values);

    // this is the current listing count, not old inventory.
    for (final listing in listings) {
      final id = listing['business_id']?.toString() ?? '';
      final business = byBusiness[id];

      if (business != null && listing['is_draft'] != true) {
        business.currentListings++;
      }
    }

    // Written by Nahyun : only count reviews written inside the period, per business
    for (final review in reviews) {
      final date = _date(review['created_at']);
      final id = review['business_id']?.toString() ?? '';
      final business = byBusiness[id];

      if (business != null &&
          date != null &&
          _inside(date, start, end)) {
        business.reviewCount++;
        business.ratingTotal += _number(review['rating']);
      }
    }

    for (final customer in customers) {
      final date = _date(customer['created_at']);

      if (date == null) {
        continue;
      }

      if (date.isBefore(end)) {
        result.registeredCustomers++;
      }

      if (_inside(date, start, end)) {
        result.newCustomers++;
      }
    }

    for (final order in selected) {
      final status = _status(order['status']);
      final customerId = order['customer_id']?.toString() ?? '';
      final businessId = order['business_id']?.toString() ?? '';
      final business = byBusiness[businessId];
      final quantity = _quantity(order);

      result.totalOrders++;
      result.statusCounts[status] =
          (result.statusCounts[status] ?? 0) + 1;

      if (customerId.isNotEmpty) {
        ordering.add(customerId);
      }

      if (business != null) {
        business.totalOrders++;
        business.orderedItems += quantity;
      }

      if (status != 'completed') {
        continue;
      }

      final revenue = _revenue(order);

      result.completedOrders++;
      result.itemsPickedUp += quantity;
      result.revenue += revenue;

      if (customerId.isNotEmpty) {
        served.add(customerId);
      }

      if (business != null) {
        business.completedOrders++;
        business.itemsPickedUp += quantity;
        business.revenue += revenue;

        if (customerId.isNotEmpty) {
          business.customerIds.add(customerId);
        }
      }
    }

    result.orderingCustomers = ordering.length;
    result.servedCustomers = served.length;

    // Written by Nahyun : tier customers who registered or completed a pickup in this period
    final active = <String>{...served};

    for (final customer in customers) {
      final date = _date(customer['created_at']);
      final id = customer['customer_id']?.toString() ?? '';

      if (date != null && id.isNotEmpty && _inside(date, start, end)) {
        active.add(id);
      }
    }

    for (final id in active) {
      final tier = _tierOf(id, lifetime);

      if (tier == 'frequent') {
        result.vipCustomers++;
      } else if (tier == 'returning') {
        result.returningCustomers++;
      } else {
        result.firstTimeCustomers++;
      }
    }

    result.businesses.sort(
      (a, b) => b.revenue.compareTo(a.revenue),
    );

    return result;
  }

  List<DashboardPoint> buildPoints(
    DateTime from,
    DateTime through,
    String interval,
  ) {
    if (!['day', 'week', 'month'].contains(interval)) {
      throw ArgumentError('Use day, week or month.');
    }

    final result = <DashboardPoint>[];
    final end = _end(through);
    var current = _start(from);

    while (current.isBefore(end)) {
      DateTime next;

      if (interval == 'month') {
        next = DateTime(current.year, current.month + 1);
      } else if (interval == 'week') {
        next = DateTime(current.year, current.month, current.day + 7);
      } else {
        next = DateTime(current.year, current.month, current.day + 1);
      }

      if (next.isAfter(end)) {
        next = end;
      }

      final lastDay = DateTime(next.year, next.month, next.day - 1);
      final p = calculate(current, lastDay);

      result.add(
        DashboardPoint(
          date: current,
          revenue: p.revenue,
          itemsPickedUp: p.itemsPickedUp,
          completedOrders: p.completedOrders,
          orderingCustomers: p.orderingCustomers,
          servedCustomers: p.servedCustomers,
          newCustomers: p.newCustomers,
          newBusinesses: p.newBusinesses,
          totalOrders: p.totalOrders,
        ),
      );

      current = next;
    }

    return result;
  }

  AnalyticsDetail getDetail(
    String metric,
    DateTime from,
    DateTime through,
  ) {
    final selected = _periodOrders(from, through);
    final period = calculate(from, through);

    if (metric.startsWith('pickup:')) {
      return _pickupDetail(metric.substring(7), selected);
    }

    if (metric == 'revenue' ||
        metric == 'items' ||
        metric == 'orders') {
      return _orderDetail(metric, selected, period);
    }

    if ([
      'newCustomers',
      'ordering',
      'served',
      'returning',
      'firstTime',
      'vip',
    ].contains(metric)) {
      return _customerDetail(metric, from, through, selected);
    }

    if (metric == 'average' || metric == 'businessesWithPickups') {
      final rows = <AnalyticsDetailRow>[];

      for (final business in period.businesses) {
        if (metric == 'businessesWithPickups' &&
            business.completedOrders == 0) {
          continue;
        }

        rows.add(
          AnalyticsDetailRow(
            title: business.name,
            subtitle: '',
            value: '${business.completedOrders}',
            identity: business.id,
          ),
        );
      }

      return AnalyticsDetail(
        title: metric == 'average'
            ? 'Average completed orders'
            : 'Businesses with pickups',
        description: 'Completed orders divided by registered businesses. '
            'Zero-order businesses are included. '
            'Orders without a matching business are excluded.',
        totalLabel: metric == 'average' ? 'Average' : 'Businesses',
        total: metric == 'average'
            ? period.businesses.isEmpty
                ? '—'
                : period.averageCompletedOrders.toStringAsFixed(1)
            : '${period.businessesWithPickups} / '
                '${period.businesses.length}',
        rows: rows,
        kind: 'business',
      );
    }

    throw ArgumentError('Unknown detail: $metric');
  }

  AnalyticsDetail _pickupDetail(
    String businessId,
    List<Map<String, dynamic>> selected,
  ) {
    String name = 'Business';

    for (final business in businesses) {
      if (business['business_id']?.toString() == businessId) {
        name = business['business_name']?.toString() ?? name;
      }
    }

    final rows = <AnalyticsDetailRow>[];
    int ordered = 0;
    int completed = 0;

    for (final order in selected) {
      if (order['business_id']?.toString() != businessId) {
        continue;
      }

      final quantity = _quantity(order);
      final status = _status(order['status']);

      ordered += quantity;

      if (status == 'completed') {
        completed += quantity;
      }

      rows.add(
        AnalyticsDetailRow(
          title: '#${_shortId(order['order_id'])}',
          subtitle: '${_dateText(order['created_at'])} · '
              '${status.replaceAll('_', ' ')}',
          value: '$quantity items',
          identity: businessId,
        ),
      );
    }

    return AnalyticsDetail(
      title: name,
      description: 'Completed item quantity ÷ quantity across all orders '
          'created in the selected period. Cancelled and no-show orders '
          'are included in the denominator. '
          'This is not a percentage of published stock.',
      totalLabel: 'Picked up / ordered',
      total: '$completed / $ordered',
      rows: rows,
      kind: 'pickup',
    );
  }

  AnalyticsDetail _orderDetail(
    String metric,
    List<Map<String, dynamic>> selected,
    DashboardPeriod period,
  ) {
    final names = <String, String>{};

    for (final business in businesses) {
      final id = business['business_id']?.toString() ?? '';
      names[id] = business['business_name']?.toString() ?? 'Business';
    }

    final rows = <AnalyticsDetailRow>[];

    for (final order in selected) {
      if (_status(order['status']) != 'completed') {
        continue;
      }

      final businessId = order['business_id']?.toString() ?? '';
      final businessName = names[businessId] ?? 'Business not linked';
      final id = _shortId(order['order_id']);
      final date = _dateText(order['created_at']);

      if (metric == 'items') {
        for (final item in _items(order)) {
          final quantity = _number(item['quantity']).toInt();
          final title = item['display_title']?.toString() ??
              item['listing_title']?.toString() ??
              'Item';

          rows.add(
            AnalyticsDetailRow(
              title: title.isEmpty ? 'Item' : title,
              subtitle: '#$id · $date',
              value: '×$quantity',
              group: businessName,
              groupId: businessId,
              amount: quantity.toDouble(),
            ),
          );
        }
      } else {
        final formula = <String>[];

        for (final item in _items(order)) {
          formula.add(
            '${_money(_number(item['price_at_time']))} × '
            '${_number(item['quantity']).toInt()}',
          );
        }

        rows.add(
          AnalyticsDetailRow(
            title: '#$id',
            subtitle: date,
            value: metric == 'orders'
                ? '${_quantity(order)} items'
                : _money(_revenue(order)),
            note: metric == 'orders'
                ? _money(_revenue(order))
                : formula.join(' + '),
            group: businessName,
            groupId: businessId,
            amount: metric == 'orders' ? 1.0 : _revenue(order),
          ),
        );
      }
    }

    return AnalyticsDetail(
      title: metric == 'revenue'
          ? 'Completed sales'
          : metric == 'items'
              ? 'Items picked up'
              : 'Completed orders',
      description: metric == 'revenue'
          ? 'Unit price × quantity. Completed orders only.'
          : metric == 'items'
              ? 'Item quantities from completed orders.'
              : 'Each completed order counts once.',
      totalLabel: metric == 'revenue'
          ? 'Total sales'
          : metric == 'items'
              ? 'Total items'
              : 'Total orders',
      total: metric == 'revenue'
          ? _money(period.revenue)
          : metric == 'items'
              ? '${period.itemsPickedUp}'
              : '${period.completedOrders}',
      rows: rows,
      kind: metric,
    );
  }

  AnalyticsDetail _customerDetail(
    String metric,
    DateTime from,
    DateTime through,
    List<Map<String, dynamic>> selected,
  ) {
    final byId = <String, Map<String, dynamic>>{};
    final ids = <String>{};
    final orderCounts = <String, int>{};
    final completedCounts = <String, int>{};
    // Written by Nahyun : completed pickups per business up to the end of this period
    final lifetime = _completedCountsBefore(_end(through));

    final start = _start(from);
    final end = _end(through);

    for (final customer in customers) {
      final id = customer['customer_id']?.toString() ?? '';

      if (id.isEmpty) {
        continue;
      }

      byId[id] = customer;
      final date = _date(customer['created_at']);

      if (metric == 'newCustomers' &&
          date != null &&
          _inside(date, start, end)) {
        ids.add(id);
      }
    }

    for (final order in selected) {
      final id = order['customer_id']?.toString() ?? '';

      if (id.isEmpty) {
        continue;
      }

      orderCounts[id] = (orderCounts[id] ?? 0) + 1;

      if (_status(order['status']) == 'completed') {
        completedCounts[id] = (completedCounts[id] ?? 0) + 1;
      }
    }

    if (metric == 'ordering') {
      ids.addAll(orderCounts.keys);
    } else if (metric != 'newCustomers') {
      // Written by Nahyun : tiers include customers who registered in this period
      final tierIds = <String>{...completedCounts.keys};

      for (final customer in customers) {
        final date = _date(customer['created_at']);
        final id = customer['customer_id']?.toString() ?? '';

        if (date != null && id.isNotEmpty && _inside(date, start, end)) {
          tierIds.add(id);
        }
      }

      for (final id in tierIds) {
        final tier = _tierOf(id, lifetime);

        // Written by Nahyun : served list only has customers with a completed pickup
        if ((metric == 'served' && completedCounts.containsKey(id)) ||
            (metric == 'firstTime' && tier == 'new') ||
            (metric == 'returning' && tier == 'returning') ||
            (metric == 'vip' && tier == 'frequent')) {
          ids.add(id);
        }
      }
    }

    final rows = <AnalyticsDetailRow>[];

    for (final id in ids) {
      final customer = byId[id];
      final first = customer?['first_name']?.toString().trim() ?? '';
      final last = customer?['last_name']?.toString().trim() ?? '';
      final email = customer?['email']?.toString().trim() ?? '';
      final name = '$first $last'.trim();

      String displayName = name;

      if (displayName.isEmpty) {
        displayName = email.isNotEmpty
            ? email.split('@').first
            : 'Customer #${_shortId(id)}';
      }

      String value;
      String? note;

      if (metric == 'newCustomers') {
        value = _dateText(customer?['created_at']);
      } else if (metric == 'ordering') {
        value = '${orderCounts[id] ?? 0} orders';
        note = '${completedCounts[id] ?? 0} completed';
      } else {
        value = '${completedCounts[id] ?? 0} completed';

        if (metric != 'served') {
          note = '${lifetime[id] ?? 0} completed orders in total';
        }
      }

      rows.add(
        AnalyticsDetailRow(
          title: displayName,
          subtitle: email,
          value: value,
          note: note,
          identity: id,
        ),
      );
    }

    rows.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );

    String title;
    String description;

    switch (metric) {
      case 'newCustomers':
        title = 'New customers';
        description = 'Customers registered in this period.';
        break;
      case 'ordering':
        title = 'Customers ordering';
        description = 'Unique ordering customers. All statuses included.';
        break;
      case 'returning':
        title = 'Returning customers';
        description = 'Customers with ${CustomerTierSettings.returningMin} to '
            '${CustomerTierSettings.frequentMin - 1} completed orders '
            'across SaveBite.';
        break;
      case 'firstTime':
        title = 'New customers (tier)';
        description = 'Customers with fewer than '
            '${CustomerTierSettings.returningMin} completed orders across SaveBite.';
        break;
      case 'vip':
        title = 'Frequent customers';
        description = 'Customers with ${CustomerTierSettings.frequentMin} or '
            'more completed orders across SaveBite.';
        break;
      default:
        title = 'Customers served';
        description = 'Unique customers with completed orders.';
    }

    return AnalyticsDetail(
      title: title,
      description: '$description Missing profile text is replaced '
          'with a customer ID.',
      totalLabel: 'Customers',
      total: '${ids.length}',
      rows: rows,
      kind: 'customer',
    );
  }
}

class DashboardPeriod {
  double revenue = 0;
  int totalOrders = 0;
  int completedOrders = 0;
  int itemsPickedUp = 0;
  int orderingCustomers = 0;
  int servedCustomers = 0;
  int newCustomers = 0;
  int newBusinesses = 0;
  int registeredCustomers = 0;
  int firstTimeCustomers = 0;
  int returningCustomers = 0;
  // Written by Nahyun : 10+ completed pickups
  int vipCustomers = 0;

  final statusCounts = <String, int>{};
  final businesses = <BusinessPerformance>[];

  double get completionRate {
    return totalOrders == 0 ? 0 : completedOrders / totalOrders * 100;
  }

  double get noShowRate {
    return totalOrders == 0
        ? 0
        : (statusCounts['no_show'] ?? 0) / totalOrders * 100;
  }

  int get businessCompletedOrders {
    int total = 0;

    for (final business in businesses) {
      total += business.completedOrders;
    }

    return total;
  }

  double get averageCompletedOrders {
    return businesses.isEmpty
        ? 0
        : businessCompletedOrders / businesses.length;
  }

  int get businessesWithPickups {
    int total = 0;

    for (final business in businesses) {
      if (business.completedOrders > 0) {
        total++;
      }
    }

    return total;
  }
}

class BusinessPerformance {
  final String id;
  final String name;
  final String location;
  // Written by Nahyun : profile image url (can be null or empty)
  final String? imageUrl;

  final String profileImageUrl;

  int totalOrders = 0;
  int completedOrders = 0;
  int orderedItems = 0;
  int itemsPickedUp = 0;
  int currentListings = 0;
  double revenue = 0;

  final customerIds = <String>{};

  // Written by Nahyun : review count and rating sum
  int reviewCount = 0;
  double ratingTotal = 0;

  BusinessPerformance({
    required this.id,
    required this.name,
    required this.location,
    this.imageUrl,
    this.profileImageUrl = '',
  });

  double? get completionRate {
    return totalOrders == 0
        ? null
        : completedOrders / totalOrders * 100;
  }

  // Written by Nahyun : average rating (null if no reviews)
  double? get averageRating {
    return reviewCount == 0 ? null : ratingTotal / reviewCount;
  }
}

class DashboardPoint {
  final DateTime date;
  final double revenue;
  final int itemsPickedUp;
  final int completedOrders;
  final int orderingCustomers;
  final int servedCustomers;
  final int newCustomers;
  final int newBusinesses;
  //Written by Nahyun : every order created in this interval (all statuses)
  final int totalOrders;

  DashboardPoint({
    required this.date,
    required this.revenue,
    required this.itemsPickedUp,
    required this.completedOrders,
    required this.orderingCustomers,
    required this.servedCustomers,
    required this.newCustomers,
    required this.newBusinesses,
    this.totalOrders = 0,
  });
}

class AnalyticsDetail {
  final String title;
  final String description;
  final String totalLabel;
  final String total;
  final List<AnalyticsDetailRow> rows;
  final String kind;

  AnalyticsDetail({
    required this.title,
    required this.description,
    required this.totalLabel,
    required this.total,
    required this.rows,
    this.kind = '',
  });
}

class AnalyticsDetailRow {
  final String title;
  final String subtitle;
  final String value;
  final String? note;
  final String group;
  final String groupId;
  final String identity;
  final double amount;

  AnalyticsDetailRow({
    required this.title,
    required this.subtitle,
    required this.value,
    this.note,
    this.group = '',
    this.groupId = '',
    this.identity = '',
    this.amount = 0,
  });
}