import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/free_area.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

const _lat0 = 46.77, _lon0 = 23.59;
final _k = math.cos(_lat0 * math.pi / 180);

/// A corner [x] m east and [y] m north of the middle, as [latitude, longitude].
List<double> _ll(double x, double y) => [_lat0 + y / 111195, _lon0 + x / (111195 * _k)];

/// A rectangle from ([x0], [y0]) to ([x1], [y1]), m.
List<List<double>> _rect(double x0, double y0, double x1, double y1) =>
    [_ll(x0, y0), _ll(x1, y0), _ll(x1, y1), _ll(x0, y1)];

/// Answers with a 10 × 6 m house in the middle of a 30 × 20 m plot of the person's own.
HomeAnswers _house() {
  final a = HomeAnswers()
    ..type = BuildingType.house
    ..place = const AssessmentPlace(lat: _lat0, lon: _lon0)
    ..around = [
      {
        'id': 'b1',
        'main': true,
        'kind': 'building',
        'outline': [for (final c in _rect(-5, -3, 5, 3)) [c[1], c[0]]],
      },
    ];
  a.setPlot(_rect(-15, -10, 15, 10));
  return a;
}

void main() {
  group('the free area drawn', () {
    test('a 10 × 8 m part on the plot: 80 m²', () {
      expect(FreeArea.of([_rect(-14, -9, -4, -1)], within: _rect(-15, -10, 15, 10)), closeTo(80, 2));
    });

    test('only the part on the plot counts', () {
      // 10 × 8 m, half of it past the plot's east edge.
      expect(FreeArea.of([_rect(10, -4, 20, 4)], within: _rect(-15, -10, 15, 10)), closeTo(40, 2));
    });

    test('the house is taken off', () {
      // 20 × 10 m round the 10 × 6 m house.
      final area = FreeArea.of([_rect(-10, -5, 10, 5)], within: _rect(-15, -10, 15, 10), out: [_rect(-5, -3, 5, 3)]);
      expect(area, closeTo(200 - 60, 3));
    });

    test('two parts overlapping are counted once', () {
      final area = FreeArea.of([_rect(0, 0, 10, 10), _rect(5, 0, 15, 10)]);
      expect(area, closeTo(150, 3));
    });

    test('nothing drawn, or a part of fewer than three corners: nothing', () {
      expect(FreeArea.of(const []), 0);
      expect(FreeArea.of([
        [_ll(0, 0), _ll(1, 1)],
      ]), 0);
    });
  });

  group('the garden of a house with its plot', () {
    test('the garden is the plot less the house; "all of it" makes that its size', () {
      final a = _house();
      expect(a.gardenFromPlot, isTrue);
      expect(a.plotAreaM2, closeTo(600, 1));
      expect(a.houseFootprintM2, closeTo(60, 1));
      expect(a.gardenM2, closeTo(540, 2));
      a.setGardenFree(GardenFree.all);
      expect(a.sizeOf(Space.garden).exactM2, closeTo(540, 2));
    });

    test('"none": the garden counts as none, and there is no yard to keep free', () {
      final a = _house()..spaces = {Space.garden};
      a.setGardenFree(GardenFree.none);
      expect(a.sizeOf(Space.garden).size, AreaSize.none);
      expect(a.hasYard, isFalse);
    });

    test('a part drawn: its m² on the plot, off the house; clearing it empties the size', () {
      final a = _house()..setGardenFree(GardenFree.part);
      expect(a.sizeOf(Space.garden).exactM2, isNull);
      a.addGardenPart(_rect(-14, -9, -4, -1));
      expect(a.sizeOf(Space.garden).exactM2, closeTo(80, 2));
      expect(jsonDecode(a.gardenPartsGeoJson!)['features'], hasLength(2));
      a.clearGardenParts();
      expect(a.sizeOf(Space.garden).exactM2, isNull);
    });

    test('kept when the assessment is saved and read back', () {
      final a = _house()
        ..setGardenFree(GardenFree.part)
        ..addGardenPart(_rect(-14, -9, -4, -1));
      final b = HomeAnswers.fromJsonForTest(jsonDecode(jsonEncode(a.toJson())) as Map<String, Object?>);
      expect(b.gardenFree, GardenFree.part);
      expect(b.gardenParts, hasLength(1));
      expect(b.gardenParts.first.first[0], closeTo(a.gardenParts.first.first[0], 1e-9));
    });

    test('a flat in a block has no garden from a plot', () {
      final a = _house()..noPlot = true;
      expect(a.gardenFromPlot, isFalse);
    });
  });
}
