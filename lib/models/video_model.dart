class VideoModel {
  final int id;
  final String name;
  final String url;
  final String createdAt;
  final bool isTrending;
  bool isFavourite;

  VideoModel({
    required this.id,
    required this.name,
    required this.url,
    required this.createdAt,
    required this.isTrending,
    this.isFavourite = false,
  });

  factory VideoModel.fromJson(Map<String, dynamic> json) {
    return VideoModel(
      id: json['id'],
      name: json['name'],
      url: json['url'],
      createdAt: json['created_at'],
      isTrending: json['is_trending'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    'created_at': createdAt,
    'is_trending': isTrending,
  };
}