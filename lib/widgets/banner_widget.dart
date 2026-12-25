import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/video_model.dart';
import '../utils/app_theme.dart';
import '../widgets/banner_ad_widget.dart';
import 'premium.dart';
import 'fire_frame.dart';

class BannerWidget extends StatefulWidget {
  final List<VideoModel> trendingVideos;
  final Function(VideoModel) onPlay;
  final Function(VideoModel) onInfo;

  const BannerWidget({
    super.key,
    required this.trendingVideos,
    required this.onPlay,
    required this.onInfo,
  });

  @override
  State<BannerWidget> createState() => _BannerWidgetState();
}

class _BannerWidgetState extends State<BannerWidget> {
  late PageController _pageController;
  int _currentPage = 0;
  Timer? _timer;
  static const int _multiplier = 1000;
  // Card ka size wahi; upar ki extra jagah aag ke liye
  static const double _height = 438;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.trendingVideos.length * _multiplier;
    _pageController = PageController(
      viewportFraction: 0.84,
      initialPage: _currentPage,
    );
    _startAutoSlide();
  }

  void _startAutoSlide() {
    _timer?.cancel();
    if (widget.trendingVideos.length <= 1) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!mounted || !_pageController.hasClients) return;
      // Home chhupa hai (doosra tab / upar movie khuli) — slide mat karo
      if (!TickerMode.valuesOf(context).enabled) return;
      _pageController.animateToPage(
        _currentPage + 1,
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  int get _realIndex => _currentPage % widget.trendingVideos.length;

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.trendingVideos.isEmpty) return const SizedBox.shrink();
    final current = widget.trendingVideos[_realIndex];

    return Column(
      children: [
        SizedBox(
          height: _height,
          child: Stack(
            children: [
              // Ambient backdrop — current poster ka colour bleed.
              // Live blur (ImageFiltered) har frame dobara banta tha (~40ms);
              // 120px thumbnail ko bada karne se wahi dhundhla look, free mein.
              Positioned.fill(
                child: RepaintBoundary(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 700),
                    child: CachedNetworkImage(
                      key: ValueKey(current.id),
                      imageUrl: youtubeThumbnail(
                        current.url,
                        quality: 'default',
                      ),
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      filterQuality: FilterQuality.medium,
                      memCacheWidth: 120,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppTheme.primaryBg.withAlpha(140),
                        AppTheme.primaryBg.withAlpha(110),
                        AppTheme.primaryBg,
                      ],
                      stops: const [0, 0.6, 1],
                    ),
                  ),
                ),
              ),

              // Pause auto-slide jab user swipe kar raha ho
              NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n is ScrollStartNotification && n.dragDetails != null) {
                    _timer?.cancel();
                  } else if (n is ScrollEndNotification) {
                    _startAutoSlide();
                  }
                  return false;
                },
                child: PageView.builder(
                  controller: _pageController,
                  physics: const BouncingScrollPhysics(),
                  onPageChanged: (i) => setState(() => _currentPage = i),
                  itemBuilder: (context, index) {
                    final video = widget
                        .trendingVideos[index % widget.trendingVideos.length];

                    return AnimatedBuilder(
                      animation: _pageController,
                      builder: (context, child) {
                        double page = _currentPage.toDouble();
                        if (_pageController.position.haveDimensions) {
                          page = _pageController.page ?? page;
                        }
                        final delta = (index - page).clamp(-1.0, 1.0);
                        final t = 1 - delta.abs();
                        // 3D tilt + scale for side cards
                        return Transform(
                          alignment: delta > 0
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.0012)
                            ..rotateY(-delta * 0.35)
                            ..scaleByDouble(
                              0.86 + 0.14 * t,
                              0.86 + 0.14 * t,
                              1,
                              1,
                            ),
                          child: Opacity(
                            opacity: 0.45 + 0.55 * t,
                            child: child,
                          ),
                        );
                      },
                      child: _PosterCard(
                        video: video,
                        isActive: index == _currentPage,
                        onPlay: () => widget.onPlay(video),
                        onInfo: () => widget.onInfo(video),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        if (widget.trendingVideos.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              widget.trendingVideos.length,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: _realIndex == i ? 22 : 6,
                height: 6,
                decoration: BoxDecoration(
                  gradient: _realIndex == i ? AppTheme.goldGradient : null,
                  color: _realIndex == i ? null : Colors.white.withAlpha(60),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),

        const SizedBox(height: 8),

        // Banner Ad — hero banner ke neeche
        const BannerAdWidget(),
      ],
    );
  }
}

class _PosterCard extends StatelessWidget {
  final VideoModel video;
  final VoidCallback onPlay;
  final VoidCallback onInfo;
  final bool isActive;

  const _PosterCard({
    required this.video,
    required this.onPlay,
    required this.onInfo,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isActive ? Colors.transparent : AppTheme.hairline,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(200),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              memCacheWidth: 900, // dikhne wale size pe decode
              imageUrl: youtubeThumbnail(video.url),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              fadeInDuration: const Duration(milliseconds: 400),
              placeholder: (context, url) => const ShimmerBox(),
              errorWidget: (context, url, error) => Container(
                color: context.cardColor,
                child: Icon(
                  Icons.movie_rounded,
                  color: context.subTextColor,
                  size: 48,
                ),
              ),
            ),

            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black, Color(0xB3000000), Colors.transparent],
                  stops: [0.0, 0.35, 0.7],
                ),
              ),
            ),

            const Positioned(
              top: 14,
              left: 14,
              child: GoldBadge(
                text: 'TRENDING',
                icon: Icons.local_fire_department_rounded,
              ),
            ),

            Positioned(
              bottom: 18,
              left: 16,
              right: 16,
              child: AnimatedOpacity(
                opacity: isActive ? 1 : 0,
                duration: const Duration(milliseconds: 400),
                child: AnimatedSlide(
                  offset: isActive ? Offset.zero : const Offset(0, 0.25),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        video.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          height: 1.2,
                          letterSpacing: 0.2,
                          shadows: [
                            Shadow(
                              blurRadius: 12,
                              color: Colors.black,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: GoldButton(
                              label: 'Play',
                              icon: Icons.play_arrow_rounded,
                              height: 44,
                              onTap: onPlay,
                            ),
                          ),
                          const SizedBox(width: 10),
                          GlassIconButton(
                            icon: Icons.info_outline_rounded,
                            size: 44,
                            onTap: onInfo,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return PressableScale(
      onTap: onInfo,
      pressedScale: 0.98,
      child: Padding(
        // Upar thodi jagah — glow aur lapten card ke upar uthti hain
        padding: const EdgeInsets.fromLTRB(6, 44, 6, 18),
        child: FireFrame(active: isActive, radius: 22, child: card),
      ),
    );
  }
}
