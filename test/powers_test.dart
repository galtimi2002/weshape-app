import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

/// What powers what now, and what to power when going green (Gál Timea, 2026-12-04, agreed with the
/// engineer).
void main() {
  test('what powers each use gives the bills to ask about; nothing is ticked for them in what to power', () {
    final a = HomeAnswers();
    a.togglePower(Use.hotWater, Power.mains);
    a.togglePower(Use.cooking, Power.gasBottles);
    a.togglePower(Use.cooking, Power.wood);
    expect(a.sources, {Source.mains, Source.gasBottles, Source.wood});
    // Nothing is ticked for them: "now" and "new" only guide.
    expect(a.uses, isEmpty);
    a.toggleUse(Use.pool);
    a.togglePower(Use.appliances, Power.mains);
    expect(a.uses, {Use.pool});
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

  test('new uses: a card each for what is ticked and not powered today; a planned car does not go on', () {
    final a = HomeAnswers();
    a.togglePower(Use.appliances, Power.mains);
    a.togglePower(Use.pool, Power.gasBottles);
    expect(a.asksNewUses, isFalse); // the pool is powered today: not new
    a.toggleUse(Use.car);
    a.toggleUse(Use.cooling);
    expect(a.newUseCards, [Use.car, Use.cooling]);
    // Cooking today gets its card too: how often they cook (KAN-340).
    a.togglePower(Use.cooking, Power.pipedGas);
    a.toggleUse(Use.cooking);
    expect(a.uses.contains(Use.cooking), isTrue);
    expect(a.newUseCards, [Use.car, Use.cooling, Use.cooking]);
    a.toggleUse(Use.cooking);
    expect(a.newUseDone(Use.car), isFalse);
    a.update((x) => x.carHave = false);
    expect(a.newUseDone(Use.car), isFalse); // only planned: coming soon, no going on
    a.update((x) => x..carHave = true..carKmYear = 12000);
    expect(a.newUseDone(Use.car), isFalse);
    a.update((x) => x.carCharge = CarCharge.mixed);
    expect(a.newUseDone(Use.car), isTrue);
    a.update((x) => x.coolWhat = CoolWhat.some);
    expect(a.newUseDone(Use.cooling), isFalse);
    a.update((x) => x.coolRooms = 2);
    expect(a.newUseDone(Use.cooling), isTrue);
    final back = HomeAnswers.fromJsonForTest(a.toJson());
    expect(back.carCharge, CarCharge.mixed);
    expect(back.coolRooms, 2);
    a.dispose();
  });
}
