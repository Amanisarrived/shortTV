import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/video_model.dart';
import '../providers/video_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/premium.dart';
import 'video_info_screen.dart';

class FavouritesScreen extends StatelessWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bgColor,
      body: SafeArea(
        child: Consumer<VideoProvider>(
          builder: (context, provider, _) {
            final favs = provider.favourites;

            return CustomScrollView(
              slivers: [
                // Header
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                    child: Row(
                      children: [
                        // Red accent line
                        Container(
                          width: 4,
                          height: 28,
                          decoration: BoxDecoration(
                            color: AppTheme.accent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'My List',
                          style: TextStyle(
                            color: context.textColor,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (favs.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.accent.withAlpha(30),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: AppTheme.accent.withAlpha(80),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              '${favs.length}',
                              style: const TextStyle(
                                color: AppTheme.accent,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // Empty state
                if (favs.isEmpty)
                  SliverFillRemaining(child: _EmptyState())
                else
                  // Grid view
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.75,
                          ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final video = favs[index];
                        return _FavCard(
                          video: video,
                          // hqdefault har video (shorts bhi) ka hota hai; maxres nahi
                          thumbnail: youtubeThumbnail(
                            video.url,
                            quality: 'hqdefault',
                          ),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => VideoInfoScreen(
                                video: video,
                                source: 'favourites',
                              ),
                            ),
                          ),
                          onRemove: () => provider.toggleFavourite(video),
                        );
                      }, childCount: favs.length),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: context.cardColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withAlpha(20), width: 1),
            ),
            child: Icon(
              Icons.favorite_border_rounded,
              color: Colors.white.withAlpha(60),
              size: 44,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'No favourites yet',
            style: TextStyle(
              color: context.textColor,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add videos to your list\nby tapping the heart icon',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withAlpha(100),
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(
                color: AppTheme.accent.withAlpha(150),
                width: 1,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'Browse Videos',
              style: TextStyle(
                color: AppTheme.accent,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FavCard extends StatelessWidget {
  final VideoModel video;
  final String thumbnail;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _FavCard({
    required this.video,
    required this.thumbnail,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: context.cardColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(100),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Thumbnail
              CachedNetworkImage(
                memCacheWidth: 480, // dikhne wale size pe decode
                imageUrl: thumbnail,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                placeholder: (context, url) =>
                    Container(color: AppTheme.cardBg),
                errorWidget: (context, url, error) => Container(
                  color: context.cardColor,
                  child: Icon(
                    Icons.movie_rounded,
                    color: context.subTextColor,
                    size: 32,
                  ),
                ),
              ),

              // Gradient
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withAlpha(230),
                      Colors.black.withAlpha(50),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),

              // Remove button — top right
              Positioned(
                top: 8,
                right: 8,
                child: GestureDetector(
                  onTap: onRemove,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(150),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: AppTheme.accent,
                      size: 16,
                    ),
                  ),
                ),
              ),

              // Play button — center
              Center(
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: context.textColor,
                  size: 40,
                ),
              ),

              // Title — bottom
              Positioned(
                bottom: 10,
                left: 10,
                right: 10,
                child: Text(
                  video.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.textColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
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
