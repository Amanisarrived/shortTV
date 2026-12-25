import 'dart:async';
import 'dart:math';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shorttv/utils/haptic_utils.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../models/video_model.dart';
import '../providers/video_provider.dart';
import '../services/ad_service.dart';
import '../services/analytics_service.dart';
import '../services/app_config.dart';
import '../services/api_service.dart';
import '../utils/app_theme.dart';
import '../widgets/premium.dart';

/// Reels-style vertical feed. Ek hi YouTube player poore feed ke peeche
/// rehta hai; page settle hone pe usi mein naya short load hota hai.
class ShortsScreen extends StatefulWidget {
  /// Tab dikh raha hai ya nahi — nahi toh video pause
  final bool active;

  /// Header ka back button — Home tab pe le jaata hai
  final VoidCallback? onBack;

  const ShortsScreen({super.key, this.active = true, this.onBack});

  @override
  State<ShortsScreen> createState() => _ShortsScreenState();
}

class _ShortsScreenState extends State<ShortsScreen>
    with WidgetsBindingObserver {
  static const String _likedKey = 'liked_shorts';
  static bool _muted = false; // tab switch ke baad bhi yaad rahe
  static const double _headerHeight = 60;

  final ApiService _api = ApiService();
  final PageController _pageController = PageController();
  YoutubePlayerController? _player;
  StreamSubscription<YoutubePlayerValue>? _valueSub;

  List<VideoModel> _shorts = [];
  bool _loading = true;
  String? _error;

  int _index = 0;
  int _swipes = 0;
  int? _loadedIndex; // jo short player mein load hai
  int? _readyIndex; // jo short sach mein chal raha hai (thumbnail hatao)
  int? _skippedIndex;
  bool _dragging = false;
  bool _userPaused = false;
  bool _showingAd = false;
  bool _foreground = true;

  Set<String> _liked = {};
  final List<_Burst> _bursts = [];
  int _burstId = 0;

  bool get _canPlay =>
      widget.active && _foreground && !_showingAd && !_userPaused;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadLiked();
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _valueSub?.cancel();
    _player?.close();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _applyPlayState();
  }

  @override
  void didUpdateWidget(ShortsScreen old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _applyPlayState();
  }

  // ───────────────────────── data ─────────────────────────

  Future<void> _loadLiked() async {
    final prefs = await SharedPreferences.getInstance();
    final liked = prefs.getStringList(_likedKey) ?? [];
    if (mounted) setState(() => _liked = liked.toSet());
  }

  Future<void> _toggleLike(VideoModel v, {bool onlyLike = false}) async {
    final id = '${v.id}';
    final isLiked = _liked.contains(id);
    if (isLiked && onlyLike) return;
    HapticUtils.light();
    if (!isLiked) {
      AnalyticsService.instance.shortLiked(v, viaDoubleTap: onlyLike);
    }
    setState(() => isLiked ? _liked.remove(id) : _liked.add(id));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_likedKey, _liked.toList());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final shorts = await _api.getShorts();
      shorts.removeWhere((v) => youtubeVideoId(v.url).isEmpty);
      shorts.shuffle(Random());
      if (!mounted) return;
      setState(() {
        _shorts = shorts;
        _loading = false;
        _index = 0;
      });
      if (shorts.isNotEmpty) {
        if (_player == null) _initPlayer();
        if (_pageController.hasClients) _pageController.jumpToPage(0);
        _loadCurrent();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load shorts';
        });
      }
    }
  }

  // ───────────────────────── player ─────────────────────────

  void _initPlayer() {
    final p = YoutubePlayerController(
      params: const YoutubePlayerParams(
        showControls: false,
        showFullscreenButton: false,
        enableCaption: false,
        showVideoAnnotations: false,
        playsInline: true,
        strictRelatedVideos: true,
      ),
    );
    _player = p;
    // YoutubePlayer widget use nahi karte — wo WebView ko app ke top Overlay
    // mein daalta hai jo nav bar aur hamare buttons ke upar aa jata hai.
    // Isliye WebView khud render karte hain aur player yahan init karte hain.
    // Internal API — isliye pubspec mein youtube_player_iframe 6.0.0 pinned hai.
    // ignore: invalid_use_of_internal_member
    p.webViewController.setBackgroundColor(Colors.black);
    // ignore: invalid_use_of_internal_member
    p.init();
    _valueSub = p.listen(_onPlayerValue);
  }

  Future<void> _loadCurrent() async {
    final p = _player;
    if (p == null || _shorts.isEmpty) return;
    final i = _index;
    _loadedIndex = i;
    setState(() {
      _readyIndex = null;
      _userPaused = false;
    });
    final id = youtubeVideoId(_shorts[i].url);
    // Tab hidden ho toh sirf cue karo, autoplay nahi
    if (_canPlay) {
      await p.loadVideoById(videoId: id);
    } else {
      await p.cueVideoById(videoId: id);
    }
    _muted ? await p.mute() : await p.unMute();
  }

  void _onPlayerValue(YoutubePlayerValue v) {
    if (!mounted) return;

    if (v.hasError) {
      _skipBroken();
      return;
    }

    switch (v.playerState) {
      case PlayerState.playing:
        if (!_canPlay) {
          _player?.pauseVideo();
          return;
        }
        if (_readyIndex != _loadedIndex) {
          setState(() => _readyIndex = _loadedIndex);
          // Ek load pe ek hi baar — pause/resume pe dobara nahi
          final i = _loadedIndex;
          if (i != null && i < _shorts.length) {
            AnalyticsService.instance.shortViewed(_shorts[i], position: i);
          }
        }
      case PlayerState.ended:
        // Loop — Reels jaisa
        _player?.seekTo(seconds: 0, allowSeekAhead: true);
        _player?.playVideo();
      default:
        break;
    }
  }

  /// Embed band ho ya video delete ho — chupchaap agle pe chalo
  void _skipBroken() {
    final i = _loadedIndex;
    if (i == null || _skippedIndex == i) return;
    _skippedIndex = i;
    if (i < _shorts.length) {
      AnalyticsService.instance.shortSkippedBroken(_shorts[i]);
    }
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted || _index != i) return;
      if (i < _shorts.length - 1) {
        _pageController.nextPage(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _applyPlayState() {
    final p = _player;
    if (p == null) return;
    if (_canPlay) {
      p.playVideo();
    } else {
      p.pauseVideo();
    }
  }

  Future<void> _onPageChanged(int i) async {
    HapticUtils.selection();
    setState(() {
      _index = i;
      _readyIndex = null;
    });
    _player?.pauseVideo();
    _swipes++;

    // Admin panel se — 0 = Shorts mein ads band
    final adEvery = AppConfig.shortsAdEvery;
    if (adEvery > 0 &&
        _swipes % adEvery == 0 &&
        AdService.instance.isAdLoaded) {
      _showingAd = true;
      await AdService.instance.showAd(placement: 'shorts_feed');
      _showingAd = false;
      if (!mounted) return;
    }
    if (_index == i) _loadCurrent();
  }

  void _togglePause() {
    setState(() => _userPaused = !_userPaused);
    _applyPlayState();
  }

  void _toggleMute() {
    HapticUtils.light();
    setState(() => _muted = !_muted);
    _muted ? _player?.mute() : _player?.unMute();
  }

  void _onDoubleTap(Offset at, VideoModel v) {
    _toggleLike(v, onlyLike: true);
    final id = _burstId++;
    setState(() => _bursts.add(_Burst(id, at)));
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _bursts.removeWhere((b) => b.id == id));
    });
  }

  // ───────────────────────── UI ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Floating bottom nav ke upar content rakho
    final bottomSpace = media.padding.bottom + 84;

    return Scaffold(
      backgroundColor: Colors.black,
      body: _buildBody(media, bottomSpace),
    );
  }

  Widget _buildBody(MediaQueryData media, double bottomSpace) {
    if (_loading || _error != null || _shorts.isEmpty) {
      return Stack(
        children: [
          Positioned.fill(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppTheme.accent,
                      strokeWidth: 2,
                    ),
                  )
                : _EmptyState(
                    message: _error ?? 'No shorts yet',
                    sub: _error != null
                        ? 'Check your connection and try again'
                        : 'New shorts are on the way. Check back soon!',
                    onRetry: _load,
                  ),
          ),
          // Loading/empty pe bhi back button
          if (widget.onBack != null)
            Positioned(
              top: media.padding.top + 10,
              left: 16,
              child: GlassIconButton(
                icon: Icons.arrow_back_rounded,
                circle: true,
                onTap: widget.onBack!,
              ),
            ),
        ],
      );
    }

    final provider = context.watch<VideoProvider>();
    // YouTube ka apna Shorts UI (logo, likes, channel) hide nahi kar sakte —
    // isliye video ko header aur nav ke beech rakhte hain taaki wo dikhe.
    final videoTop = media.padding.top + _headerHeight;

    return Stack(
      children: [
        // 1. Single player — feed ke peeche
        if (_player != null)
          Positioned(
            top: videoTop,
            left: 0,
            right: 0,
            bottom: bottomSpace,
            child: IgnorePointer(
              // ignore: invalid_use_of_internal_member
              child: WebViewWidget(controller: _player!.webViewController),
            ),
          ),

        // 2. Swipe feed (thumbnail + overlays)
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollStartNotification && n.dragDetails != null) {
              setState(() => _dragging = true);
            } else if (n is ScrollEndNotification && _dragging) {
              setState(() => _dragging = false);
            }
            return false;
          },
          child: PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            itemCount: _shorts.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, i) {
              final v = _shorts[i];
              return _ShortPage(
                video: v,
                showVideo: !_dragging && _readyIndex == i && i == _index,
                paused: _userPaused && i == _index,
                liked: _liked.contains('${v.id}'),
                favourite: provider.isFavourite(v.id),
                videoTop: videoTop,
                bottomSpace: bottomSpace,
                onTap: _togglePause,
                onDoubleTap: (at) => _onDoubleTap(at, v),
                onLike: () => _toggleLike(v),
                onFavourite: () {
                  HapticUtils.light();
                  AnalyticsService.instance.favouriteToggled(
                    v,
                    added: !provider.isFavourite(v.id),
                  );
                  provider.toggleFavourite(v);
                },
                onShare: () {
                  AnalyticsService.instance.shared(v, from: 'short');
                  SharePlus.instance.share(
                    ShareParams(
                      text: '${v.name}\n${v.url}',
                      subject: 'Watch on ShortTV',
                    ),
                  );
                },
              );
            },
          ),
        ),

        // 3. Header — title + mute
        Positioned(
          top: media.padding.top,
          left: 16,
          right: 16,
          height: _headerHeight,
          child: Row(
            children: [
              if (widget.onBack != null) ...[
                GlassIconButton(
                  icon: Icons.arrow_back_rounded,
                  circle: true,
                  onTap: widget.onBack!,
                ),
                const SizedBox(width: 12),
              ],
              ShaderMask(
                shaderCallback: (r) => AppTheme.goldGradient.createShader(r),
                child: const Text(
                  'Shorts',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                  ),
                ),
              ),
              const Spacer(),
              GlassIconButton(
                icon: _muted
                    ? Icons.volume_off_rounded
                    : Icons.volume_up_rounded,
                circle: true,
                onTap: _toggleMute,
              ),
            ],
          ),
        ),

        // 4. Double-tap hearts
        for (final b in _bursts)
          Positioned(
            left: b.at.dx - 50,
            top: b.at.dy - 50,
            child: _HeartBurst(key: ValueKey(b.id)),
          ),
      ],
    );
  }
}

