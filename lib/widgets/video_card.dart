import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/video_model.dart';
import '../utils/app_theme.dart';
import 'premium.dart';

class VideoCard extends StatelessWidget {
  final VideoModel video;
  final VoidCallback onTap;

  /// Info screen tak thumbnail fly karne ke liye. Ek screen pe unique hona chahiye.
  final String? heroTag;

  const VideoCard({
    super.key,
    required this.video,
    required this.onTap,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    Widget thumb = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CachedNetworkImage(
        memCacheWidth: 480, // dikhne wale size pe decode
        imageUrl: youtubeThumbnail(video.url),
        fit: BoxFit.cover,
        width: 200,
        height: 113,
        fadeInDuration: const Duration(milliseconds: 350),
        placeholder: (context, url) => const ShimmerBox(),
        errorWidget: (context, url, error) => Container(
          color: context.cardColor,
          child: Icon(
            Icons.movie_rounded,
            color: context.subTextColor,
            size: 28,
          ),
        ),
      ),
    );
    if (heroTag != null) thumb = Hero(tag: heroTag!, child: thumb);

    return PressableScale(
      onTap: onTap,
      child: Container(
        width: 200,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(140),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: SizedBox(
                width: 200,
                height: 113, // 16:9
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    thumb,

                    // Bottom gradient + hairline border
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.hairline,
                            width: 0.8,
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.center,
                            colors: [
                              Colors.black.withAlpha(170),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Play icon
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(140),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppTheme.accent.withAlpha(150),
                            width: 0.8,
                          ),
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: AppTheme.accent,
                          size: 16,
                        ),
                      ),
                    ),

                    if (video.isTrending)
                      const Positioned(
                        top: 6,
                        left: 6,
                        child: GoldBadge(text: 'HOT', fontSize: 9),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            Text(
              video.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.textColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
