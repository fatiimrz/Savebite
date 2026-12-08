import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared category service — fetches from Supabase `listing_categories`
/// table so admin-managed categories propagate everywhere.
class CategoryService {
  static final _supabase = Supabase.instance.client;

  static List<String> _cached = [];
  static bool _loaded = false;

  /// Hardcoded fallback — matches what the app shipped with.
  static const defaults = [
    'Bakery',
    'Restaurant',
    'Cafe',
    'Deli',
    'Grocery',
    'Pizza',
    'Asian',
    'Mexican',
    'Other',
  ];

  /// Async fetch — returns cached after first successful load.
  static Future<List<String>> getCategories() async {
    if (_loaded && _cached.isNotEmpty) return _cached;
    try {
      final res = await _supabase
          .from('listing_categories')
          .select('name')
          .order('name');
      final names = (res as List).map((r) => r['name'].toString()).toList();
      if (names.isNotEmpty) {
        _cached = names;
        _loaded = true;
      } else {
        // Table is empty — use defaults
        _cached = List.from(defaults);
        _loaded = true;
      }
    } catch (_) {
      // Network/table error — fall back to defaults
      _cached = List.from(defaults);
      _loaded = true;
    }
    return _cached;
  }

  /// Sync getter — returns cached list, or defaults if not loaded yet.
  static List<String> get categories => _loaded ? _cached : defaults;

  /// Force next call to re-fetch from database.
  static void invalidate() {
    _loaded = false;
    _cached = [];
  }
}
