import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

/// What powers what now, and what to power when going green (Gál Timea, 2026-12-04, agreed with the
/// engineer).
void main() {
  test('what powers each use gives the bills to ask about; everything is to power until they change it', () {
    final a = HomeAnswers();
    a.togglePower(Use.hotWater, Power.mains);
    a.togglePower(Use.cooking, Power.gasBottles);
    a.togglePower(Use.cooking, Power.wood);
    expect(a.sources, {Source.mains, Source.gasBottles, Source.wood});
    // Everything is ticked to start with: what they have now and the rest as new.
    expect(a.uses, Use.values.toSet());
    // They take out the pool: from now on what they want is theirs.
    a.toggleUse(Use.pool);
    a.togglePower(Use.appliances, Power.mains);
    expect(a.uses, Use.values.toSet()..remove(Use.pool));
    // Untick: the source goes when nothing uses it.
    a.togglePower(Use.cooking, Power.wood);
    expect(a.sources.contains(Source.wood), isFalse);
    a.dispose();
  });

  test('a heat pump runs on mains; only a solar water heater or by hand is "nothing" to pay', () {
    final a = HomeAnswers();
    a.togglePower(Use.pool, Power.heatPump);
    expect(a.sources, {Source.mains});
    final b = HomeAnswers();
    b.togglePower(Use.hotWater, Power.solarWater);
    expect(b.sources, {Source.nothing});
    a.dispose();
    b.dispose();
  });

  test('gas bottles: winter and summer only when they heat; saved and read back', () {
    final a = HomeAnswers();
    a.togglePower(Use.cooking, Power.gasBottles);
    expect(a.bottlesHeat, isFalse);
    a.togglePower(Use.heating, Power.gasBottles);
    expect(a.bottlesHeat, isTrue);
    final back = HomeAnswers.fromJsonForTest(a.toJson());
    expect(back.powers[Use.heating], {Power.gasBottles});
    expect(back.powers[Use.cooking], {Power.gasBottles});
    expect(back.usesChosen, isFalse);
    // A draft from before what powers what was asked: both seasons, and its uses are its own.
    final old = HomeAnswers.fromJsonForTest({'uses': ['heating'], 'sources': ['gasBottles']});
    expect(old.bottlesHeat, isTrue);
    expect(old.usesChosen, isTrue);
    a.dispose();
    back.dispose();
    old.dispose();
  });
}
