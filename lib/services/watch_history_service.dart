import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/video_model.dart';

class WatchHistoryService {
  static const String _key = 'watch_history';
  static const int _maxHistory = 6;

  static Future<void> saveVideo(VideoModel video) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await getHistory();
    list.removeWhere((v) => v.id == video.id);
    list.insert(0, video);
    final trimmed = list.take(_maxHistory).toList();
    final jsonList = trimmed.map((v) => v.toJson()).toList();
    await prefs.setString(_key, jsonEncode(jsonList));
  }

  static Future<List<VideoModel>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString(_key);
    if (data == null) return [];
    return (jsonDecode(data) as List)
        .map((e) => VideoModel.fromJson(e))
        .toList();
  }

  static Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
