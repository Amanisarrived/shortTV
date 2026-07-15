import 'dart:convert';

import 'package:flutter/material.dart';
import '../models/category_model.dart';
import '../models/video_model.dart';
import '../services/api_service.dart';
import '../services/cache_service.dart';

class VideoProvider extends ChangeNotifier {
  final ApiService _apiService = ApiService();

  List<CategoryModel> _categories = [];
  final List<VideoModel> _favourites = [];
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
  static const int _shortsCategoryId = 53;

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
          .where((c) => c.id != _shortsCategoryId)
          .toList();
      _trendingVideos = results[1] as List<VideoModel>;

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

  void toggleFavourite(VideoModel video) {
    video.isFavourite = !video.isFavourite;
    if (video.isFavourite) {
      _favourites.add(video);
    } else {
      _favourites.removeWhere((v) => v.id == video.id);
    }
    notifyListeners();
  }

  bool isFavourite(int videoId) {
    return _favourites.any((v) => v.id == videoId);
  }

  Future<void> forceRefresh() async {
    _selectedCategory = null;
    await CacheService.clearCache();
    await fetchAll();
  }
}
