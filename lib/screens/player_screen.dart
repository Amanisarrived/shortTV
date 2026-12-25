import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shorttv/utils/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../models/video_model.dart';
import '../services/analytics_service.dart';
import '../services/watch_history_service.dart';
import '../widgets/premium.dart';

class PlayerScreen extends StatefulWidget {
  final VideoModel video;

  const PlayerScreen({super.key, required this.video});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late YoutubePlayerController _controller;
  bool _hasError = false;

  void _goBack() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    // watch?v=, youtu.be/, /shorts/ — sab handle (favourites mein shorts bhi)
    final videoId = youtubeVideoId(widget.video.url);

    _controller = YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        mute: false,
        loop: false,
        showVideoAnnotations: false,
        playsInline: true,
        strictRelatedVideos: true,
        privacyEnhancedMode: true,
      ),
    );

    // Watch history mein save karo
    WatchHistoryService.saveVideo(widget.video);
    AnalyticsService.instance.screen('Player');
    AnalyticsService.instance.moviePlayStarted(widget.video);

    // Sirf error state pe trigger karo
    _controller.listen((value) {
      if (!mounted) return;
      if (value.error != YoutubeError.none &&
          value.playerState != PlayerState.unknown) {
        setState(() => _hasError = true);
      }
    });
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _goBack();
      },
      child: YoutubePlayerControllerProvider(
        controller: _controller,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: _hasError
              ? _buildErrorScreen()
              : Stack(
                  children: [
                    Center(
                      child: YoutubePlayer(
                        controller: _controller,
                        aspectRatio: 16 / 9,
                        autoFullScreen: true,
                      ),
                    ),
                    Positioned(
                      top: 40,
                      left: 8,
                      child: GestureDetector(
                        onTap: _goBack,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(153),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            color: context.textColor,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildErrorScreen() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.videocam_off_rounded,
            color: AppTheme.accent,
            size: 64,
          ),
          const SizedBox(height: 16),
          const Text(
            'Video Unavailable',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'This video cannot be played here.\nWatch it directly on YouTube.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.grey, fontSize: 14),
          ),
          const SizedBox(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _goBack,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppTheme.grey),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppTheme.grey,
                  size: 18,
                ),
                label: const Text(
                  'Go Back',
                  style: TextStyle(color: AppTheme.grey),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () async {
                  final url = widget.video.url;
                  if (await canLaunchUrl(Uri.parse(url))) {
                    await launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF0000),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(
                  Icons.play_circle_fill_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                label: const Text(
                  'Watch on YouTube',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
