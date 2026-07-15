import 'package:shared_preferences/shared_preferences.dart';

class CacheService {
  static const String _categoriesKey = 'cached_categories';
  static const String _trendingKey = 'cached_trending';
  static const String _cacheTimeKey = 'cache_time';
  static const int _cacheValidMinutes = 30;

  // Singleton instance
  static SharedPreferences? _prefs;
  static Future<SharedPreferences> get _instance async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  // Cache valid hai?
  static Future<bool> isCacheValid() async {
    final prefs = await _instance;
    final savedTime = prefs.getInt(_cacheTimeKey);
    if (savedTime == null) return false;
    final diff = DateTime.now().millisecondsSinceEpoch - savedTime;
    return diff < _cacheValidMinutes * 60 * 1000;
  }

  // Categories save
  static Future<void> saveCategories(String jsonData) async {
    final prefs = await _instance;
    await prefs.setString(_categoriesKey, jsonData);
    await prefs.setInt(_cacheTimeKey, DateTime.now().millisecondsSinceEpoch);
  }

  // Categories load
  static Future<String?> loadCategories() async {
    final prefs = await _instance;
    return prefs.getString(_categoriesKey);
  }

  // Trending save
  static Future<void> saveTrending(String jsonData) async {
    final prefs = await _instance;
    await prefs.setString(_trendingKey, jsonData);
  }

  // Trending load
  static Future<String?> loadTrending() async {
    final prefs = await _instance;
    return prefs.getString(_trendingKey);
  }

  // Cache clear
  static Future<void> clearCache() async {
    final prefs = await _instance;
    await prefs.remove(_categoriesKey);
    await prefs.remove(_trendingKey);
    await prefs.remove(_cacheTimeKey);
  }
}
