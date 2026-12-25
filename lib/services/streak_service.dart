import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'analytics_service.dart';
import 'app_config.dart';

enum StreakKind {
  /// Pehli baar app khola
  first,

  /// Kal bhi aaya tha — streak +1
  continued,

  /// Ek din miss hua, hafte ka free Freeze laga
  saved,

  /// 2+ din miss — phir se 1 se
  restarted,
}

class StreakResult {
  final StreakKind kind;
  final int streak;
  final int previous; // pehle kitni thi (count-up animation / restart msg)
  final int best;

  const StreakResult({
    required this.kind,
    required this.streak,
    required this.previous,
    required this.best,
  });

  bool get isMilestone =>
      const {3, 7, 14, 21, 30, 50, 75, 100}.contains(streak) ||
      (streak > 100 && streak % 50 == 0);
}

/// Roz ki streak — DIN count hote hain, app opens nahi (5 baar kholne se
/// 5 din nahi bante). Sab phone pe hi (SharedPreferences).
class StreakService {
  static const _lastDayKey = 'streak_last_day'; // yyyy-MM-dd
  static const _countKey = 'streak_count';
  static const _bestKey = 'streak_best';
  static const _freezeWeekKey = 'streak_freeze_week';

  static StreakResult? _pending;
  static bool _celebratedThisSession = false;

  /// Aaj ka celebration jo abhi dikhana baaki hai
  static StreakResult? get pending => _pending;
  static bool get celebratedThisSession => _celebratedThisSession;

  static void markCelebrated() {
    _pending = null;
    _celebratedThisSession = true;
  }

  // UTC date — DST/time-of-day se din ka hisaab na bigde
  static DateTime _dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  // Monday se shuru hone wale hafte — Freeze hafte mein ek
  static int _weekNumber(DateTime d) =>
      d.difference(DateTime.utc(2024, 1, 1)).inDays ~/ 7;

  /// Home khulne pe. Aaj pehli baar hai toh streak update + celebration pending.
  static Future<void> recordToday({DateTime? now}) async {
    if (!AppConfig.streakEnabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = _dateOnly(now ?? DateTime.now());
      final count = prefs.getInt(_countKey) ?? 0;
      final best = prefs.getInt(_bestKey) ?? 0;
      final lastRaw = prefs.getString(_lastDayKey);
      final last = lastRaw == null
          ? null
          : DateTime.tryParse('${lastRaw}T00:00:00Z');

      StreakKind kind;
      int streak;
      if (last == null || count <= 0) {
        kind = StreakKind.first;
        streak = 1;
      } else {
        final gap = today.difference(last).inDays;
        // Aaj pehle hi gin liya, ya phone ki ghadi peeche ki — kuch mat karo
        if (gap <= 0) return;
        if (gap == 1) {
          kind = StreakKind.continued;
          streak = count + 1;
        } else if (gap == 2 &&
            prefs.getInt(_freezeWeekKey) != _weekNumber(today)) {
          kind = StreakKind.saved;
          streak = count + 1;
          await prefs.setInt(_freezeWeekKey, _weekNumber(today));
        } else {
          kind = StreakKind.restarted;
          streak = 1;
        }
      }

      final newBest = max(best, streak);
      await prefs.setString(_lastDayKey, _fmt(today));
      await prefs.setInt(_countKey, streak);
      await prefs.setInt(_bestKey, newBest);

      _pending = StreakResult(
        kind: kind,
        streak: streak,
        previous: count,
        best: newBest,
      );
    } catch (e) {
      debugPrint('Streak update failed: $e');
      return;
    }
    // Analytics alag — wo fail ho toh streak pe asar na pade
    try {
      final r = _pending;
      if (r != null) AnalyticsService.instance.streak(r.kind.name, r.streak);
    } catch (e) {
      debugPrint('Streak analytics skipped: $e');
    }
  }
}
