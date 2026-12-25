import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/video_provider.dart';
import '../models/video_model.dart';
import '../services/analytics_service.dart';
import '../services/app_config.dart';
import '../services/connectivity_service.dart';
import '../services/notification_router.dart';
import '../services/notification_service.dart';
import '../services/rate_prompt_service.dart';
import '../services/reminder_service.dart';
import '../services/streak_service.dart';
import '../widgets/streak_celebration.dart';
import '../main.dart' show routeObserver;
import '../widgets/rate_prompt_dialog.dart';
import '../services/watch_history_service.dart';
import '../utils/app_theme.dart';
import '../widgets/top_nav_bar.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/banner_widget.dart';
import '../widgets/category_row.dart';
import '../widgets/shimmer_loader.dart';
import '../widgets/no_internet_widget.dart';
import '../widgets/video_card.dart';
import '../widgets/banner_ad_widget.dart';
import '../widgets/premium.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'favourites_screen.dart';
import 'settings_screen.dart';
import 'shorts_screen.dart';
import 'video_info_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with RouteAware {
  static const int _shortsTab = 1;
  int _currentIndex = 0;
  bool _shortsOpened = false; // pehli baar tab khulne pe hi player banao
  AppLifecycleListener? _lifecycle;

  /// "Your usual time" reminder: kal ke liye phir se (aaj aa gaya hai)
  void _scheduleReminder() {
    if (!mounted) return;
    ReminderService.onAppOpen(context.read<VideoProvider>());
  }

  static const _tabNames = ['Home', 'Shorts', 'Favourites', 'Settings'];

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen(_tabNames[0]);
    // Notification tap — app band/background/khula, sab yahan aate hain.
    // Splash ke dauraan aaya ho toh pehle frame ke baad handle karo.
    NotificationService.instance.pendingOpen.addListener(_onNotificationTap);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _onNotificationTap();
      // Aaj ka din gino; pehla open hai toh fire animation
      await StreakService.recordToday();
      _maybeShowStreak();
      _scheduleReminder();
    });
    // Background se wapas aaya (agle din bhi ho sakta hai) — streak gino
    // aur kal ka reminder dobara set karo
    _lifecycle = AppLifecycleListener(
      onResume: () async {
        await StreakService.recordToday();
        _maybeShowStreak();
        _scheduleReminder();
      },
    );
    // Home settle hone do, phir rate popup (agar panel ne on kiya ho)
    Future.delayed(const Duration(seconds: 4), _maybeShowRatePrompt);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) routeObserver.subscribe(this, route);
  }

  /// Upar wali screen (movie, dialog) band hui — streak baaki ho toh ab dikhao
  @override
  void didPopNext() {
    Future.delayed(const Duration(milliseconds: 400), _maybeShowStreak);
  }

  Future<void> _maybeShowStreak() async {
    final result = StreakService.pending;
    if (result == null || !mounted) return;
    // Sirf jab Home tab dikh raha ho aur upar kuch khula na ho
    final onHome =
        _currentIndex == 0 && (ModalRoute.of(context)?.isCurrent ?? false);
    if (!onHome) return;
    StreakService.markCelebrated();
    await showStreakCelebration(context, result);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    routeObserver.unsubscribe(this);
    NotificationService.instance.pendingOpen.removeListener(_onNotificationTap);
    super.dispose();
  }

  void _onNotificationTap() {
    final pending = NotificationService.instance.pendingOpen;
    final data = pending.value;
    if (data == null || !mounted) return;
    pending.value = null; // ek hi baar handle ho

    // Upar jo khula ho (player, dialog, notification list) band karo aur
    // Home tab pe aao — Shorts chal raha ho toh wo bhi pause ho jaata hai
    Navigator.of(context).popUntil((route) => route.isFirst);

    // Daily "Shorts dekho" push — seedha Shorts tab
    if (data['type'] == 'open_shorts') {
      AnalyticsService.instance.notificationOpened(
        type: 'open_shorts',
        movieId: null,
        source: data['_source'] ?? 'push',
      );
      _setTab(_shortsTab);
      return;
    }

    _setTab(0);
    openNotificationTarget(context, data);
  }

  void _setTab(int index) {
    if (index == _currentIndex) return;
    setState(() {
      _currentIndex = index;
      if (index == _shortsTab) _shortsOpened = true;
    });
    AnalyticsService.instance.screen(_tabNames[index]);
    // Doosre tab se Home pe aaye — tab bhi chance do (session mein ek hi baar)
    if (index == 0) {
      Future.delayed(const Duration(milliseconds: 400), _maybeShowStreak);
      Future.delayed(const Duration(seconds: 2), _maybeShowRatePrompt);
    }
  }

  Future<void> _maybeShowRatePrompt() async {
    if (!mounted || !await RatePromptService.shouldShow()) return;
    if (!mounted) return;
    // Sirf jab user Home pe hai aur upar kuch khula nahi (movie, dialog,
    // notification se khuli movie) aur app foreground mein hai
    final onHome =
        _currentIndex == 0 && (ModalRoute.of(context)?.isCurrent ?? false);
    final foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (!onHome || !foreground) return;
    await showRatePromptDialog(context);
  }

  void _goHome() => _setTab(0);

  @override
  Widget build(BuildContext context) {
    // Kisi aur tab pe back dabaye toh pehle Home pe aao, app band nahi
    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome();
      },
      child: Scaffold(
        extendBody: true,
        backgroundColor: AppTheme.primaryBg,
        body: IndexedStack(
          index: _currentIndex,
          children:
              [
                    const _HomeContent(),
                    _shortsOpened
                        ? ShortsScreen(
                            active: _currentIndex == _shortsTab,
                            onBack: _goHome,
                          )
                        : const SizedBox.shrink(),
                    const FavouritesScreen(),
                    const SettingsScreen(),
                  ]
                  .asMap()
                  .entries
                  // Chhupe tabs ki animations band (aag, slider) — battery + smooth
                  .map(
                    (e) => TickerMode(
                      enabled: e.key == _currentIndex,
                      child: e.value,
                    ),
                  )
                  .toList(),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [BottomNavBar(currentIndex: _currentIndex, onTap: _setTab)],
        ),
      ),
    );
  }
}

