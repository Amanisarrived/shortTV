import 'package:flutter/material.dart';
import '../services/ad_service.dart';
import '../services/analytics_service.dart';
import '../utils/app_theme.dart';
import '../utils/snackbar_utils.dart';

class WatchOptionsDialog extends StatefulWidget {
  final VoidCallback onContinue;

  const WatchOptionsDialog({super.key, required this.onContinue});

  @override
  State<WatchOptionsDialog> createState() => _WatchOptionsDialogState();
}

class _WatchOptionsDialogState extends State<WatchOptionsDialog> {
  bool _isLoading = false;
  bool _adWatched = false;

  Future<void> _watchAd() async {
    setState(() => _isLoading = true);

    // Agar ad loaded nahi hai toh load karo aur wait karo
    if (!AdService.instance.isRewardedAdLoaded) {
      AdService.instance.loadRewardedAd();

      // Give the ad a bit more time to load before giving up.
      int waited = 0;
      while (!AdService.instance.isRewardedAdLoaded && waited < 8000) {
        await Future.delayed(const Duration(milliseconds: 500));
        waited += 500;
      }
    }

    if (!mounted) return;

    // Ab bhi loaded nahi toh error dikhao
    if (!AdService.instance.isRewardedAdLoaded) {
      setState(() => _isLoading = false);
      SnackbarUtils.show(
        context,
        message:
            'Rewarded ad is not ready right now. Please try again in a moment.',
        isError: true,
      );
      return;
    }

    final rewarded = await AdService.instance.showRewardedAd();
    AnalyticsService.instance.rewardedResult(rewarded: rewarded);
    if (!mounted) return;

    if (rewarded) {
      setState(() {
        _isLoading = false;
        _adWatched = true;
      });
    } else {
      setState(() => _isLoading = false);
      SnackbarUtils.show(
        context,
        message: 'Rewarded ad could not be shown. Please try again.',
        isError: true,
      );
    }
  }

  void _playNow() {
    Navigator.pop(context);
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppTheme.cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withAlpha(20), width: 0.8),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(200),
              blurRadius: 30,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Logo
            RichText(
              text: const TextSpan(
                children: [
                  TextSpan(
                    text: 'Short',
                    style: TextStyle(
                      color: AppTheme.accent,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  TextSpan(
                    text: 'TV',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),

            Text(
              _adWatched
                  ? 'You\'re all set! Enjoy the film 🎬'
                  : 'Watch a short ad to continue',
              style: TextStyle(
                color: Colors.white.withAlpha(150),
                fontSize: 13,
              ),
            ),

            const SizedBox(height: 24),

            // Watch Ad button — ad nahi dekhi toh dikhao
            if (!_adWatched)
              GestureDetector(
                onTap: _isLoading ? null : _watchAd,
                child: AnimatedOpacity(
                  opacity: _isLoading ? 0.5 : 1.0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(10),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.play_circle_outline_rounded,
                            color: Colors.black,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Watch Ad to Continue',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Short ad — then enjoy your film!',
                                style: TextStyle(
                                  color: Colors.black54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          color: Colors.black54,
                          size: 14,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Play Now button — ad dekh li toh dikhao
            if (_adWatched)
              GestureDetector(
                onTap: _playNow,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.accent, AppTheme.accentDeep],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accent.withAlpha(80),
                        blurRadius: 12,
                        spreadRadius: 0,
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Play Now',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 16),

            if (_isLoading)
              const CircularProgressIndicator(color: AppTheme.accent),
          ],
        ),
      ),
    );
  }
}
