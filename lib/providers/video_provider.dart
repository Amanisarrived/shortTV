import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/category_model.dart';
import '../models/video_model.dart';
import '../services/api_service.dart';
import '../services/cache_service.dart';

class VideoProvider extends ChangeNotifier {
  VideoProvider() {
    _loadFavourites();
  }

  final ApiService _apiService = ApiService();

  static const String _favouritesKey = 'favourites_v1';

  List<CategoryModel> _categories = [];

  /// Newest first. Phone pe save hota hai — app band karne pe bhi rehta hai.
  final List<VideoModel> _favourites = [];
  bool _favouritesLoaded = false;
  // Saved list padh nahi paaye toh save mat karo — asli list overwrite hoti
  bool _favouritesReadFailed = false;
  // Load poora hone se pehle user ne jo hataya — load unhe wapas na laaye
  final Set<int> _removedBeforeLoad = {};
  bool _isLoading = false;
  String? _error;
  List<VideoModel> _trendingVideos = [];
  String? _selectedCategory; // selected chip

  List<VideoModel> get trendingVideos => _trendingVideos;
  List<CategoryModel> get categories => _categories;
  List<VideoModel> get favourites => _favourites;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get selectedCategory => _selectedCategory;

  // Filtered categories — selected chip ke hisaab se
  List<CategoryModel> get filteredCategories {
    if (_selectedCategory == null) return _categories;
    return _categories.where((c) => c.name == _selectedCategory).toList();
  }

  // Chip select/deselect
  void selectCategory(String name) {
    if (_selectedCategory == name) {
      _selectedCategory = null; // deselect
    } else {
      _selectedCategory = name;
    }
    notifyListeners();
  }

  Future<void> fetchAll() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _apiService.getCategories(),
        _apiService.getTrendingMovies(),
      ]);

      _categories = (results[0] as List<CategoryModel>)
          .where((c) => !c.isShorts)
          .toList();
      _trendingVideos = results[1] as List<VideoModel>;
      _refreshFavouriteDetails();

      final jsonList = _categories.map((e) => e.toJson()).toList();
      await CacheService.saveCategories(jsonEncode(jsonList));
    } catch (e) {
      final cached = await CacheService.loadCategories();
      if (cached != null) {
        _categories = (jsonDecode(cached) as List)
            .map((e) => CategoryModel.fromJson(e))
            .toList();
      } else {
        _error = e.toString();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ───────────── Favourites ─────────────

  Future<void> _loadFavourites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_favouritesKey) ?? const <String>[];
      final ids = _favourites.map((v) => v.id).toSet();
      for (final item in raw) {
        try {
          final v = VideoModel.fromJson(
            jsonDecode(item) as Map<String, dynamic>,
          );
          // Load ke dauraan add/remove hua ho toh wahi maano
          if (ids.contains(v.id) || _removedBeforeLoad.contains(v.id)) {
            continue;
          }
          ids.add(v.id);
          _favourites.add(v);
        } catch (e) {
          // Ek kharab entry poori list na tode
          debugPrint('Skipping corrupt favourite: $e');
        }
      }
    } catch (e) {
      debugPrint('Favourites load failed: $e');
      _favouritesReadFailed = true;
    }
    final changedDuringLoad = _removedBeforeLoad.isNotEmpty;
    _favouritesLoaded = true;
    _removedBeforeLoad.clear();
    notifyListeners();
    // Load ke dauraan add/remove hua ho toh merged list save karo
    if (changedDuringLoad || _favourites.isNotEmpty) _saveFavourites();
  }

  Future<void> _saveFavourites() async {
    // Load se pehle save kiya toh purani saved list overwrite ho jaati
    if (!_favouritesLoaded || _favouritesReadFailed) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _favouritesKey,
        _favourites.map((v) => jsonEncode(v.toJson())).toList(),
      );
    } catch (e) {
      debugPrint('Favourites save failed: $e');
    }
  }

  /// ID se toggle — same movie alag lists se aaye toh bhi duplicate nahi.
  void toggleFavourite(VideoModel video) {
    final i = _favourites.indexWhere((v) => v.id == video.id);
    if (i >= 0) {
      _favourites.removeAt(i);
      if (!_favouritesLoaded) _removedBeforeLoad.add(video.id);
    } else {
      _favourites.insert(0, video);
      _removedBeforeLoad.remove(video.id);
    }
    notifyListeners();
    _saveFavourites();
  }

  bool isFavourite(int videoId) {
    return _favourites.any((v) => v.id == videoId);
  }

  /// Backend pe naam/URL badla ho toh saved favourites bhi update karo.
  /// Backend se hati movie list mein rehti hai — user ne save ki thi.
  void _refreshFavouriteDetails() {
    if (_favourites.isEmpty) return;
    final latest = <int, VideoModel>{
      for (final c in _categories)
        for (final m in c.movies) m.id: m,
      for (final m in _trendingVideos) m.id: m,
    };
    var changed = false;
    for (var i = 0; i < _favourites.length; i++) {
      final fresh = latest[_favourites[i].id];
      if (fresh != null &&
          (fresh.name != _favourites[i].name ||
              fresh.url != _favourites[i].url)) {
        _favourites[i] = fresh;
        changed = true;
      }
    }
    if (changed) _saveFavourites();
  }

  // ───────────── Lookup (notifications) ─────────────

  VideoModel? _findLoaded(int id) {
    for (final c in _categories) {
      for (final m in c.movies) {
        if (m.id == id) return m;
      }
    }
    for (final m in _trendingVideos) {
      if (m.id == id) return m;
    }
    for (final m in _favourites) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Movie dhoondo: pehle loaded data, phir server, phir notification ka
  /// apna data. Kuch na mile toh null (movie delete ho gayi).
  Future<VideoModel?> findMovie(
    int id, {
    String? fallbackName,
    String? fallbackUrl,
  }) async {
    final loaded = _findLoaded(id);
    if (loaded != null) return loaded;

    try {
      final fromServer = await _apiService
          .getMovieById(id)
          .timeout(const Duration(seconds: 8));
      if (fromServer != null) return fromServer;
      // Server ne jawab diya aur movie nahi hai — delete ho chuki
      return null;
    } catch (e) {
      debugPrint('findMovie($id) server lookup failed: $e');
    }

    // Offline / server down — notification ke data se kaam chalao
    if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
      return VideoModel(
        id: id,
        name: (fallbackName == null || fallbackName.isEmpty)
            ? 'New movie'
            : fallbackName,
        url: fallbackUrl,
        createdAt: '',
        isTrending: false,
      );
    }
    return null;
  }

  Future<void> forceRefresh() async {
    _selectedCategory = null;
    await CacheService.clearCache();
    await fetchAll();
  }
}