class _HomeContent extends StatefulWidget {
  const _HomeContent();

  @override
  State<_HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends State<_HomeContent>
    with AutomaticKeepAliveClientMixin {
  bool _isConnected = true;
  StreamSubscription? _connectivitySub;
  List<VideoModel> _watchHistory = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _checkConnectivity();
    _loadHistory();

    _connectivitySub = ConnectivityService.instance.connectivityStream.listen((
      connected,
    ) {
      if (mounted) {
        setState(() => _isConnected = connected);
        if (connected) {
          context.read<VideoProvider>().fetchAll();
        }
      }
    });
  }

  Future<void> _loadHistory() async {
    final history = await WatchHistoryService.getHistory();
    if (mounted) setState(() => _watchHistory = history);
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  Future<void> _checkConnectivity() async {
    final connected = await ConnectivityService.instance.isConnected();
    if (mounted) {
      setState(() => _isConnected = connected);
      if (connected) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          context.read<VideoProvider>().fetchAll();
        });
      }
    }
  }

  // Har itne category rows ke baad ek in-feed ad
  // Admin panel se aata hai. 0 = in-feed ads band.
  int get _adEvery => AppConfig.homeAdEveryRows;

  void _onVideoTap(VideoModel video, [String? heroTag]) {
    // heroTag prefix se pata chalta hai card kahan tha
    final source = heroTag == null
        ? 'hero_banner'
        : heroTag.startsWith('cw-')
        ? 'continue_watching'
        : 'category_row';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            VideoInfoScreen(video: video, heroTag: heroTag, source: source),
      ),
    ).then((_) => _loadHistory());
  }

  // Category rows + beech ke ads. Last row ke baad ad nahi.
  int _itemCount(int rows) {
    final every = _adEvery;
    if (rows == 0 || every <= 0) return rows;
    return rows + (rows - 1) ~/ every;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (!_isConnected) {
      return Scaffold(
        backgroundColor: AppTheme.primaryBg,
        body: NoInternetWidget(onRetry: _checkConnectivity),
      );
    }

    return Consumer<VideoProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading) {
          return const ShimmerLoader();
        }

        if (provider.error != null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: AppTheme.accent,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  provider.error!,
                  style: const TextStyle(color: AppTheme.grey),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => provider.fetchAll(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        if (provider.categories.isEmpty) {
          return const Center(
            child: Text(
              'No videos found',
              style: TextStyle(color: AppTheme.grey),
            ),
          );
        }

        final bannerVideos = provider.trendingVideos.isNotEmpty
            ? provider.trendingVideos
            : [provider.categories.first.movies.first];

        return RefreshIndicator(
          color: AppTheme.accent,
          backgroundColor: AppTheme.cardBg,
          onRefresh: () async {
            await provider.forceRefresh();
            await _loadHistory();
          },
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SafeArea(bottom: false, child: TopNavBar()),
                    BannerWidget(
                      trendingVideos: bannerVideos,
                      onPlay: _onVideoTap,
                      onInfo: _onVideoTap,
                    ),

                    // Continue Watching row
                    if (_watchHistory.isNotEmpty) ...[
                      const SectionHeader(
                        title: 'Continue Watching',
                        icon: Icons.history_rounded,
                      ),
                      SizedBox(
                        height: 172,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _watchHistory.length,
                          itemBuilder: (context, index) {
                            final video = _watchHistory[index];
                            final tag = 'cw-${video.id}';
                            return VideoCard(
                              video: video,
                              heroTag: tag,
                              onTap: () => _onVideoTap(video, tag),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],

                    // Category chips row
                    SizedBox(
                      height: 40,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: provider.categories.length,
                        itemBuilder: (context, index) {
                          final cat = provider.categories[index];
                          final isSelected =
                              provider.selectedCategory == cat.name;
                          return PressableScale(
                            onTap: () {
                              if (!isSelected) {
                                AnalyticsService.instance.categoryFilter(
                                  cat.name,
                                );
                              }
                              provider.selectCategory(cat.name);
                            },
                            pressedScale: 0.92,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOutCubic,
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                gradient: isSelected
                                    ? AppTheme.goldGradient
                                    : null,
                                color: isSelected
                                    ? null
                                    : Colors.white.withAlpha(12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.transparent
                                      : AppTheme.hairline,
                                  width: 0.8,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: AppTheme.accent.withAlpha(60),
                                          blurRadius: 12,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Text(
                                cat.name,
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.black
                                      : Colors.white70,
                                  fontSize: 12,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 12),
                  ],
                ),
              ),

              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  // Har (_adEvery + 1)-th slot ek ad hai; 0 = koi ad nahi
                  final every = _adEvery;
                  var catIndex = index;
                  if (every > 0) {
                    final slot = every + 1;
                    if (index % slot == every) {
                      return const BannerAdWidget(size: AdSize.mediumRectangle);
                    }
                    catIndex = index - index ~/ slot;
                  }
                  return RepaintBoundary(
                    child: FadeSlideIn(
                      index: catIndex,
                      child: CategoryRow(
                        category: provider.filteredCategories[catIndex],
                        onVideoTap: _onVideoTap,
                      ),
                    ),
                  );
                }, childCount: _itemCount(provider.filteredCategories.length)),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        );
      },
    );
  }
}
