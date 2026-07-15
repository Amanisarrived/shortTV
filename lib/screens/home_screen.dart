import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/video_provider.dart';
import '../models/video_model.dart';
import '../services/connectivity_service.dart';
import '../services/watch_history_service.dart';
import '../utils/app_theme.dart';
import '../widgets/top_nav_bar.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/banner_widget.dart';
import '../widgets/category_row.dart';
import '../widgets/shimmer_loader.dart';
import '../widgets/no_internet_widget.dart';
import '../widgets/video_card.dart';
import 'favourites_screen.dart';
import 'settings_screen.dart';
import 'video_info_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: AppTheme.primaryBg,
      body: IndexedStack(
        index: _currentIndex,
        children: const [_HomeContent(), FavouritesScreen(), SettingsScreen()],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BottomNavBar(
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
          ),
        ],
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

  void _onVideoTap(VideoModel video) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => VideoInfoScreen(video: video)),
    ).then((_) => _loadHistory());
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
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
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
                            const Text(
                              'Continue Watching',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: 180,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _watchHistory.length,
                          itemBuilder: (context, index) {
                            return VideoCard(
                              video: _watchHistory[index],
                              onTap: () => _onVideoTap(_watchHistory[index]),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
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
                          return GestureDetector(
                            onTap: () => provider.selectCategory(cat.name),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppTheme.accent
                                    : Colors.white.withAlpha(15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? AppTheme.accent
                                      : Colors.white.withAlpha(30),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                cat.name,
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white70,
                                  fontSize: 12,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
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
                  return RepaintBoundary(
                    child: CategoryRow(
                      category: provider.filteredCategories[index],
                      onVideoTap: _onVideoTap,
                    ),
                  );
                }, childCount: provider.filteredCategories.length),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        );
      },
    );
  }
}
