import 'package:flutter/material.dart';
import 'package:shorttv/screens/category_detail_screen.dart';
import '../models/category_model.dart';
import '../models/video_model.dart';
import 'premium.dart';
import 'video_card.dart';

class CategoryRow extends StatelessWidget {
  final CategoryModel category;
  final void Function(VideoModel video, String heroTag) onVideoTap;

  const CategoryRow({
    super.key,
    required this.category,
    required this.onVideoTap,
  });

  @override
  Widget build(BuildContext context) {
    if (category.movies.isEmpty) return const SizedBox.shrink();

    // Reverse + max 6 videos
    final movies = category.movies.reversed.take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: category.name,
          onSeeAll: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CategoryDetailScreen(category: category),
            ),
          ),
        ),
        SizedBox(
          height: 172,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: movies.length,
            itemBuilder: (context, index) {
              final video = movies[index];
              final tag = 'cat-${category.id}-${video.id}';
              return VideoCard(
                video: video,
                heroTag: tag,
                onTap: () => onVideoTap(video, tag),
              );
            },
          ),
        ),
      ],
    );
  }
}
