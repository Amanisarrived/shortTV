import 'video_model.dart';

class CategoryModel {
  final int id;
  final String name;
  final String thumbnail;
  final List<VideoModel> movies;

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