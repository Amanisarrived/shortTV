import 'package:dio/dio.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import '../models/category_model.dart';
import '../models/video_model.dart';

class ApiService {
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ),
  );
  String? _cachedBaseUrl;

  Future<String> getBaseUrl() async {
    if (_cachedBaseUrl != null) return _cachedBaseUrl!;
    final remoteConfig = FirebaseRemoteConfig.instance;
    await remoteConfig.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval: const Duration(hours: 1),
      ),
    );
    await remoteConfig.fetchAndActivate();
    _cachedBaseUrl = remoteConfig.getString('base_url');
    return _cachedBaseUrl!;
  }

  Future<List<CategoryModel>> getCategories() async {
    try {
      final baseUrl = await getBaseUrl();
      final response = await _dio.get('$baseUrl/categories');
      return (response.data['categories'] as List)
          .map((e) => CategoryModel.fromJson(e))
          .toList();
    } catch (e) {
      throw Exception('Failed: $e');
    }
  }

  /// Ek movie by ID — notification se aaye aur local list mein na ho tab.
  /// Na mile toh null.
  Future<VideoModel?> getMovieById(int id) async {
    final baseUrl = await getBaseUrl();
    final response = await _dio.get('$baseUrl/movies');
    for (final e in (response.data['movies'] as List)) {
      if (e is Map<String, dynamic> && '${e['id']}' == '$id') {
        return VideoModel.fromJson(e);
      }
    }
    return null;
  }

  Future<List<VideoModel>> getTrendingMovies() async {
    try {
      final baseUrl = await getBaseUrl();
      final response = await _dio.get('$baseUrl/movies');
      return (response.data['movies'] as List)
          .map((e) => VideoModel.fromJson(e))
          .where((v) => v.isTrending)
          .toList();
    } catch (e) {
      throw Exception('Failed: $e');
    }
  }

  Future<List<VideoModel>> getShorts() async {
    try {
      final baseUrl = await getBaseUrl();
      final response = await _dio.get('$baseUrl/categories');
      final categories = response.data['categories'] as List;

      // Saari shorts categories ke videos, duplicate IDs hata ke
      final seen = <int>{};
      return categories
          .where((c) => CategoryModel.isShortsCategory(c['id'], c['name']))
          .expand((c) => (c['movies'] as List? ?? const []))
          .map((e) => VideoModel.fromJson(e))
          .where((v) => seen.add(v.id))
          .toList();
    } catch (e) {
      throw Exception('Failed: $e');
    }
  }
}
