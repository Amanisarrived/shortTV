import 'video_model.dart';

class CategoryModel {
  final int id;
  final String name;
  final String thumbnail;
  final List<VideoModel> movies;

  static const int legacyShortsId = 53;
  static final RegExp _shortsName = RegExp(
    r'^\s*shorts?\s*$',
    caseSensitive: false,
  );

  /// Backend mein shorts category — naam "Short"/"Shorts" ya purana ID 53.
  /// Cloud Function (functions/index.js) mein bhi yahi rule hai.
  static bool isShortsCategory(int id, String? name) =>
      id == legacyShortsId || _shortsName.hasMatch(name ?? '');

  bool get isShorts => isShortsCategory(id, name);

  CategoryModel({
    required this.id,
    required this.name,
    required this.thumbnail,
    required this.movies,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id'],
      name: json['name'],
      thumbnail: json['thumbnail'],
      movies: (json['movies'] as List)
          .map((e) => VideoModel.fromJson(e))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'thumbnail': thumbnail,
    'movies': movies.map((e) => e.toJson()).toList(),
  };
}
