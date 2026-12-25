import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // Cinematic dark + gold palette
  static const Color primaryBg = Color(0xFF07070A);
  static const Color cardBg = Color(0xFF131318);
  static const Color surfaceHigh = Color(0xFF1C1C23);
  static const Color accent = Color(0xFFD4AF37); // gold
  static const Color accentLight = Color(0xFFF3D98B);
  static const Color accentDeep = Color(0xFF9C7A1C);
  static const Color white = Colors.white;
  static const Color grey = Color(0xFF9A9AA5);
  static const Color hairline = Color(0x1FFFFFFF);

  static const LinearGradient goldGradient = LinearGradient(
    colors: [accentLight, accent, accentDeep],
    stops: [0.0, 0.55, 1.0],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Light theme colors
  static const Color lightBg = Color(0xFFF5F5F5);
  static const Color lightCardBg = Colors.white;
  static const Color lightText = Color(0xFF1A1A1A);
  static const Color lightGrey = Color(0xFF757575);

  static const _pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: CinematicPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    },
  );

  static ThemeData darkTheme = ThemeData.dark().copyWith(
    scaffoldBackgroundColor: primaryBg,
    primaryColor: accent,
    pageTransitionsTheme: _pageTransitions,
    splashFactory: InkSparkle.splashFactory,
    colorScheme: const ColorScheme.dark(
      primary: accent,
      secondary: accentLight,
      surface: cardBg,
      onPrimary: Colors.black,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: accent),
    textTheme: GoogleFonts.montserratTextTheme(
      const TextTheme(
        headlineLarge: TextStyle(
          color: white,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
        headlineMedium: TextStyle(
          color: white,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        bodyLarge: TextStyle(color: white, fontSize: 16),
        bodyMedium: TextStyle(color: grey, fontSize: 14),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: primaryBg,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: GoogleFonts.montserrat(
        color: white,
        fontSize: 20,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.5,
      ),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: cardBg,
      selectedItemColor: accent,
      unselectedItemColor: grey,
    ),
  );

  static ThemeData lightTheme = ThemeData.light().copyWith(
    scaffoldBackgroundColor: lightBg,
    primaryColor: accent,
    pageTransitionsTheme: _pageTransitions,
    colorScheme: const ColorScheme.light(primary: accent, surface: lightCardBg),
    textTheme: GoogleFonts.montserratTextTheme(
      const TextTheme(
        headlineLarge: TextStyle(
          color: lightText,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
        headlineMedium: TextStyle(
          color: lightText,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        bodyLarge: TextStyle(color: lightText, fontSize: 16),
        bodyMedium: TextStyle(color: lightGrey, fontSize: 14),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: lightCardBg,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: GoogleFonts.montserrat(
        color: lightText,
        fontSize: 20,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.5,
      ),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: lightCardBg,
      selectedItemColor: accent,
      unselectedItemColor: lightGrey,
    ),
  );
}

/// Har MaterialPageRoute pe smooth fade + slight rise + scale transition.
class CinematicPageTransitionsBuilder extends PageTransitionsBuilder {
  const CinematicPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final enter = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final exit = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
    );

    return FadeTransition(
      opacity: enter,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(enter),
        child: ScaleTransition(
          // Peeche wali screen thoda andar jaati hai
          scale: Tween(begin: 1.0, end: 0.96).animate(exit),
          child: child,
        ),
      ),
    );
  }
}

extension ThemeExtension on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get bgColor => isDark ? AppTheme.primaryBg : AppTheme.lightBg;
  Color get cardColor => isDark ? AppTheme.cardBg : AppTheme.lightCardBg;
  Color get textColor => isDark ? AppTheme.white : AppTheme.lightText;
  Color get subTextColor => isDark ? AppTheme.grey : AppTheme.lightGrey;
}
