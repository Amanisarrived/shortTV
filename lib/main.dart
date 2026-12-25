import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import 'package:shorttv/services/notification_service.dart';
import 'services/app_config.dart';
import 'utils/frame_stats.dart';
import 'services/rate_prompt_service.dart';
import 'firebase_options.dart';
import 'providers/theme_provider.dart';
import 'providers/video_provider.dart';
import 'screens/splash_screen.dart';
import 'services/ad_service.dart';
import 'utils/app_theme.dart';

/// Home ko batata hai jab upar wali screen band hui (streak baad mein dikhane ke liye)
final RouteObserver<ModalRoute<void>> routeObserver =
    RouteObserver<ModalRoute<void>>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Crashlytics — debug mein band, warna testing ke crashes report mein aa jaate
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
    !kDebugMode,
  );
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
  PaintingBinding.instance.imageCache.maximumSize = 100;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 50 * 1024 * 1024;

  // Yeh sab optional hain — fail / hang ho toh bhi app khulni chahiye.
  // (Pehle FCM fail hone pe app logo pe hi atak jaati thi.)
  await _optionalStep(
    'Ads',
    () => MobileAds.instance.initialize(),
    const Duration(seconds: 6),
  );
  await _optionalStep(
    'Ad preload',
    () => AdService.instance.init(),
    const Duration(seconds: 3),
  );
  await _optionalStep(
    'Notifications',
    () => NotificationService.instance.init(),
    const Duration(seconds: 8),
  );
  await AppConfig.init(); // admin panel settings ke defaults
  RatePromptService.recordAppOpen(); // rate popup "N opens ke baad" ke liye

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  FrameStats.start(); // sirf profile build: smoothness logcat pe
  runApp(const MyApp());
}

/// Startup step jo app ko rok na sake: time limit + error pe aage badho
Future<void> _optionalStep(
  String name,
  Future<Object?> Function() step,
  Duration limit,
) async {
  try {
    await step().timeout(limit);
  } catch (e, st) {
    debugPrint('Startup step "$name" skipped: $e');
    FirebaseCrashlytics.instance.recordError(e, st, reason: 'startup:$name');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => VideoProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: 'ShortTV',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            navigatorObservers: [routeObserver],
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}
