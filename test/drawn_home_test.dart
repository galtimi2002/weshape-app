import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/core/models/building.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

/// Their building drawn on the map when the map does not have it (Gál Timea, 2026-12-04).
void main() {
  const lat = 46.77, lon = 23.6;
  // About 10 m east-west and 8 m north-south.
  const dLat = 8 / 111195.0, dLon = 10 / (111195.0 * 0.6845);
  final rect = [
    [lat, lon],
    [lat, lon + dLon],
    [lat + dLat, lon + dLon],
    [lat + dLat, lon],
  ];

  HomeAnswers drawn() {
    final a = HomeAnswers()..place = const AssessmentPlace(lat: lat, lon: lon, country: 'RO');
    a.startDrawingHome();
    a.setDrawnHome(rect);
    return a;
  }

  test('a rectangle drawn becomes their building: main, about 80 m², a typical height until the floors', () {
    final a = drawn();
    expect(a.mainBuilding?['id'], HomeAnswers.drawnHomeId);
    expect(a.aroundMine, HomeAnswers.drawnHomeId);
    expect((a.drawnHome!['areaM2'] as num).toDouble(), closeTo(80, 2));
    // One floor (3 m) until they set it.
    expect(a.drawnHome!['heightM'], 3.0);
    // The map's outline order: [longitude, latitude].
    final first = (a.drawnHome!['outline'] as List).first as List;
    expect(first[0] as double, closeTo(lon, 1e-9));
    expect(first[1] as double, closeTo(lat, 1e-9));
    expect(a.houseFootprintM2, closeTo(80, 2));
    a.endDrawingHome();
    expect(a.drawingHome, isFalse);
    a.dispose();
  });

  test('floors give its height (3 m each) and answer "how many floors" too; turning keeps its size', () {
    final a = drawn();
    a.setDrawnHomeFloors(2);
    expect(a.drawnHome!['heightM'], 6.0);
    expect(a.floors, 2);
    a.setDrawnHomeRotation(30);
    expect(a.drawnHome!['rotation'], 30.0);
    expect((a.drawnHome!['areaM2'] as num).toDouble(), closeTo(80, 2));
    expect(a.drawnHome!['heightM'], 6.0);
    // Floors changed later, on the building question: the drawing follows.
    a.setFloors(3);
    expect(a.drawnHome!['heightM'], 9.0);
    // The whole height typed in, until the floors change again.
    a.setDrawnHomeHeight(7.5);
    expect(a.drawnHome!['heightM'], 7.5);
    a.setDrawnHomeRotation(10);
    expect(a.drawnHome!['heightM'], 7.5);
    a.setDrawnHomeFloors(2);
    expect(a.drawnHome!['heightM'], 6.0);
    a.dispose();
  });

  test('it stays theirs when the map is read again; a building of the map chosen instead replaces it', () {
    final a = drawn();
    const near = BuildingShape(
      id: 'b1',
      outline: [
        [lon + 0.001, lat],
        [lon + 0.0011, lat],
        [lon + 0.0011, lat + 0.0001],
        [lon + 0.001, lat],
      ],
      areaM2: 60,
    );
    a.setAround(const BuildingsAt(building: near, nearby: [], attribution: ''));
    expect(a.mainBuilding?['id'], HomeAnswers.drawnHomeId);
    expect(a.around.where((b) => b['main'] == true), hasLength(1));
    a.makeMine('b1');
    expect(a.drawnHome, isNull);
    expect(a.mainBuilding?['id'], 'b1');
    a.dispose();
  });

  test('drawing it again clears it; it is saved and read back; the map gets its outline', () {
    final a = drawn();
    a.setDrawnHomeFloors(1);
    final back = HomeAnswers.fromJsonForTest(jsonDecode(jsonEncode(a.toJson())) as Map<String, Object?>);
    expect(back.mainBuilding?['id'], HomeAnswers.drawnHomeId);
    expect(back.drawnHome!['floors'], 1);
    final shape = jsonDecode(a.withDrawnHome(null)!) as Map;
    expect((shape['features'] as List).single['properties'], {'home': true, 'height': 3.0});
    expect(a.withDrawnHome(null), isNotNull);
    a.redrawHome();
    expect(a.drawnHome, isNull);
    expect(a.mainBuilding, isNull);
    expect(a.drawingHome, isTrue);
    expect(a.withDrawnHome(null), isNull);
    a.dispose();
    back.dispose();
  });

  test('sides and gaps: a building 5 m east and a tree 10 m north are measured, nearest first', () {
    final a = drawn();
    final (w, d) = a.drawnHomeSides!;
    expect(w, closeTo(10, 0.2));
    expect(d, closeTo(8, 0.2));
    // A 6 × 6 m building whose west side is 5 m east of the drawn one.
    const x0 = lon + 15 / (111195.0 * 0.6845), x1 = lon + 21 / (111195.0 * 0.6845);
    a.around.add({
      'id': 'b1',
      'kind': 'building',
      'main': false,
      'heightM': 7.0,
      'from': 'typical',
      'outline': [
        [x0, lat],
        [x1, lat],
        [x1, lat + 6 / 111195.0],
        [x0, lat + 6 / 111195.0],
      ],
    });
    a.around.add({'id': 't1', 'kind': 'tree', 'main': false, 'heightM': 8.0, 'lat': lat + 18 / 111195.0, 'lon': lon + dLon / 2});
    final gaps = a.drawnHomeGaps();
    expect(gaps.map((g) => g.kind), [HomeGapKind.building, HomeGapKind.tree]);
    expect(gaps[0].metres, closeTo(5, 0.2));
    expect(gaps[1].metres, closeTo(10, 0.2));
    // On the map: the two sides and the two gaps written, the gaps drawn.
    final f = (jsonDecode(a.withDrawnHome(null, length: (m) => '${m.round()} m')!) as Map)['features'] as List;
    expect(f.where((x) => (x as Map)['properties']['label'] != null).map((x) => (x as Map)['properties']['label']),
        ['10 m', '8 m', '5 m', '10 m']);
    expect(f.where((x) => (x as Map)['properties']['measure'] == true), hasLength(2));
    a.dispose();
  });

  /// A rectangle x0..x1 m east and y0..y1 m north of (lat, lon), corners [lat, lon].
  List<List<double>> box(double x0, double y0, double x1, double y1) {
    const k = 111195.0 * 0.6845;
    return [
      [lat + y0 / 111195.0, lon + x0 / k],
      [lat + y0 / 111195.0, lon + x1 / k],
      [lat + y1 / 111195.0, lon + x1 / k],
      [lat + y1 / 111195.0, lon + x0 / k],
    ];
  }

  test('a house and an extension: two joined rectangles make one L-shaped outline of six corners', () {
    final a = drawn(); // 10 × 8 m
    a.addHomePart();
    a.setDrawnHome(box(10, 0, 14, 4)); // 4 × 4 m on its east side
    expect(HomeAnswers.homeParts(a.drawnHome), hasLength(2));
    expect((a.drawnHome!['outline'] as List), hasLength(6));
    expect((a.drawnHome!['areaM2'] as num).toDouble(), closeTo(96, 2));
    expect(a.drawnHomeSides, isNull);
    // A third part, overlapping: still one building.
    a.addHomePart();
    a.setDrawnHome(box(2, 7, 6, 12));
    expect(HomeAnswers.homeParts(a.drawnHome), hasLength(3));
    expect((a.drawnHome!['areaM2'] as num).toDouble(), closeTo(96 + 16, 2));
    // No fourth: the next one drawn replaces the last part.
    a.addHomePart();
    a.setDrawnHome(box(2, 8, 6, 11));
    expect(HomeAnswers.homeParts(a.drawnHome), hasLength(3));
    expect((a.drawnHome!['areaM2'] as num).toDouble(), closeTo(96 + 12, 2));
    a.dispose();
  });

  test('a part that does not join is not taken: it must be one building; a hand-drawn small gap still joins', () {
    final a = drawn();
    a.addHomePart();
    a.setDrawnHome(box(20, 0, 24, 4)); // 10 m away
    expect(a.homePartApart, isTrue);
    expect(HomeAnswers.homeParts(a.drawnHome), hasLength(1));
    expect((a.drawnHome!['areaM2'] as num).toDouble(), closeTo(80, 2));
    // Half a metre off: taken as touching.
    a.setDrawnHome(box(10.5, 0, 14, 4));
    expect(a.homePartApart, isFalse);
    expect(HomeAnswers.homeParts(a.drawnHome), hasLength(2));
    a.dispose();
  });

  test('while it is drawn, their building stands as tall as its floors say, else one floor', () {
    final a = HomeAnswers();
    expect(a.drawingHomeHeightM, HomeAnswers.levelM);
    a.floors = 2;
    expect(a.drawingHomeHeightM, 2 * HomeAnswers.levelM);
    a.dispose();
    final b = drawn();
    expect(b.drawingHomeHeightM, (b.drawnHome!['heightM'] as num).toDouble());
    b.dispose();
  });

  test('the sides can be typed in after drawing: the first corner stays; parts apart are not taken', () {
    final a = drawn(); // 10 × 8 m
    final (l0, w0) = a.homePartSides(0)!;
    expect(l0, closeTo(10, 0.05));
    expect(w0, closeTo(8, 0.05));
    a.setHomePartSides(0, length: 12);
    expect(a.homePartSides(0)!.$1, closeTo(12, 0.05));
    expect(a.homePartSides(0)!.$2, closeTo(8, 0.05));
    expect((a.drawnHome!['areaM2'] as num).toDouble(), closeTo(96, 1));
    a.setHomePartSides(0, width: 5);
    expect((a.drawnHome!['areaM2'] as num).toDouble(), closeTo(60, 1));
    // A garage on its east side (from 12 m): shortening the house to 6 m leaves it apart.
    a.addHomePart();
    a.setDrawnHome(box(12, 0, 16, 4));
    expect(HomeAnswers.homeParts(a.drawnHome), hasLength(2));
    a.setHomePartSides(0, length: 6);
    expect(a.homeSizeApart, isTrue);
    expect(a.homePartSides(0)!.$1, closeTo(12, 0.05));
    a.setHomePartSides(0, length: 14);
    expect(a.homeSizeApart, isFalse);
    expect(a.homePartSides(0)!.$1, closeTo(14, 0.05));
    a.dispose();
  });

  test('drawn over a building on the map: allowed, with a warning, until it is taken off the map', () {
    final a = drawn(); // 10 × 8 m at (0, 0)
    List<List<double>> lonLat(List<List<double>> c) => [for (final p in c) [p[1], p[0]]];
    a.setAround(BuildingsAt(building: null, nearby: [
      BuildingShape(id: 'under', outline: lonLat(box(4, 2, 8, 6)), areaM2: 16),
      BuildingShape(id: 'far', outline: lonLat(box(30, 0, 36, 6)), areaM2: 36),
    ], attribution: ''));
    expect(a.mainBuilding?['id'], HomeAnswers.drawnHomeId);
    expect(a.drawnHomeCovers.map((c) => c.$1), ['under']);
    a.setAroundGone('under', true);
    expect(a.drawnHomeCovers, isEmpty);
    // Read again (around their building): still taken off.
    a.setAround(BuildingsAt(building: null, nearby: [
      BuildingShape(id: 'under', outline: lonLat(box(4, 2, 8, 6)), areaM2: 16),
    ], attribution: ''));
    expect(a.drawnHomeCovers, isEmpty);
    a.dispose();
  });

  test('more buildings read around their drawn building are added as neighbours, once each', () {
    BuildingShape s(String id) => BuildingShape(id: id, outline: const [[23.6, 46.77], [23.6001, 46.77], [23.6001, 46.7701]], areaM2: 50);
    final first = BuildingsAt(building: s('a'), nearby: [s('b')], attribution: 'x');
    final more = BuildingsAt(building: s('b'), nearby: [s('c'), s('a')], attribution: '');
    final both = first.withMore(more);
    expect(both.building!.id, 'a');
    expect(both.nearby.map((b) => b.id), ['b', 'c']);
    expect(both.attribution, 'x');
  });

  test('drawn over a tree or on a road: warned, until the tree is taken off or the road ignored', () {
    final a = drawn(); // 10 × 8 m at (0, 0)
    a.around.add({'id': 'tin', 'kind': 'tree', 'main': false, 'heightM': 8.0, 'lat': lat + 4 / 111195.0, 'lon': lon + dLon / 2});
    expect(a.drawnHomeCovers, [('tin', 1, true)]);
    a.setAroundGone('tin', true);
    expect(a.drawnHomeCovers, isEmpty);
    // A road through it.
    a.setRoads([(3.0, [[lat - 0.001, lon + dLon / 2], [lat + 0.001, lon + dLon / 2]])]);
    expect(a.drawnHomeOnRoad, isTrue);
    a.setDrawnHomeRoadOk();
    expect(a.drawnHomeOnRoad, isFalse);
    // Beside the road (it runs 20 m to the east of it): fine.
    a.setRoads([(3.0, [[lat - 0.001, lon + 2 * dLon], [lat + 0.001, lon + 2 * dLon]])]);
    expect(a.drawnHomeOnRoad, isFalse);
    a.dispose();
  });

  test('a small tree under their drawing is in the way too, though it casts no shade', () {
    final a = drawn();
    a.setAroundTrees([
      const MapTree(id: 'small', lat: lat + 4 / 111195.0, lon: lon + dLon / 2, heightM: 2),
    ]);
    expect(a.around.where((b) => b['kind'] == 'tree'), isEmpty);
    expect(a.drawnHomeCovers, [('small', 0, true)]);
    a.setAroundGone('small', true);
    expect(a.drawnHomeCovers, isEmpty);
    expect(a.smallTreesGone, {'small'});
    a.dispose();
  });

  test('their own building needs its floors and its height before going on; those around do not', () {
    final a = drawn();
    expect(a.mainNeedsFloors, isTrue);
    expect(a.mainNeedsHeight, isTrue);
    a.setDrawnHomeHeight(7.5);
    expect(a.mainNeedsHeight, isFalse);
    expect(a.mainNeedsFloors, isTrue);
    a.setDrawnHomeFloors(2);
    expect(a.mainNeedsFloors, isFalse);
    expect(a.mainNeedsHeight, isFalse);
    // Given through the list's row, the same.
    final b = drawn();
    b.setAroundFloors(HomeAnswers.drawnHomeId, 1);
    expect(b.mainNeedsFloors, isFalse);
    expect(b.mainNeedsHeight, isFalse);
    a.dispose();
    b.dispose();
  });

  test('a height emptied around waits for a new one; floors around may stay empty', () {
    final a = drawn();
    a.around.add({'id': 'n1', 'kind': 'building', 'main': false, 'heightM': 7.0, 'from': 'typical'});
    expect(a.aroundNeedsHeight, isFalse);
    a.setAroundFloors('n1', null);
    expect(a.aroundNeedsHeight, isFalse);
    a.setAroundHeightEmpty('n1');
    expect(a.aroundNeedsHeight, isTrue);
    a.setAroundHeight('n1', 9);
    expect(a.aroundNeedsHeight, isFalse);
    expect(a.around.last['heightM'], 9.0);
    a.dispose();
  });

  test('more floors than the height holds (2 m a floor) waits for a taller height', () {
    final a = drawn();
    a.setDrawnHomeFloors(4);
    expect(a.anyHeightTooLow, isFalse);
    a.setDrawnHomeHeight(1);
    expect(a.anyHeightTooLow, isTrue);
    expect(HomeAnswers.minHeightFor(a.drawnHome!), 8.0);
    a.setDrawnHomeHeight(7);
    expect(a.anyHeightTooLow, isTrue);
    a.setDrawnHomeHeight(8);
    expect(a.anyHeightTooLow, isFalse);
    a.dispose();
  });

  test('built already or only planned: asked, and kept when it is drawn again', () {
    final a = drawn();
    expect(a.drawnHomeBuilt, isNull);
    a.setDrawnHomeBuilt(false);
    expect(a.drawnHomeBuilt, isFalse);
    a.setDrawnHome(rect);
    expect(a.drawnHomeBuilt, isFalse);
    a.setDrawnHomeBuilt(true);
    a.setDrawnHomeRotation(20);
    expect(a.drawnHomeBuilt, isTrue);
    final back = HomeAnswers.fromJsonForTest(a.toJson());
    expect(back.drawnHomeBuilt, isTrue);
    a.dispose();
    back.dispose();
  });
}
