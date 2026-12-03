import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/core/models/building.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';
import 'package:weshape_app/features/home/map/map_peek.dart';

/// The building at Florești as the backend returned it (one neighbour kept).
const _answer = '''
{"building":{"id":"a119","outline":[[23.4937676,46.7473194],[23.4936841,46.7473193],[23.4936847,46.7471071],
 [23.4937681,46.7471072],[23.4937676,46.7473194]],"areaM2":150.0,"perimeterM":59.9,"distanceM":0.0,"bearingDeg":53.0,
 "heightM":null,"floors":null,"roofShape":null,"roofDirectionDeg":null,"kind":null,
 "walls":[{"lengthM":6.4,"facingDeg":0.0},{"lengthM":23.6,"facingDeg":270.0},{"lengthM":6.4,"facingDeg":180.0},
 {"lengthM":23.6,"facingDeg":90.0}],"mainAxisDeg":0.0},
 "nearby":[{"id":"c695","outline":[[23.49366,46.7473884],[23.4936628,46.7473435],[23.4937324,46.7473455],
 [23.4937272,46.7474299],[23.49366,46.7473884]],"areaM2":43.0,"walls":null,"mainAxisDeg":null}],
 "release":"2026-10-21.0","attribution":"Overture"}''';

void main() {
  test('the backend answer reads, and the map gets the building at the place as main', () {
    final at = BuildingsAt.fromJson(jsonDecode(_answer) as Map<String, dynamic>);
    expect(at.building!.areaM2, 150);
    expect(at.building!.walls, hasLength(4));
    expect(at.nearby.single.walls, isEmpty);
    expect(at.building!.contains(46.7472, 23.4937), isTrue);
    expect(at.building!.contains(46.7472, 23.4940), isFalse);
    final geo = jsonDecode(at.toGeoJson()) as Map<String, dynamic>;
    final features = geo['features'] as List;
    expect(features, hasLength(2));
    expect((features.first as Map)['properties'], {'main': 1, 'id': 'a119', 'sel': 0});
  });

  test('a tap on the map under the question turns into the point there, and back', () {
    const size = Size(1200, 800);
    const lat = 46.7472, lon = 23.4937;
    // The place itself sits at its spot below the question.
    expect(MapPeek.toScreen(size, lat, lon, lat, lon), MapPeek.placeAt(size));
    final (tLat, tLon) = MapPeek.toLatLon(size, lat, lon, MapPeek.placeAt(size) + const Offset(100, -50));
    expect(tLon, greaterThan(lon));
    expect(tLat, greaterThan(lat));
    final back = MapPeek.toScreen(size, lat, lon, tLat, tLon);
    expect((back - (MapPeek.placeAt(size) + const Offset(100, -50))).distance, lessThan(0.01));
    // About 0.2 m per pixel at zoom 18 here: 100 px east is some 20 m.
    expect((tLon - lon) * 111320 * 0.685, closeTo(20.5, 1));
  });

  test('an outline drawn corner by corner gives its area', () {
    // A 10 × 20 m rectangle near Florești.
    const lat = 46.7472, lon = 23.4937;
    const dLat = 10 / 111195.0, dLon = 20 / (111195.0 * 0.6853);
    final corners = [
      [lat, lon],
      [lat, lon + dLon],
      [lat + dLat, lon + dLon],
      [lat + dLat, lon],
    ];
    expect(HomeAnswers.outlineArea(corners), closeTo(200, 2));
    expect(HomeAnswers.outlineArea(corners.sublist(0, 2)), 0);
  });

  test('a size picked or typed becomes a square of that area around the point', () {
    final a = HomeAnswers()
      ..newLat = 46.7472
      ..newLon = 23.4937
      ..newKind = NewThingKind.building;
    a.setNewSize(AreaSize.medium);
    expect(HomeAnswers.outlineArea(a.newOutline), closeTo(40, 0.5));
    a.setNewArea(100);
    expect(HomeAnswers.outlineArea(a.newOutline), closeTo(100, 1));
    // Drawn by hand: kept, and "Cancel" brings back the square.
    a.startDrawing();
    a.setNewOutline([
      [46.7472, 23.4937],
      [46.7472, 23.4938],
      [46.7473, 23.4938],
    ]);
    expect(a.newOutlineDrawn, isTrue);
    a.endDrawing(keep: false);
    expect(a.newOutlineDrawn, isFalse);
    expect(HomeAnswers.outlineArea(a.newOutline), closeTo(100, 1));
    a.dispose();
  });

  test('turning the outline keeps its area', () {
    final a = HomeAnswers()
      ..newLat = 46.7472
      ..newLon = 23.4937
      ..newKind = NewThingKind.building;
    a.setNewArea(100);
    a.newRotation = 30;
    expect(HomeAnswers.outlineArea(a.newShape), closeTo(100, 1));
    expect(a.newShape.first, isNot(a.newOutline.first));
    a.dispose();
  });

  test('a square that would reach onto the road is pushed off it', () {
    const lat = 46.7472, lon = 23.4937;
    final a = HomeAnswers()
      ..newLat = lat + 2 / 111195.0 // 2 m north of the road's middle
      ..newLon = lon
      ..newKind = NewThingKind.building;
    a.setRoads([
      (
        4.0,
        [
          [lat, lon - 0.001],
          [lat, lon + 0.001],
        ],
      ),
    ]);
    a.setNewArea(100); // 10 × 10 m: would reach 3 m over the road's middle
    final south = a.newShape.map((c) => c[0]).reduce((x, y) => x < y ? x : y);
    // Its south side is now beyond the road's half width (4 m) and the margin.
    expect((south - lat) * 111195.0, closeTo(4.5, 0.05));
    expect(HomeAnswers.outlineArea(a.newShape), closeTo(100, 1));
    a.dispose();
  });

  test('a road through the middle of a large outline: it stays, and the person is told', () {
    const lat = 46.7472, lon = 23.4937;
    final a = HomeAnswers()
      ..newLat = lat
      ..newLon = lon
      ..newKind = NewThingKind.other;
    a.setRoads([
      (
        4.0,
        [
          [lat, lon - 0.02],
          [lat, lon + 0.02],
        ],
      ),
    ]);
    a.setNewArea(200 * 200); // 200 m wide, the road right through its middle
    expect(a.newCrossesRoad, isTrue);
    expect(a.newShift, [0, 0]);
    // Smaller again, and only touching the road's edge: pushed as before, no warning.
    a.newLat = lat + 8 / 111195.0;
    a.setNewArea(100);
    expect(a.newCrossesRoad, isFalse);
    expect(a.newShift[0], greaterThan(0));
    a.dispose();
  });

  test('an outline far larger than the thing marked is flagged, per kind', () {
    final a = HomeAnswers()
      ..newLat = 46.7472
      ..newLon = 23.4937
      ..newKind = NewThingKind.pool;
    a.setNewArea(1000);
    expect(a.newTooBig, isFalse);
    a.setNewArea(1001);
    expect(a.newTooBig, isTrue);
    a.newKind = NewThingKind.building;
    expect(a.newTooBig, isFalse); // 1001 m² is fine for a building (up to 2000)
    a.setNewArea(2500);
    expect(a.newTooBig, isTrue);
    a.newKind = NewThingKind.tree;
    expect(a.newTooBig, isFalse); // trees have a height, not an area
    a.dispose();
  });

  group('several things marked on the map (Gál Timea, 2026-11-29)', () {
    test('five trees, a pool and a building: each its own, the tree height offered again', () {
      final a = HomeAnswers()..newThing = true;
      a.update((x) => x.markAt(46.7473, 23.4937));
      expect(a.editing, 0);
      a.update((x) {
        x.newKind = NewThingKind.tree;
        x.newTreeHeight = TreeHeight.veryTall;
      });
      expect(a.editingComplete, isTrue);
      // A double click elsewhere, once the first is complete, starts the next tree.
      for (var i = 1; i < 5; i++) {
        a.update((x) => x.markAt(46.7473 + i * 0.0001, 23.4937));
        expect(a.editing, i);
        expect(a.newKind, NewThingKind.tree);
        expect(a.newTreeHeight, TreeHeight.veryTall);
      }
      a.update((x) => x.addThing());
      a.update((x) {
        x.markAt(46.7480, 23.4940);
        x.newKind = NewThingKind.pool;
        x.setNewSize(AreaSize.medium);
      });
      a.update((x) => x.addThing());
      a.update((x) {
        x.markAt(46.7482, 23.4942);
        x.newKind = NewThingKind.building;
        x.setNewSize(AreaSize.small);
        x.newUsable = NewUse.yes;
      });
      expect(a.thingsComplete, isFalse, reason: 'the building needs its height');
      a.update((x) => x.newHeightM = 6.5);
      expect(a.things, hasLength(7));
      expect(a.thingsComplete, isTrue);
      // The map shows every thing: five tree points, the pool, the building.
      final shapes = jsonDecode(a.thingsGeoJson!)['features'] as List;
      expect(shapes.where((f) => f['geometry']['type'] == 'Point').length, greaterThanOrEqualTo(5));

      // Kept with the answers and read back the same.
      final back = HomeAnswers.fromJsonForTest(a.toJson());
      expect(back.things, hasLength(7));
      expect(back.things[6]['newHeightM'], 6.5);
      expect(back.thingsComplete, isTrue);

      // "Change" picks one again; "Remove" takes it off.
      a.update((x) => x.editThing(2));
      expect(a.editing, 2);
      a.update((x) => x.markAt(46.7490, 23.4950)); // moves the one picked
      expect(a.things, hasLength(7));
      expect(a.newLat, 46.7490);
      a.update((x) => x.removeThing(2));
      expect(a.things, hasLength(6));
      expect(a.editing, isNull);
      a.dispose();
    });

    test('an answer saved before keeps its one thing, and "trees" reads as a tree', () {
      final a = HomeAnswers.fromJsonForTest({
        'newThing': true,
        'newKind': 'trees',
        'newLat': 46.7,
        'newLon': 23.5,
        'newTreeHeight': 'tall',
      });
      expect(a.things, hasLength(1));
      expect(a.newKind, NewThingKind.tree);
      expect(a.thingsComplete, isTrue);
      a.dispose();
    });
  });

  group('the buildings around, with their heights', () {
    BuildingShape shape(String id, double x, {double? h, int? floors, double size = 0.0002}) => BuildingShape.fromJson({
          'id': id,
          'outline': [
            [x, 46.0],
            [x + size, 46.0],
            [x + size, 46.0 + size],
            [x, 46.0 + size],
            [x, 46.0],
          ],
          'areaM2': size == 0.0002 ? 120.0 : 12.0,
          'heightM': h,
          'floors': floors,
          'walls': [],
        });

    test('each gets a height: the map data, its floors, or typical for its size', () {
      final a = HomeAnswers();
      a.setAround(BuildingsAt.fromJson({
        'building': shape('home', 23.0, h: 8.4).toJson(),
        'nearby': [shape('n1', 23.001, floors: 3).toJson(), shape('shed', 23.002, size: 0.00004).toJson()],
        'attribution': '',
      }));
      expect(a.around, hasLength(3));
      expect(a.around[0]['main'], isTrue);
      expect(a.around[0]['heightM'], 8.4);
      expect(a.around[0]['from'], 'map');
      expect(a.around[1]['heightM'], 9.0); // 3 floors × 3 m (the engineer, 2026-12-03)
      expect(a.around[2]['heightM'], 3.0);
      expect(a.around[2]['from'], 'typical');
    });

    test('the person corrects one; kept when the map is read again and saved', () {
      final a = HomeAnswers();
      final found = BuildingsAt.fromJson({
        'building': shape('home', 23.0).toJson(),
        'nearby': [shape('n1', 23.001).toJson()],
        'attribution': '',
      });
      a.setAround(found);
      expect(a.around[1]['from'], 'typical');
      a.update((x) => x.setAroundHeight('n1', 14));
      a.setAround(found);
      expect(a.around[1]['heightM'], 14);
      expect(a.around[1]['from'], 'person');
      final back = HomeAnswers.fromJsonForTest(a.toJson());
      expect(back.around[1]['heightM'], 14);
      expect(back.around[1]['from'], 'person');
    });

    test('levels counted (rows of windows) give 3 m each; typed metres replace them', () {
      final a = HomeAnswers();
      a.setAround(BuildingsAt.fromJson({
        'building': shape('home', 23.0).toJson(),
        'nearby': [shape('n1', 23.001).toJson()],
        'attribution': '',
      }));
      a.update((x) => x.setAroundFloors('n1', 4));
      expect(a.around[1]['heightM'], 12.0);
      expect(a.around[1]['floors'], 4);
      expect(a.around[1]['from'], 'person');
      a.update((x) => x.setAroundHeight('n1', 12));
      expect(a.around[1]['floors'], 4, reason: 'the same height keeps the levels');
      a.update((x) => x.setAroundHeight('n1', 13));
      expect(a.around[1].containsKey('floors'), isFalse);
    });

    test('trees from the map join the list after the buildings, numbered on their own', () {
      final a = HomeAnswers();
      final found = BuildingsAt.fromJson({
        'building': shape('home', 23.0).toJson(),
        'nearby': [shape('n1', 23.001).toJson()],
        'attribution': '',
      });
      a.setAround(found);
      a.setAroundTrees([
        const MapTree(id: 'osm-n1', lat: 46.0003, lon: 23.0005),
        const MapTree(id: 'osm-n2', lat: 46.0004, lon: 23.0006, heightM: 14),
        const MapTree(id: 'sat-1', lat: 46.0005, lon: 23.0007, heightM: 9, source: 'satellite'),
        const MapTree(id: 'bush', lat: 46.0006, lon: 23.0008, heightM: 3, source: 'satellite'),
      ]);
      expect(a.around.any((b) => b['id'] == 'bush'), isFalse, reason: 'only trees taller than 3 m count');
      expect(a.around.last['from'], 'satellite');
      a.setAroundTrees([
        const MapTree(id: 'osm-n1', lat: 46.0003, lon: 23.0005),
        const MapTree(id: 'osm-n2', lat: 46.0004, lon: 23.0006, heightM: 14),
      ]);
      expect(a.around.map((b) => b['id']), ['home', 'n1', 'osm-n1', 'osm-n2']);
      expect(a.around[2]['heightM'], HomeAnswers.typicalTreeM);
      expect(a.around[2]['from'], 'typical');
      expect(a.around[3]['heightM'], 14);
      expect(a.around[3]['from'], 'map');
      expect(a.aroundNumbers, {'n1': 1, 'osm-n1': 1, 'osm-n2': 2});
      // A tap on the crown picks the tree.
      expect(a.aroundAt(46.0003, 23.0005), 'osm-n1');
      // Buildings read again keep the trees, and the other way round.
      a.update((x) => x.setAroundHeight('osm-n1', 11));
      a.setAround(found);
      expect(a.around, hasLength(4));
      a.setAroundTrees(const [MapTree(id: 'osm-n1', lat: 46.0003, lon: 23.0005)]);
      expect(a.around.map((b) => b['id']), ['home', 'n1', 'osm-n1']);
      expect(a.around[2]['heightM'], 11);
    });

    test('a tree stands in 3D: a trunk and a round crown of slices, label on the trunk', () {
      const tree = MapTree(id: 't', lat: 46.0, lon: 23.0);
      final parts = tree.features(heightM: 10, label: '10 m', number: 2);
      expect(parts, hasLength(9));
      final props = [for (final f in parts) f['properties'] as Map];
      expect(props.first['trunk'], 1);
      expect(props.first['label'], '10 m');
      expect(props.first['num'], '2 · ');
      expect(props.skip(1).every((p) => !p.containsKey('label')), isTrue);
      expect(props.last['h'], closeTo(10, 0.001));
      expect((props[1]['b'] as double) < (props[1]['h'] as double), isTrue);
    });

    test('marked trees stand in 3D: a single tree, and a drawn row every 5 m', () {
      final a = HomeAnswers();
      a.update((x) => x.newThing = true);
      a.update((x) => x.addThing());
      a.update((x) {
        x.markAt(46.0, 23.0);
        x.newKind = NewThingKind.tree;
        x.newTreeHeight = TreeHeight.tall;
      });
      expect(a.markedTrees.single.heightM, 15);
      // A row 20 m long and 3 m wide, east–west: four trees along its middle.
      final ring = [
        [46.0, 23.0],
        [46.0, 23.0 + 20 / (111320 * 0.6947)],
        [46.0 + 3 / 111320, 23.0 + 20 / (111320 * 0.6947)],
        [46.0 + 3 / 111320, 23.0],
      ];
      // A row drawn as a line, 21 m long east–west: four trees along it, the length shown.
      final a2 = HomeAnswers();
      a2.update((x) => x.newThing = true);
      a2.update((x) => x.addThing());
      a2.update((x) {
        x.markAt(46.0, 23.0);
        x.newKind = NewThingKind.treeRow;
        x.newTreeHeight = TreeHeight.medium;
        x.setNewOutline([
          [46.0, 23.0],
          [46.0, 23.0 + 21 / (111320 * 0.6947)],
        ]);
      });
      expect(a2.newLineLengthM, closeTo(21, 0.1));
      expect(a2.editingComplete, isTrue);
      expect(a2.markedTrees, hasLength(4));
      expect(a2.markedTrees.first.heightM, 7.5);

      final points = HomeAnswers.rowPoints(ring);
      expect(points, hasLength(4));
      expect(points.first[0], closeTo(46.0 + 1.5 / 111320, 1e-7));
    });

    test('another building can become the person\'s own: the place moves into it', () {
      final a = HomeAnswers();
      a.place = const AssessmentPlace(lat: 46.0001, lon: 23.0001, title: 'Strada X 1');
      a.setAround(BuildingsAt.fromJson({
        'building': shape('home', 23.0).toJson(),
        'nearby': [shape('n1', 23.001).toJson()],
        'attribution': '',
      }));
      a.update((x) => x.makeMine('n1'));
      expect(a.aroundAt(a.place!.lat, a.place!.lon), 'n1');
      expect(a.place!.title, 'Strada X 1');
      expect(a.around.firstWhere((b) => b['id'] == 'n1')['main'], isTrue);
      expect(a.around.firstWhere((b) => b['id'] == 'home')['main'], isFalse);
      // The map read again still names "home" as nearest: the choice stands, and can change back.
      a.setAround(BuildingsAt.fromJson({
        'building': shape('home', 23.0).toJson(),
        'nearby': [shape('n1', 23.001).toJson()],
        'attribution': '',
      }));
      expect(a.around.firstWhere((b) => b['id'] == 'n1')['main'], isTrue);
      expect(a.around.firstWhere((b) => b['id'] == 'home')['main'], isFalse);
      a.update((x) => x.makeMine('home'));
      expect(a.around.firstWhere((b) => b['id'] == 'home')['main'], isTrue);
      expect(HomeAnswers.fromJsonForTest(a.toJson()).aroundMine, 'home');
      // A spot with none of the listed buildings: the place moves there, the choice is open again.
      a.update((x) {
        x.aroundChoosing = true;
        x.choosePlaceAt(46.01, 23.01);
      });
      expect(a.place!.lat, 46.01);
      expect(a.aroundMine, isNull);
      expect(a.aroundChoosing, isFalse);
    });

    test('the step waits for the buildings and the trees; a failed read lets it go on', () {
      final a = HomeAnswers();
      expect(a.aroundLoading, isFalse);
      a.aroundLoadStarted();
      expect(a.aroundLoading, isTrue);
      a.aroundLoadDone(trees: true);
      expect(a.aroundLoading, isTrue, reason: 'the buildings are not in yet');
      a.aroundLoadDone(buildings: true);
      expect(a.aroundState, 'ready');

      a.aroundLoadStarted();
      a.aroundLoadDone(buildings: true, failed: true);
      expect(a.aroundState, 'failed');
      expect(a.aroundLoading, isFalse);
    });

    test('a tap on the map picks the building under it', () {
      final a = HomeAnswers();
      a.setAround(BuildingsAt.fromJson({
        'building': shape('home', 23.0).toJson(),
        'nearby': [shape('n1', 23.001).toJson()],
        'attribution': '',
      }));
      expect(a.aroundAt(46.0001, 23.0011), 'n1');
      expect(a.aroundAt(46.0001, 23.0001), 'home');
      expect(a.aroundAt(46.01, 23.01), isNull);
    });

    test('the map numbers them like the list and raises them by their heights', () {
      final a = HomeAnswers();
      final found = BuildingsAt.fromJson({
        'building': shape('home', 23.0, h: 8.4).toJson(),
        'nearby': [shape('n1', 23.001).toJson(), shape('n2', 23.002).toJson()],
        'attribution': '',
      });
      a.setAround(found);
      expect(a.aroundNumbers, {'n1': 1, 'n2': 2});
      final geo = jsonDecode(found.toGeoJson(
        labels: {'home': '8.4 m', 'n1': '7 m'},
        numbers: a.aroundNumbers,
        heights: {'home': 8.4, 'n1': 7.0},
      )) as Map<String, dynamic>;
      final props = [for (final f in geo['features'] as List) (f as Map)['properties'] as Map];
      expect(props[0]['h'], 8.4);
      expect(props[0].containsKey('num'), isFalse);
      expect(props[1]['num'], '1 · ');
      expect(props[1]['label'], '7 m');
      expect(props[2].containsKey('h'), isFalse);
    });
  });
}
