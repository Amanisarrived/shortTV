import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/video_model.dart';
import '../providers/video_provider.dart';
import 'app_config.dart';
import 'watch_history_service.dart';

/// "Your usual time" reminder — phone pe schedule hota hai, server nahi.
///
/// Har app open pe: aaj ka pehla-open ghanta yaad rakho, purana reminder
/// cancel, aur KAL ke usual time pe naya schedule. Agar user kal us time se
/// pehle khud aa gaya → phir cancel + aage. Isliye reminder sirf usi din
/// aata hai jab user apne time pe nahi aaya.
class ReminderService {
  static const int _notifId = 7001;
  static const String _openDaysKey = 'reminder_open_days'; // {yyyy-MM-dd: hour}
  static const String _userEnabledKey = 'reminder_user_enabled';
  static const int _historyDays = 14;
  static const int _minDays = 3; // habit samajhne ke liye kam se kam

  static const _channel = AndroidNotificationDetails(
    'shorttv_reminders',
    'Daily reminder',
    channelDescription: 'A reminder at your usual movie time',
    importance: Importance.high,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
  );

  static final _plugin = FlutterLocalNotificationsPlugin(); // singleton
  static bool _tzReady = false;

  // Server jaisa: adult / non-movie cheezein lock screen pe kabhi nahi
  static final _unsafeCategory = RegExp(
    r'18\s*\+|adult|cricket|sport|highlight|news|ipl',
    caseSensitive: false,
  );
  static final _unsafeTitle = RegExp(
    r'\bhot\b|sexy|kiss|\bbold\b|bed\s*scene|romance\s*scene|18\s*\+|adult|'
    r'ullu|uncut|\bnude|seduc|highlights|\binnings\b|\bvs\.?\s|\bt20|\bipl\b',
    caseSensitive: false,
  );

  // ───────────── user switch (Settings) ─────────────

