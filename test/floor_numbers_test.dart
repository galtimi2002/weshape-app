import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/floor_numbers.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

void main() {
  test('most of Europe: ground floor 0, nothing left out', () {
    final n = FloorNumbering.of('RO');
    expect(n.isPlain, isTrue);
    expect(n.realOf(15), 15);
    expect(n.labelOf(15), 15);
  });

  test('unknown country counts plainly', () {
    expect(FloorNumbering.of(null).isPlain, isTrue);
  });

  test('China: ground floor 1, 4, 13, 14, 24 … left out', () {
    final n = FloorNumbering.of('cn');
    expect(n.groundIsOne, isTrue);
    expect(n.skippedUpTo(25), [4, 13, 14, 24]);
    // Lift button 15: floors 2, 3, 5 … 12, 15 above the ground floor = 11 levels.
    expect(n.realOf(15), 11);
    expect(n.labelOf(11), 15);
    expect(n.realOf(1), 0);
    expect(n.labelOf(0), 1);
  });

  test('USA: ground floor 1, 13 left out', () {
    final n = FloorNumbering.of('US');
    expect(n.realOf(15), 13);
    expect(n.labelOf(12), 14);
    expect(n.skippedUpTo(20), [13]);
  });

  test('Russia: ground floor 1, nothing left out', () {
    final n = FloorNumbering.of('RU');
    expect(n.realOf(9), 8);
    expect(n.skippedUpTo(30), isEmpty);
  });

  test('label and real level round-trip', () {
    for (final c in ['CN', 'US', 'MY', 'HU', 'FI']) {
      final n = FloorNumbering.of(c);
      for (var r = 0; r < 60; r++) {
        expect(n.realOf(n.labelOf(r)), r, reason: '$c $r');
        expect(n.skipped(n.labelOf(r)), isFalse);
      }
    }
  });

  test('a place keeps its country through JSON', () {
    const place = AssessmentPlace(lat: 39.9, lon: 116.4, title: 'Beijing', country: 'CN');
    final back = AssessmentPlace.fromJson(place.toJson())!;
    expect(back.country, 'CN');
    expect(const AssessmentPlace(lat: 1, lon: 2).withCountry('US').country, 'US');
  });
}
