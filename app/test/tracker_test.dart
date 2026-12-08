// Money, habits and focus that Yura keeps for Hiro.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yura/core/tracker.dart';
import 'package:yura/core/util.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('amounts are understood and shown in Ngultrum', () {
    expect(parseAmount('350'), 350);
    expect(parseAmount('Nu 1,200'), 1200);
    expect(parseAmount('1.5k'), 1500);
    expect(parseAmount('nothing'), isNull);
    expect(nu(1200), 'Nu 1,200');
    expect(nu(12.5), 'Nu 12.50');
  });

  test('spending adds up by category and can be undone', () async {
    final t = Tracker();
    await t.spend(350, 'Food', 'lunch');
    await t.spend(1200, 'transport', 'petrol');
    await t.spend(150, 'food', 'tea');
    final month = DateTime(DateTime.now().year, DateTime.now().month);
    expect(t.spentSince(month), 1700);
    expect(t.byCategory(month).keys.first, 'transport');
    expect(t.byCategory(month)['food'], 500);
    await t.removeLastSpend();
    expect(t.spentSince(month), 1550);
    final again = Tracker();
    await again.load();
    expect(again.spends.length, 2);
  });

  test('habit streaks count days in a row', () async {
    final t = Tracker();
    final today = DateTime.now();
    for (var i = 3; i >= 1; i--) {
      await t.habitDone('Water', today.subtract(Duration(days: i)));
    }
    expect(t.streak('water'), 3); // not done yet today: yesterday's streak still counts
    await t.habitDone('water');
    expect(t.streak('water'), 4);
    expect(t.summary(), contains('water: done today, streak 4 days'));
    expect(dayKey(today), isNotEmpty);
  });

  test('focus sessions are logged', () async {
    final t = Tracker();
    t.startFocus(25, 'Yura app');
    expect(t.focusing, isTrue);
    expect(t.summary(), contains('focus session on "Yura app"'));
    t.session = (project: 'Yura app', minutes: 25, start: DateTime.now().subtract(const Duration(minutes: 30)));
    expect(t.focusFinished, isTrue);
    final log = await t.endFocus();
    expect(log!.minutes, 25);
    expect(t.focusSince(DateTime.now().subtract(const Duration(days: 1)))['Yura app'], 25);
  });
}
