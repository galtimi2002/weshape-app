import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';
import 'package:weshape_app/features/assessment/plot_estimate.dart';

const _lat0 = 46.77, _lon0 = 23.59;
final _k = math.cos(_lat0 * math.pi / 180);

/// A point [x] m east and [y] m north of the middle, as [longitude, latitude].
List<double> _ll(double x, double y) => [_lon0 + x / (111195 * _k), _lat0 + y / 111195];

/// A rectangle from (x0, y0) to (x1, y1), m, as an outline [longitude, latitude].
List<List<double>> _box(double x0, double y0, double x1, double y1) =>
    [_ll(x0, y0), _ll(x1, y0), _ll(x1, y1), _ll(x0, y1), _ll(x0, y0)];

/// The plot's reach past each side of the 10 × 8 m house in the middle: west, east, south, north.
List<double> _reach(List<List<double>> plot) {
  final xs = [for (final c in plot) (c[1] - _lon0) * 111195 * _k];
  final ys = [for (final c in plot) (c[0] - _lat0) * 111195];
  return [-5 - xs.reduce(math.min), xs.reduce(math.max) - 5, -4 - ys.reduce(math.min), ys.reduce(math.max) - 4];
}

void main() {
  final house = _box(-5, -4, 5, 4);

  test('with nothing near, the plot reaches 8 m past each side of the building', () {
    final plot = PlotEstimate.around(house: house);
    expect(plot, hasLength(4));
    for (final r in _reach(plot)) {
      expect(r, closeTo(PlotEstimate.freeM, 0.05));
    }
    expect(HomeAnswers.outlineArea(plot), closeTo(26 * 24, 2));
  });

  test('it stops halfway to the next building and at the edge of a road', () {
    // A building 6 m east of the house; a road 5 m north of it, 6 m wide.
    final plot = PlotEstimate.around(
      house: house,
      others: [_box(11, -4, 20, 4)],
      roads: [
        (3.0, [for (final x in [-40.0, 40.0]) [_lat0 + 9 / 111195, _lon0 + x / (111195 * _k)]]),
      ],
    );
    final r = _reach(plot);
    expect(r[0], closeTo(8, 0.05)); // west: nothing
    expect(r[1], closeTo(3, 0.05)); // east: halfway to the neighbour
    expect(r[2], closeTo(8, 0.05)); // south: nothing
    expect(r[3], closeTo(2, 0.1)); // north: the road's edge
  });

  test('a turned building gets a plot turned like it', () {
    const a = 30 * math.pi / 180;
    List<double> turned(double x, double y) => _ll(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a));
    final plot = PlotEstimate.around(house: [turned(-5, -4), turned(5, -4), turned(5, 4), turned(-5, 4)]);
    // Like the straight one: 26 × 24 m.
    expect(HomeAnswers.outlineArea(plot), closeTo(26 * 24, 2));
  });

  test('the answers show the estimate until the person moves a corner, and keep theirs', () {
    final a = HomeAnswers();
    a.around = [
      {'id': 'home', 'kind': 'building', 'main': true, 'outline': house, 'heightM': 8.0, 'from': 'map'},
    ];
    final estimate = a.plotShown!;
    expect(a.plotByPerson, isFalse);
    expect(a.plotAreaM2, closeTo(624, 2));
    final mine = [
      [_lat0, _lon0],
      [_lat0, _lon0 + 0.0003],
      [_lat0 + 0.0002, _lon0 + 0.0003],
    ];
    a.setPlot(mine);
    expect(a.plotShown, mine);
    expect(a.plotByPerson, isTrue);
    final back = HomeAnswers.fromJsonForTest(a.toJson());
    expect(back.plotShown, mine);
    a.resetPlot();
    expect(a.plotShown, estimate);
    a.noPlot = true;
    expect(a.plotShown, isNull);
  });
}
