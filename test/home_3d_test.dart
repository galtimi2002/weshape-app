import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/home_3d.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

const _lat0 = 46.77, _lon0 = 23.59;
final _k = math.cos(_lat0 * math.pi / 180);

/// A point [x] m east and [y] m north of the middle, as [longitude, latitude].
List<double> _ll(double x, double y) => [_lon0 + x / (111195 * _k), _lat0 + y / 111195];

void main() {
  // A 10 × 8 m house, 6 m to the eaves.
  final box = [const V3(-5, -4), const V3(5, -4), const V3(5, 4), const V3(-5, 4)];

  test('a gable roof rises from the eaves to the ridge over the middle', () {
    final scene = HomeScene.build(HomeModel(outline: box, heightM: 6, roof: RoofShape.gable, pitchDeg: 45));
    // The ridge runs along the long side (east-west), 4 m above the eaves at 45°.
    expect(scene.ridgeM, closeTo(10, 0.01));
    expect(scene.roofZ(0, 0), closeTo(10, 0.01));
    expect(scene.roofZ(0, 4), closeTo(6, 0.01));
    expect(scene.roofZ(3, -2), closeTo(8, 0.01));
    expect(scene.roofZ(20, 0), isNull);
    // Down the roof is south on its south half.
    final down = scene.downhill(0, -2)!;
    expect(down.y, closeTo(-1, 1e-9));
    expect(HomeScene.facingDeg(down), closeTo(180, 1e-6));
  });

  test('a hipped roof slopes down to the ends too; a flat one is the top of the walls', () {
    final hip = HomeScene.build(HomeModel(outline: box, heightM: 6, roof: RoofShape.hip, pitchDeg: 45));
    expect(hip.roofZ(4.5, 0)!, lessThan(hip.roofZ(0, 0)!));
    final flat = HomeScene.build(HomeModel(outline: box, heightM: 9, roof: RoofShape.flat, pitchDeg: 35));
    expect(flat.roofZ(1, 1), 9);
    expect(flat.downhill(1, 1), isNull);
  });

  test('an L-shaped building gets its pitched roof over the main wing only', () {
    // A 20 × 6 m wing with a 6 × 8 m wing out of its east end, northwards.
    final l = [const V3(0, 0), const V3(20, 0), const V3(20, 14), const V3(14, 14), const V3(14, 6), const V3(0, 6)];
    final scene = HomeScene.build(HomeModel(outline: l, heightM: 3, roof: RoofShape.gable, pitchDeg: 35));
    // Over the long wing it is pitched; over the short one's far end it is flat.
    expect(scene.roofZ(7, 3)!, greaterThan(3.5));
    expect(scene.roofZ(17, 12), 3);
  });

  test('roof things, balconies, the plot and trees all stand in the picture', () {
    final scene = HomeScene.build(HomeModel(
      outline: box,
      heightM: 8,
      roof: RoofShape.gable,
      pitchDeg: 35,
      plot: [const V3(-13, -12), const V3(13, -12), const V3(13, 12), const V3(-13, 12)],
      trees: [(const V3(9, 9), 10)],
      roads: [(3, [const V3(-60, -15), const V3(60, -15)])],
      roofThings: const [RoofThing('chimney', 2, 2), RoofThing('skylight', -2, -2)],
      balconies: const [Balcony(0, 0.5, 2, 3)],
    ));
    final hits = {for (final s in scene.solids) for (final f in s.faces) f.hit};
    expect(hits, containsAll(['roof:0', 'roof:1', 'wall:0', 'roofThing:0', 'roofThing:1', 'balcony:0']));
    expect(scene.ground.map((g) => g.$2), containsAll(['plot', 'road']));
    expect(scene.solids.any((s) => s.faces.any((f) => f.surface == Surface.rail)), isTrue);
  });

  test('the answers build the picture from the building said to be theirs', () {
    final a = HomeAnswers();
    a.around = [
      {
        'id': 'home',
        'kind': 'building',
        'main': true,
        'outline': [_ll(-5, -4), _ll(5, -4), _ll(5, 4), _ll(-5, 4), _ll(-5, -4)],
        'heightM': 8.0,
        'from': 'map',
        'roofShape': 'hipped',
      },
      {'id': 't1', 'kind': 'tree', 'main': false, 'lat': _lat0 + 10 / 111195, 'lon': _lon0, 'heightM': 9.0, 'from': 'map'},
    ];
    expect(a.roofDrawn, RoofShape.hip);
    expect(a.roofFromMap, RoofShape.hip);
    a.addRoofThing('chimney', 1, 1);
    a.addBalcony(0, 0.5, 2);
    final m = HomeModel.of(a)!;
    expect(m.outline, hasLength(4));
    expect(m.heightM, 8);
    expect(m.trees.single.$1.y, closeTo(10, 0.01));
    expect(m.roofThings.single.kind, 'chimney');
    expect(m.balconies.single.level, 2);
    final back = HomeAnswers.fromJsonForTest(a.toJson());
    expect(back.roofThingsShown, hasLength(1));
    expect(back.balconiesShown, hasLength(1));
    // Another building becomes theirs: what was put on the first one is not shown.
    a.around.first['main'] = false;
    a.around.add({
      'id': 'other',
      'kind': 'building',
      'main': true,
      'outline': [_ll(20, 0), _ll(30, 0), _ll(30, 8), _ll(20, 8)],
      'heightM': 6.0,
      'from': 'map',
    });
    expect(a.roofThingsShown, isEmpty);
  });

  testWidgets('the picture paints and a tap on the roof is reported', (tester) async {
    String? hit;
    V3? at;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 500,
          child: HomeView3D(
            model: HomeModel(outline: box, heightM: 6, roof: RoofShape.gable, pitchDeg: 35),
            onTap: (h, p) {
              hit = h;
              at = p;
            },
          ),
        ),
      ),
    ));
    final picture = find.byType(HomeView3D);
    final centre = tester.getCenter(picture);
    // The middle of the picture is the building; a little up is its roof.
    await tester.tapAt(centre - const Offset(0, 40));
    expect(hit, isNotNull);
    expect(hit, anyOf(startsWith('roof:'), startsWith('wall:')));
    expect(at, isNotNull);
  });

  test('a house takes only as many of each as is real; a flat in a block only balconies', () {
    final a = HomeAnswers();
    a.around = [
      {
        'id': 'home',
        'kind': 'building',
        'main': true,
        'outline': [_ll(-5, -4), _ll(5, -4), _ll(5, 4), _ll(-5, 4)],
        'heightM': 8.0,
        'from': 'map',
      },
    ];
    for (var i = 0; i < 10; i++) {
      a.addRoofThing('chimney', -4 + i * 1.5, 0);
    }
    expect(a.roofThingCount('chimney'), roofThingMax['chimney']);
    expect(a.canAdd('chimney'), isFalse);
    a.addRoofThing('chimney', 4, 3);
    expect(a.homeNotice, 'max');
    // Not too near another one.
    a.addRoofThing('skylight', -4, 0.3);
    expect(a.roofThingCount('skylight'), 0);
    expect(a.homeNotice, 'tooClose');
    // Dormers until the roof (about 98 m² at 35°, 70 % of it usable) has no room left.
    for (var x = -20.0; x <= 20; x += 3) {
      for (var y = 2.0; y <= 20; y += 3) {
        a.addRoofThing('dormer', x, y);
      }
    }
    expect(a.homeNotice, 'full');
    final used = [for (final t in a.roofThingsShown) HomeAnswers.roofThingRoomM2(t['kind'] as String)].reduce((p, q) => p + q);
    expect(used, lessThanOrEqualTo(a.roofAreaM2 * roofUsableShare));
    // In a block: nothing on the roof, three balconies at most.
    a.noPlot = true;
    expect(a.roofThingsShown, isEmpty);
    expect(a.canAdd('skylight'), isFalse);
    expect(a.roofDrawn, RoofShape.flat);
    for (var i = 0; i < 5; i++) {
      a.addBalcony(0, 0.2 * i, 3);
    }
    expect(a.balconiesShown, hasLength(balconyMaxFlat));
  });

  test('a flat in a block: where it is and its own yard show in the picture and are kept', () {
    final a = HomeAnswers()..noPlot = true;
    a.around = [
      {
        'id': 'block',
        'kind': 'building',
        'main': true,
        'outline': [_ll(-20, -6), _ll(20, -6), _ll(20, 6), _ll(-20, 6)],
        'heightM': 40.0,
        'from': 'map',
      },
    ];
    a.setBlockFloors(10);
    expect(a.mainBuilding!['heightM'], 40);
    a.setFlatFloor(4);
    // The floor typed wins over where the tap was.
    a.setFlatSpot(0, 0.3, 9);
    expect(a.flatSpot!['level'], 5);
    // No size until it is given.
    expect(a.flatAreaM2, isNull);
    a.setFlatWidth(8);
    a.setFlatDepth(10);
    expect(a.flatAreaM2, 80);
    a.toggleFlatWindowAt(12.0);
    a.toggleFlatWindowAt(15.5);
    a.toggleFlatWindowAt(12.3);
    expect(a.flatSpot!['windows'], [15.5]);
    // Moved to another floor: its size stays, its windows go.
    a.setFlatFloor(5);
    expect(a.flatSpot!['widthM'], 8);
    expect(a.flatSpot!['windows'], isEmpty);
    a.setFlatFloor(4);
    a.toggleFlatWindowAt(15.5);
    a.yardShare = YardShare.own;
    a.setYardAt(0, -15);
    expect(a.yardAreaM2, isNull);
    a.setYardWidth(5);
    a.setYardLength(10);
    final m = HomeModel.of(a)!;
    expect(m.flat!.level, 5);
    expect(HomeAnswers.outlineArea([for (final p in m.yard) [p.y / 111195, p.x / 111195]]), greaterThan(0));
    final scene = HomeScene.build(m);
    expect(scene.ground.map((g) => g.$2), contains('yard'));
    expect(scene.solids.any((s) => s.faces.any((f) => f.hit == 'flat:0')), isTrue);
    expect(scene.solids.any((s) => s.faces.any((f) => f.hit == 'flatWindow:0')), isTrue);
    // A block has no ready-made rows of windows.
    expect(scene.solids.first.faces.every((f) => f.decals.isEmpty), isTrue);
    final back = HomeAnswers.fromJsonForTest(a.toJson());
    expect(back.flatSpotShown?['level'], 5);
    expect(back.flatAreaM2, 80);
    expect(back.flatFloor, 4);
    expect(back.flatSpot!['windows'], [15.5]);
    expect(back.yardShare, YardShare.own);
    expect((back.yardShown?['lengthM'] as num?)?.toDouble(), 10);
    // No yard: none is shown.
    a.yardShare = YardShare.none;
    expect(HomeModel.of(a)!.yard, isEmpty);
  });
}
