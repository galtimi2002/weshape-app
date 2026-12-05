import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/home_3d.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

/// A flat leaves its block's roof out; a very small flat is asked about; the roof faces of the
/// drawn house are front, back, left and right as seen from the street (Gál Timea, 2026-12-05).
void main() {
  test('a flat: the roof is not a place and its zones are only its walls and balcony', () {
    final a = HomeAnswers();
    a.update((x) {
      x.type = BuildingType.flat;
      x.spaces = {Space.roof, Space.balcony};
      x.zones = {Zone.roofFront, Zone.flatWall};
    });
    // The places follow the drawing now (none here): never the block's roof.
    expect(a.spaces.contains(Space.roof), isFalse);
    expect(a.zones, {Zone.flatWall});
    expect(a.roofInPlay, isFalse);
  });

  test('a house keeps no flat zones', () {
    final a = HomeAnswers();
    a.update((x) {
      x.type = BuildingType.house;
      x.zones = {Zone.roofFront, Zone.flatBalcony};
    });
    expect(a.zones, {Zone.roofFront});
  });

  test('under 10 m² a flat is asked about, and new sizes ask again', () {
    final a = HomeAnswers();
    a.setFlatWidth(2);
    a.setFlatDepth(4);
    expect(a.flatSmall, isTrue);
    expect(a.flatSmallAsked, isTrue);
    a.update((x) => x.flatSmallOk = true);
    expect(a.flatSmallAsked, isFalse);
    a.setFlatDepth(4.2);
    expect(a.flatSmallAsked, isTrue);
    a.setFlatDepth(5);
    expect(a.flatSmall, isFalse);
  });

  HomeModel house(RoofShape roof, double roadY) => HomeModel(
        outline: const [V3(-6, -4), V3(6, -4), V3(6, 4), V3(-6, 4)],
        heightM: 6,
        roof: roof,
        pitchDeg: 35,
        roads: [
          (3.0, [V3(-30, roadY), V3(30, roadY)]),
        ],
      );

  test('the roof side towards the street is the front', () {
    final south = roofFaceZones(house(RoofShape.gable, -20));
    final north = roofFaceZones(house(RoofShape.gable, 20));
    expect(south.values.toSet(), {Zone.roofFront, Zone.roofBack});
    // The street on the other side: the sides swap.
    expect(north['roof:0'], isNot(south['roof:0']));
    expect(roofFaceZones(house(RoofShape.flat, -20)), {'roof:0': Zone.roofWhole});
  });

  test('a hipped roof has four different sides, left and right as seen from the street', () {
    final z = roofFaceZones(house(RoofShape.hip, -20));
    expect(z.values.toSet(), {Zone.roofFront, Zone.roofBack, Zone.roofLeft, Zone.roofRight});
    final other = roofFaceZones(house(RoofShape.hip, 20));
    final rightSouth = z.entries.firstWhere((e) => e.value == Zone.roofRight).key;
    // Seen from the north, the end that was on the right is on the left.
    expect(other[rightSouth], Zone.roofLeft);
  });

  test('a side of the roof is kept by what is on it; nothing marked leaves it free', () {
    final a = HomeAnswers();
    a.setRoofSide(Zone.roofFront, (k) => k.whys.add(KeepWhy.panels));
    expect(a.zones, {Zone.roofFront});
    expect(a.keeps[Zone.roofFront]!.complete, isFalse);
    a.setRoofSide(Zone.roofFront, (k) => k
      ..panelsW = 4
      ..panelsH = 2);
    expect(a.keeps[Zone.roofFront]!.complete, isTrue);
    a.setRoofSide(Zone.roofFront, (k) => k.whys.remove(KeepWhy.panels));
    expect(a.zones, isEmpty);
    expect(a.keeps, isEmpty);
  });

  test("a flat's wall: all of it or a part, with a reason", () {
    final a = HomeAnswers();
    a.update((x) => x.type = BuildingType.flat);
    a.setFlatKeep('wall', (k) => k.extent = KeepExtent.part);
    expect(a.flatKeeps['wall']!.done(false), isFalse);
    a.setFlatKeep('wall', (k) {
      k.s = 2;
      k.z = 1;
      k.whys.add(KeepWhy.rules);
    });
    expect(a.flatKeeps['wall']!.done(false), isTrue);
    expect(a.zones, {Zone.flatWall});
    expect(a.keeps[Zone.flatWall]!.whys, {KeepWhy.rules});
    // The same choice again: nothing kept there.
    a.setFlatKeep('wall', (k) => k.extent = null);
    expect(a.zones, isEmpty);
    a.setFlatKeep('balcony:0', (k) {
      k.extent = KeepExtent.part;
      k.whys.add(KeepWhy.notWanted);
    });
    expect(a.flatKeeps['balcony:0']!.done(true), isFalse);
    a.setFlatKeep('balcony:0', (k) => k.railing = 'left');
    expect(a.flatKeeps['balcony:0']!.done(true), isTrue);
    expect(a.zones, {Zone.flatBalcony});
  });
}
