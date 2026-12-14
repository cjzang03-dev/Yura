import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:yura/core/her_day.dart';

void main() {
  test('her own day: something fitting the hours he was away', () {
    final now = DateTime(2026, 12, 14, 18);
    expect(whatIDid(const Duration(minutes: 30), now), isNull); // not gone long
    final did = whatIDid(const Duration(hours: 4), now, rng: Random(1))!; // away 14:00–18:00
    expect(dayThings(16), contains(did));
    expect(dayThings(2), isNotEmpty);
  });
}
