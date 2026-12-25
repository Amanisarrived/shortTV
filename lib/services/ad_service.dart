import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'analytics_service.dart';

class AdService {
  static AdService instance = AdService._();
  AdService._();

  static const String _productionRewardedAdUnitId =
      'ca-app-pub-2590111716650280/7114180593';
  static const String _testRewardedAdUnitId =
      'ca-app-pub-3940256099942544/5224354917';
  static const String _productionInterstitialAdUnitId =
      'ca-app-pub-2590111716650280/6657567407';
  static const String _testInterstitialAdUnitId =
      'ca-app-pub-3940256099942544/1033173712';

  InterstitialAd? _interstitialAd;
  RewardedAd? _rewardedAd;
  bool _adLoaded = false;
  bool _rewardedAdLoaded = false;

  Future<void> init() async {
    loadAd();
    loadRewardedAd();
  }

  void loadAd() {
    InterstitialAd.load(
      // Release mein hi asli ads (debug/profile = test ads)
      adUnitId: kReleaseMode
          ? _productionInterstitialAdUnitId
          : _testInterstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
          _adLoaded = true;
        },
        onAdFailedToLoad: (error) => _adLoaded = false,
      ),
    );
  }

  String get rewardedAdUnitId =>
      kReleaseMode ? _productionRewardedAdUnitId : _testRewardedAdUnitId;

  void loadRewardedAd() {
    RewardedAd.load(
      adUnitId: rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          debugPrint('Rewarded ad loaded successfully.');
          _rewardedAd = ad;
          _rewardedAdLoaded = true;
        },
        onAdFailedToLoad: (error) {
          debugPrint('Rewarded ad failed to load: $error');
          _rewardedAdLoaded = false;
        },
      ),
    );
  }

  Future<void> showAd({String placement = 'unknown'}) async {
    if (_adLoaded && _interstitialAd != null) {
      AnalyticsService.instance.interstitialShown(placement: placement);
      final completer = Completer<void>();
      _interstitialAd!.fullScreenContentCallback = FullScreenContentCallback(
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          _interstitialAd = null;
          _adLoaded = false;
          loadAd();
          completer.complete();
        },
        onAdFailedToShowFullScreenContent: (ad, error) {
          ad.dispose();
          _interstitialAd = null;
          _adLoaded = false;
          loadAd();
          completer.complete();
        },
      );
      await _interstitialAd!.show();
      await completer.future;
    }
  }

  Future<bool> showRewardedAd() async {
    if (!_rewardedAdLoaded || _rewardedAd == null) {
      loadRewardedAd();
      return false;
    }

    final completer = Completer<bool>();
    bool rewarded = false;

    _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        debugPrint('Rewarded ad dismissed.');
        ad.dispose();
        _rewardedAd = null;
        _rewardedAdLoaded = false;
        loadRewardedAd();
        completer.complete(rewarded);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Rewarded ad failed to show: $error');
        ad.dispose();
        _rewardedAd = null;
        _rewardedAdLoaded = false;
        loadRewardedAd();
        completer.complete(false);
      },
    );

    await _rewardedAd!.show(
      onUserEarnedReward: (ad, reward) {
        rewarded = true;
      },
    );

    return completer.future;
  }

  bool get isAdLoaded => _adLoaded;
  bool get isRewardedAdLoaded => _rewardedAdLoaded;
}
