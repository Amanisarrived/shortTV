import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/video_model.dart';
import '../providers/video_provider.dart';
import '../services/analytics_service.dart';
import '../utils/app_theme.dart';
import 'video_info_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  List<VideoModel> _results = [];
  List<VideoModel> _allVideos = [];
  bool _hasSearched = false;
  Timer? _searchLog; // har keystroke pe nahi, typing rukne pe log

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('Search');
    // Sab videos ek list mein collect karo
    final provider = context.read<VideoProvider>();
    _allVideos = provider.categories
        .expand((cat) => cat.movies)
        .toSet() // duplicates hatao
        .toList();

    // Auto focus keyboard
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  void _onSearch(String query) {
    _searchLog?.cancel();
    if (query.trim().length >= 2) {
      _searchLog = Timer(
        const Duration(seconds: 1),
        () => AnalyticsService.instance.search(query.trim()),
      );
    }
    if (query.trim().isEmpty) {
      setState(() {
        _results = [];
        _hasSearched = false;
      });
      return;
    }

    final q = query.toLowerCase().trim();
    setState(() {
      _hasSearched = true;
      _results = _allVideos
          .where((v) => v.name.toLowerCase().contains(q))
          .toList();
    });
  }

  String _getThumbnail(String url) {
    final uri = Uri.parse(url);
    String? videoId;
    if (uri.host.contains('youtu.be')) {
      videoId = uri.pathSegments.first;
    } else {
      videoId = uri.queryParameters['v'];
    }
    return 'https://img.youtube.com/vi/$videoId/mqdefault.jpg';
  }

  @override
  void dispose() {
    _searchLog?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bgColor,
      body: SafeArea(
        child: Column(
          children: [
            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  // Back button
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.arrow_back_rounded,
                        color: context.textColor,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Search field
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E1E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withAlpha(20),
                          width: 0.8,
                        ),
                      ),
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        onChanged: _onSearch,
                        style: TextStyle(
                          color: context.textColor,
                          fontSize: 15,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search videos...',
                          hintStyle: TextStyle(
                            color: Colors.white.withAlpha(80),
                            fontSize: 15,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: context.subTextColor,
                            size: 22,
                          ),
                          suffixIcon: _controller.text.isNotEmpty
                              ? GestureDetector(
                                  onTap: () {
                                    _controller.clear();
                                    _onSearch('');
                                  },
                                  child: Icon(
                                    Icons.close_rounded,
                                    color: context.subTextColor,
                                    size: 20,
                                  ),
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Divider
            Divider(color: Colors.white.withAlpha(15), height: 1),

            // Results
            Expanded(child: _buildContent()),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    // Initial state — suggestions dikhao
    if (!_hasSearched) {
      return _buildSuggestions();
    }

    // No results
    if (_results.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off_rounded,
              color: Colors.white.withAlpha(60),
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              'No results for "${_controller.text}"',
              style: TextStyle(
                color: Colors.white.withAlpha(100),
                fontSize: 15,
              ),
            ),
          ],
        ),
      );
    }

    // Results list
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final video = _results[index];
        return _SearchResultTile(
          video: video,
          thumbnail: _getThumbnail(video.url),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => VideoInfoScreen(video: video, source: 'search'),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSuggestions() {
    // Top 6 trending ya random videos dikhao
    final suggestions = _allVideos.take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Text(
            'Popular',
            style: TextStyle(
              color: Colors.white.withAlpha(150),
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 16 / 9,
            ),
            itemCount: suggestions.length,
            itemBuilder: (context, index) {
              final video = suggestions[index];
              return GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        VideoInfoScreen(video: video, source: 'search'),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        memCacheWidth: 480, // dikhne wale size pe decode
                        imageUrl: _getThumbnail(video.url),
                        fit: BoxFit.cover,
                        placeholder: (context, url) =>
                            Container(color: AppTheme.cardBg),
                        errorWidget: (context, url, error) =>
                            Container(color: AppTheme.cardBg),
                      ),
                      // Gradient
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withAlpha(200),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                      // Title
                      Positioned(
                        bottom: 6,
                        left: 6,
                        right: 6,
                        child: Text(
                          video.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.textColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  final VideoModel video;
  final String thumbnail;
  final VoidCallback onTap;

  const _SearchResultTile({
    required this.video,
    required this.thumbnail,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: context.cardColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withAlpha(10), width: 0.8),
        ),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: CachedNetworkImage(
                memCacheWidth: 480, // dikhne wale size pe decode
                imageUrl: thumbnail,
                width: 100,
                height: 56,
                fit: BoxFit.cover,
                placeholder: (context, url) =>
                    Container(color: AppTheme.primaryBg),
                errorWidget: (context, url, error) => Container(
                  color: AppTheme.primaryBg,
                  child: Icon(
                    Icons.movie_rounded,
                    color: context.subTextColor,
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Title
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.textColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                  if (video.isTrending) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.local_fire_department_rounded,
                          color: AppTheme.accent,
                          size: 12,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'Trending',
                          style: TextStyle(
                            color: AppTheme.accent.withAlpha(200),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            Icon(
              Icons.play_circle_outline_rounded,
              color: context.subTextColor,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
