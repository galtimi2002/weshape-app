import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

/// Where, how thick and of what the wall and roof insulation is; thickness in mm or as the
/// R-value on a US pack (Gál Timea, 2026-12-05).
void main() {
  test('no insulation, or not known, settles the wall', () {
    final a = HomeAnswers();
    expect(a.insDone(false, askPlace: true, us: false), isFalse);
    a.setInsPlace(false, InsulationPlace.none);
    expect(a.wallInsulation, InsulationLevel.none);
    expect(a.insDone(false, askPlace: true, us: false), isTrue);
    a.setInsPlace(false, InsulationPlace.unknown);
    expect(a.wallInsulation, InsulationLevel.unknown);
    expect(a.insDone(false, askPlace: true, us: false), isTrue);
  });

  test('in mm the material is asked too', () {
    final a = HomeAnswers();
    a.setInsPlace(false, InsulationPlace.outside);
    expect(a.wallInsulation, isNull);
    a.setInsLevel(false, InsulationLevel.medium);
    expect(a.insDone(false, askPlace: true, us: false), isFalse);
    a.setInsMaterial(false, InsulationMaterial.graphiteEps);
    expect(a.insDone(false, askPlace: true, us: false), isTrue);
    // Another place keeps the answers.
    a.setInsPlace(false, InsulationPlace.inside);
    expect(a.wallMaterial, InsulationMaterial.graphiteEps);
  });

  test('the R-value on the pack gives the level, and no material is asked', () {
    final a = HomeAnswers();
    a.setInsPlace(true, InsulationPlace.slope);
    a.setInsByR(true, true);
    a.setInsR(true, 19);
    expect(a.roofInsulation, InsulationLevel.thick);
    expect(a.insDone(true, askPlace: true, us: false), isTrue);
    expect(HomeAnswers.levelForR(13), InsulationLevel.medium);
    expect(HomeAnswers.levelForR(6), InsulationLevel.thin);
    // Another number: nothing until it is typed.
    a.setInsR(true, null, other: true);
    expect(a.insDone(true, askPlace: true, us: false), isFalse);
    a.setInsR(true, 49, other: true);
    expect(a.roofInsulation, InsulationLevel.thick);
    expect(a.roofROther, isTrue);
    // US units start on the R-value.
    expect(HomeAnswers().insByR(false, true), isTrue);
  });

  test('the answers are kept', () {
    final a = HomeAnswers();
    a.setInsPlace(true, InsulationPlace.atticFloor);
    a.setInsByR(true, true);
    a.setInsR(true, 30);
    a.setRoofM2(120);
    final b = HomeAnswers.fromJsonForTest(a.toJson());
    expect(b.roofPlace, InsulationPlace.atticFloor);
    expect(b.roofByR, isTrue);
    expect(b.roofR, 30);
    expect(b.roofM2, 120);
  });
}
