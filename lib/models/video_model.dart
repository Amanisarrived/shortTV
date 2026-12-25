class VideoModel {
  final int id;
  final String name;
  final String url;
  final String createdAt;
  final bool isTrending;

  VideoModel({
    required this.id,
    required this.name,
    required this.url,
    required this.createdAt,
    required this.isTrending,
  });

  // Backend / saved favourites / notification payload — sab se aa sakta hai,
  // isliye types pe lenient: id string ho ya null fields, crash nahi.
  factory VideoModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    return VideoModel(
      id: rawId is int ? rawId : int.parse('$rawId'),
      name: (json['name'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      isTrending: json['is_trending'] == true,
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
