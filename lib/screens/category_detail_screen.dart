import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/category_model.dart';
import '../models/video_model.dart';
import '../services/analytics_service.dart';
import '../utils/app_theme.dart';
import '../utils/haptic_utils.dart';
import 'video_info_screen.dart';

class CategoryDetailScreen extends StatefulWidget {
  final CategoryModel category;

  const CategoryDetailScreen({super.key, required this.category});

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('Category: ${widget.category.name}');
  }

  String _getThumbnail(String url) {
    final uri = Uri.parse(url);
    String? videoId;
    if (uri.host.contains('youtu.be')) {
      videoId = uri.pathSegments.first;
    } else {
      videoId = uri.queryParameters['v'];
    }
    return 'https://img.youtube.com/vi/$videoId/maxresdefault.jpg';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.primaryBg,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // App Bar
          SliverAppBar(
            expandedHeight: 180,
            pinned: true,
            backgroundColor: AppTheme.primaryBg,
            automaticallyImplyLeading: false,
            title: Row(
              children: [
                GestureDetector(
                  onTap: () {
                    HapticUtils.light();
                    Navigator.pop(context);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(120),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 3,
                  height: 16,
                  decoration: BoxDecoration(
                    color: AppTheme.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.category.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            flexibleSpace: widget.category.movies.isEmpty
                ? Container(color: AppTheme.cardBg)
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      GridView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              childAspectRatio: 16 / 9,
                            ),
                        itemCount: widget.category.movies.length > 6
                            ? 6
                            : widget.category.movies.length,
                        itemBuilder: (context, index) {
                          return CachedNetworkImage(
                            memCacheWidth: 900, // dikhne wale size pe decode
                            imageUrl: _getThumbnail(
                              widget.category.movies[index].url,
                            ),
                            fit: BoxFit.cover,
                            placeholder: (context, url) =>
                                Container(color: AppTheme.cardBg),
                            errorWidget: (context, url, error) =>
                                Container(color: AppTheme.cardBg),
                          );
                        },
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withAlpha(80),
                              Colors.black.withAlpha(160),
                              AppTheme.primaryBg,
                            ],
                            stops: const [0.0, 0.6, 1.0],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),

          // Stats row — gap kam kiya
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.white.withAlpha(20),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.play_circle_outline_rounded,
                          color: Colors.white.withAlpha(150),
                          size: 14,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${widget.category.movies.length} Videos',
                          style: TextStyle(
                            color: Colors.white.withAlpha(150),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Videos grid
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.4,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final video = widget.category.movies[index];
                return _VideoGridCard(
                  video: video,
                  thumbnail: _getThumbnail(video.url),
                  onTap: () {
                    HapticUtils.light();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VideoInfoScreen(
                          video: video,
                          source: 'category_page',
                        ),
                      ),
                    );
                  },
                );
              }, childCount: widget.category.movies.length),
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoGridCard extends StatelessWidget {
  final VideoModel video;
  final String thumbnail;
  final VoidCallback onTap;

  const _VideoGridCard({
    required this.video,
    required this.thumbnail,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                memCacheWidth: 480, // dikhne wale size pe decode
                imageUrl: thumbnail,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                placeholder: (context, url) =>
                    Container(color: AppTheme.cardBg),
                errorWidget: (context, url, error) => Container(
                  color: AppTheme.cardBg,
                  child: const Icon(
                    Icons.movie_rounded,
                    color: AppTheme.grey,
                    size: 28,
                  ),
                ),
              ),

              // Gradient
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black.withAlpha(200), Colors.transparent],
                    stops: const [0.0, 0.6],
                  ),
                ),
              ),

              // Trending badge
              if (video.isTrending)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withAlpha(200),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.local_fire_department_rounded,
                          color: Colors.white,
                          size: 9,
                        ),
                        SizedBox(width: 2),
                        Text(
                          'HOT',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Play icon — dull
              Positioned(
                top: 6,
                right: 6,
                child: Icon(
                  Icons.play_circle_fill_rounded,
                  color: Colors.white.withAlpha(180),
                  size: 22,
                ),
              ),

              // Title
              Positioned(
                bottom: 6,
                left: 6,
                right: 6,
                child: Text(
                  video.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withAlpha(220),
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
