import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../models/video_model.dart';
import '../services/api_service.dart';
import '../utils/app_theme.dart';

class ShortsScreen extends StatefulWidget {
  const ShortsScreen({super.key});

  @override
  State<ShortsScreen> createState() => _ShortsScreenState();
}

class _ShortsScreenState extends State<ShortsScreen> {
  final ApiService _apiService = ApiService();
  List<VideoModel> _shorts = [];
  bool _isLoading = true;
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadShorts();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    _pageController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _loadShorts() async {
    try {
      final shorts = await _apiService.getShorts();
      if (mounted) {
        setState(() {
          _shorts = shorts;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: AppTheme.accent)),
      );
    }

    if (_shorts.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text(
            'No Shorts available',
            style: TextStyle(color: AppTheme.grey),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            onPageChanged: (index) => setState(() => _currentIndex = index),
            itemCount: _shorts.length,
            itemBuilder: (context, index) {
              return _ShortItem(
                video: _shorts[index],
                isActive: index == _currentIndex,
              );
            },
          ),

          // Back button
          Positioned(
            top: 48,
            left: 12,
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(120),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ),

          // Title top center
          Positioned(
            top: 52,
            left: 0,
            right: 0,
            child: Center(
              child: RichText(
                text: const TextSpan(
                  children: [
                    TextSpan(
                      text: 'Short',
                      style: TextStyle(
                        color: AppTheme.accent,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    TextSpan(
                      text: 'TV Shorts',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortItem extends StatefulWidget {
  final VideoModel video;
  final bool isActive;

  const _ShortItem({required this.video, required this.isActive});

  @override
  State<_ShortItem> createState() => _ShortItemState();
}

class _ShortItemState extends State<_ShortItem> {
  late YoutubePlayerController _controller;
  bool _showThumbnail = true;

  String _extractVideoId(String url) {
    final uri = Uri.parse(url);
    if (url.contains('/shorts/')) return uri.pathSegments.last;
    if (uri.host.contains('youtu.be')) return uri.pathSegments.first;
    return uri.queryParameters['v'] ?? '';
  }

  String _getThumbnail(String url) {
    final videoId = _extractVideoId(url);
    return 'https://img.youtube.com/vi/$videoId/maxresdefault.jpg';
  }

  @override
  void initState() {
    super.initState();
    final videoId = _extractVideoId(widget.video.url);
    _controller = YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: false,
      params: const YoutubePlayerParams(
        showControls: false,
        showFullscreenButton: false,
        mute: false,
        loop: true,
        showVideoAnnotations: false,
        playsInline: true,
        strictRelatedVideos: true,
        privacyEnhancedMode: true,
      ),
    );
  }

  @override
  void didUpdateWidget(_ShortItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      // Active hua — play karo
      setState(() => _showThumbnail = false);
      _controller.playVideo();
    } else if (!widget.isActive && oldWidget.isActive) {
      // Inactive hua — pause karo
      _controller.pauseVideo();
      setState(() => _showThumbnail = true);
    }
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // YouTube Player — 9:16 vertical
        YoutubePlayerControllerProvider(
          controller: _controller,
          child: YoutubePlayer(controller: _controller, aspectRatio: 9 / 16),
        ),

        // Thumbnail — player load hone tak
        if (_showThumbnail)
          Image.network(
            _getThumbnail(widget.video.url),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: AppTheme.cardBg),
          ),

        // Gradient bottom
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 300,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Colors.black.withAlpha(220), Colors.transparent],
              ),
            ),
          ),
        ),

        // Bottom content — title + play button
        Positioned(
          bottom: 80,
          left: 16,
          right: 72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.video.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),

        // Right side actions
        Positioned(
          right: 12,
          bottom: 100,
          child: Column(
            children: [
              _ActionIcon(
                icon: Icons.share_rounded,
                label: 'Share',
                onTap: () {
                  SharePlus.instance.share(
                    ShareParams(
                      text: '${widget.video.name}\n${widget.video.url}',
                      subject: 'Watch on ShortTV',
                    ),
                  );
                },
              ),
            ],
          ),
        ),

        // Swipe hint
        if (widget.isActive)
          Positioned(
            bottom: 32,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.keyboard_arrow_up_rounded,
                  color: Colors.white.withAlpha(150),
                  size: 20,
                ),
                Text(
                  'Swipe up for next',
                  style: TextStyle(
                    color: Colors.white.withAlpha(150),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ActionIcon({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, color: Colors.white, size: 28),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
