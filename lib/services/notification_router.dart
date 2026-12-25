import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/video_provider.dart';
import '../screens/video_info_screen.dart';
import '../utils/app_theme.dart';
import '../utils/snackbar_utils.dart';
import 'analytics_service.dart';

/// Notification ke data se sahi screen kholo.
/// `new_movie` → us movie ka detail page. `new_movies` (summary) → Home hi.
/// [context] HomeScreen ka hona chahiye (root navigator).
Future<void> openNotificationTarget(
  BuildContext context,
  Map<String, String> data,
) async {
  final id = int.tryParse(data['movie_id'] ?? '');
  AnalyticsService.instance.notificationOpened(
    type: data['type'] ?? 'unknown',
    movieId: id,
    source: data['_source'] ?? 'push',
  );
  if (id == null) return; // summary push — Home pe hi rehna theek hai

  final provider = context.read<VideoProvider>();
  final navigator = Navigator.of(context);

  // Movie local mein mil gayi toh turant khulti hai; server lagna pade tab
  // hi loader dikhao, warna ek flash dikhta hai
  var loaderShown = false;
  final loaderTimer = Timer(const Duration(milliseconds: 300), () {
    if (!context.mounted) return;
    loaderShown = true;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator(color: AppTheme.accent)),
      ),
    );
  });

  final video = await provider.findMovie(
    id,
    fallbackName: data['movie_name'],
    fallbackUrl: data['url'],
  );

  loaderTimer.cancel();
  if (loaderShown && navigator.mounted) navigator.pop();
  if (!context.mounted) return;

  if (video == null) {
    SnackbarUtils.show(
      context,
      message: 'This movie is no longer available',
      isError: true,
    );
    return;
  }

  navigator.push(
    MaterialPageRoute(
      builder: (_) => VideoInfoScreen(video: video, source: 'notification'),
    ),
  );
}
