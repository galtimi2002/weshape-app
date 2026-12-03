import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';
import 'package:weshape_app/features/assessment/roof_summary.dart';

/// A corner [x] m east and [y] m north of a point at [lat], as [lon, lat].
List<double> _at(double x, double y, {double lat = 46.77, double lon = 23.59}) =>
    [lon + x / (111195 * math.cos(lat * math.pi / 180)), lat + y / 111195];

List<List<double>> _box(double w, double d, {double lat = 46.77}) =>
    [_at(-w / 2, -d / 2, lat: lat), _at(w / 2, -d / 2, lat: lat), _at(w / 2, d / 2, lat: lat), _at(-w / 2, d / 2, lat: lat)];

void main() {
  test('a 10 × 6 m house, 35° gable, ridge east–west: the south half, less the 0.5 m edges', () {
    final s = RoofSummary.work(_box(10, 6), RoofShape.gable, 35, const [], latitude: 46.77)!;
    expect(s.footprintM2, closeTo(60, 0.5));
    expect(RoofSummary.wayIndex(s.ridgeDeg!) % 4, 2); // east–west
    expect(RoofSummary.wayIndex(s.azimuthDeg!), 4); // south
    // 10 m long, 3 ÷ cos 35° = 3.66 m deep; 0.5 m off each edge: 9 × 2.66.
    expect(s.usableM2, closeTo(9 * (3 / math.cos(35 * math.pi / 180) - 1), 0.3));
    expect(s.planes, 1);
  });

  test('a roof window on the south half takes 3.0 × 2.8 m with the 1 m round it', () {
    final bare = RoofSummary.work(_box(10, 6), RoofShape.gable, 35, const [], latitude: 46.77)!;
    final withWindow = RoofSummary.work(_box(10, 6), RoofShape.gable, 35, const [('skylight', 0, -1.5)], latitude: 46.77)!;
    expect(bare.usableM2 - withWindow.usableM2, closeTo(8.4, 0.01));
  });

  test('ridge north–south: both halves face east and west, and they go together', () {
    final s = RoofSummary.work(_box(6, 10), RoofShape.gable, 35, const [], latitude: 46.77)!;
    expect(RoofSummary.wayIndex(s.azimuthDeg!) % 4, 2);
    expect(s.planes, 2);
    expect(RoofSummary.wayIndex(s.otherAzimuthDeg!), (RoofSummary.wayIndex(s.azimuthDeg!) + 4) % 8);
  });

  test('in the southern hemisphere the half facing north is used', () {
    final s = RoofSummary.work(_box(10, 6, lat: -33.9), RoofShape.gable, 35, const [], latitude: -33.9)!;
    expect(RoofSummary.wayIndex(s.azimuthDeg!), 0);
  });

  test('a gambrel roof: panels on the upper 30° slope only, the same as the backend works out', () {
    final s = RoofSummary.work(_box(10, 6), RoofShape.gambrel, 35, const [], latitude: 46.77)!;
    expect(RoofSummary.wayIndex(s.azimuthDeg!), 4);
    final slope = 1 / math.cos(30 * math.pi / 180);
    const upper = 3 * 0.6;
    expect(s.usableM2, closeTo(30 * 0.6 * slope * RoofSummary.edgeShare(10, upper * slope), 0.3));
  });

  test('a Dutch gable has larger sides than a hipped roof', () {
    final d = RoofSummary.work(_box(10, 6), RoofShape.dutchGable, 35, const [], latitude: 46.77)!;
    final h = RoofSummary.work(_box(10, 6), RoofShape.hip, 35, const [], latitude: 46.77)!;
    expect(d.usableM2, greaterThan(h.usableM2));
    expect(RoofSummary.wayIndex(d.azimuthDeg!), 4);
  });

  test('a flat roof: one plane, facing nowhere', () {
    final s = RoofSummary.work(_box(10, 6), RoofShape.flat, 35, const [], latitude: 46.77)!;
    expect(s.azimuthDeg, isNull);
    expect(s.ridgeDeg, isNull);
    expect(s.usableM2, closeTo(9 * 5, 0.5));
  });

  test('a hipped roof, ridge east–west: only the south side is used, the ends and the north side are not', () {
    final s = RoofSummary.work(_box(10, 6), RoofShape.hip, 45, const [], latitude: 46.77)!;
    expect(RoofSummary.wayIndex(s.azimuthDeg!), 4);
    expect(s.planes, 1);
    expect(s.otherAzimuthDeg, isNull);
    // The side: (60 − 2 × 9) ÷ 2 of plan, on the slope, less the 0.5 m edges.
    final slope = 1 / math.cos(45 * math.pi / 180);
    expect(s.usableM2, closeTo(21 * slope * RoofSummary.edgeShare(10, 3 * slope), 0.3));
  });

  test('a chimney takes its 2 m² from the side it stands on, not from the other one', () {
    final bare = RoofSummary.work(_box(10, 6), RoofShape.gable, 35, const [], latitude: 46.77)!;
    final south = RoofSummary.work(_box(10, 6), RoofShape.gable, 35, const [('chimney', 2, -1)], latitude: 46.77)!;
    final north = RoofSummary.work(_box(10, 6), RoofShape.gable, 35, const [('chimney', 2, 1)], latitude: 46.77)!;
    expect(bare.usableM2 - south.usableM2, closeTo(2, 0.01));
    expect(north.usableM2, closeTo(bare.usableM2, 0.01));
  });

  test('the factors: south best, north least; swapped in the south; all the same near the equator', () {
    expect(RoofSummary.factor(0, 46), 1.0);
    expect(RoofSummary.factor(2, 46), 0.80);
    expect(RoofSummary.factor(4, 46), 0.475);
    expect(RoofSummary.factor(4, -30), 1.0);
    expect(RoofSummary.factor(0, -30), 0.475);
    expect(RoofSummary.factor(4, 5), 1.0);
    expect(RoofSummary.fromSouth(90), 2);
    expect(RoofSummary.fromSouth(270), 2);
    expect(RoofSummary.fromSouth(0), 4);
  });

  test('from the answers: their building from the map, its gambrel roof; nothing in a block', () {
    final a = HomeAnswers()
      ..place = const AssessmentPlace(lat: 46.77, lon: 23.59)
      ..around = [
        {'id': 'b1', 'main': true, 'kind': 'building', 'outline': _box(10, 6), 'roofShape': 'gambrel'},
      ];
    expect(a.roofDrawn, RoofShape.gambrel);
    expect(a.roofPitchDeg, gambrelUpperDeg);
    final s = RoofSummary.of(a);
    expect(s, isNotNull);
    expect(s!.shape, RoofShape.gambrel);
    expect(s.footprintM2, closeTo(60, 0.5));
    a.noPlot = true;
    expect(RoofSummary.of(a), isNull);
  });

  test('a new roof shape keeps only the parts of the roof it has', () {
    final a = HomeAnswers()..roofShape = RoofShape.dutchGable;
    a.zones.addAll({Zone.roofLeft, Zone.roofFront});
    a.setRoofShape(RoofShape.gambrel);
    expect(a.zones, {Zone.roofFront});
    expect(roofZones[RoofShape.dutchGable], contains(Zone.roofLeft));
  });

  test('no drawing: a block of flats or no building', () {
    final a = HomeAnswers();
    expect(RoofSummary.of(a), isNull);
  });
}