  static Future<bool> isUserEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_userEnabledKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> setUserEnabled(bool on, VideoProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_userEnabledKey, on);
    if (on) {
      await reschedule(provider);
    } else {
      await _cancel();
    }
  }

  // ───────────── app open ─────────────

  /// Home khulne / app wapas aane pe.
  static Future<void> onAppOpen(VideoProvider provider) async {
    try {
      await recordOpen(DateTime.now());
      await reschedule(provider);
    } catch (e) {
      debugPrint('Reminder update failed: $e');
    }
  }

  static Future<void> reschedule(VideoProvider provider) async {
    await _cancel();
    if (!AppConfig.remindersEnabled || !await isUserEnabled()) return;
    if (!await _notificationsAllowed()) return;

    final hour = await usualHour();
    if (hour == null) return; // abhi habit pata nahi

    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, hour);
    await _schedule(tomorrow, provider);
  }

  /// Sirf debug: 1 minute baad wahi reminder — phone pe test karne ke liye.
  static Future<void> scheduleTestInOneMinute(VideoProvider provider) async {
    if (!kDebugMode) return;
    await _cancel();
    await _schedule(DateTime.now().add(const Duration(minutes: 1)), provider);
  }

  // ───────────── habit ─────────────

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<Map<String, int>> _openDays() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(prefs.getString(_openDaysKey) ?? '{}') as Map;
      return raw.map((k, v) => MapEntry('$k', (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  /// Din ka PEHLA open ghanta (din mein 5 baar khole toh bhi ek entry)
  @visibleForTesting
  static Future<void> recordOpen(DateTime now) async {
    final days = await _openDays();
    days.putIfAbsent(_day(now), () => now.hour);
    // Sirf pichhle 14 din
    final keys = days.keys.toList()..sort();
    while (keys.length > _historyDays) {
      days.remove(keys.removeAt(0));
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_openDaysKey, jsonEncode(days));
  }

  /// Sabse aam ghanta (naye din zyada wazan). null = abhi pata nahi / raat.
  static Future<int?> usualHour() async {
    final days = await _openDays();
    if (days.length < _minDays) return null;
    final sorted = days.keys.toList()..sort((a, b) => b.compareTo(a));
    final score = <int, double>{};
    for (var i = 0; i < sorted.length; i++) {
      final h = days[sorted[i]]!;
      score[h] = (score[h] ?? 0) + max(0.3, 1 - i * 0.07);
    }
    final best = score.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    // Raat 11 se subah 8 tak koi notification nahi
    if (best < 8) return null;
    return min(best, 22);
  }

  // ───────────── content ─────────────

  static String _shortTitle(String name) {
    var t = name.split('|').first.trim();
    t = t.replaceFirst(RegExp(r'^\[[^\]]*\]\s*'), '');
    void cut(RegExp re, int minLen) {
      final head = t.split(re).first.trim();
      if (head.length >= minLen) t = head;
    }

    cut(RegExp(r'[(\[]'), 2);
    cut(RegExp(r'\s+[—–-]\s+'), 4);
    cut(RegExp(r'\s+(19|20)\d\d\b'), 2);
    cut(
      RegExp(
        r'\s+(full|hindi\s+dubbed|new\s+south|new\s+releas\w*|official)\b',
        caseSensitive: false,
      ),
      2,
    );
    if (t.length > 40) t = '${t.substring(0, 38).trim()}…';
    return t;
  }

  /// Jo category sabse zyada dekhi, usme se ek nayi (na dekhi) movie
  static Future<({VideoModel movie, String? category})?> _pick(
    VideoProvider provider,
  ) async {
    final cats = provider.categories
        .where((c) => !_unsafeCategory.hasMatch(c.name))
        .toList();
    if (cats.isEmpty) return null;

    final history = await WatchHistoryService.getHistory();
    final seen = history.map((v) => v.id).toSet();
    bool ok(VideoModel m) =>
        !seen.contains(m.id) &&
        !_unsafeTitle.hasMatch(m.name) &&
        _shortTitle(m.name).length >= 2;

    // Dekhi hui movies kis category ki thi
    final counts = <String, int>{};
    for (final c in cats) {
      final n = c.movies.where((m) => seen.contains(m.id)).length;
      if (n > 0) counts[c.name] = n;
    }
    final rand = Random();

    if (counts.isNotEmpty) {
      final topName = counts.entries
          .reduce((a, b) => a.value >= b.value ? a : b)
          .key;
      final top = cats.firstWhere((c) => c.name == topName);
      final pool = top.movies.where(ok).toList()
        ..sort((a, b) => b.id.compareTo(a.id));
      if (pool.isNotEmpty) {
        return (
          movie: pool[rand.nextInt(min(5, pool.length))],
          category: top.name,
        );
      }
    }

    // History nahi / category khatam — nayi safe movie kahin se bhi
    final all = {for (final c in cats) ...c.movies.where(ok)}.toList()
      ..sort((a, b) => b.id.compareTo(a.id));
    if (all.isEmpty) return null;
    return (movie: all[rand.nextInt(min(8, all.length))], category: null);
  }

  static (String, String) _text(String? movie, String? category, int seed) {
    if (movie == null) {
      return ('🍿 Your movie time!', 'New movies are waiting for you on ShortTV');
    }
    final m = '“$movie”';
    final withCategory = [
      ('🍿 Your movie time!', '$m is waiting for you — you love $category'),
      ('👀 Picked for you', 'Love $category? Watch $m now'),
    ];
    final plain = [
      ('🍿 Your movie time!', '$m is waiting for you'),
      ('⏰ Time for a break?', 'Watch $m — just tap to start'),
      ('🎬 Showtime!', '$m is ready to play'),
    ];
    final lines = category != null ? [...withCategory, ...plain] : plain;
    return lines[seed % lines.length];
  }

  // ───────────── scheduling ─────────────

  static Future<bool> _notificationsAllowed() async {
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.areNotificationsEnabled() ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> _cancel() async {
    try {
      await _plugin.cancel(id: _notifId);
    } catch (e) {
      debugPrint('Reminder cancel failed: $e');
    }
  }

  static Future<void> _schedule(DateTime when, VideoProvider provider) async {
    if (!_tzReady) {
      tzdata.initializeTimeZones();
      _tzReady = true;
    }
    final picked = await _pick(provider);
    final name = picked == null ? null : _shortTitle(picked.movie.name);
    final (title, body) = _text(name, picked?.category, when.day);

    final payload = picked == null
        ? null
        : jsonEncode({
            'type': 'reminder',
            '_source': 'local_reminder',
            'movie_id': '${picked.movie.id}',
            'url': picked.movie.url,
            'movie_name': picked.movie.name,
          });

    // Local time ka exact pal UTC mein — tz name ki zaroorat nahi
    final at = tz.TZDateTime.from(when, tz.UTC);
    await _plugin.zonedSchedule(
      id: _notifId,
      title: title,
      body: body,
      scheduledDate: at,
      payload: payload,
      notificationDetails: const NotificationDetails(android: _channel),
      // Exact alarm permission nahi chahiye; 10-15 min late chal jaata hai
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
    debugPrint('Reminder scheduled for $when: $title | $body');
  }
}
