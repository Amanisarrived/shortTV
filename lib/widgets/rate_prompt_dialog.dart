import 'package:flutter/material.dart';
import '../services/app_config.dart';
import '../services/rate_prompt_service.dart';
import '../utils/app_theme.dart';
import 'premium.dart';

/// Panel se text aata hai; khali ho toh yeh defaults.
const _defaultTitle = 'Enjoying ShortTV?';
const _defaultMessage =
    'Rate us on the Play Store — it takes 5 seconds and helps us add more movies.';

Future<void> showRatePromptDialog(BuildContext context) async {
  await RatePromptService.markShown();
  if (!context.mounted) return;

  final rated = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withAlpha(170),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => const _RatePromptCard(),
    transitionBuilder: (_, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.85, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );

  // Bahar tap / back = Later
  if (rated == true) {
    await RatePromptService.rateNow();
  } else {
    await RatePromptService.later();
  }
}

class _RatePromptCard extends StatelessWidget {
  const _RatePromptCard();

  @override
  Widget build(BuildContext context) {
    final title = AppConfig.ratePromptTitle.isEmpty
        ? _defaultTitle
        : AppConfig.ratePromptTitle;
    final message = AppConfig.ratePromptMessage.isEmpty
        ? _defaultMessage
        : AppConfig.ratePromptMessage;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 320,
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 14),
          decoration: BoxDecoration(
            color: AppTheme.cardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.accent.withAlpha(90)),
            boxShadow: [
              BoxShadow(
                color: AppTheme.accent.withAlpha(40),
                blurRadius: 40,
                spreadRadius: -6,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _Stars(),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.grey,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              GoldButton(
                label: 'Rate now',
                icon: Icons.star_rounded,
                onTap: () => Navigator.of(context).pop(true),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(
                  'Later',
                  style: TextStyle(
                    color: AppTheme.grey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paanch gold stars ek-ek karke pop hote hain
class _Stars extends StatefulWidget {
  const _Stars();

  @override
  State<_Stars> createState() => _StarsState();
}

class _StarsState extends State<_Stars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final start = 0.1 + i * 0.12;
        final anim = CurvedAnimation(
          parent: _c,
          curve: Interval(
            start,
            (start + 0.4).clamp(0, 1),
            curve: Curves.easeOutBack,
          ),
        );
        return ScaleTransition(
          scale: anim,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 2),
            child: Icon(Icons.star_rounded, color: AppTheme.accent, size: 34),
          ),
        );
      }),
    );
  }
}
