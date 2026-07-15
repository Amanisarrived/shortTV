import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static const Color primaryBg = Color(0xFF0A0A0A);
  static const Color cardBg = Color(0xFF141414);
  static const Color accent = Color(0xFFE50914);
  static const Color white = Colors.white;
  static const Color grey = Color(0xFF9E9E9E);

  // Light theme colors
  static const Color lightBg = Color(0xFFF5F5F5);
  static const Color lightCardBg = Colors.white;
  static const Color lightText = Color(0xFF1A1A1A);
  static const Color lightGrey = Color(0xFF757575);

  static ThemeData darkTheme = ThemeData.dark().copyWith(
    scaffoldBackgroundColor: primaryBg,
    primaryColor: accent,
    colorScheme: const ColorScheme.dark(primary: accent, surface: cardBg),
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

extension ThemeExtension on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get bgColor => isDark ? AppTheme.primaryBg : AppTheme.lightBg;
  Color get cardColor => isDark ? AppTheme.cardBg : AppTheme.lightCardBg;
  Color get textColor => isDark ? AppTheme.white : AppTheme.lightText;
  Color get subTextColor => isDark ? AppTheme.grey : AppTheme.lightGrey;
}
