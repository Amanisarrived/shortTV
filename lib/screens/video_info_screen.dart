import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shorttv/utils/haptic_utils.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/video_model.dart';
import '../providers/video_provider.dart';
import '../services/ad_service.dart';
import '../services/analytics_service.dart';
import '../services/app_config.dart';
import '../utils/app_theme.dart';
import '../widgets/banner_ad_widget.dart';
import '../widgets/premium.dart';
import 'player_screen.dart';
import 'watch_options_dialog.dart';

class VideoInfoScreen extends StatefulWidget {
  final VideoModel video;

  /// Card se aaye toh same tag — thumbnail fly karke aata hai
  final String? heroTag;

  /// Analytics ke liye — kahan se khola (home_row, hero, search, ...)
  final String source;

  const VideoInfoScreen({
    super.key,
    required this.video,
    this.heroTag,
    this.source = 'unknown',
  });

  @override
  State<VideoInfoScreen> createState() => _VideoInfoScreenState();
}

class _VideoInfoScreenState extends State<VideoInfoScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('Movie Detail');
    AnalyticsService.instance.movieOpened(widget.video, source: widget.source);
    // Screen open hone pe interstitial — transition khatam hone ke baad
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted && AppConfig.movieInterstitialEnabled) {
        AdService.instance.showAd(placement: 'movie_detail');
      }
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _onPlayTap() {
    HapticUtils.medium();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => WatchOptionsDialog(
        onContinue: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlayerScreen(video: widget.video),
            ),
          );
        },
      ),
    );
  }

  String get _date {
    final c = widget.video.createdAt;
    return c.length >= 10 ? c.substring(0, 10) : c;
  }

  String get _year {
    final c = widget.video.createdAt;
    return c.length >= 4 ? c.substring(0, 4) : '';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VideoProvider>();
    final isFav = provider.isFavourite(widget.video.id);
    final thumb = youtubeThumbnail(widget.video.url);
    final topPad = MediaQuery.of(context).padding.top;

    Widget poster = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: CachedNetworkImage(
        memCacheWidth: 1080, // dikhne wale size pe decode
        imageUrl: thumb,
        fit: BoxFit.cover,
        placeholder: (_, _) => const ShimmerBox(),
        errorWidget: (_, _, _) => Container(color: AppTheme.cardBg),
      ),
    );
    if (widget.heroTag != null) {
      poster = Hero(tag: widget.heroTag!, child: poster);
    }

    var i = 0; // stagger index
    return Scaffold(
      backgroundColor: AppTheme.primaryBg,
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header: blurred backdrop + sharp poster ──
            Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CachedNetworkImage(
                      // 120px thumb bada = free blur (live blur har frame banta tha)
                      memCacheWidth: 120,
                      filterQuality: FilterQuality.medium,
                      imageUrl: youtubeThumbnail(
                        widget.video.url,
                        quality: 'default',
                      ),
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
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
                          AppTheme.primaryBg.withAlpha(120),
                          AppTheme.primaryBg.withAlpha(150),
                          AppTheme.primaryBg,
                        ],
                        stops: const [0, 0.65, 1],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 20),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          GlassIconButton(
                            icon: Icons.arrow_back_rounded,
                            circle: true,
                            onTap: () => Navigator.pop(context),
                          ),
                          const Spacer(),
                          GlassIconButton(
                            icon: Icons.ios_share_rounded,
                            circle: true,
                            onTap: _share,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      // Poster with glow + pulsing play
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: AppTheme.accent.withAlpha(90),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(200),
                              blurRadius: 30,
                              offset: const Offset(0, 16),
                            ),
                            BoxShadow(
                              color: AppTheme.accent.withAlpha(40),
                              blurRadius: 40,
                              spreadRadius: -6,
                            ),
                          ],
                        ),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              poster,
                              Center(child: _pulsingPlay()),
                              if (widget.video.isTrending)
                                const Positioned(
                                  top: 10,
                                  left: 10,
                                  child: GoldBadge(
                                    text: 'TRENDING',
                                    icon: Icons.local_fire_department_rounded,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ── Details ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FadeSlideIn(
                    index: i++,
                    child: Text(
                      widget.video.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        height: 1.25,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  FadeSlideIn(
                    index: i++,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_year.isNotEmpty) _MetaTag(text: _year),
                        const _MetaTag(text: 'HD', gold: true),
                        const _MetaTag(text: 'Free'),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  FadeSlideIn(
                    index: i++,
                    child: GoldButton(
                      label: 'Play Now',
                      icon: Icons.play_arrow_rounded,
                      height: 52,
                      onTap: _onPlayTap,
                    ),
                  ),

                  const SizedBox(height: 18),

                  FadeSlideIn(
                    index: i++,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _ActionButton(
                          icon: isFav ? Icons.check_rounded : Icons.add_rounded,
                          label: isFav ? 'Added' : 'My List',
                          active: isFav,
                          onTap: () {
                            provider.toggleFavourite(widget.video);
                            AnalyticsService.instance.favouriteToggled(
                              widget.video,
                              added: !isFav,
                            );
                          },
                        ),
                        _ActionButton(
                          icon: Icons.open_in_new_rounded,
                          label: 'YouTube',
                          onTap: () async {
                            AnalyticsService.instance.openOnYoutube(
                              widget.video,
                            );
                            final uri = Uri.parse(widget.video.url);
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                        ),
                        _ActionButton(
                          icon: Icons.share_rounded,
                          label: 'Share',
                          onTap: _share,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 8),
                ],
              ),
            ),

            // In-feed ad
            const BannerAdWidget(size: AdSize.mediumRectangle),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FadeSlideIn(
                index: i++,
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.hairline, width: 0.8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'About',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _StatItem(
                        icon: Icons.calendar_today_rounded,
                        label: 'Added',
                        text: _date,
                      ),
                      const SizedBox(height: 10),
                      const _StatItem(
                        icon: Icons.hd_rounded,
                        label: 'Quality',
                        text: 'HD',
                      ),
                      const SizedBox(height: 10),
                      const _StatItem(
                        icon: Icons.language_rounded,
                        label: 'Source',
                        text: 'YouTube',
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }

  void _share() {
    AnalyticsService.instance.shared(widget.video, from: 'movie');
    SharePlus.instance.share(
      ShareParams(
        text: '${widget.video.name}\n${widget.video.url}',
        subject: 'Watch on ShortTV',
      ),
    );
  }

  Widget _pulsingPlay() {
    return PressableScale(
      onTap: _onPlayTap,
      pressedScale: 0.88,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          final t = _pulse.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              // Expanding gold ring
              Container(
                width: 64 + 36 * t,
                height: 64 + 36 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTheme.accent.withAlpha((180 * (1 - t)).round()),
                    width: 2,
                  ),
                ),
              ),
              child!,
            ],
          );
        },
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            gradient: AppTheme.goldGradient,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: Colors.black.withAlpha(120), blurRadius: 20),
            ],
          ),
          child: const Icon(
            Icons.play_arrow_rounded,
            color: Colors.black,
            size: 38,
          ),
        ),
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  final String text;
  final bool gold;
  const _MetaTag({required this.text, this.gold = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: gold
            ? AppTheme.accent.withAlpha(25)
            : Colors.white.withAlpha(12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: gold ? AppTheme.accent.withAlpha(140) : AppTheme.hairline,
          width: 0.8,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: gold ? AppTheme.accent : Colors.white70,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      pressedScale: 0.9,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              gradient: active ? AppTheme.goldGradient : null,
              color: active ? null : Colors.white.withAlpha(12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: active ? Colors.transparent : AppTheme.hairline,
                width: 0.8,
              ),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                icon,
                key: ValueKey(icon),
                color: active ? Colors.black : Colors.white,
                size: 24,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: active ? AppTheme.accent : Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String text;

  const _StatItem({
    required this.icon,
    required this.label,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.accent, size: 16),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(color: Colors.white54, fontSize: 13),
        ),
        const Spacer(),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
