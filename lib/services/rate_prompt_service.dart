import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'analytics_service.dart';
import 'app_config.dart';
import 'streak_service.dart';

/// "Rate us" popup — admin panel se control. Rules:
/// - Panel mein off ho ya kabhi trigger na hua ho → nahi
/// - User ne pehle "Rate" dabaya ho → kabhi nahi
/// - Har campaign (panel ka "Show again") pe max 1 baar
/// - Naye users ko nahi — kam se kam N app opens ke baad
class RatePromptService {
  static const String _opensKey = 'app_open_count';
  static const String _seenCampaignKey = 'rate_prompt_seen_campaign';
  static const String _ratedKey = 'rate_prompt_rated';
  static const String _packageId = 'com.aman.shorttv';

  static bool _shownThisSession = false;

  /// App cold start pe ek baar (main.dart).
  static Future<void> recordAppOpen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_opensKey, (prefs.getInt(_opensKey) ?? 0) + 1);
    } catch (e) {
      debugPrint('recordAppOpen failed: $e');
    }
  }

  static Future<bool> shouldShow() async {
    if (_shownThisSession || !AppConfig.ratePromptEnabled) return false;
    // Aaj streak animation dikh chuki / dikhni baaki — do popup ek saath nahi
    if (StreakService.celebratedThisSession || StreakService.pending != null) {
      return false;
    }
    final campaign = AppConfig.ratePromptCampaign;
    if (campaign <= 0) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_ratedKey) ?? false) return false;
      if ((prefs.getInt(_seenCampaignKey) ?? 0) >= campaign) return false;
      return (prefs.getInt(_opensKey) ?? 0) >= AppConfig.ratePromptMinOpens;
    } catch (e) {
      debugPrint('Rate prompt check failed: $e');
      return false;
    }
  }

  /// Dikhate hi mark karo — app beech mein band ho toh bhi dobara na aaye
  static Future<void> markShown() async {
    _shownThisSession = true;
    final campaign = AppConfig.ratePromptCampaign;
    AnalyticsService.instance.ratePrompt('shown', campaign: campaign);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_seenCampaignKey, campaign);
    } catch (_) {}
  }

  static Future<void> later() async {
    AnalyticsService.instance.ratePrompt(
      'later',
      campaign: AppConfig.ratePromptCampaign,
    );
  }

  /// Play Store page kholo. In-App Review API yahan nahi — Google ke rules:
  /// button se review card nahi khulna chahiye (quota ki wajah se kabhi
  /// dikhta hi nahi), isliye seedha store listing.
  static Future<void> rateNow() async {
    AnalyticsService.instance.ratePrompt(
      'rate',
      campaign: AppConfig.ratePromptCampaign,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_ratedKey, true);
    } catch (_) {}

    final market = Uri.parse('market://details?id=$_packageId');
    final web = Uri.parse(
      'https://play.google.com/store/apps/details?id=$_packageId',
    );
    try {
      if (await launchUrl(market, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Play Store app nahi hai — browser
    }
    try {
      await launchUrl(web, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Could not open Play Store: $e');
    }
  }
}
