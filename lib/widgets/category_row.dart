import 'package:flutter/material.dart';
import 'package:shorttv/screens/category_detail_screen.dart';
import 'package:shorttv/utils/haptic_utils.dart';
import '../models/category_model.dart';
import '../models/video_model.dart';
import '../utils/app_theme.dart';
import 'video_card.dart';

class CategoryRow extends StatelessWidget {
  final CategoryModel category;
  final Function(VideoModel) onVideoTap;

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

    return Padding(
      padding: const EdgeInsets.only(bottom: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: GestureDetector(
              onTap: () {
                HapticUtils.light();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CategoryDetailScreen(category: category),
                  ),
                );
              },
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 20,
                    decoration: BoxDecoration(
                      color: AppTheme.accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    category.name,
                    style: TextStyle(
                      color: context.textColor,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: AppTheme.accent,
                    size: 11,
                  ),
                  const Spacer(),
                  const Text(
                    'See All',
                    style: TextStyle(
                      color: AppTheme.grey,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),

          const SizedBox(height: 10),

          SizedBox(
            height: 180,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: movies.length,
              itemBuilder: (context, index) {
                return VideoCard(
                  video: movies[index],
                  onTap: () => onVideoTap(movies[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
