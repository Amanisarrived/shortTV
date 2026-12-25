import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Admin panel (shorttv-admin.web.app) se control hone wali settings.
/// Remote Config mein na ho / galat ho toh yahi defaults — app pehle jaisa chale.
/// Fetch ApiService.getBaseUrl() mein hota hai (splash pe).
class AppConfig {
  static const _defaults = <String, dynamic>{
    'shorts_ad_every': 6,
    'home_ad_every_rows': 3,
    'movie_interstitial_enabled': true,
    'streak_enabled': true,
    'reminders_enabled': true,
    'rate_prompt_enabled': false,
    'rate_prompt_campaign': 0,
    'rate_prompt_min_opens': 3,
    'rate_prompt_title': '',
    'rate_prompt_message': '',
  };

  static FirebaseRemoteConfig get _rc => FirebaseRemoteConfig.instance;

  static Future<void> init() async {
    try {
      await _rc.setDefaults(_defaults);
    } catch (e) {
      debugPrint('AppConfig defaults failed: $e');
    }
  }

  static int _int(String key, int min, int max) {
    try {
      final v = _rc.getInt(key);
      return v.clamp(min, max);
    } catch (_) {
      return _defaults[key] as int;
    }
  }

  /// Har N shorts ke baad full-screen ad. 0 = off.
  static int get shortsAdEvery => _int('shorts_ad_every', 0, 50);

  /// Home pe har N category rows ke baad in-feed ad. 0 = off.
  static int get homeAdEveryRows => _int('home_ad_every_rows', 0, 20);

  /// Movie page khulne pe full-screen ad.
  static bool get movieInterstitialEnabled =>
      _bool('movie_interstitial_enabled', true);

  static bool _bool(String key, bool fallback) {
    try {
      return _rc.getBool(key);
    } catch (_) {
      return fallback;
    }
  }

  static String _string(String key) {
    try {
      return _rc.getString(key).trim();
    } catch (_) {
      return '';
    }
  }

  /// Roz ki streak animation (panel se band ho sakti hai)
  static bool get streakEnabled => _bool('streak_enabled', true);

  /// "Your usual time" reminder — panel kill switch
  static bool get remindersEnabled => _bool('reminders_enabled', true);

  // ── Rate popup (panel: App settings → Rate popup) ──
  static bool get ratePromptEnabled => _bool('rate_prompt_enabled', false);

  /// Panel ka "Show again" isse badhata hai. 0 = kabhi trigger nahi hua.
  static int get ratePromptCampaign => _int('rate_prompt_campaign', 0, 1000000);
  static int get ratePromptMinOpens => _int('rate_prompt_min_opens', 1, 50);

  /// Khali = app ka default text
  static String get ratePromptTitle => _string('rate_prompt_title');
  static String get ratePromptMessage => _string('rate_prompt_message');
}