class _Burst {
  final int id;
  final Offset at;
  _Burst(this.id, this.at);
}

class _ShortPage extends StatelessWidget {
  final VideoModel video;
  final bool showVideo;
  final bool paused;
  final bool liked;
  final bool favourite;
  final double videoTop;
  final double bottomSpace;
  final VoidCallback onTap;
  final ValueChanged<Offset> onDoubleTap;
  final VoidCallback onLike;
  final VoidCallback onFavourite;
  final VoidCallback onShare;

  const _ShortPage({
    required this.video,
    required this.showVideo,
    required this.paused,
    required this.liked,
    required this.favourite,
    required this.videoTop,
    required this.bottomSpace,
    required this.onTap,
    required this.onDoubleTap,
    required this.onLike,
    required this.onFavourite,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    Offset lastDown = Offset.zero;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onDoubleTapDown: (d) => lastDown = d.globalPosition,
      onDoubleTap: () => onDoubleTap(lastDown),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Thumbnail — video chalne tak / swipe ke dauraan (video box mein)
          Positioned(
            top: videoTop,
            left: 0,
            right: 0,
            bottom: bottomSpace,
            child: AnimatedOpacity(
              opacity: showVideo ? 0 : 1,
              duration: Duration(milliseconds: showVideo ? 300 : 0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _VerticalThumb(url: video.url),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xCC000000)],
                        stops: [0.55, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Pause indicator
          Center(
            child: AnimatedScale(
              scale: paused ? 1 : 0.6,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              child: AnimatedOpacity(
                opacity: paused ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(110),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.accent.withAlpha(150)),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: AppTheme.accent,
                    size: 44,
                  ),
                ),
              ),
            ),
          ),

          // Title — sirf thumbnail ke time; video pe YouTube apna title dikhata hai
          Positioned(
            left: 16,
            right: 84,
            bottom: bottomSpace + 16,
            child: AnimatedOpacity(
              opacity: showVideo ? 0 : 1,
              duration: const Duration(milliseconds: 250),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const GoldBadge(text: 'SHORTS', icon: Icons.bolt_rounded),
                  const SizedBox(height: 10),
                  Text(
                    video.name.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Right-side actions — YouTube ke like button ke upar
          Positioned(
            right: 10,
            bottom: bottomSpace + 190,
            child: Column(
              children: [
                _SideAction(
                  icon: liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: 'Like',
                  active: liked,
                  activeColor: const Color(0xFFFF3B5C),
                  onTap: onLike,
                ),
                const SizedBox(height: 18),
                _SideAction(
                  icon: favourite
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  label: favourite ? 'Saved' : 'Save',
                  active: favourite,
                  onTap: onFavourite,
                ),
                const SizedBox(height: 18),
                _SideAction(
                  icon: Icons.reply_rounded,
                  label: 'Share',
                  mirror: true,
                  onTap: onShare,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shorts ka vertical thumbnail (oardefault), na mile toh hqdefault.
class _VerticalThumb extends StatelessWidget {
  final String url;
  const _VerticalThumb({required this.url});

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      memCacheWidth: 720, // dikhne wale size pe decode
      imageUrl: youtubeThumbnail(url, quality: 'oardefault'),
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (_, _) => const ShimmerBox(),
      errorWidget: (_, _, _) => CachedNetworkImage(
        memCacheWidth: 720, // dikhne wale size pe decode
        imageUrl: youtubeThumbnail(url, quality: 'hqdefault'),
        fit: BoxFit.cover,
        placeholder: (_, _) => const ShimmerBox(),
        errorWidget: (_, _, _) => Container(color: AppTheme.cardBg),
      ),
    );
  }
}

class _SideAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color activeColor;
  final bool mirror;
  final VoidCallback onTap;

  const _SideAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeColor = AppTheme.accent,
    this.mirror = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget iconW = Icon(
      icon,
      key: ValueKey(icon),
      color: active ? activeColor : Colors.white,
      size: 30,
      shadows: const [Shadow(blurRadius: 10, color: Colors.black54)],
    );
    if (mirror) {
      iconW = Transform.flip(flipX: true, child: iconW);
    }

    return PressableScale(
      onTap: onTap,
      haptic: false,
      pressedScale: 0.85,
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.black.withAlpha(70),
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.hairline, width: 0.8),
            ),
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (c, a) => ScaleTransition(
                  scale: Tween(begin: 0.5, end: 1.0).animate(
                    CurvedAnimation(parent: a, curve: Curves.easeOutBack),
                  ),
                  child: c,
                ),
                child: iconW,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(blurRadius: 6, color: Colors.black)],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeartBurst extends StatefulWidget {
  const _HeartBurst({super.key});

  @override
  State<_HeartBurst> createState() => _HeartBurstState();
}

class _HeartBurstState extends State<_HeartBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..forward();
  final double _tilt = (Random().nextDouble() - 0.5) * 0.6;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final scale = t < 0.25
              ? Curves.easeOutBack.transform(t / 0.25) * 1.2
              : 1.2 - 0.2 * ((t - 0.25) / 0.75);
          final opacity = t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4;
          return Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, -40 * t),
              child: Transform.rotate(
                angle: _tilt,
                child: Transform.scale(
                  scale: scale,
                  child: const Icon(
                    Icons.favorite_rounded,
                    color: Color(0xFFFF3B5C),
                    size: 100,
                    shadows: [Shadow(blurRadius: 20, color: Colors.black45)],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String message;
  final String sub;
  final VoidCallback onRetry;

  const _EmptyState({
    required this.message,
    required this.sub,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.accent.withAlpha(20),
                border: Border.all(color: AppTheme.accent.withAlpha(90)),
              ),
              child: const Icon(
                Icons.slow_motion_video_rounded,
                color: AppTheme.accent,
                size: 40,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.grey, fontSize: 13),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 160,
              child: GoldButton(
                label: 'Refresh',
                icon: Icons.refresh_rounded,
                height: 44,
                onTap: onRetry,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
