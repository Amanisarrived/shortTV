import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shorttv/services/reminder_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  DateTime at(int day, int hour, [int minute = 0]) =>
      DateTime(2026, 11, day, hour, minute);

  test('needs at least 3 days before guessing a habit', () async {
    await ReminderService.recordOpen(at(1, 21));
    await ReminderService.recordOpen(at(2, 21));
    expect(await ReminderService.usualHour(), isNull);
    await ReminderService.recordOpen(at(3, 21));
    expect(await ReminderService.usualHour(), 21);
  });

  test('only the first open of a day counts', () async {
    await ReminderService.recordOpen(at(1, 9));
    await ReminderService.recordOpen(at(1, 21)); // same day, ignored
    await ReminderService.recordOpen(at(1, 22));
    await ReminderService.recordOpen(at(2, 9));
    await ReminderService.recordOpen(at(3, 9));
    expect(await ReminderService.usualHour(), 9);
  });

  test('picks the most common hour', () async {
    for (final (day, hour) in [(1, 20), (2, 14), (3, 20), (4, 20), (5, 14)]) {
      await ReminderService.recordOpen(at(day, hour));
    }
    expect(await ReminderService.usualHour(), 20);
  });

  test('recent days win a tie', () async {
    // 2 old days at 13, 2 recent days at 19
    for (final (day, hour) in [(1, 13), (2, 13), (9, 19), (10, 19)]) {
      await ReminderService.recordOpen(at(day, hour));
    }
    expect(await ReminderService.usualHour(), 19);
  });

  test('night owls get no reminder (11 PM – 8 AM is quiet)', () async {
    for (final day in [1, 2, 3, 4]) {
      await ReminderService.recordOpen(at(day, 1));
    }
    expect(await ReminderService.usualHour(), isNull);
  });

  test('11 PM habit is moved to 10 PM', () async {
    for (final day in [1, 2, 3]) {
      await ReminderService.recordOpen(at(day, 23));
    }
    expect(await ReminderService.usualHour(), 22);
  });

  test('keeps only the last 14 days', () async {
    for (var day = 1; day <= 10; day++) {
      await ReminderService.recordOpen(at(day, 8)); // old habit
    }
    for (var day = 11; day <= 24; day++) {
      await ReminderService.recordOpen(at(day, 18)); // new habit, 14 days
    }
    expect(await ReminderService.usualHour(), 18);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('reminder_open_days'), isNot(contains('2026-11-01')));
  });
}
