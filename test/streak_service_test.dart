import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shorttv/services/streak_service.dart';

/// Ek din ka open simulate karo aur us din ka result lo (null = kuch nahi dikhega)
Future<StreakResult?> openOn(DateTime day) async {
  await StreakService.recordToday(now: day);
  final r = StreakService.pending;
  StreakService.markCelebrated(); // agle din ke liye saaf
  return r;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  // 2026-11-09 Monday — ek hi hafte mein rakhne ke liye
  DateTime d(int day, [int hour = 10]) => DateTime(2026, 11, day, hour);

  test('first ever open starts a 1-day streak', () async {
    final r = await openOn(d(9));
    expect(r!.kind, StreakKind.first);
    expect(r.streak, 1);
  });

  test('opening again the same day shows nothing and does not count', () async {
    await openOn(d(9, 9));
    expect(await openOn(d(9, 23)), isNull);
    final next = await openOn(d(10));
    expect(next!.streak, 2); // 1 se 2, beech wala open gina nahi
  });

  test('next day continues and flips from previous', () async {
    await openOn(d(9));
    final r = await openOn(d(10, 0)); // aadhi raat ke baad bhi agla din
    expect(r!.kind, StreakKind.continued);
    expect(r.previous, 1);
    expect(r.streak, 2);
  });

  test('one missed day uses the weekly freeze, only once per week', () async {
    await openOn(d(9));
    final saved = await openOn(d(11)); // 10 miss
    expect(saved!.kind, StreakKind.saved);
    expect(saved.streak, 2);

    final again = await openOn(d(13)); // 12 miss — freeze is hafte use ho chuka
    expect(again!.kind, StreakKind.restarted);
    expect(again.streak, 1);
    expect(again.previous, 2);
    expect(again.best, 2);
  });

  test('freeze comes back the next week', () async {
    await openOn(d(9));
    expect((await openOn(d(11)))!.kind, StreakKind.saved); // week 1 freeze
    for (var day = 12; day <= 16; day++) {
      await openOn(d(day));
    }
    final r = await openOn(d(18)); // 17 miss, naya hafta (Mon 16 se)
    expect(r!.kind, StreakKind.saved);
  });

  test('two or more missed days restart but keep best', () async {
    for (var day = 1; day <= 5; day++) {
      await openOn(d(day));
    }
    final r = await openOn(d(9)); // 6,7,8 miss
    expect(r!.kind, StreakKind.restarted);
    expect(r.streak, 1);
    expect(r.previous, 5);
    expect(r.best, 5);
  });

  test('phone clock moved backwards changes nothing', () async {
    await openOn(d(9));
    await openOn(d(10));
    expect(await openOn(d(8)), isNull);
    final r = await openOn(d(11));
    expect(r!.streak, 3);
  });

  test('day 7 is a milestone, day 6 is not', () async {
    StreakResult? r;
    for (var day = 1; day <= 7; day++) {
      r = await openOn(d(day));
      if (day == 6) expect(r!.isMilestone, isFalse);
    }
    expect(r!.streak, 7);
    expect(r.isMilestone, isTrue);
  });

  test('month boundary counts as consecutive days', () async {
    await StreakService.recordToday(now: DateTime(2026, 10, 31, 22));
    StreakService.markCelebrated();
    final r = await openOn(DateTime(2026, 11, 1, 8));
    expect(r!.kind, StreakKind.continued);
    expect(r.streak, 2);
  });
}
