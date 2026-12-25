import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import '../models/video_model.dart';

/// Saare Firebase Analytics events ek jagah — naam/params consistent rahein.
/// Console: Analytics → Realtime / Events. Debug: DebugView.
class AnalyticsService {
  static final AnalyticsService instance = AnalyticsService._();
  AnalyticsService._();

  final FirebaseAnalytics _fa = FirebaseAnalytics.instance;

  Future<void> _log(String name, [Map<String, Object>? params]) async {
    try {
      await _fa.logEvent(name: name, parameters: params);
    } catch (e) {
      // Analytics kabhi app crash na kare
      debugPrint('Analytics $name failed: $e');
    }
  }

  Map<String, Object> _video(VideoModel v) => {
    'video_id': v.id,
    // GA4 param values max 100 chars
    'video_name': v.name.trim().length > 100
        ? v.name.trim().substring(0, 100)
        : v.name.trim(),
  };

  // ── Screens ──
  Future<void> screen(String name) async {
    try {
      await _fa.logScreenView(screenName: name, screenClass: name);
    } catch (e) {
      debugPrint('Analytics screen $name failed: $e');
    }
  }

  // ── Movies ──
  Future<void> movieOpened(VideoModel v, {required String source}) =>
      _log('movie_open', {..._video(v), 'source': source});

  Future<void> moviePlayStarted(VideoModel v) => _log('movie_play', _video(v));

  // ── Shorts ──
  Future<void> shortViewed(VideoModel v, {required int position}) =>
      _log('short_view', {..._video(v), 'position': position});

  Future<void> shortLiked(VideoModel v, {required bool viaDoubleTap}) => _log(
    'short_like',
    {..._video(v), 'method': viaDoubleTap ? 'double_tap' : 'button'},
  );

  Future<void> shortSkippedBroken(VideoModel v) =>
      _log('short_unavailable', _video(v));

  // ── Engagement ──
  Future<void> favouriteToggled(VideoModel v, {required bool added}) =>
      _log(added ? 'favourite_add' : 'favourite_remove', _video(v));

  Future<void> shared(VideoModel v, {required String from}) async {
    try {
      await _fa.logShare(
        contentType: from,
        itemId: '${v.id}',
        method: 'system_share',
      );
    } catch (e) {
      debugPrint('Analytics share failed: $e');
    }
  }

  Future<void> search(String term) async {
    try {
      await _fa.logSearch(searchTerm: term);
    } catch (e) {
      debugPrint('Analytics search failed: $e');
    }
  }

  Future<void> categoryFilter(String name) =>
      _log('category_filter', {'category': name});

  Future<void> openOnYoutube(VideoModel v) => _log('open_youtube', _video(v));

  // ── Ads ──
  Future<void> interstitialShown({required String placement}) =>
      _log('ad_interstitial_shown', {'placement': placement});

  Future<void> rewardedResult({required bool rewarded}) =>
      _log('ad_rewarded_result', {'rewarded': rewarded ? 1 : 0});

  // ── Streak ──
  Future<void> streak(String kind, int days) =>
      _log('streak', {'kind': kind, 'days': days});

  // ── Rate popup ──
  Future<void> ratePrompt(String action, {required int campaign}) =>
      _log('rate_prompt', {'action': action, 'campaign': campaign});

  // ── Notifications ──
  Future<void> notificationOpened({
    required String type,
    required int? movieId,
    required String source,
  }) => _log('notification_tap', {
    'type': type,
    'source': source,
    if (movieId != null) 'video_id': movieId,
  });

  Future<void> notificationPermission({required bool granted}) =>
      _log('notification_permission', {'granted': granted ? 1 : 0});
}
