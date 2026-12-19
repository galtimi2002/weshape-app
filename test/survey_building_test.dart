import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

/// The building step from the survey of the plot (Gál Timea, 2026-12-04): type, floors and area
/// come from the drawing; the basement and the attic are heated now, to be heated, or not.
void main() {
  const lat = 46.77, lon = 23.6;
  // About 10 m east-west and 8 m north-south: about 80 m².
  const dLat = 8 / 111195.0, dLon = 10 / (111195.0 * 0.6845);
  final rect = [
    [lat, lon],
    [lat, lon + dLon],
    [lat + dLat, lon + dLon],
    [lat + dLat, lon],
  ];

  HomeAnswers house(int floors) {
    final a = HomeAnswers()..place = const AssessmentPlace(lat: lat, lon: lon, country: 'RO');
    // As the app does: the drawing's changes go through update().
    a.update((x) {
      x.startDrawingHome();
      x.setDrawnHome(rect);
      x.setDrawnHomeFloors(floors);
      x.endDrawingHome();
    });
    return a;
  }

  test('a drawn house with its floors: type, floors and area follow, the attic is 70%', () {
    final a = house(2);
    expect(a.fromSurvey, isTrue);
    expect(a.type, BuildingType.house);
    expect(a.floors, 2);
    expect(a.livingM2, closeTo(160, 4));
    expect(a.area, closeTo(160, 4));
    expect(a.hasAttic, isTrue); // the roof is not flat
    expect(a.atticAreaM2, closeTo(56, 2));
    a.dispose();
  });

  test('the basement and the attic count where heated now, and in the area to heat when wanted', () {
    final a = house(2);
    a.update((x) => x.uses = {Use.heating});
    expect(a.surveyComplete, isFalse);
    a.setCellar(true);
    a.setCellarHeat(ExtraHeat.now);
    a.setAtticHeat(ExtraHeat.want);
    expect(a.surveyComplete, isTrue);
    expect(a.heatedNowM2, closeTo(240, 6)); // 2 floors and the basement
    expect(a.area, closeTo(240, 6));
    expect(a.heatedWantM2, closeTo(296, 8)); // and the attic
    expect(a.toJson()['areaWanted'], closeTo(296, 8));
    // The parts go too, for the basement and attic in the heating (KAN-215).
    expect(a.toJson()['livingM2'], closeTo(160, 4));
    expect(a.toJson()['cellarM2'], closeTo(80, 2));
    expect(a.toJson()['atticAreaM2'], closeTo(56, 2));
    a.setAtticHeat(ExtraHeat.no);
    a.setCellar(false);
    expect(a.heatedWantM2, closeTo(160, 4));
    expect(a.toJson()['cellarM2'], isNull);
    a.dispose();
  });

  test('the attic is never larger than the footprint', () {
    final a = house(1);
    a.setAtticM2(500);
    expect(a.atticAreaM2, closeTo(a.houseFootprintM2, 1e-9));
    a.setAtticM2(40);
    expect(a.atticAreaM2, 40);
    a.dispose();
  });

  test('no basement: its insulation is not kept', () {
    final a = house(1);
    a.update((x) => x.floorInsulation = FloorInsulation.insulated);
    a.setCellar(false);
    expect(a.floorInsulation, isNull);
    expect(a.toJson()['cellar'], isFalse);
    a.dispose();
  });
}
