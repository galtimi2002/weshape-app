import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/building.dart';
import '../../core/units/units.dart';
import 'free_area.dart';
import 'home_3d.dart';
import 'home_union.dart';
import 'plot_estimate.dart';

/// Who the assessment is for (question 1). Only [home] is open for now.
enum Audience { home, farm, business, community, village, site }

/// What the person wants to power (question 3, pick any). [heating] is heating only since cooling and a
/// pool's heating have rows of their own (Gál Timea, 2026-12-04, agreed with the engineer).
enum Use { appliances, cooking, heating, cooling, hotWater, car, pool, pumping }

/// What powers one use today (Gál Timea, 2026-12-04, agreed with the engineer): asked for each use, so
/// nothing is assumed about which source does what (water heated with electricity, or boiled on the
/// stove). [stove]: boiled on the cooking stove; [solarWater]: a solar water heater; [byHand]: no energy.
enum Power { mains, generator, solarPanels, pipedGas, gasBottles, wood, pellets, district, stove, solarWater, heatPump, byHand }

enum BuildingType { house, flat }

enum BuildEra { before1960, from1960, from1990, from2010, unknown }

/// What the building is made of (backend `RoofSafety.Material`): with the age and a renovated roof
/// it says whether the roof can carry panels.
/// What the walls are built of, in groups people recognise (Gál Timea, 2026-12-05). Saved before
/// that, `stoneAdobe` reads as [stone].
enum BuildMaterial { brick, aerated, concreteBlock, concrete, stone, earth, wood, metal, plant, mixed, unknown }

/// Words people may type for each material, in no language in particular: brand names and
/// everyday words (the names in every language of the app are searched too).
const buildMaterialKeywords = {
  BuildMaterial.brick: 'porotherm poroton caramida tegla ziegel brick',
  BuildMaterial.aerated: 'ytong siporex hebel bca aac cellet cellbeton celular gazbeton gasbeton porenbeton',
  BuildMaterial.concreteBlock: 'bolțari boltari cinder breeze cmu hollow block salak schlacke batako',
  BuildMaterial.concrete: 'panel plattenbau beton concrete monolit',
  BuildMaterial.stone: 'stone piatra ko kamen stein',
  BuildMaterial.earth: 'adobe cob chirpici valyog paianta patics rammed wattle daub lehm',
  BuildMaterial.wood: 'lemn fa holz timber log osb clt',
  BuildMaterial.metal: 'container sandwich tabla steel acel mabati zinc yero',
  BuildMaterial.plant: 'bamboo straw reed stuf paie nad szalma',
  BuildMaterial.mixed: '',
  BuildMaterial.unknown: '',
};

enum Renovation { walls, roof, windows, heating, none, unknown }

enum RenovationAge { recent, middle, old }

enum InsulationLevel { none, thin, medium, thick, unknown }

enum FloorInsulation { none, insulated, unknown }

/// What the outer doors are like (Gál Timea, 2026-12-05).
enum DoorKind { oldWood, insulated, metal, glass, unknown }

/// What the doors to the unheated parts (basement, attic, garage, stairwell) are like.
enum InnerDoors { insulated, plain, open, none, unknown }

/// Where a wall's or the roof's insulation is (Gál Timea, 2026-12-05): the roof's in the slope or
/// on the attic floor, the wall's outside, inside or within it.
enum InsulationPlace { slope, atticFloor, both, outside, inside, cavity, none, unknown }

/// What the insulation is made of. A US pack gives the R-value instead, which already says this.
enum InsulationMaterial { rockWool, glassWool, eps, graphiteEps, pur, cellulose, woodFibre, traditional, unknown }

/// The uses ticked as new (Gál Timea, 2026-12-05): a few questions each, for their kWh.
enum CarCharge { home, mixed, elsewhere }

enum CoolWhat { whole, some }

enum PoolCover { covered, open, indoor }

enum PumpSource { well, surface, tank }

enum CookOften { rarely, once, more }

/// A basement or an attic: heated now, to be heated with the green energy, or not at all
/// (Gál Timea, 2026-12-04). Heated now means it stays heated.
enum ExtraHeat { now, want, no }

enum WindowKind { single, doubleOld, doubleNew, triple, mix, unknown }

/// How the home gets energy today (question 5, pick any; [nothing] stands alone).
/// How the home gets its energy today. Equipment of its own is not asked: the bills are
/// what renewable energy would replace.
/// What the home uses for energy. [wood] is firewood or charcoal; [pellets] apart, so nobody has to
/// type 0 for the one they do not use (decided with Gál Timea, 2026-11-21).
enum Source { mains, pipedGas, district, gasBottles, wood, pellets, generator, nothing }


/// Unit of the gas bill (backend `GasBill.Unit`): cubic metres, kWh, MJ (Hungarian bills), or the US
/// therm and CCF (a hundred cubic feet).
enum GasUnit { m3, kwh, mj, therm, ccf }

/// Unit of a gas bottle's size (backend `GasBottle.Unit`): litres of the bottle, kg of gas, US gallons,
/// pounds of gas (US tanks: 20 lb).
enum BottleUnit { litre, kg, gallon, lb }

/// What a bottle's litres mean: the size of the bottle as written on it (filled only to about 80%), or
/// the liquid gas put in (paid by the litre where bottles are refilled). Backend `GasBottle.Unit`
/// LITRE and LITRE_LIQUID.
enum BottleLitres { bottle, gas }

/// How firewood is measured (backend `Firewood.Unit`): stacked, loose or solid cubic metres, 100 kg
/// (mázsa, quintal), tonnes, or US cords.
enum WoodUnit { stacked, loose, solid, quintal, tonne, cord }

/// How pellets are counted (backend `Pellets.Unit`): bags (of [HomeAnswers.pelletBagKg]), kg, tonnes,
/// or US short tons (907 kg).
enum PelletUnit { bag, kg, tonne, shortTon }

/// The unit of the heat on a district heating bill (backend `DistrictHeat.Unit`): kWh, MWh, GJ (Hungary),
/// Gcal (Romania).
enum DistrictUnit { kwh, mwh, gj, gcal }

/// Where there is free space (question 8, pick any; [nowhere] stands alone).
enum Space { roof, garden, land, balcony, notSure, nowhere }

/// [none]: only for the garden, when someone who was not sure has no garden or yard after all.
enum AreaSize { small, medium, large, none }

/// How much of their garden or yard is free for equipment (Gál Timea, 2026-12-03): all of it,
/// a part they draw on the plot, or none.
enum GardenFree { all, part, none }

enum Facing { south, eastWest, north, flat }

enum Ownership { own, building, rent, shared }

enum Priority { upfront, running, environment, reliable, balanced }

/// Animals, food waste and crop residue (pick any; [none] stands alone).
enum Animals { few, foodWaste, crops, none }

/// Which animals (backend `Biogas.Animal`): only kind and number are asked, the manure is worked out.
enum AnimalKind { cattle, pigs, poultry, horses, sheepGoats }

/// What stays on the fields after the harvest (backend `CropResidue.Crop`).
enum CropKind { maize, wheatBarley, sunflower, rapeseed, vineyardOrchard }

enum MassUnit { kg, lb }

/// How often the power goes out (backend `Battery.Cuts`).
enum PowerCuts { never, hardlyEver, monthly, mostDays }

/// How long a cut usually lasts (backend `Battery.CutLength`).
enum CutLength { underHour, hours, overDay }

enum RiverAccess { through, others, cannot, notSure }

/// The kind of firewood burnt (backend `Firewood.Kind`).
enum WoodKind { hardwood, softwood, mixed, unknown }

enum WindExposure { open, some, lots }

/// Parts of the place the person does not want anything on (question 13). Left and right
/// are as seen from the street.
enum Zone { roofFront, roofBack, roofLeft, roofRight, roofWhole, frontYard, backYard, sideLeft, sideRight, flatWall, flatBalcony }

/// In a block only the flat's own walls and balcony can be kept free: the block's roof is not
/// theirs and nothing goes on it (Gál Timea, 2026-12-05).
const flatZones = [Zone.flatWall, Zone.flatBalcony];

/// The parts of the plot around the house, which can be missing at someone's place.
const groundZones = [Zone.frontYard, Zone.backYard, Zone.sideLeft, Zone.sideRight];

/// Something on the plot that the map does not show: each is marked on its own (one tree
/// is one mark, with its own height; a row of trees is drawn around; Gál Timea, 2026-11-29).
enum NewThingKind { building, pool, tree, treeRow, other }

/// Whether something could go on the new thing (on a building's roof, say): [unsure] when
/// it may not bear it (light, temporary).
enum NewUse { yes, no, unsure }

/// How tall a tree is, in bands: under 5 m, 5–10 m, 10–20 m, over 20 m. What matters for its
/// shade, and for a wind turbine near it.
enum TreeHeight { low, medium, tall, veryTall }

/// The roof's shape, as picked over the 3D drawing of question 13.
enum RoofShape { gable, hip, gambrel, dutchGable, flat }

/// A gambrel (barn) roof: on each side a steep lower slope and a shallow upper one
/// [Engineer, 2026-12-03: the usual 60° and 30°], the lower one over this share of the
/// half-width (Gál Timea, 2026-12-03).
const gambrelLowerDeg = 60.0, gambrelUpperDeg = 30.0, gambrelLowerShare = 0.4;

/// A Dutch gable roof: a hipped roof with a small gable on top. Its hipped ends rise over this
/// share of the half-width, then the gable wall stands up to the ridge [Engineer, 2026-12-03].
const dutchGableHipShare = 0.5;

/// Whether a flat in a block has a yard or garden: none, one shared by the whole block, or
/// one of its own.
enum YardShare { none, shared, own }

/// How steep the roof is: about 15°, 35° or 45°.
enum RoofPitch { low, medium, steep }

/// What can be put on the roof in the 3D picture of the person's home.
const roofThingKinds = ['chimney', 'skylight', 'dormer', 'other'];

/// The most chimneys one family house can have (Gál Timea, 2026-11-29); the rest is limited by the
/// room on the roof. Balconies: on a house, and on a flat in a block.
const roofThingMax = {'chimney': 5};
const balconyMaxHouse = 6;
const balconyMaxFlat = 3;

/// The size of each thing on the roof, m: across and along the slope.
const roofThingSize = {
  'chimney': (0.6, 0.6),
  'skylight': (1.0, 0.8),
  'dormer': (1.5, 1.5),
  'other': (0.8, 0.5),
};

/// Room kept free round each thing on the roof, m (for fixing it, for water to run off).
const roofThingClearM = 0.5;

/// The share of the roof things may take, with the room round them: the edges, the ridge
/// and the eaves stay free.
const roofUsableShare = 0.7;

/// The parts of each roof shape that can be kept free.
const roofZones = {
  RoofShape.gable: [Zone.roofFront, Zone.roofBack],
  RoofShape.hip: [Zone.roofFront, Zone.roofBack, Zone.roofLeft, Zone.roofRight],
  RoofShape.gambrel: [Zone.roofFront, Zone.roofBack],
  RoofShape.dutchGable: [Zone.roofFront, Zone.roofBack, Zone.roofLeft, Zone.roofRight],
  RoofShape.flat: [Zone.roofWhole],
};

/// Why a part is kept free; more than one can be true (a chimney and a window).
enum KeepWhy { chimney, window, notWanted, hardToReach, rules, panels }

/// What can be on a side of the roof (Gál Timea, 2026-12-05): solar panels already there and a
/// roof window (with their size) and a chimney only take their place; "not wanted" and "the rules
/// forbid it" keep the whole side free.
const roofSideWhys = [KeepWhy.panels, KeepWhy.window, KeepWhy.chimney, KeepWhy.notWanted, KeepWhy.rules];

/// Why a flat's wall or balcony, or part of it, is kept free.
const flatKeepWhys = [KeepWhy.notWanted, KeepWhy.rules, KeepWhy.hardToReach];

/// How much of a flat's wall or balcony is kept free.
enum KeepExtent { whole, part }

/// One wall of a flat (`wall`, or `side` round the corner) or one balcony (`balcony:<i>`) kept
/// free (Gál Timea, 2026-12-05): all of it, or a part. On a wall the part is a rectangle (middle
/// [s] m along the side, [z] m above the floor, [w] × [h] m); on a balcony a side of its railing.
class FlatKeep {
  KeepExtent? extent;
  double? s;
  double? z;
  double w = 1.5;
  double h = 1.2;

  /// `front`, `left` or `right` (as seen facing the balcony).
  String? railing;
  Set<KeepWhy> whys = {};

  /// Answered: the part marked (when only a part) and at least one reason.
  bool done(bool balcony) {
    if (extent == null) return true;
    if (whys.isEmpty) return false;
    if (extent == KeepExtent.part) return balcony ? railing != null : s != null && z != null;
    return true;
  }

  Map<String, Object?> toJson() => {
        'extent': extent?.name,
        's': s,
        'z': z,
        'w': w,
        'h': h,
        'railing': railing,
        'whys': [for (final y in whys) y.name],
      };

  static FlatKeep fromJson(Object? json) {
    final k = FlatKeep();
    if (json is Map) {
      k.extent = _enum(KeepExtent.values, json['extent']);
      k.s = (json['s'] as num?)?.toDouble();
      k.z = (json['z'] as num?)?.toDouble();
      k.w = (json['w'] as num?)?.toDouble() ?? 1.5;
      k.h = (json['h'] as num?)?.toDouble() ?? 1.2;
      k.railing = json['railing'] as String?;
      k.whys = _enumSet(KeepWhy.values, json['whys']);
    }
    return k;
  }
}

/// Why one part is kept free, and with a window its rough size (m).
class ZoneKeep {
  Set<KeepWhy> whys = {};
  double? windowW;
  double? windowH;

  /// Solar panels already on that side of the roof: how wide and how high they cover, m.
  double? panelsW;
  double? panelsH;

  /// Answered: at least one reason, and with a window or panels their size.
  bool get complete {
    if (whys.isEmpty) return false;
    if (whys.contains(KeepWhy.window) && (windowW == null || windowH == null)) return false;
    if (whys.contains(KeepWhy.panels) && (panelsW == null || panelsH == null)) return false;
    return true;
  }

  Map<String, Object?> toJson() => {
        'whys': [for (final w in whys) w.name],
        'windowW': windowW,
        'windowH': windowH,
        'panelsW': panelsW,
        'panelsH': panelsH,
      };

  static ZoneKeep fromJson(Object? json) {
    final k = ZoneKeep();
    if (json is Map) {
      k.whys = _enumSet(KeepWhy.values, json['whys']);
      // Saved before the reasons were one list: a reason, and with "something there" its things.
      if (!json.containsKey('whys')) {
        final reason = json['reason'];
        final things = json['things'];
        if (reason is String && KeepWhy.values.any((w) => w.name == reason)) {
          k.whys.add(KeepWhy.values.byName(reason));
        }
        if (reason == 'somethingThere' && things is List) {
          if (things.contains('chimney')) k.whys.add(KeepWhy.chimney);
          if (things.contains('window')) k.whys.add(KeepWhy.window);
        }
      }
      k.windowW = (json['windowW'] as num?)?.toDouble();
      k.windowH = (json['windowH'] as num?)?.toDouble();
      k.panelsW = (json['panelsW'] as num?)?.toDouble();
      k.panelsH = (json['panelsH'] as num?)?.toDouble();
    }
    return k;
  }
}

/// The place being assessed.
@immutable
class AssessmentPlace {
  const AssessmentPlace({required this.lat, required this.lon, this.title = '', this.detail = '', this.country});

  final double lat;
  final double lon;

  /// The country the place is in (ISO alpha-2), when known: how floors are numbered there.
  final String? country;

  AssessmentPlace withCountry(String? code) =>
      AssessmentPlace(lat: lat, lon: lon, title: title, detail: detail, country: code ?? country);

  /// What the place is called ("Strada Memorandumului 12"); empty when no name was found.
  final String title;
  final String detail;

  Map<String, Object?> toJson() => {'lat': lat, 'lon': lon, 'title': title, 'detail': detail, 'country': country};

  static AssessmentPlace? fromJson(Object? json) {
    if (json is! Map) return null;
    return AssessmentPlace(
      lat: (json['lat'] as num).toDouble(),
      lon: (json['lon'] as num).toDouble(),
      title: json['title'] as String? ?? '',
      detail: json['detail'] as String? ?? '',
      country: json['country'] as String?,
    );
  }
}

/// Size of one free place (question 8b): a size by comparison, or the exact area.
class SpaceSize {
  AreaSize? size;
  double? exactM2;

  Map<String, Object?> toJson() => {'size': size?.name, 'm2': exactM2};

  static SpaceSize fromJson(Object? json) {
    final s = SpaceSize();
    if (json is Map) {
      s.size = _enum(AreaSize.values, json['size']);
      s.exactM2 = (json['m2'] as num?)?.toDouble();
    }
    return s;
  }
}

T? _enum<T extends Enum>(List<T> values, Object? name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}

Set<T> _enumSet<T extends Enum>(List<T> values, Object? names) => {
      if (names is List)
        for (final n in names)
          if (_enum(values, n) case final T v) v,
    };

List<double?> _doubles(Object? list, int length) => [
      for (var i = 0; i < length; i++)
        list is List && i < list.length ? (list[i] as num?)?.toDouble() : null,
    ];

/// The answers of the home assessment. Kept while the person moves between the tabs, and
/// saved on the device, so someone who leaves to find a bill continues where they stopped.
class HomeAnswers extends ChangeNotifier {
  HomeAnswers() {
    final now = DateTime.now();
    // The last three full months, oldest first.
    months = [for (var k = 3; k >= 1; k--) (now.month - 1 - k) % 12];
  }

  static const _storageKey = 'assessment.home.v2';

  /// Where the person is: the id of the current screen.
  String screen = 'audience';

  /// The units the assessment is filled in, set when it starts; the report uses them. Switching
  /// units means starting again (decided with Gál Timea, 2026-11-21).
  UnitSystem? unitSystem;

  /// Something has been answered: switching units would clear it.
  bool get started => screen != 'audience' || audience != null;

  /// When the person first answered, set once and kept with the answers; sent with the finished
  /// assessment so the report can say when the answers were given, from–to (Gál Timea, 2026-11-22).
  DateTime? startedOn;

  // Every question starts unanswered: nothing is picked for the person, so an answer is
  // always theirs (decided with the team). Null or empty means "not answered yet".
  Audience? audience;
  AssessmentPlace? place;

  Set<Use> uses = {};

  BuildingType? type;
  int? floors;
  int? people;
  int? area;
  bool areaSet = false;

  /// The building step from the survey (Gál Timea, 2026-12-04): whether there is a basement, and
  /// how the basement and the attic are heated. [atticM2] is null while the 70% of the footprint
  /// is taken.
  bool? cellar;

  /// The uses ticked as new (Gál Timea, 2026-12-05). An electric car: had already (else only
  /// planned, "coming soon"), km a year, where it is charged (home 100%, both 50%, elsewhere not
  /// counted). Cooling: the whole home or some rooms. A pool: its area, its cover, months in use,
  /// the water's temperature. Pumping: where from, how deep, litres a day (or the pump's power and
  /// hours). Cooking: how often.
  bool? carHave;
  double? carKmYear;
  CarCharge? carCharge;
  CoolWhat? coolWhat;
  int? coolRooms;
  double? poolM2;
  PoolCover? poolCover;
  int? poolMonths;
  double? poolTempC;
  PumpSource? pumpSource;
  double? pumpDepthM;
  double? pumpLitresDay;
  bool pumpByPower = false;
  double? pumpWatts;
  double? pumpHours;
  CookOften? cookOften;
  ExtraHeat? cellarHeat;
  ExtraHeat? atticHeat;
  double? atticM2;

  BuildEra? era;
  BuildMaterial? material;
  Set<Renovation> renovations = {};
  Map<Renovation, RenovationAge> renovationAge = {};
  InsulationLevel? wallInsulation;
  InsulationLevel? roofInsulation;
  FloorInsulation? floorInsulation;

  // Where, how thick and of what (Gál Timea, 2026-12-05). The thickness stays in [wallInsulation] and
  // [roofInsulation]; given as the R-value on a US pack it is turned into one of those levels too.
  InsulationPlace? wallPlace;
  InsulationPlace? roofPlace;
  InsulationMaterial? wallMaterial;
  InsulationMaterial? roofMaterial;

  /// Thickness given as the R-value on the pack rather than in mm; null: as the units chosen.
  bool? wallByR;
  bool? roofByR;

  /// The US R-value picked or typed (ft²·°F·h/BTU).
  double? wallR;
  double? roofR;

  /// "Another number" picked: the R-value is typed.
  bool wallROther = false;
  bool roofROther = false;

  /// The roof's area typed over the one worked out from the drawing, m².
  double? roofM2;
  WindowKind? windows;

  /// The doors (Gál Timea, 2026-12-05): how many open outside (3 meaning 3 or more), what they are
  /// like, a porch before the front door, and the doors to the unheated parts. Not yet counted.
  int? outerDoors;
  DoorKind? doorKind;
  bool? porch;
  InnerDoors? innerDoors;

  Set<Source> sources = {};

  /// What powers each use today (step "What do you power now, and with what?"); [sources] follows it.
  Map<Use, Set<Power>> powers = {};

  /// The person changed what they want to power (step 2): it no longer follows what they power now.
  bool usesChosen = false;

  /// What each use can be powered by, in the order shown.
  static const powerChoices = <Use, List<Power>>{
    Use.appliances: [Power.mains, Power.generator, Power.solarPanels],
    Use.cooking: [Power.mains, Power.pipedGas, Power.gasBottles, Power.wood],
    Use.heating: [Power.mains, Power.pipedGas, Power.gasBottles, Power.wood, Power.pellets, Power.district],
    // Solar panels too where they often run it already (Gál Timea, 2026-12-04).
    Use.cooling: [Power.mains, Power.solarPanels],
    Use.hotWater: [Power.mains, Power.pipedGas, Power.gasBottles, Power.wood, Power.stove, Power.solarWater],
    Use.car: [Power.mains, Power.solarPanels],
    Use.pool: [Power.mains, Power.solarWater, Power.heatPump, Power.pipedGas, Power.gasBottles],
    Use.pumping: [Power.mains, Power.generator, Power.solarPanels, Power.byHand],
  };

  /// What powers [use] today is ticked or not.
  void togglePower(Use use, Power p) => update((a) {
        final set = {...?a.powers[use]};
        set.contains(p) ? set.remove(p) : set.add(p);
        a.powers = {...a.powers, use: set}..removeWhere((_, v) => v.isEmpty);
        a._syncFromPowers();
      });

  /// What they want to power is ticked or not (step 2): from now on it is theirs.
  void toggleUse(Use use) => update((a) {
        a.usesChosen = true;
        a.uses.contains(use) ? a.uses.remove(use) : a.uses.add(use);
      });

  /// The sources of the bills to ask about follow what powers the uses. Until the person changes them,
  /// nothing is ticked for them in "What would you like to power?": "now" and "new" only guide
  /// them, and they tick what they want (Gál Timea, 2026-12-05).
  void _syncFromPowers() {
    final all = {for (final s in powers.values) ...s};
    sources = {
      if (all.contains(Power.mains) || all.contains(Power.heatPump)) Source.mains,
      if (all.contains(Power.generator)) Source.generator,
      if (all.contains(Power.pipedGas)) Source.pipedGas,
      if (all.contains(Power.gasBottles)) Source.gasBottles,
      if (all.contains(Power.wood)) Source.wood,
      if (all.contains(Power.pellets)) Source.pellets,
      if (all.contains(Power.district)) Source.district,
    };
    if (sources.isEmpty && all.isNotEmpty) sources = {Source.nothing};
  }

  /// Gas bottles also heat the home: their use differs between winter and summer, so both are asked;
  /// otherwise (cooking, hot water) one average month (the engineer, 2026-12-04). Drafts from before
  /// what powers what was asked keep both.
  bool get bottlesHeat => powers.isEmpty || (powers[Use.heating]?.contains(Power.gasBottles) ?? false);

  /// Month indexes 0–11 of the three months asked about.
  List<int> months = [0, 1, 2];
  bool useAverage = false;

  /// The bill is not monthly (two months, a year): the yearly totals are given instead
  /// (decided with Gál Timea, 2026-11-21). For electricity and its payments.
  bool useYear = false;
  double? electricityYearKwh;
  double? paidYear;
  List<double?> electricityKwh = [null, null, null];
  double? electricityAverageKwh;
  List<double?> paid = [null, null, null];
  double? paidAverage;
  String? currency;

  /// The unit on the gas bill: m³ to start with, the person switches to what their bill says (kWh, MJ,
  /// therm, CCF). Not a question of metric or US units (decided with Gál Timea, 2026-11-21).
  GasUnit gasUnit = GasUnit.m3;
  List<double?> gasAmount = [null, null, null];
  List<double?> gasPaid = [null, null, null];

  /// Gas: the yearly totals instead of three months, in [gasUnit] and [currency].
  bool gasUseYear = false;
  double? gasYearAmount;
  double? gasYearPaid;

  /// Power cuts, their usual length, and whether the person wants to be fully off the grid; asked
  /// only on the grid (docs/decisions/2026-11-14-power-cuts-back.md in the backend).
  PowerCuts? cuts;
  CutLength? cutLength;
  bool? independent;

  /// "I don't know" to full independence: a neutral answer, as some people genuinely do not know
  /// (feedback, Gál Timea, 2026-12-04). [independent] stays null then; the report plans for staying
  /// on the grid.
  bool independentUnsure = false;

  /// Firewood burnt in a heating season, in [firewoodUnit].
  double? firewoodAmount;
  WoodUnit? firewoodUnit;
  WoodKind? firewoodKind;

  /// Price of one [firewoodUnit] of firewood, in [currency].
  double? firewoodPrice;
  /// Pellets burnt in a heating season, in [pelletsUnit].
  double? pelletsAmount;
  PelletUnit? pelletsUnit;

  /// The weight of one bag, kg (15 kg in Europe, 40 lb in the US unless typed otherwise).
  double? pelletBagKg;

  /// The price of one of [pelletsUnit] (a bag, a kg, a tonne), like the firewood price.
  double? pelletsPrice;

  /// Bottled gas in a winter month and in a summer month (decided with Gál Timea, 2026-11-21: the months
  /// between follow the place's heating need), and the price of one full bottle.
  double? gasBottlesWinter;
  double? gasBottlesSummer;
  double? bottlePrice;

  /// What the generator's fuel (diesel or petrol) costs a month (Gál Timea, 2026-12-04).
  double? generatorFuelPerMonth;

  /// What one litre (or one US gallon, see [generatorFuelPriceUnit]) of its fuel costs (Gál Timea,
  /// 2026-12-04): with the monthly spend this gives the litres it burns.
  double? generatorFuelPrice;

  /// 'litre' or 'gallon', as the price was given.
  String? generatorFuelPriceUnit;

  /// What the generator runs on: 'diesel', 'petrol' or 'unknown' (KAN-216, Gál Timea, 2026-12-19). The
  /// backend counts 'unknown' (and older answers without it) as petrol and says so in the report.
  String? generatorFuelType;

  /// One bottle's size in [bottleUnit]: as written on it (26 L, 11 kg).
  double? bottleSize;
  BottleUnit? bottleUnit;

  /// Only with litres: whether they are the bottle's size or the gas put in.
  BottleLitres? bottleLitres;
  double? districtPerMonth;

  /// District heating paid every month of the year (true) or only in the heating season (false).
  bool? districtWholeYear;

  /// The heat on a month's district heating bill, in [districtUnit]; none when the bill does not say
  /// (paid by m² or a flat fee).
  double? districtHeatAmount;
  DistrictUnit districtUnit = DistrictUnit.kwh;
  bool districtNotOnBill = false;


  Set<Space> spaces = {};
  Map<Space, SpaceSize> sizes = {};
  Facing? facing;

  /// Which way the balcony or wall faces (the panels hang almost upright there); not flat.
  Facing? balconyFacing;

  Ownership? ownership;
  Priority? priority;

  Set<Animals> animals = {};
  Map<AnimalKind, int> animalCounts = {};

  /// Food waste a week, in [foodWasteUnit].
  double? foodWastePerWeek;
  MassUnit? foodWasteUnit;

  /// Area of each crop, in [cropUnit].
  Map<CropKind, double?> cropArea = {};
  AreaUnit? cropUnit;
  RiverAccess? river;
  WindExposure? wind;

  bool? excludeSomewhere;
  /// Only shapes the drawing of the exclude question; a gable roof is drawn until picked.
  RoofShape? roofShape;

  /// The roof shape drawn: the person's, else the map data's, else a gable roof (a block of
  /// flats: the map's, else flat).
  RoofShape get roofDrawn => noPlot ? (roofFromMap ?? RoofShape.flat) : roofShape ?? roofFromMap ?? RoofShape.gable;

  /// The roof shape the map data gives their building, if any.
  RoofShape? get roofFromMap => switch (mainBuilding?['roofShape']) {
        'flat' => RoofShape.flat,
        'gambrel' => RoofShape.gambrel,
        'gabled' || 'saltbox' => RoofShape.gable,
        'hipped' || 'pyramidal' || 'half_hipped' || 'mansard' => RoofShape.hip,
        _ => null,
      };

  RoofPitch? roofPitch;

  /// The roof's pitch drawn, degrees (an average roof until the person picks one). A gambrel
  /// roof has its own two pitches: the upper one is given here.
  double get roofPitchDeg => roofDrawn == RoofShape.gambrel ? gambrelUpperDeg : switch (roofPitch ?? RoofPitch.medium) {
        RoofPitch.low => 15,
        RoofPitch.medium => 35,
        RoofPitch.steep => 45,
      };

  /// What the person put on their roof in the 3D picture: `kind` (one of [roofThingKinds]),
  /// `x`, `y` (m east and north of the middle of the building), for the building [homeFor].
  List<Map<String, dynamic>> roofThings = [];

  /// Their balconies: `wall` (side of the outline), `along` (0–1 along it), `level` (1: ground
  /// floor), `widthM`; for the building [homeFor].
  List<Map<String, dynamic>> balconies = [];
  String? homeFor;

  /// In a block: where their flat is (`wall`, `along`, `level`, as a balcony's; `widthM` along
  /// the wall, `depthM` into the building; `windows`: the ones marked as theirs), and the yard
  /// or garden that goes with it: shared or their own, where and how big (`x`, `y`, m from the
  /// middle of the building; `widthM`, `lengthM`).
  Map<String, dynamic>? flatSpot;
  YardShare? yardShare;
  Map<String, dynamic>? yard;

  Map<String, dynamic>? get flatSpotShown =>
      noPlot && homeFor != null && homeFor == mainBuilding?['id'] ? flatSpot : null;
  /// Only a yard or garden of their own counts (Gál Timea, 2026-11-30): one shared by the whole
  /// block is not theirs to decide about, so it is taken as none.
  Map<String, dynamic>? get yardShown =>
      noPlot && yardShare == YardShare.own && homeFor != null && homeFor == mainBuilding?['id'] ? yard : null;

  /// Which floor their flat is on, as they typed it (0: the ground floor).
  int? flatFloor;

  /// Their flat's floor area, m², as in the sale or rental contract or the land register (Gál Timea,
  /// 2026-12-16): the flat may not be a rectangle, so its largest length and width are drawn, and this is
  /// its real area. Null until given.
  double? flatFloorAreaM2;

  /// "I don't know" the floor area: the largest length × width is used, and the report says it is estimated.
  bool flatFloorAreaUnknown = false;

  /// How many floors the block has, as the map data or the person gives it.
  int? get blockFloors => (mainBuilding?['floors'] as num?)?.toInt();

  /// The person says how many floors the block has: its height is that many levels.
  void setBlockFloors(int? n) {
    final id = mainBuilding?['id'] as String?;
    if (id != null) setAroundFloors(id, n);
  }

  /// The person says which floor their flat is on (0: ground floor).
  void setFlatFloor(int? n) {
    flatFloor = n?.clamp(0, 199);
    final f = flatSpot;
    if (f == null || n == null) return;
    if (f['level'] != n + 1) f['windows'] = <Map<String, double>>[];
    f['level'] = n + 1;
    _followFlat();
  }

  /// Their flat is on side [wall] of the block, round [along] it (0–1), on the floor they
  /// typed (else on [level], where the tap was). Its size stays; the windows marked go when it
  /// moves to another side or level.
  /// [end]: put close to an end of that side (0 its start, 1 its end), the flat stays in that
  /// corner of the building whatever its length.
  void setFlatSpot(int wall, double along, int level, {int? end}) {
    _ownHome();
    final before = flatSpot;
    final lv = flatFloor != null ? flatFloor! + 1 : level.clamp(1, 200);
    final same = before != null && before['wall'] == wall && before['level'] == lv;
    flatSpot = {
      'wall': wall,
      'along': _round(along.clamp(0.0, 1.0)),
      'level': lv,
      if (end == 0 || end == 1) 'end': end,
      for (final k in ['widthM', 'depthM', 'heightM'])
        if (flatSizesWaiting[k] ?? (before?[k] as num?)?.toDouble() case final v?) k: v,
      'windows': same ? flatWindowsOf(before) : <Map<String, double>>[],
    };
    _followFlat(moved: true);
  }

  /// The flat's sizes given before it is placed (Gál Timea, 2026-12-05: sizes first, then the tap
  /// on the wall, so the box is placed at its real size): 'widthM', 'depthM', 'heightM'. Not saved.
  Map<String, double> flatSizesWaiting = {};

  /// Under this a flat is asked about: is it really so small? Said yes, it is still worked out as
  /// this much, the least the backend takes (Gál Timea, 2026-12-05).
  static const flatSmallM2 = 10.0;

  /// "Yes, it is this small", said for the sizes given; new sizes ask again.
  bool flatSmallOk = false;

  /// The flat's floor area from its sizes, placed or not yet, m².
  double? get flatSizeM2 {
    final w = flatSize('widthM'), d = flatSize('depthM');
    return w == null || d == null ? null : w * d;
  }

  bool get flatSmall => (flatSizeM2 ?? flatSmallM2) < flatSmallM2;

  /// Waiting on "yes, it is this small".
  bool get flatSmallAsked => flatSmall && !flatSmallOk;

  /// A size of the flat ('widthM', 'depthM' or 'heightM'): of the flat placed, else as given.
  /// What is shown is what counts: the placed flat's own size once it is on the wall.
  double? flatSize(String key) {
    final f = flatSpot;
    return f != null ? (f[key] as num?)?.toDouble() : flatSizesWaiting[key];
  }

  /// All three sizes are given: the flat can be placed.
  bool get flatSizesGiven => ['widthM', 'depthM', 'heightM'].every((k) => flatSize(k) != null);

  /// Taken off the wall (tapped again, or "Remove"): its sizes wait for the next tap.
  void takeFlatAway() {
    final f = flatSpot;
    if (f != null) {
      for (final k in ['widthM', 'depthM', 'heightM']) {
        if (f[k] is num) flatSizesWaiting[k] = (f[k] as num).toDouble();
      }
    }
    flatSpot = null;
    balconies = [];
    flatKeeps = {};
    _syncFlatZones();
  }

  void _setFlatSize(String key, double? m, double lo, double hi) {
    if (key != 'heightM') flatSmallOk = false;
    // Kept for the next placing too, so a flat moved or put back keeps every size given.
    if (m == null) {
      flatSizesWaiting.remove(key);
    } else {
      flatSizesWaiting[key] = m.clamp(lo, hi);
    }
    final f = flatSpot;
    if (f == null) return;
    if (m == null) {
      f.remove(key);
    } else {
      f[key] = m.clamp(lo, hi);
    }
    if (key != 'heightM') _followFlat();
  }

  /// How tall one level of the block is, m: its height over its floors (null: not known).
  double? get blockLevelM {
    final h = (mainBuilding?['heightM'] as num?)?.toDouble();
    final n = blockFloors;
    return h == null || n == null || n <= 0 ? null : h / n;
  }

  /// The flat's rooms are given taller than one level of the block (Gál Timea, 2026-12-05).
  bool get flatTooTall {
    final level = blockLevelM, h = flatSize('heightM');
    return level != null && h != null && h > level + 0.01;
  }

  /// The least length and width of a flat, m (Gál Timea, 2026-11-30): less is not taken.
  static const flatMinM = 2.0;

  /// Whether their flat is given smaller than [flatMinM] either way.
  bool get flatTooSmall {
    final f = flatSpot;
    final w = (f?['widthM'] as num?)?.toDouble(), d = (f?['depthM'] as num?)?.toDouble();
    return (w != null && w < flatMinM) || (d != null && d < flatMinM);
  }

  /// How long their flat is along that side, and how deep into the building, m (null: not
  /// given yet).
  void setFlatWidth(double? m) => _setFlatSize('widthM', m, 0.1, 100.0);

  /// In a block: their flat has a balcony; it goes on their flat's side and floor by itself,
  /// as long as the flat (shorter when they say so).
  bool get flatHasBalcony => inBlock && balconiesShown.isNotEmpty;

  void setFlatBalcony(bool on) {
    final f = flatSpot;
    if (!on || f == null) {
      balconies = [];
      return;
    }
    _ownHome();
    balconies = [
      {'wall': f['wall'], 'along': f['along'], 'level': f['level'], 'widthM': (f['widthM'] as num?)?.toDouble() ?? 3.0},
    ];
  }

  /// A flat on a corner of the block may have a second balcony round the corner (Gál Timea,
  /// 2026-11-30): on side [cornerWall], [cornerAlong] it, as long as the flat is deep.
  void setFlatBalconies(int count, {int? cornerWall, double? cornerAlong}) {
    final f = flatSpot;
    if (count <= 0 || f == null) {
      balconies = [];
      return;
    }
    setFlatBalcony(true);
    if (count >= 2 && cornerWall != null && cornerAlong != null) {
      balconies.add({
        'wall': cornerWall,
        'along': _round(cornerAlong.clamp(0.0, 1.0)),
        'level': f['level'],
        'widthM': (f['depthM'] as num?)?.toDouble() ?? 3.0,
        'corner': true,
      });
    }
  }

  /// A corner flat with one balcony: the person says on which side it is ([corner]: round
  /// the corner, on side [cornerWall] at [cornerAlong]; else on the flat's own side).
  void setFlatBalconySide({required bool corner, int? cornerWall, double? cornerAlong}) {
    if (!corner) {
      setFlatBalcony(true);
      return;
    }
    setFlatBalconies(2, cornerWall: cornerWall, cornerAlong: cornerAlong);
    balconies.removeWhere((b) => b['corner'] != true);
  }

  /// Clears what was given in the 3D step (Gál Timea, 2026-11-30), to start it again: the roof, what
  /// is on it, the balconies, the flat and its yard; in a block, the floors typed too.
  void resetHome() {
    final main = mainBuilding;
    if (inBlock && main != null && main['from'] == 'person') {
      main.remove('floors');
      setAroundHeight(main['id'] as String, null);
    }
    roofShape = null;
    roofPitch = null;
    roofThings = [];
    balconies = [];
    flatSpot = null;
    flatFloor = null;
    flatFloorAreaM2 = null;
    flatFloorAreaUnknown = false;
    yard = null;
    yardShare = null;
    nextWindowW = null;
    nextWindowH = null;
    homeTool = null;
    homeNotice = null;
    homePage = 0;
  }

  /// In a block, clears only the part of the flat questions on screen ([page]): the floors,
  /// the flat's sizes (its place stays), its windows and balconies, or its yard.
  void resetFlatPage(int page) {
    final f = flatSpot;
    if (page == 1) homeTool = 'flat';
    switch (page) {
      case 0:
        final main = mainBuilding;
        if (main != null && main['from'] == 'person') {
          main.remove('floors');
          setAroundHeight(main['id'] as String, null);
        }
        flatFloor = null;
        // The flat was marked on a floor given here: it goes with it.
        flatSpot = null;
        balconies = [];
      case 1:
        // Where the flat is and its sizes: the flat goes, and with it what hangs on it (its
        // windows and balconies).
        flatSpot = null;
        flatSizesWaiting = {};
        flatFloorAreaM2 = null;
        flatFloorAreaUnknown = false;
        balconies = [];
      case 2:
        if (f != null) f['windows'] = <Map<String, double>>[];
        balconies = [];
        nextWindowW = null;
        nextWindowH = null;
      case 3:
        yard = null;
        yardShare = null;
    }
    homeNotice = null;
  }

  /// How many balconies their flat has (a corner flat may have two).
  int get flatBalconyCount => inBlock ? balconiesShown.length : 0;

  /// Keeps their balcony on their flat when it moves or changes size (never longer than the
  /// flat); the one round the corner stays only while the flat stays where it is.
  void _followFlat({bool moved = false}) {
    final f = flatSpot;
    if (!inBlock || f == null || balconies.isEmpty) return;
    // The one on the flat's own side, and the one round the corner, as there were.
    final own = balconies.where((x) => x['corner'] != true).firstOrNull;
    final corner = balconies.where((x) => x['corner'] == true).firstOrNull;
    final most = (f['widthM'] as num?)?.toDouble();
    final deep = (f['depthM'] as num?)?.toDouble();
    balconies = [
      if (own != null || (moved && corner != null))
        () {
          final width = ((own ?? corner)!['widthM'] as num).toDouble();
          return <String, dynamic>{
            'wall': f['wall'],
            // A flat kept in a corner has its balcony there too (the picture keeps it on the side).
            'along': switch (f['end']) { 0 => 0.0, 1 => 1.0, _ => f['along'] },
            'level': f['level'],
            'widthM': most != null && width > most ? most : width,
          };
        }(),
      if (corner != null && !moved) {...corner, 'level': f['level'], if (deep != null) 'widthM': deep},
    ];
  }

  /// How long their balcony is, m: at most as long as their flat.
  void setFlatBalconyWidth(double? m) {
    final f = flatSpot;
    if (m == null || balconies.isEmpty || f == null) return;
    final most = (f['widthM'] as num?)?.toDouble();
    balconies.first['widthM'] = most != null && m > most ? most : m.clamp(0.5, 100.0);
  }

  /// The height of their flat's rooms, m (null: not given yet).
  void setFlatHeight(double? m) => _setFlatSize('heightM', m, 1.5, 10.0);

  /// Which part of the flat questions shows (a block of flats: the building, where the flat
  /// is, its windows, its yard, all of it to check). Not saved.
  int homePage = 0;

  void setFlatDepth(double? m) => _setFlatSize('depthM', m, 0.1, 60.0);

  /// The size of the next window they put on their flat, m (null: not given yet). Not saved.
  double? nextWindowW;
  double? nextWindowH;

  /// Puts a window of the size given ([nextWindowW] × [nextWindowH]) with its middle [s] m
  /// along that side and [z] m above the flat's floor; nothing when no size is given.
  /// The space kept between two windows, m (none: side by side they may touch, so four
  /// 2 × 2 m windows fill a 4 × 4 m side).
  static const windowGapM = 0.0;

  /// A window of the size given, its middle at [s] (m along the side) and [z] (m above the
  /// flat's floor), on the flat's side that runs from [from] to [to] along the wall and is
  /// [height] high. It must fit on that side and not cover another window (Gál Timea, 2026-11-30:
  /// four 2 × 2 m windows on a 4 × 4 m side at most); a tap near the edge moves it just inside,
  /// a tap on a place taken moves it to the nearest free one. If none is left, or it is larger
  /// than the side, none is added and [homeNotice] says why ('windowNoRoom', 'windowTooBig').
  void addFlatWindow(double s, double z,
      {required double from, required double to, required double height, bool corner = false}) {
    final f = flatSpot;
    final w = nextWindowW, h = nextWindowH;
    if (f == null || w == null || h == null) return;
    if (w > to - from + 1e-9 || h > height + 1e-9) {
      homeNotice = 'windowTooBig';
      return;
    }
    final windows = flatWindowsOf(f);
    // Only the windows on the same side can be in the way.
    final others = windows.where((o) => (o['corner'] == 1) == corner).toList();
    bool free(double cs, double cz) => !others.any((o) =>
        (cs - o['s']!).abs() < (w + o['w']!) / 2 + windowGapM - 1e-9 &&
        (cz - o['z']!).abs() < (h + o['h']!) / 2 + windowGapM - 1e-9);
    // Where the tap was, kept on the side; if another window is in the way there, the free
    // place nearest to it (Gál Timea, 2026-11-30: a tap a little off should still put it in).
    final s0 = from + w / 2, s1 = to - w / 2, z0 = h / 2, z1 = height - h / 2;
    var cs = s.clamp(s0, s1).toDouble(), cz = z.clamp(z0, z1).toDouble();
    if (!free(cs, cz)) {
      // Every 5 cm on the side, and right beside each window already there.
      const step = 0.05;
      List<double> places(double lo, double hi, Iterable<double> beside) => [
            for (var i = 0; i <= ((hi - lo) / step).ceil(); i++) math.min(lo + i * step, hi),
            for (final b in beside)
              if (b >= lo - 1e-9 && b <= hi + 1e-9) b,
          ];
      final ss = places(s0, s1, [for (final o in others) ...[o['s']! - (o['w']! + w) / 2, o['s']! + (o['w']! + w) / 2]]);
      final zs = places(z0, z1, [for (final o in others) ...[o['z']! - (o['h']! + h) / 2, o['z']! + (o['h']! + h) / 2]]);
      double? best;
      for (final ts in ss) {
        for (final tz in zs) {
          if (!free(ts, tz)) continue;
          final d = (ts - s) * (ts - s) + (tz - z) * (tz - z);
          if (best == null || d < best) {
            best = d;
            cs = ts;
            cz = tz;
          }
        }
      }
      if (best == null) {
        homeNotice = 'windowNoRoom';
        return;
      }
    }
    homeNotice = null;
    f['windows'] = [
      ...windows,
      {'s': _round(cs), 'z': _round(cz), 'w': w, 'h': h, if (corner) 'corner': 1.0},
    ];
  }

  void removeFlatWindow(int i) {
    final f = flatSpot;
    if (f == null) return;
    final list = flatWindowsOf(f);
    if (i >= 0 && i < list.length) list.removeAt(i);
    f['windows'] = list;
  }

  /// The windows they put on their flat: `s` (m along that side), `z` (its middle, m above
  /// the flat's floor), `w` and `h` (its size, m); `corner` 1 for one on its side round the
  /// corner (then `s` is m from the corner inwards). Anything else kept there (a flat saved
  /// before windows had sizes) counts as none.
  static List<Map<String, double>> flatWindowsOf(Map<String, dynamic>? flat) {
    final list = flat?['windows'];
    if (list is! List) return [];
    return [
      for (final v in list)
        if (v is Map && v['s'] is num && v['z'] is num && v['w'] is num && v['h'] is num)
          {
            's': (v['s'] as num).toDouble(),
            'z': (v['z'] as num).toDouble(),
            'w': (v['w'] as num).toDouble(),
            'h': (v['h'] as num).toDouble(),
            // On the flat's side round the corner (a corner flat), `s` from the corner inwards.
            if (v['corner'] == 1 || v['corner'] == true) 'corner': 1.0,
          },
    ];
  }

  /// The floor area of their flat, m²: the area they gave, else (not known, or not given yet) its largest
  /// length × width once the flat is on the wall.
  double? get flatAreaM2 {
    final given = flatFloorAreaM2;
    if (!flatFloorAreaUnknown && given != null && given > 0) return given;
    final f = flatSpotShown;
    final w = f?['widthM'], d = f?['depthM'];
    return w is num && d is num ? w.toDouble() * d.toDouble() : null;
  }

  /// The largest length × width typed, m² (placed on the wall or not yet).
  double? get flatBoxM2 {
    final w = flatSize('widthM'), d = flatSize('depthM');
    return w != null && d != null ? w * d : null;
  }

  /// The floor area is given, or "I don't know" is ticked.
  bool get flatAreaAnswered => flatFloorAreaUnknown || (flatFloorAreaM2 ?? 0) > 0;

  /// The area given is larger than the largest length × width: asked about, not refused.
  bool get flatAreaOverBox {
    final given = flatFloorAreaM2, box = flatBoxM2;
    return !flatFloorAreaUnknown && given != null && box != null && given > box + 0.5;
  }

  /// Their yard or garden is round [x], [y] (m from the middle of the building).
  void setYardAt(double x, double y) {
    _ownHome();
    yard = {
      'x': _round(x),
      'y': _round(y),
      if (yard?['widthM'] is num) 'widthM': yard!['widthM'],
      if (yard?['lengthM'] is num) 'lengthM': yard!['lengthM'],
    };
  }

  /// The yard's width and length, m (null: not given yet).
  void setYardWidth(double? m) {
    final y = yard;
    if (y == null) return;
    if (m == null) {
      y.remove('widthM');
    } else {
      y['widthM'] = m.clamp(1.0, 500.0);
    }
  }

  void setYardLength(double? m) {
    final y = yard;
    if (y == null) return;
    if (m == null) {
      y.remove('lengthM');
    } else {
      y['lengthM'] = m.clamp(1.0, 500.0);
    }
  }

  /// The yard's area, m², once both its width and length are given.
  double? get yardAreaM2 {
    final y = yardShown;
    final w = y?['widthM'], l = y?['lengthM'];
    return w is num && l is num ? w.toDouble() * l.toDouble() : null;
  }

  /// What a tap on the 3D picture puts on the building: a roof thing's kind, `balcony`, `flat`
  /// (where their flat is) or `yard`. Not saved.
  String? homeTool;

  /// What was put on the building, while it is still theirs.
  List<Map<String, dynamic>> get roofThingsShown =>
      !noPlot && homeFor != null && homeFor == mainBuilding?['id'] ? roofThings : const [];
  List<Map<String, dynamic>> get balconiesShown =>
      homeFor != null && homeFor == mainBuilding?['id'] ? balconies : const [];

  /// In a block of flats (no plot of their own): nothing goes on the roof, only on their
  /// balcony (Gál Timea, 2026-11-29).
  bool get inBlock => noPlot;

  /// A flat, drawn in its block or said on the building step: its block's roof is not theirs.
  bool get isFlat => noPlot || type == BuildingType.flat;

  /// How many of [kind] are on the roof.
  int roofThingCount(String kind) => roofThingsShown.where((t) => t['kind'] == kind).length;

  /// Why the last thing could not go on the roof: `max` (as many as a house has), `tooClose`
  /// (too near another one) or `full` (no room left). Not saved.
  String? homeNotice;

  /// Whether one more [kind] (a roof thing or `balcony`) may go on the building, by count.
  bool canAdd(String kind) => kind == 'balcony'
      ? balconiesShown.length < (inBlock ? balconyMaxFlat : balconyMaxHouse)
      : !inBlock && roofThingCount(kind) < (roofThingMax[kind] ?? 1 << 30);

  /// The roof's area, m²: the building's footprint, larger by the slope.
  double get roofAreaM2 {
    final main = mainBuilding;
    if (main == null) return 0;
    final ring = [for (final p in _lonLat(main['outline'])) [p[1], p[0]]];
    final flat = outlineArea(ring);
    if (roofDrawn == RoofShape.flat) return flat;
    if (roofDrawn == RoofShape.gambrel) {
      double c(double deg) => math.cos(deg * math.pi / 180);
      return flat * (gambrelLowerShare / c(gambrelLowerDeg) + (1 - gambrelLowerShare) / c(gambrelUpperDeg));
    }
    return flat / math.cos(roofPitchDeg * math.pi / 180);
  }

  /// The room one thing takes on the roof, with the free room round it, m².
  static double roofThingRoomM2(String kind) {
    final (w, d) = roofThingSize[kind] ?? (1.0, 1.0);
    return (w + 2 * roofThingClearM) * (d + 2 * roofThingClearM);
  }

  /// Puts a thing on the roof at [x], [y] (m from the middle of the building), unless the
  /// house has as many as it can, it is too near another one, or the roof has no room left;
  /// [homeNotice] then says why.
  void addRoofThing(String kind, double x, double y) {
    homeNotice = null;
    if (!canAdd(kind)) {
      homeNotice = 'max';
      return;
    }
    double reach(String k) {
      final (w, d) = roofThingSize[k] ?? (1.0, 1.0);
      return math.max(w, d) / 2;
    }

    var used = roofThingRoomM2(kind);
    for (final t in roofThingsShown) {
      final dx = (t['x'] as num) - x, dy = (t['y'] as num) - y;
      final need = reach(kind) + reach(t['kind'] as String) + roofThingClearM;
      if (dx * dx + dy * dy < need * need) {
        homeNotice = 'tooClose';
        return;
      }
      used += roofThingRoomM2(t['kind'] as String);
    }
    if (used > roofAreaM2 * roofUsableShare) {
      homeNotice = 'full';
      return;
    }
    _ownHome();
    roofThings.add({'kind': kind, 'x': _round(x), 'y': _round(y)});
  }

  void removeRoofThing(int i) {
    if (i >= 0 && i < roofThings.length) roofThings.removeAt(i);
  }

  /// A balcony on side [wall] of the outline, [along] it (0–1), on [level].
  void addBalcony(int wall, double along, int level) {
    if (!canAdd('balcony')) return;
    // In a block, their balconies are on their flat's floor.
    final f = flatSpotShown;
    final onLevel = inBlock && f != null ? (f['level'] as num).toInt() : level;
    _ownHome();
    balconies.add({'wall': wall, 'along': _round(along.clamp(0.0, 1.0)), 'level': onLevel.clamp(1, 200), 'widthM': 3.0});
  }

  void removeBalcony(int i) {
    if (i >= 0 && i < balconies.length) balconies.removeAt(i);
    // What was kept free on the balconies goes with them (their numbers change).
    flatKeeps.removeWhere((k, _) => k.startsWith('balcony:'));
    _syncFlatZones();
  }

  void setBalconyWidth(int i, double m) {
    if (i >= 0 && i < balconies.length) balconies[i]['widthM'] = m;
  }

  /// What was put on another building goes when the first thing is put on this one.
  void _ownHome() {
    final id = mainBuilding?['id'] as String?;
    if (homeFor == id) return;
    homeFor = id;
    roofThings = [];
    balconies = [];
    flatSpot = null;
    yard = null;
  }

  static double _round(double v) => (v * 100).round() / 100;

  /// What the person marked on the map that stands or lies on the land (not trees): kind
  /// (`building`, `pool`, `other`), corners [latitude, longitude] and height, m.
  List<(String, List<List<double>>, double)> get thingShapes {
    final out = <(String, List<List<double>>, double)>[];
    for (var i = 0; i < things.length; i++) {
      final t = i == editing ? _editorJson() : things[i];
      final kind = t['newKind'];
      if (kind != 'building' && kind != 'pool' && kind != 'other') continue;
      final outline = [
        if (t['newOutline'] is List)
          for (final c in t['newOutline'] as List)
            if (c is List && c.length == 2) [(c[0] as num).toDouble(), (c[1] as num).toDouble()],
      ];
      if (outline.length < 3) continue;
      final shift = t['newShift'] is List && (t['newShift'] as List).length == 2
          ? [for (final v in t['newShift'] as List) (v as num).toDouble()]
          : const [0.0, 0.0];
      final ring = [
        for (final c in turned(outline, (t['newRotation'] as num?)?.toDouble() ?? 0)) [c[0] + shift[0], c[1] + shift[1]],
      ];
      final h = switch (kind) {
        'building' => (t['newHeightM'] as num?)?.toDouble() ?? 3.0,
        'pool' => 0.0,
        _ => 2.0,
      };
      out.add((kind as String, ring, h));
    }
    return out;
  }
  Set<Zone> zones = {};
  /// Parts of the plot that this place does not have (no front yard, the house on the boundary).
  Set<Zone> missing = {};
  /// Something the map does not show yet: asked right after the place, over its map. Each
  /// thing marked is kept in [things]; the one being worked on ([editing]) is also in the
  /// `new…` fields below, which the question edits.
  bool? newThing;

  /// Every thing marked, in the order marked, each as the `new…` fields it was edited with.
  List<Map<String, dynamic>> things = [];

  /// Which of [things] the `new…` fields show; null when none is being worked on.
  int? editing;

  /// The thing being worked on was picked again with "Change": a double click then moves it,
  /// even when it is complete. Not saved.
  bool _editPicked = false;

  /// How tall a new building is, m (to its ridge: what casts shade).
  double? newHeightM;

  /// The buildings at the place and within 50 m, from the map, each with its height (m):
  /// `id`, `main` (the building at the place), `areaM2`, `outline` ([longitude, latitude]),
  /// `heightM`, `floors` (levels, when known: rows of windows) and `from`: `map` (the map data
  /// has it), `typical` (our estimate) or `person`.
  List<Map<String, dynamic>> around = [];

  /// The building picked on the map or in the list. Not saved.
  String? aroundPicked;

  /// The building the person said is theirs ("This is my building"), by id; it stays theirs
  /// when the map is read again, whichever building is nearest the place.
  String? aroundMine;

  /// The person's plot round their building, corners [latitude, longitude], once they moved a
  /// corner of our estimate ([plotShown] is the estimate until then); for the building [plotFor].
  List<List<double>>? plot;
  String? plotFor;

  /// "I have no plot of my own" (a flat, a shared yard): no plot is shown.
  bool noPlot = false;

  /// The building said to be theirs (or the one at the place), if the map found one.
  Map<String, dynamic>? get mainBuilding =>
      around.where((b) => b['kind'] != 'tree' && b['main'] == true).firstOrNull;

  Object? _plotKey;
  List<List<double>> _plotEstimate = const [];

  /// The plot shown on the map: the person's, else our estimate round their building (halfway
  /// to the next building, up to the roads). Null without a building, or with [noPlot].
  List<List<double>>? get plotShown {
    final main = mainBuilding;
    if (noPlot || main == null) return null;
    final own = plot;
    if (own != null && own.length >= 3 && plotFor == main['id']) return own;
    final key = Object.hash(identityHashCode(around), around.length, identityHashCode(roads), main['id']);
    if (key != _plotKey) {
      _plotKey = key;
      _plotEstimate = PlotEstimate.around(
        house: _lonLat(main['outline']),
        others: [
          for (final b in around)
            if (b['kind'] != 'tree' && !identical(b, main)) _lonLat(b['outline']),
        ],
        roads: roads,
      );
    }
    return _plotEstimate.length >= 3 ? _plotEstimate : null;
  }

  /// The person moved a corner of the plot: it is theirs from now on.
  void setPlot(List<List<double>> corners) {
    if (corners.length < 3) return;
    plot = corners;
    plotFor = mainBuilding?['id'] as String?;
    noPlot = false;
    // The garden is the plot less the house: its free room follows a new plot.
    if (gardenFree != null) _gardenToSize();
  }

  /// Back to our estimate.
  void resetPlot() {
    plot = null;
    plotFor = null;
    if (gardenFree != null) _gardenToSize();
  }

  /// Whether the plot shown is the person's own (they moved its corners).
  bool get plotByPerson => plot != null && plotFor != null && plotFor == mainBuilding?['id'];

  /// Size of the plot shown, m².
  double? get plotAreaM2 {
    final shown = plotShown;
    return shown == null ? null : outlineArea(shown);
  }

  /// Their building's outline as [latitude, longitude] corners (empty without one).
  List<List<double>> get houseOutline => [for (final p in _lonLat(mainBuilding?['outline'])) [p[1], p[0]]];

  /// The area of their building on the ground, m².
  double get houseFootprintM2 => outlineArea(houseOutline);

  /// A house with its plot on the map: the garden's size comes from it, and the person says how
  /// much of it is free instead of picking a size (Gál Timea, 2026-12-03). Not in a block.
  bool get gardenFromPlot => type != BuildingType.flat && !noPlot && mainBuilding != null && plotShown != null;

  /// The garden or yard: the plot less the house, m² (null without a plot).
  double? get gardenM2 {
    final plot = plotAreaM2;
    return plot == null ? null : math.max(0.0, plot - houseFootprintM2);
  }

  /// How much of it is free, and the parts drawn when only some of it is ([latitude, longitude]
  /// corners each).
  GardenFree? gardenFree;
  List<List<List<double>>> gardenParts = [];

  /// The free room in the garden, m²: all of it, none, or the parts drawn on the plot (outside
  /// the house).
  double get gardenFreeM2 => switch (gardenFree) {
        GardenFree.all => gardenM2 ?? 0,
        GardenFree.part => FreeArea.of(gardenParts, within: plotShown, out: [houseOutline]),
        GardenFree.none || null => 0,
      };

  /// Their answer to "how much of it is free"; the garden's size follows it, as the report reads
  /// the size: the free m², or "none".
  void setGardenFree(GardenFree? v) {
    gardenFree = v;
    if (v != GardenFree.part) gardenParts = [];
    _gardenToSize();
  }

  /// One more part drawn on the plot (a rectangle's corners).
  void addGardenPart(List<List<double>> corners) {
    if (corners.length < 3) return;
    gardenParts = [...gardenParts, [for (final c in corners) List.of(c)]];
    _gardenToSize();
  }

  void clearGardenParts() {
    gardenParts = [];
    _gardenToSize();
  }

  void _gardenToSize() {
    final size = sizeOf(Space.garden);
    switch (gardenFree) {
      case GardenFree.none:
        size
          ..size = AreaSize.none
          ..exactM2 = null;
      case GardenFree.all || GardenFree.part:
        final m2 = gardenFreeM2.roundToDouble();
        size
          ..size = null
          ..exactM2 = m2 > 0 ? m2 : null;
      case null:
        size
          ..size = null
          ..exactM2 = null;
    }
  }

  /// The sides of their drawn building, m: the rectangle as drawn (turning keeps them).
  /// Null when it is drawn as several parts (each side is written on the map then).
  (double, double)? get drawnHomeSides {
    final parts = homeParts(drawnHome);
    if (parts.length != 1) return null;
    final c = parts.single;
    if (c.length < 3) return null;
    return (_metresBetween(c[0], c[1]), _metresBetween(c[1], c[2]));
  }

  /// Where to read what is around their drawn building: its middle and its corners
  /// [latitude, longitude], to about 10 m (so the map reads them once, not at each small change).
  /// Null when none is drawn.
  List<(double, double)>? get drawnHomeReadPoints {
    final ring = _lonLat(drawnHome?['outline']);
    if (ring.isEmpty) return null;
    double r(double v) => (v * 1e4).round() / 1e4;
    final lat = ring.map((c) => c[1]).reduce((x, y) => x + y) / ring.length;
    final lon = ring.map((c) => c[0]).reduce((x, y) => x + y) / ring.length;
    // The corners only for a big drawing: within 20 m of its middle, what is 30 m from its sides
    // is read with the middle (50 m round it), and each point read takes a while.
    final far = ring.any((c) => _metresBetween([lat, lon], [c[1], c[0]]) > 20);
    final points = <(double, double)>[
      (r(lat), r(lon)),
      if (far) for (final c in ring) (r(c[1]), r(c[0])),
    ];
    return points.toSet().toList();
  }

  /// The map's buildings and trees their drawn building covers or touches (id, number, a tree):
  /// a building maybe pulled down since the map was made, or their own building drawn there by
  /// the map in another shape; a tree maybe cut. The drawing is allowed, with a word of warning
  /// and a way to take each off (Gál Timea, 2026-12-04).
  List<(String, int, bool)> get drawnHomeCovers {
    final gaps = drawnHomeGaps(count: 1000);
    final numbers = aroundNumbers;
    // The small trees too (no number): in the way all the same, though they cast no shade.
    final ring = [for (final p in _lonLat(drawnHome?['outline'])) (p[0], p[1])];
    final small = <(String, int, bool)>[];
    if (ring.length >= 3) {
      final lat0 = ring.first.$2;
      const m = 111195.0;
      final k = math.cos(lat0 * math.pi / 180);
      final house = [for (final c in ring) ((c.$1 - ring.first.$1) * m * k, (c.$2 - lat0) * m)];
      for (final t in smallTrees) {
        if (smallTreesGone.contains(t.id)) continue;
        final p = ((t.lon - ring.first.$1) * m * k, (t.lat - lat0) * m);
        final (d, _, _) = _gap(house, [p], closed: false);
        if (d < ((t.heightM ?? minTreeM) * 0.3).clamp(1.0, 6.0)) small.add((t.id, 0, true));
      }
    }
    return [
      ...small,
      for (final g in gaps)
        if (g.kind == HomeGapKind.building ? g.metres < 0.01 : g.kind == HomeGapKind.tree && g.metres < _crownOf(g.number))
          for (final e in numbers.entries)
            if (e.value == g.number &&
                around.any((b) => b['id'] == e.key && (b['kind'] == 'tree') == (g.kind == HomeGapKind.tree)))
              (e.key, e.value, g.kind == HomeGapKind.tree),
    ];
  }

  /// The crown radius of tree number [n], m, as the map draws it (0.3 × its height, 1–6 m): a
  /// tree whose crown reaches under their building counts as covered, not only its trunk.
  double _crownOf(int? n) {
    final numbers = aroundNumbers;
    for (final b in around) {
      if (b['kind'] == 'tree' && numbers[b['id']] == n) {
        return (((b['heightM'] as num?)?.toDouble() ?? typicalTreeM) * 0.3).clamp(1.0, 6.0);
      }
    }
    return 0;
  }

  /// Their drawn building touches or stands on a road of the map (its half width included), and
  /// they have not chosen to ignore it: then it is theirs to answer for (Gál Timea, 2026-12-04).
  bool get drawnHomeOnRoad {
    final b = drawnHome;
    if (b == null || b['roadOk'] == true) return false;
    return drawnHomeGaps(count: 0).any((g) => g.kind == HomeGapKind.road && g.metres < 0.5);
  }

  /// "Ignore": the road their drawn building touches is left as it is (until it is drawn anew).
  void setDrawnHomeRoadOk() {
    final b = drawnHome;
    if (b == null) return;
    _placeDrawnHome({...b, 'roadOk': true});
  }

  static double _metresBetween(List<double> a, List<double> b) {
    const m = 111195.0;
    final k = math.cos(a[0] * math.pi / 180);
    return math.sqrt(math.pow((b[0] - a[0]) * m, 2) + math.pow((b[1] - a[1]) * m * k, 2));
  }

  /// How far their drawn building is from the nearest buildings and trees around (the map's,
  /// still there) and from the nearest road, so they can see whether they drew it in the right
  /// place (Gál Timea, 2026-12-04). Nearest first: up to [count] buildings and trees, then the
  /// road. Each with where the gap starts and ends, [latitude, longitude], for the map.
  List<HomeGap> drawnHomeGaps({int count = 3}) {
    final home = drawnHome;
    if (home == null) return const [];
    final ring = [for (final p in _lonLat(home['outline'])) [p[1], p[0]]];
    if (ring.length < 3) return const [];
    final lat0 = ring.map((c) => c[0]).reduce((x, y) => x + y) / ring.length;
    final lon0 = ring.map((c) => c[1]).reduce((x, y) => x + y) / ring.length;
    const m = 111195.0;
    final k = math.cos(lat0 * math.pi / 180);
    (double, double) xy(List<double> c) => ((c[1] - lon0) * m * k, (c[0] - lat0) * m);
    List<double> back((double, double) p) => [lat0 + p.$2 / m, lon0 + p.$1 / (m * k)];
    final house = [for (final c in ring) xy(c)];
    final numbers = aroundNumbers;
    final found = <HomeGap>[];
    for (final b in around) {
      if (b['id'] == drawnHomeId || b['gone'] == true) continue;
      final id = b['id'] as String;
      if (b['kind'] == 'tree') {
        final lat = (b['lat'] as num?)?.toDouble(), lon = (b['lon'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;
        final (d, from, to) = _gap(house, [xy([lat, lon])], closed: false);
        found.add(HomeGap(HomeGapKind.tree, numbers[id], d, back(from), back(to)));
      } else {
        final other = [for (final p in _lonLat(b['outline'])) xy([p[1], p[0]])];
        if (other.length < 3) continue;
        final (d, from, to) = _gap(house, other, closed: true);
        found.add(HomeGap(HomeGapKind.building, numbers[id], d, back(from), back(to)));
      }
    }
    found.sort((x, y) => x.metres.compareTo(y.metres));
    HomeGap? road;
    for (final (half, line) in roads) {
      final pts = [for (final c in line) xy(c)];
      if (pts.length < 2) continue;
      final (d, from, to) = _gap(house, pts, closed: false);
      final gap = HomeGap(HomeGapKind.road, null, math.max(0.0, d - half), back(from), back(to));
      if (road == null || gap.metres < road.metres) road = gap;
    }
    return [...found.take(count), if (road != null) road];
  }

  /// The shortest gap between the house's outline and another shape (a closed outline, a line,
  /// or one point): its length, m, and its two ends. Zero when they touch or overlap.
  static (double, (double, double), (double, double)) _gap(
      List<(double, double)> house, List<(double, double)> other, {required bool closed}) {
    ((double, double), double) nearest((double, double) p, (double, double) a, (double, double) b) {
      final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
      final len2 = dx * dx + dy * dy;
      final t = len2 == 0 ? 0.0 : (((p.$1 - a.$1) * dx + (p.$2 - a.$2) * dy) / len2).clamp(0.0, 1.0);
      final q = (a.$1 + t * dx, a.$2 + t * dy);
      return (q, math.sqrt(math.pow(p.$1 - q.$1, 2) + math.pow(p.$2 - q.$2, 2)));
    }

    List<((double, double), (double, double))> sides(List<(double, double)> pts, bool loop) => [
          for (var i = 0; i + 1 < pts.length; i++) (pts[i], pts[i + 1]),
          if (loop && pts.length > 2) (pts.last, pts.first),
        ];

    var best = double.infinity;
    var from = house.first, to = other.first;
    // From each corner of the other shape to the house's sides, and back.
    for (final p in other) {
      for (final (a, b) in sides(house, true)) {
        final (q, d) = nearest(p, a, b);
        if (d < best) (best, from, to) = (d, q, p);
      }
    }
    for (final p in house) {
      if (other.length == 1) break;
      for (final (a, b) in sides(other, closed)) {
        final (q, d) = nearest(p, a, b);
        if (d < best) (best, from, to) = (d, p, q);
      }
    }
    if (other.length == 1 && _insideXY(house, other.first)) best = 0;
    if (closed && (_insideXY(other, house.first) || _insideXY(house, other.first))) best = 0;
    // A side crossing one of the house's (a road straight through it, both ends outside): they
    // touch where they cross, though no corner is near the other.
    if (best > 0 && other.length > 1) {
      for (final (a, b) in sides(house, true)) {
        for (final (c, d) in sides(other, closed)) {
          final r = (b.$1 - a.$1, b.$2 - a.$2), q = (d.$1 - c.$1, d.$2 - c.$2);
          final den = r.$1 * q.$2 - r.$2 * q.$1;
          if (den.abs() < 1e-12) continue;
          final t = ((c.$1 - a.$1) * q.$2 - (c.$2 - a.$2) * q.$1) / den;
          final u = ((c.$1 - a.$1) * r.$2 - (c.$2 - a.$2) * r.$1) / den;
          if (t >= 0 && t <= 1 && u >= 0 && u <= 1) {
            final x = (a.$1 + t * r.$1, a.$2 + t * r.$2);
            return (0, x, x);
          }
        }
      }
    }
    return (best, from, to);
  }

  static bool _insideXY(List<(double, double)> ring, (double, double) p) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final (xi, yi) = ring[i];
      final (xj, yj) = ring[j];
      if ((yi > p.$2) != (yj > p.$2) && p.$1 < (xj - xi) * (p.$2 - yi) / (yj - yi) + xi) inside = !inside;
    }
    return inside;
  }

  /// [geojson] with their drawn building added, for the map: the map's own data does not have it.
  /// With [length] (metres written as the person reads them), its sides are written along them,
  /// and the gaps to what is nearest are drawn with their lengths ([drawnHomeGaps]).
  String? withDrawnHome(String? geojson, {String Function(double metres)? length}) {
    final b = drawnHome;
    final ring = b == null ? const <List<double>>[] : _lonLat(b['outline']);
    if (ring.length < 3) return geojson;
    final features = <Object?>[
      if (geojson != null) ...((jsonDecode(geojson) as Map)['features'] as List),
      {
        'type': 'Feature',
        // Stands up on the map as tall as it is.
        'properties': <String, Object?>{'home': true, 'height': (b!['heightM'] as num?)?.toDouble() ?? 3.0},
        'geometry': {
          'type': 'Polygon',
          'coordinates': [
            [...ring, ring.first],
          ],
        },
      },
    ];
    if (length != null) {
      // Each side's length at its middle ([lon, lat]).
      for (var i = 0; i < ring.length; i++) {
        final a = ring[i], c = ring[(i + 1) % ring.length];
        final side = _metresBetween([a[1], a[0]], [c[1], c[0]]);
        // A rectangle: two of its sides say it all; several parts: every side.
        if (homeParts(b).length == 1 && i >= 2) break;
        if (side < 1) continue;
        features.add({
          'type': 'Feature',
          'properties': <String, Object?>{'label': length(side)},
          'geometry': {
            'type': 'Point',
            'coordinates': [(a[0] + c[0]) / 2, (a[1] + c[1]) / 2],
          },
        });
      }
      for (final g in drawnHomeGaps()) {
        if (g.metres < 0.5) continue;
        features.add({
          'type': 'Feature',
          'properties': <String, Object?>{'measure': true},
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [g.from[1], g.from[0]],
              [g.to[1], g.to[0]],
            ],
          },
        });
        features.add({
          'type': 'Feature',
          'properties': <String, Object?>{'label': length(g.metres)},
          'geometry': {
            'type': 'Point',
            'coordinates': [(g.from[1] + g.to[1]) / 2, (g.from[0] + g.to[0]) / 2],
          },
        });
      }
    }
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  /// The free parts drawn, as GeoJSON for the map; null when there are none.
  String? get gardenPartsGeoJson => gardenParts.isEmpty
      ? null
      : jsonEncode({
          'type': 'FeatureCollection',
          'features': [
            for (final p in gardenParts) ...[
              {
                'type': 'Feature',
                'properties': <String, Object?>{},
                'geometry': {
                  'type': 'Polygon',
                  'coordinates': [
                    [for (final c in [...p, p.first]) [c[1], c[0]]],
                  ],
                },
              },
              {
                'type': 'Feature',
                'properties': <String, Object?>{},
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [for (final c in [...p, p.first]) [c[1], c[0]]],
                },
              },
            ],
          ],
        });

  static List<List<double>> _lonLat(Object? outline) => [
        for (final p in (outline as List?) ?? const [])
          if (p is List && p.length >= 2) [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
      ];

  /// "The pin is in the wrong place" was pressed: the next building tapped becomes theirs, any other
  /// spot moves the pin there. Not saved.
  bool aroundChoosing = false;

  /// The building of the map the person said is theirs on the pin's card ("Everything is right", or
  /// tapped as theirs), by id. Not saved.
  String? _pinGoodFor;

  /// The building marked on the map is confirmed as theirs.
  bool get pinGood => _pinGoodFor != null && _pinGoodFor == mainBuilding?['id'];

  void confirmPin() => _pinGoodFor = mainBuilding?['id'] as String?;

  /// The map's building that was theirs before they drew one: theirs again when the drawing is put
  /// away. Not saved.
  Map<String, dynamic>? _mapHome;

  /// The drawing put away when another answer was pressed ([putDrawingAway]). Not saved.
  Map<String, dynamic>? _awayDrawing;

  /// What had been taken off the map under that drawing.
  Set<String> _awayGone = const {};

  /// The map has a building at the pin, also while a drawn one stands in its place.
  bool get mapHasHome => drawnHome == null ? mainBuilding != null : _mapHome != null;

  /// Another answer than "I'll draw it" was pressed: the drawing goes off the map (Gál Timea,
  /// 2026-12-28), what was taken off under it comes back, and the map's building is theirs again. It
  /// is not lost: [bringDrawingBack], until the pin moves.
  void putDrawingAway() {
    endDrawingHome();
    final drawn = drawnHome;
    if (drawn == null) return;
    // What stands under the drawing: found as if nothing had been taken off the map.
    final goneAround = {for (final b in around) if (b['gone'] == true) b['id'] as String};
    final goneTrees = {...smallTreesGone};
    for (final b in around) {
      b.remove('gone');
    }
    smallTreesGone.clear();
    final under = {for (final (id, _, _) in drawnHomeCovers) id};
    smallTreesGone.addAll(goneTrees.difference(under));
    final home = _mapHome;
    around = [
      if (home != null && !around.any((b) => b['id'] == home['id'])) {...home, 'main': true},
      for (final b in around)
        if (b['id'] != drawnHomeId)
          {
            ...b,
            if (b['kind'] != 'tree') 'main': b['id'] == home?['id'],
            if (goneAround.contains(b['id']) && !under.contains(b['id']) && b['id'] != home?['id']) 'gone': true,
          },
    ];
    aroundMine = home?['id'] as String?;
    aroundPicked = null;
    _awayDrawing = drawn;
    _awayGone = under.intersection({...goneAround, ...goneTrees});
  }

  /// The drawing put away is theirs again ("I'll draw it" pressed once more, or "Cancel"). False when
  /// there is none.
  bool bringDrawingBack() {
    final drawn = _awayDrawing;
    if (drawn == null) return false;
    final gone = _awayGone;
    _placeDrawnHome(drawn);
    for (final id in gone) {
      setAroundGone(id, true);
    }
    return true;
  }

  /// Their home is found: the building marked is confirmed, or theirs is drawn.
  bool get pinSettled => !drawingHome && !aroundChoosing && (pinGood || drawnHome != null);

  /// The step over the map has two cards (KAN-347, Gál Timea, 2026-12-28): where the home is, then the
  /// details (floors, heights, what else is there). The place the first one was finished for; another
  /// place, or drawing again, brings it back. Not saved.
  String? _pinDoneFor;
  String get _placeKey => '${place?.lat},${place?.lon}';
  bool get pinDone => _pinDoneFor == _placeKey && pinSettled;

  void setPinDone(bool done) => _pinDoneFor = done ? _placeKey : null;

  /// The id of the building the person drew because the map does not have it (a new house, a
  /// village the map has not reached): every assessment is of a home, so there is always one
  /// (Gál Timea, 2026-12-04). It stands in [around] like a building of the map, with `drawn`,
  /// its rectangle (`corners`, [latitude, longitude]) and its turn (`rotation`, degrees).
  static const drawnHomeId = 'drawn-home';

  /// Drawing their building on the map: a drag draws its rectangle, until "Done". Not saved.
  bool drawingHome = false;

  /// Their building as they drew it, if they did.
  Map<String, dynamic>? get drawnHome => around.where((b) => b['id'] == drawnHomeId).firstOrNull;

  /// "My building isn't on the map": from now on a drag draws it.
  void startDrawingHome() {
    _awayDrawing = null;
    drawingHome = true;
    aroundChoosing = false;
  }

  /// "Done", or "Cancel" before anything was drawn.
  /// How tall their building stands while it is drawn: as drawn so far, else from the floors
  /// answered, else one floor.
  double get drawingHomeHeightM {
    final h = (drawnHome?['heightM'] as num?)?.toDouble();
    if (h != null && h > 0) return h;
    final n = floors;
    return n != null && n > 0 ? n * levelM : levelM;
  }

  void endDrawingHome() {
    drawingHome = false;
    homeAddingPart = false;
    homePartApart = false;
  }

  /// The sizes typed for a part did not keep their building in one piece, so they were not
  /// taken (Gál Timea, 2026-12-04). Not saved.
  bool homeSizeApart = false;

  /// The two sides of part [i] of their drawn building, m: from its first corner to the second
  /// (its length) and from the second to the third (its width). Null if there is no such part.
  (double, double)? homePartSides(int i) {
    final parts = homeParts(drawnHome);
    if (i < 0 || i >= parts.length || parts[i].length < 4) return null;
    final c = parts[i];
    return (_metresBetween(c[0], c[1]), _metresBetween(c[1], c[2]));
  }

  /// Part [i] of their drawn building made [length] × [width] m, typed in rather than drawn
  /// (Gál Timea, 2026-12-04): its first corner stays and its sides keep their directions. Sizes
  /// that would leave the parts apart are not taken ([homeSizeApart]): it must be one building.
  void setHomePartSides(int i, {double? length, double? width}) {
    final b = drawnHome;
    final parts = homeParts(b);
    if (b == null || i < 0 || i >= parts.length || parts[i].length < 4) return;
    final c = parts[i];
    const m = 111195.0;
    final k = math.cos(c[0][0] * math.pi / 180);
    List<double> metres(List<double> p) => [(p[1] - c[0][1]) * m * k, (p[0] - c[0][0]) * m];
    final u = metres(c[1]), w = metres(c[3]);
    final lu = math.sqrt(u[0] * u[0] + u[1] * u[1]), lw = math.sqrt(w[0] * w[0] + w[1] * w[1]);
    if (lu < 0.01 || lw < 0.01) return;
    final su = (length ?? lu).clamp(1.0, 300.0) / lu, sw = (width ?? lw).clamp(1.0, 300.0) / lw;
    List<double> at(double x, double y) => [c[0][0] + y / m, c[0][1] + x / (m * k)];
    final part = [
      c[0],
      at(u[0] * su, u[1] * su),
      at(u[0] * su + w[0] * sw, u[1] * su + w[1] * sw),
      at(w[0] * sw, w[1] * sw),
    ];
    final next = [...parts]..[i] = part;
    if (unionOutline(next) == null) {
      homeSizeApart = true;
      return;
    }
    homeSizeApart = false;
    _placeDrawnHome({...b, 'parts': next});
  }

  /// "Draw it again": the drawing goes, and a drag draws it anew (the map stays where it is).
  void redrawHome() {
    _awayDrawing = null;
    around = [for (final b in around) if (b['id'] != drawnHomeId) b];
    if (aroundMine == drawnHomeId) aroundMine = null;
    drawingHome = true;
    homeAddingPart = false;
    homePartApart = false;
    homeSizeApart = false;
  }

  /// At most this many rectangles make up a drawn building (a house, an extension, a garage).
  static const maxHomeParts = 3;

  /// "Add another part": the next rectangle drawn is added to their building instead of
  /// replacing its last part. Not saved.
  bool homeAddingPart = false;

  /// The last rectangle drawn did not join their building, so it was not taken: it must be one
  /// building (Gál Timea, 2026-12-04). Not saved.
  bool homePartApart = false;

  void addHomePart() {
    homeAddingPart = true;
    homePartApart = false;
    drawingHome = true;
  }

  /// The rectangles their building is drawn as, corners [latitude, longitude] (before turning).
  static List<List<List<double>>> homeParts(Map<String, dynamic>? b) {
    if (b == null) return const [];
    List<List<double>> corners(Object? list) => [
          for (final c in (list as List?) ?? const [])
            if (c is List && c.length >= 2) [(c[0] as num).toDouble(), (c[1] as num).toDouble()],
        ];
    final parts = b['parts'];
    if (parts is List) return [for (final p in parts) corners(p)];
    return [corners(b['corners'])];
  }

  /// A rectangle drawn for their building (corners [latitude, longitude]): it becomes theirs,
  /// with the floors given before (3 m each), else a typical height for its size. It replaces
  /// the last part drawn, or is added to them after "Add another part"; a part that does not
  /// join the others is not taken.
  void setDrawnHome(List<List<double>> corners) {
    if (corners.length < 3) return;
    final old = drawnHome;
    final before = homeParts(old);
    final part = [for (final c in corners) [c[0], c[1]]];
    final parts = before.isEmpty
        ? [part]
        : homeAddingPart && before.length < maxHomeParts
            ? [...before, part]
            : [...before.sublist(0, before.length - 1), part];
    if (unionOutline(parts) == null) {
      homePartApart = true;
      return;
    }
    homePartApart = false;
    homeAddingPart = false;
    final n = (old?['floors'] as num?)?.toInt() ?? floors;
    final entry = <String, dynamic>{
      'id': drawnHomeId,
      'kind': 'building',
      'main': true,
      'drawn': true,
      'parts': parts,
      'rotation': (old?['rotation'] as num?)?.toDouble() ?? 0.0,
      'from': 'person',
    };
    if (n != null && n > 0) entry['floors'] = n;
    if (old?['built'] is bool) entry['built'] = old!['built'];
    // A height given before stays; else the floors already known give it.
    final set = (old?['heightSetM'] as num?)?.toDouble() ?? (n != null && n > 0 ? n * levelM : null);
    if (set != null) entry['heightSetM'] = set;
    _placeDrawnHome(entry);
  }

  /// Their drawn building turned (degrees, clockwise) to lie as on the map.
  void setDrawnHomeRotation(double degrees) {
    final b = drawnHome;
    if (b == null) return;
    _placeDrawnHome({...b, 'rotation': degrees});
  }

  /// How many floors their drawn building has; its height is then floors × [levelM] (it can be
  /// typed over afterwards). Also the answer to "how many floors" later on, so it is not asked
  /// twice. Null (the field emptied): no floors given, which "Next" waits for again.
  void setDrawnHomeFloors(int? n) {
    final b = drawnHome;
    if (b == null) return;
    if (n == null || n <= 0) {
      floors = null;
      _placeDrawnHome({...b}..remove('floors'));
      return;
    }
    floors = n;
    // New floors: the height follows them, over one typed in before, and counts as given.
    _placeDrawnHome({...b, 'floors': n, 'heightSetM': n * levelM});
  }

  /// Their drawn building's whole height typed in, m (Gál Timea, 2026-12-04): it stands so tall
  /// whatever its floors say, until the floors are changed. Null (the field emptied): no height
  /// given, which "Next" waits for again.
  void setDrawnHomeHeight(double? m) {
    final b = drawnHome;
    if (b == null) return;
    if (m == null || m <= 0) {
      _placeDrawnHome({...b}..remove('heightSetM'));
      return;
    }
    _placeDrawnHome({...b, 'heightSetM': m.clamp(1.0, 300.0)});
  }

  /// Whether their drawn building already stands (it is only missing from the map) or is still
  /// being planned; null until answered. A planned house cannot go on yet: the questions that
  /// follow are about what is used and paid now (Gál Timea, 2026-12-04; planned houses coming soon).
  bool? get drawnHomeBuilt => drawnHome?['built'] as bool?;

  void setDrawnHomeBuilt(bool built) {
    final b = drawnHome;
    if (b == null) return;
    _placeDrawnHome({...b, 'built': built});
  }

  /// The least height of one floor, m (Gál Timea, 2026-12-04): a building given more floors
  /// than its height holds (4 floors, 1 m) is a typing mistake.
  static const minLevelM = 2.0;

  /// The least height [b]'s floors need, m; null when it has no floors given.
  static double? minHeightFor(Map<String, dynamic> b) {
    final n = (b['floors'] as num?)?.toInt();
    return n != null && n > 0 ? n * minLevelM : null;
  }

  /// [b]'s height is lower than its floors need: outlined in red, and "Next" waits.
  static bool heightTooLow(Map<String, dynamic> b) {
    final min = minHeightFor(b), h = (b['heightM'] as num?)?.toDouble();
    return min != null && h != null && h < min - 0.01;
  }

  /// A building (theirs or one around, still standing) lower than its floors need.
  bool get anyHeightTooLow =>
      around.any((b) => b['kind'] != 'tree' && b['gone'] != true && heightTooLow(b));

  /// The height field of a building or tree around emptied (Gál Timea, 2026-12-04): its height
  /// is needed (shade), so the field is outlined in red and "Next" waits for a new one; the one
  /// it had still counts meanwhile. Its floors may stay empty.
  void setAroundHeightEmpty(String id) {
    if (id == drawnHomeId) return setDrawnHomeHeight(null);
    for (final b in around) {
      if (b['id'] == id) b['heightEmpty'] = true;
    }
  }

  /// A height emptied around and not given again (one pulled down or cut does not count).
  bool get aroundNeedsHeight => around.any((b) => b['heightEmpty'] == true && b['gone'] != true);

  /// Their own building (drawn, or one of the map's) still waits for its floors: both its floors
  /// and its height must be given before going on; for the buildings around they are optional
  /// (Gál Timea, 2026-12-04). The field is outlined in red and "Next" stays off.
  bool get mainNeedsFloors {
    final b = mainBuilding;
    return b != null && b['floors'] == null;
  }

  /// Their own building's height is not given yet: drawn, none typed (floors fill it in); one of
  /// the map's, no floors and only our guess from its size (a height in the map's data counts).
  bool get mainNeedsHeight {
    final b = mainBuilding;
    if (b == null) return false;
    if (b['id'] == drawnHomeId) return b['heightSetM'] == null;
    if (b['heightEmpty'] == true) return true;
    if (b['floors'] != null) return false;
    return b['from'] != 'person' && b['from'] != 'map';
  }

  void _placeDrawnHome(Map<String, dynamic> entry) {
    final union = unionOutline(homeParts(entry));
    if (union == null) return;
    final ring = turned(union, (entry['rotation'] as num?)?.toDouble() ?? 0);
    final area = outlineArea(ring);
    final n = (entry['floors'] as num?)?.toInt();
    entry['outline'] = [for (final c in ring) [c[1], c[0]]];
    entry['areaM2'] = area;
    // As typed in, else its floors × 3 m, else one floor: not guessed from its size, they set it
    // (Gál Timea, 2026-12-04).
    final set = (entry['heightSetM'] as num?)?.toDouble();
    entry['heightM'] = set ?? (n != null && n > 0 ? n * levelM : levelM);
    entry['main'] = true;
    if (drawnHome == null) {
      final home = mainBuilding;
      _mapHome = home == null ? null : ({...home}..remove('gone'));
    }
    _awayDrawing = null;
    _pinGoodFor = null;
    around = [
      entry,
      for (final b in around)
        if (b['id'] != drawnHomeId) b['kind'] == 'tree' ? b : {...b, 'main': false},
    ];
    aroundMine = drawnHomeId;
    aroundPicked = null;
  }

  /// Reading the buildings and trees around: "loading", "ready" or "failed" (or slow: after
  /// [aroundWaitLimit] the step goes on without them). Not saved.
  String aroundState = 'ready';

  /// Raised by "Try again": the map reads the surroundings again (Gál Timea, 2026-12-04). Not saved.
  int aroundReload = 0;

  /// The building whose height is being typed: a red post shows its whole height on the map
  /// (Gál Timea, 2026-12-05). Not saved.
  String? heightGuideFor;

  /// Where the post stands (the building's southernmost corner, the side the map looks at) and
  /// how tall it is: (lat, lon, m); null when no height is being typed.
  (double, double, double)? get heightGuide {
    final id = heightGuideFor;
    if (id == null) return null;
    final b = around.where((x) => x['id'] == id).firstOrNull;
    // Their own building: to the top of its walls, as the field asks (Gál Timea, 2026-12-05).
    final h = b?['main'] == true ? HomeModel.of(this)?.heightM : (b?['heightM'] as num?)?.toDouble();
    final ring = _lonLat(b?['outline']);
    if (b == null || h == null || ring.isEmpty) return null;
    var low = ring.first;
    for (final p in ring) {
      if (p[1] < low[1]) low = p;
    }
    return (low[1], low[0], h);
  }
  bool _buildingsIn = true, _treesIn = true;
  Timer? _aroundTimer;
  static const aroundWaitLimit = Duration(seconds: 20);

  bool get aroundLoading => aroundState == 'loading';

  /// The map starts reading the buildings and trees around the place.
  void aroundLoadStarted() {
    _buildingsIn = false;
    _treesIn = false;
    aroundState = 'loading';
    _aroundTimer?.cancel();
    _aroundTimer = Timer(aroundWaitLimit, () {
      if (aroundState != 'loading') return;
      aroundState = 'failed';
      notifyListeners();
    });
    notifyListeners();
  }

  /// One of the two reads is done ([failed]: the buildings could not be read; trees that
  /// cannot be read simply leave none).
  void aroundLoadDone({bool buildings = false, bool trees = false, bool failed = false}) {
    if (buildings) _buildingsIn = true;
    if (trees) _treesIn = true;
    if (aroundState != 'loading') return;
    if (failed) {
      aroundState = 'failed';
    } else if (_buildingsIn && _treesIn) {
      aroundState = 'ready';
    } else {
      return;
    }
    _aroundTimer?.cancel();
    notifyListeners();
  }
  NewThingKind? newKind;
  /// Where the new thing is, tapped on the map: latitude, longitude.
  double? newLat;
  double? newLon;

  /// Its size: by comparison, as a number of m², or drawn round on the map ([newOutline],
  /// whose area then goes into [newAreaM2]). Trees are asked their height instead.
  AreaSize? newSize;
  double? newAreaM2;
  List<List<double>> newOutline = [];
  TreeHeight? newTreeHeight;

  /// The outline was drawn by the person; otherwise it is a square of the size given,
  /// around the point marked.
  bool newOutlineDrawn = false;

  /// How far the outline is turned round its middle, degrees (clockwise): [newOutline] is
  /// kept as drawn, [newShape] is what the map shows.
  double newRotation = 0;

  /// How far the outline was moved off the roads, [latitude, longitude] degrees.
  List<double> newShift = const [0, 0];

  /// The roads around the place (half width kept free, m; line [lat, lon]), from the map.
  /// Not saved: the map gives them again.
  List<(double, List<List<double>>)> roads = const [];

  /// Counts the changes ([update] calls), so a notice can go with the next one.
  int changes = 0;

  /// The change ([changes]) in which the outline was last moved off a road; 0: never.
  int roadPushAt = 0;

  /// A road runs through the middle of the outline: it cannot be moved off it, so it stays and
  /// the person is asked to draw it smaller or on one side.
  bool newCrossesRoad = false;

  /// Above this the outline is almost surely drawn by mistake (m²; none for trees).
  static double? tooBigNewM2(NewThingKind? kind) => switch (kind) {
        NewThingKind.building => 2000,
        NewThingKind.pool => 1000,
        NewThingKind.tree || NewThingKind.treeRow || null => null,
        NewThingKind.other => 10000,
      };

  /// The outline is far larger than the thing marked.
  bool get newTooBig {
    final limit = tooBigNewM2(newKind), area = newAreaShown;
    return limit != null && area != null && area > limit;
  }

  /// The outline is being drawn on the map right now (press and drag, as often as needed,
  /// until "Done"). Not saved: a refresh ends the drawing.
  bool drawingNew = false;

  /// What the outline was before the drawing started, for "Cancel".
  ({List<List<double>> outline, double? area, AreaSize? size, bool drawn, double rotation, List<double> shift})?
      _beforeDrawing;
  NewUse? newUsable;

  /// Only for a building or something else: nothing goes on a pool or on trees.
  bool get asksNewUse => newKind == NewThingKind.building || newKind == NewThingKind.other;
  /// Why each part kept free is kept free, and what is there.
  Map<Zone, ZoneKeep> keeps = {};
  ZoneKeep keepOf(Zone z) => keeps.putIfAbsent(z, ZoneKeep.new);

  /// A side of the roof: what is on it. Something marked puts the side among the parts kept
  /// (wholly or in part); nothing marked leaves it free to use (Gál Timea, 2026-12-05).
  void setRoofSide(Zone z, void Function(ZoneKeep k) f) => update((a) {
        final k = a.keepOf(z);
        f(k);
        if (k.whys.isEmpty) {
          a.zones.remove(z);
          a.keeps.remove(z);
        } else {
          a.zones.add(z);
        }
      });

  /// A flat's walls and balconies kept free, by `wall`, `side` or `balcony:<i>`.
  Map<String, FlatKeep> flatKeeps = {};

  /// Changes one of them; with nothing kept it goes. The zones the backend reads follow: the
  /// flat's walls, its balcony, each with the reasons given on any of them.
  void setFlatKeep(String key, void Function(FlatKeep k) f) => update((a) {
        final k = a.flatKeeps.putIfAbsent(key, FlatKeep.new);
        f(k);
        if (k.extent == null) a.flatKeeps.remove(key);
        a._syncFlatZones();
      });

  void _syncFlatZones() {
    for (final (zone, balcony) in [(Zone.flatWall, false), (Zone.flatBalcony, true)]) {
      final kept = [
        for (final e in flatKeeps.entries)
          if (e.key.startsWith('balcony:') == balcony && e.value.extent != null) e.value,
      ];
      if (kept.isEmpty) {
        zones.remove(zone);
        keeps.remove(zone);
      } else {
        zones.add(zone);
        keepOf(zone).whys = {for (final k in kept) ...k.whys};
      }
    }
  }

  SpaceSize sizeOf(Space s) => sizes.putIfAbsent(s, SpaceSize.new);

  /// Typical sizes of a new thing, m²: small, medium, large.
  static List<int> typicalNewM2(NewThingKind? kind) => switch (kind) {
        NewThingKind.building => const [15, 40, 80],
        NewThingKind.pool => const [15, 30, 50],
        _ => const [10, 25, 50],
      };

  /// The new thing's area, m²: typed, drawn, or the typical one of the size picked.
  double? get newAreaShown {
    if (newAreaM2 != null) return newAreaM2;
    final size = newSize;
    if (size == null || size == AreaSize.none) return null;
    return typicalNewM2(newKind)[size.index].toDouble();
  }

  /// Unless the person drew it, the outline is a square of the size given, centred on the
  /// point marked (call after the point, the kind or the size changed).
  void squareNew() {
    if (newOutlineDrawn) return;
    final area = newAreaShown, lat = newLat, lon = newLon;
    if (area == null ||
        area <= 0 ||
        lat == null ||
        lon == null ||
        newKind == NewThingKind.tree ||
        newKind == NewThingKind.treeRow) {
      newOutline = [];
      newCrossesRoad = false;
      return;
    }
    final half = math.sqrt(area) / 2;
    const r = 6371000.0;
    final dLat = half / r * 180 / math.pi;
    final dLon = dLat / math.cos(lat * math.pi / 180);
    newOutline = [
      [lat - dLat, lon - dLon],
      [lat - dLat, lon + dLon],
      [lat + dLat, lon + dLon],
      [lat + dLat, lon - dLon],
    ];
    fitNewToRoads();
  }

  /// A size picked by comparison: the outline becomes a square of it.
  void setNewSize(AreaSize size) {
    newSize = size;
    newAreaM2 = null;
    newOutlineDrawn = false;
    squareNew();
  }

  /// An area typed in: the outline becomes a square of it.
  void setNewArea(double? m2) {
    newAreaM2 = m2;
    if (m2 != null) newSize = null;
    newOutlineDrawn = false;
    squareNew();
  }

  /// "Draw it on the map": from now on a drag draws the outline, until [endDrawing].
  void startDrawing() {
    _beforeDrawing = (
      outline: newOutline,
      area: newAreaM2,
      size: newSize,
      drawn: newOutlineDrawn,
      rotation: newRotation,
      shift: newShift,
    );
    drawingNew = true;
  }

  /// "Done" keeps what was drawn; "Cancel" ([keep] false) brings back the outline before.
  void endDrawing({required bool keep}) {
    final before = _beforeDrawing;
    if (!keep && before != null) {
      newOutline = before.outline;
      newAreaM2 = before.area;
      newSize = before.size;
      newOutlineDrawn = before.drawn;
      newRotation = before.rotation;
      newShift = before.shift;
    }
    _beforeDrawing = null;
    drawingNew = false;
  }

  /// A rectangle drawn on the map (corners [latitude, longitude]): its area replaces a size
  /// picked before. Drawing goes on until "Done".
  void setNewOutline(List<List<double>> corners) {
    newOutline = [for (final c in corners) List.of(c)];
    // Two points: a line (a row of trees), with a length and no area.
    newAreaM2 = newOutline.length >= 3 ? outlineArea(newOutline).roundToDouble() : null;
    newSize = null;
    newOutlineDrawn = true;
    newRotation = 0;
    fitNewToRoads();
  }

  /// A new turn of the outline; it is moved off the roads again.
  void setNewRotation(double degrees) {
    newRotation = degrees;
    fitNewToRoads();
  }

  /// The roads around the place arrived from the map: the outline is moved off them.
  void setRoads(List<(double, List<List<double>>)> list) {
    roads = list;
    fitNewToRoads();
  }

  /// Moves the outline off the roads: nothing new stands on a road, so where the size given
  /// (or the drawing) would reach onto one, the outline is pushed back to the side of the
  /// road it is on, by as much as needed.
  void fitNewToRoads() {
    final before = newShift;
    final shape = _turned();
    newCrossesRoad = false;
    if (shape.length < 3 || roads.isEmpty) {
      newShift = const [0, 0];
      return;
    }
    const r = 6371000.0;
    final lat0 = shape.first[0], lon0 = shape.first[1];
    final k = math.cos(lat0 * math.pi / 180);
    (double, double) local(List<double> c) =>
        ((c[1] - lon0) * math.pi / 180 * r * k, (c[0] - lat0) * math.pi / 180 * r);
    final pts = [for (final c in shape) local(c)];
    final segments = <((double, double), (double, double), double)>[
      for (final road in roads)
        for (var i = 0; i + 1 < road.$2.length; i++) (local(road.$2[i]), local(road.$2[i + 1]), road.$1),
    ];
    var sx = 0.0, sy = 0.0;
    const margin = 0.5;
    for (var round = 0; round < 8; round++) {
      var moved = false;
      for (final (a, b, half) in segments) {
        final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
        final len = math.sqrt(dx * dx + dy * dy);
        if (len < 0.01) continue;
        final moving = [for (final p in pts) (p.$1 + sx, p.$2 + sy)];
        if (_distance(moving, a, b) >= half + margin) continue;
        // The side of the road the middle of the outline is on.
        var cx = 0.0, cy = 0.0;
        for (final p in moving) {
          cx += p.$1;
          cy += p.$2;
        }
        cx /= moving.length;
        cy /= moving.length;
        var nx = -dy / len, ny = dx / len;
        if ((cx - a.$1) * nx + (cy - a.$2) * ny < 0) {
          nx = -nx;
          ny = -ny;
        }
        var lowest = double.infinity;
        for (final p in moving) {
          lowest = math.min(lowest, (p.$1 - a.$1) * nx + (p.$2 - a.$2) * ny);
        }
        final push = half + margin - lowest;
        if (push > 0.01) {
          sx += nx * push;
          sy += ny * push;
          moved = true;
        }
      }
      if (!moved) break;
    }
    // A road through the middle: pushing would carry the outline far away (more than 15 m and
    // more than a third of its width) or leave it still on a road. Then it stays where it is.
    // A small outline is still pushed a few metres, even when its middle is on the road.
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final p in pts) {
      minX = math.min(minX, p.$1);
      maxX = math.max(maxX, p.$1);
      minY = math.min(minY, p.$2);
      maxY = math.max(maxY, p.$2);
    }
    final width = math.min(maxX - minX, maxY - minY);
    final shifted = [for (final p in pts) (p.$1 + sx, p.$2 + sy)];
    final stillOn = segments.any((s) => _distance(shifted, s.$1, s.$2) < s.$3);
    final push = math.sqrt(sx * sx + sy * sy);
    if (stillOn || (push > 15 && push > width / 3)) {
      newShift = const [0, 0];
      newCrossesRoad = true;
      return;
    }
    newShift = [sy / r * 180 / math.pi, sx / (r * k) * 180 / math.pi];
    // A new push (not the same one again, e.g. when the roads arrive for a saved outline).
    final moved = (newShift[0] - before[0]).abs() + (newShift[1] - before[1]).abs() > 1e-7;
    if (moved && sx * sx + sy * sy > 0.01) roadPushAt = changes;
  }

  /// Distance between a polygon (local metres) and a segment: 0 when they cross.
  static double _distance(List<(double, double)> poly, (double, double) a, (double, double) b) {
    double seg((double, double) p, (double, double) q, (double, double) x) {
      final dx = q.$1 - p.$1, dy = q.$2 - p.$2;
      final l2 = dx * dx + dy * dy;
      final t = l2 == 0 ? 0.0 : (((x.$1 - p.$1) * dx + (x.$2 - p.$2) * dy) / l2).clamp(0.0, 1.0);
      final ex = p.$1 + t * dx - x.$1, ey = p.$2 + t * dy - x.$2;
      return math.sqrt(ex * ex + ey * ey);
    }

    double cross((double, double) o, (double, double) p, (double, double) q) =>
        (p.$1 - o.$1) * (q.$2 - o.$2) - (p.$2 - o.$2) * (q.$1 - o.$1);
    var best = double.infinity;
    var inside = false;
    for (var i = 0; i < poly.length; i++) {
      final p = poly[i], q = poly[(i + 1) % poly.length];
      final d1 = cross(a, b, p), d2 = cross(a, b, q), d3 = cross(p, q, a), d4 = cross(p, q, b);
      if (((d1 > 0) != (d2 > 0)) && ((d3 > 0) != (d4 > 0))) return 0;
      best = math.min(best, math.min(seg(p, q, a), seg(p, q, b)));
      best = math.min(best, math.min(seg(a, b, p), seg(a, b, q)));
      // Point a inside the polygon (ray to the east).
      if ((p.$2 > a.$2) != (q.$2 > a.$2) && a.$1 < (q.$1 - p.$1) * (a.$2 - p.$2) / (q.$2 - p.$2) + p.$1) inside = !inside;
    }
    return inside ? 0 : best;
  }

  /// [newOutline] turned by [newRotation] round its middle and moved off the roads by
  /// [newShift]: what the map shows.
  List<List<double>> get newShape => [
        for (final c in _turned()) [c[0] + newShift[0], c[1] + newShift[1]],
      ];

  List<List<double>> _turned() => turned(newOutline, newRotation);

  /// An outline turned by [rotation] degrees (clockwise) round its middle.
  static List<List<double>> turned(List<List<double>> newOutline, double newRotation) {
    if (newRotation == 0 || newOutline.length < 3) return newOutline;
    var cLat = 0.0, cLon = 0.0;
    for (final c in newOutline) {
      cLat += c[0];
      cLon += c[1];
    }
    cLat /= newOutline.length;
    cLon /= newOutline.length;
    final k = math.cos(cLat * math.pi / 180);
    // Clockwise on the map: east goes south.
    final a = -newRotation * math.pi / 180;
    return [
      for (final c in newOutline)
        () {
          final x = (c[1] - cLon) * k, y = c[0] - cLat;
          final rx = x * math.cos(a) - y * math.sin(a), ry = x * math.sin(a) + y * math.cos(a);
          return [cLat + ry, cLon + rx / k];
        }(),
    ];
  }

  /// Area of an outline of [latitude, longitude] corners, m² (flat sums, fine for a plot).
  static double outlineArea(List<List<double>> corners) {
    if (corners.length < 3) return 0;
    const r = 6371000.0;
    final lat0 = corners.first[0] * math.pi / 180;
    final pts = [
      for (final c in corners)
        (r * (c[1] - corners.first[1]) * math.pi / 180 * math.cos(lat0), r * (c[0] - corners.first[0]) * math.pi / 180),
    ];
    var sum = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      sum += a.$1 * b.$2 - b.$1 * a.$2;
    }
    return sum.abs() / 2;
  }

  /// The outline being drawn, as GeoJSON for the map (corners, the line, the area); null
  /// when there is none.
  String? get newOutlineGeoJson {
    if (newOutline.isEmpty) return null;
    final ring = [for (final c in newShape) [c[1], c[0]]];
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        if (ring.length >= 3)
          {
            'type': 'Feature',
            'properties': <String, Object?>{},
            'geometry': {
              'type': 'Polygon',
              'coordinates': [
                [...ring, ring.first],
              ],
            },
          }
        else if (ring.length == 2)
          {
            'type': 'Feature',
            'properties': <String, Object?>{},
            'geometry': {'type': 'LineString', 'coordinates': ring},
          },
        for (final c in ring)
          {
            'type': 'Feature',
            'properties': <String, Object?>{},
            'geometry': {'type': 'Point', 'coordinates': c},
          },
      ],
    });
  }

  /// The `new…` fields from one thing's JSON (none: all empty).
  void _readEditor(Map<String, dynamic> j) {
    newKind = j['newKind'] == 'trees' ? NewThingKind.tree : _enum(NewThingKind.values, j['newKind']);
    newUsable = switch (j['newUsable']) {
      true => NewUse.yes,
      false => NewUse.no,
      final Object? v => _enum(NewUse.values, v),
    };
    newLat = (j['newLat'] as num?)?.toDouble();
    newLon = (j['newLon'] as num?)?.toDouble();
    newSize = _enum(AreaSize.values, j['newSize']);
    newAreaM2 = (j['newAreaM2'] as num?)?.toDouble();
    newOutline = [
      if (j['newOutline'] is List)
        for (final c in j['newOutline'] as List)
          if (c is List && c.length == 2) [(c[0] as num).toDouble(), (c[1] as num).toDouble()],
    ];
    newTreeHeight = _enum(TreeHeight.values, j['newTreeHeight']);
    newOutlineDrawn = j['newOutlineDrawn'] as bool? ?? false;
    newRotation = (j['newRotation'] as num?)?.toDouble() ?? 0;
    newShift = j['newShift'] is List && (j['newShift'] as List).length == 2
        ? [for (final v in j['newShift'] as List) (v as num).toDouble()]
        : const [0, 0];
    newHeightM = (j['newHeightM'] as num?)?.toDouble();
  }

  /// The thing being worked on, as JSON (while drawing, what was there before: a drawing
  /// counts once "Done").
  Map<String, dynamic> _editorJson() => {
        'newKind': newKind?.name,
        'newUsable': newUsable?.name,
        'newLat': newLat,
        'newLon': newLon,
        // What is drawn counts at once, before "Done" (Gál Timea, 2026-11-29: Continue need not wait
        // for it); "Cancel" brings the earlier shape back.
        'newSize': newSize?.name,
        'newAreaM2': newAreaM2,
        'newOutline': newOutline,
        'newOutlineDrawn': newOutlineDrawn,
        'newRotation': newRotation,
        'newShift': newShift,
        'newTreeHeight': newTreeHeight?.name,
        'newHeightM': newHeightM,
      };

  /// The thing being worked on is kept in [things] after every change.
  void _keepEditing() {
    final e = editing;
    if (e != null && e < things.length) things[e] = _editorJson();
  }

  /// Starts a new thing, at [lat], [lon] if given; the kind and height of the one before are
  /// offered again (five trees in a row: only the point changes).
  void addThing({double? lat, double? lon}) {
    final before = editing == null ? null : _editorJson();
    if (drawingNew) endDrawing(keep: false);
    things.add({});
    editing = things.length - 1;
    _editPicked = false;
    _readEditor({
      if (before != null) 'newKind': before['newKind'],
      if (before != null && (before['newKind'] == NewThingKind.tree.name || before['newKind'] == NewThingKind.treeRow.name))
        'newTreeHeight': before['newTreeHeight'],
      if (lat != null) 'newLat': lat,
      if (lon != null) 'newLon': lon,
    });
    squareNew();
  }

  /// Works on thing [i] again.
  void editThing(int i) {
    if (i < 0 || i >= things.length) return;
    if (drawingNew) endDrawing(keep: false);
    _keepEditing();
    editing = i;
    _editPicked = true;
    _readEditor(things[i]);
  }

  /// Takes thing [i] off the map.
  void removeThing(int i) {
    if (i < 0 || i >= things.length) return;
    if (drawingNew) endDrawing(keep: false);
    things.removeAt(i);
    final e = editing;
    if (e == i) {
      editing = null;
      _readEditor(const {});
    } else if (e != null && e > i) {
      editing = e - 1;
    }
  }

  /// A double click on the map: moves the thing being worked on while it is not complete (or
  /// was picked with "Change"); otherwise starts a new thing there.
  void markAt(double lat, double lon) {
    if (editing == null || (editingComplete && !_editPicked)) {
      addThing(lat: lat, lon: lon);
      return;
    }
    newLat = lat;
    newLon = lon;
    squareNew();
  }

  /// Whether a thing (as JSON) has all it needs: where, what, and how big or tall.
  static bool thingComplete(Map<String, dynamic> j) {
    if (j['newLat'] == null || j['newLon'] == null) return false;
    final kind = j['newKind'] == 'trees' ? NewThingKind.tree : _enum(NewThingKind.values, j['newKind']);
    if (kind == null) return false;
    if (kind == NewThingKind.tree) return j['newTreeHeight'] != null;
    // A row of trees: its height and the line drawn along it.
    if (kind == NewThingKind.treeRow) {
      return j['newTreeHeight'] != null && j['newOutlineDrawn'] == true && j['newOutline'] is List && (j['newOutline'] as List).length >= 2;
    }
    final sized = j['newSize'] != null || ((j['newAreaM2'] as num?) ?? 0) > 0;
    if (!sized) return false;
    if (kind == NewThingKind.building && ((j['newHeightM'] as num?) ?? 0) <= 0) return false;
    if ((kind == NewThingKind.building || kind == NewThingKind.other) && j['newUsable'] == null) return false;
    return true;
  }

  /// A building's height when the person has not given one: the map data's, else from its
  /// floors (3 m each since the engineer, 2026-12-03), else typical for its size [our estimate].
  static (double, String) suggestedHeight({double? heightM, int? floors, required double areaM2}) {
    if (heightM != null && heightM > 0) return (heightM, 'map');
    if (floors != null && floors > 0) return (floors * levelM, 'map');
    return (areaM2 < 30 ? 3.0 : areaM2 < 250 ? 7.0 : 10.0, 'typical');
  }

  /// The buildings read from the map: each gets its suggested height, unless the person gave
  /// one before (kept by its id).
  void setAround(BuildingsAt found) {
    final before = {for (final b in around) b['id']: b};
    final trees = [for (final b in around) if (b['kind'] == 'tree') b];
    // A building chosen as theirs that is not around any more (another place): forgotten.
    final ids = {if (found.building != null) found.building!.id, for (final b in found.nearby) b.id};
    // Their building as they drew it stays theirs when the map is read again.
    final drawn = drawnHome;
    if (aroundMine != null && aroundMine != drawnHomeId && !ids.contains(aroundMine)) aroundMine = null;
    final mine = drawn != null ? drawnHomeId : aroundMine;
    final all = [
      if (found.building != null) (found.building!, mine == null || found.building!.id == mine),
      for (final b in found.nearby) (b, b.id == mine),
    ];
    around = [
      if (drawn != null) drawn,
      for (final (b, main) in all)
        () {
          final old = before[b.id];
          if (old != null && old['from'] == 'person') return {...old, 'main': main, 'outline': b.outline};
          final (h, from) = suggestedHeight(heightM: b.heightM, floors: b.floors, areaM2: b.areaM2);
          return <String, dynamic>{
            'id': b.id,
            'kind': 'building',
            'main': main,
            'areaM2': b.areaM2,
            'outline': b.outline,
            if (b.floors != null && b.floors! > 0) 'floors': b.floors,
            if (b.roofShape != null) 'roofShape': b.roofShape,
            'heightM': h,
            'from': from,
            // Marked pulled down before the map was read again (around their drawn building).
            if (old?['gone'] == true && !main) 'gone': true,
          };
        }(),
      ...trees,
    ];
  }

  /// Height of one level, m: what a counted row of windows adds (Gál Timea, 2026-11-29; 3 m since the
  /// engineer's answers of 2026-12-03, the EU average being 2.9 m; before, 4 m). The backend counts the same.
  static const levelM = 3.0;

  /// A building pulled down or a tree cut since the map was made (Gál Timea, 2026-11-30): it no
  /// longer shades anything, so it is left out of the picture, the map and the sums. Their own
  /// building cannot go.
  void setAroundGone(String id, bool gone) {
    if (smallTrees.any((t) => t.id == id)) {
      gone ? smallTreesGone.add(id) : smallTreesGone.remove(id);
      return;
    }
    for (final b in around) {
      if (b['id'] != id || b['main'] == true) continue;
      if (gone) {
        b['gone'] = true;
      } else {
        b.remove('gone');
      }
    }
  }

  /// The person counted a building's levels (rows of windows): its height is levels × 4 m.
  void setAroundFloors(String id, int? n) {
    // Their drawn building: as on its own panel, so both say the same.
    if (id == drawnHomeId) return setDrawnHomeFloors(n);
    for (final b in around) {
      if (b['id'] != id) continue;
      if (n == null || n <= 0) {
        b.remove('floors');
        continue;
      }
      b['floors'] = n;
      b['heightM'] = n * levelM;
      b['from'] = 'person';
    }
  }

  /// The trees around up to [minTreeM] tall: shown on the map, not counted for shade.
  List<MapTree> smallTrees = const [];

  /// Those of [smallTrees] taken off the map (cut, or to be cut when they build).
  Set<String> smallTreesGone = {};

  /// A tree's height when the person has not given one, m [our estimate].
  static const typicalTreeM = 8.0;

  /// Trees at most this tall do not count for shade (Gál Timea, 2026-11-29: only taller than 3 m).
  static const minTreeM = 3.0;

  /// The single trees from the map, after the buildings; a height the person gave stays.
  void setAroundTrees(List<MapTree> found) {
    // Trees up to [minTreeM] cast no shade worth counting: kept apart, only so that one under
    // their drawn building is still in the way until taken off the map (Gál Timea, 2026-12-04).
    smallTrees = [for (final t in found) if ((t.heightM ?? typicalTreeM) <= minTreeM) t];
    found = [for (final t in found) if ((t.heightM ?? typicalTreeM) > minTreeM) t];
    final before = {for (final b in around) b['id']: b};
    around = [
      for (final b in around)
        if (b['kind'] != 'tree') b,
      for (final t in found)
        () {
          final old = before[t.id];
          if (old != null && old['from'] == 'person') return {...old, 'outline': t.outline};
          return <String, dynamic>{
            'id': t.id,
            'kind': 'tree',
            'main': false,
            'areaM2': MapTree.crownM * MapTree.crownM * math.pi / 4,
            'lat': t.lat,
            'lon': t.lon,
            'outline': t.outline,
            'heightM': t.heightM ?? typicalTreeM,
            'from': t.heightM == null ? 'typical' : (t.source == 'satellite' ? 'satellite' : 'map'),
          };
        }(),
    ];
  }

  /// The person's own height for a building; none: back to the suggested one.
  void setAroundHeight(String id, double? m) {
    if (id == drawnHomeId) return setDrawnHomeHeight(m);
    for (final b in around) {
      if (b['id'] != id) continue;
      b.remove('heightEmpty');
      if (m == null || m <= 0) {
        final (h, from) = b['kind'] == 'tree'
            ? (typicalTreeM, 'typical')
            : suggestedHeight(areaM2: (b['areaM2'] as num?)?.toDouble() ?? outlineArea([for (final p in _lonLat(b['outline'])) [p[1], p[0]]]));
        b['heightM'] = h;
        b['from'] = from;
      } else {
        b['heightM'] = m;
        b['from'] = 'person';
        // Typed metres that no longer match the levels counted: the levels go.
        final f = b['floors'];
        // Not for their own building: both its floors and its height are asked (a high roof, a
        // tall ground floor), so one does not undo the other (Gál Timea, 2026-12-04).
        if (f is num && (f * levelM - m).abs() > 0.05 && b['main'] != true) b.remove('floors');
      }
    }
  }

  /// Each building's number in the list (1, 2, …), and each tree's (1, 2, … of its own);
  /// the building at the place has none.
  Map<String, int> get aroundNumbers {
    var n = 0, trees = 0;
    return {
      for (final b in around)
        if (b['kind'] == 'tree')
          b['id'] as String: ++trees
        else if (b['main'] != true)
          b['id'] as String: ++n,
    };
  }

  /// The person says another building around is theirs: the place moves into it, so the map
  /// reads the buildings again with that one as theirs. Heights given stay (kept by id).
  void makeMine(String id) {
    final b = around.where((x) => x['id'] == id && x['kind'] != 'tree').firstOrNull;
    final before = place;
    if (b == null || before == null) return;
    final ring = [
      for (final p in (b['outline'] as List?) ?? const [])
        if (p is List && p.length >= 2) [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
    ];
    if (ring.length < 3) return;
    var cLon = 0.0, cLat = 0.0;
    final corners = ring.first[0] == ring.last[0] && ring.first[1] == ring.last[1] ? ring.sublist(0, ring.length - 1) : ring;
    for (final p in corners) {
      cLon += p[0];
      cLat += p[1];
    }
    cLon /= corners.length;
    cLat /= corners.length;
    // The middle, or (an L-shaped building) a point halfway to a corner that is inside.
    final candidates = [
      [cLat, cLon],
      for (final p in corners) [(cLat + p[1]) / 2, (cLon + p[0]) / 2],
    ];
    final inside = candidates.firstWhere((c) => aroundAt(c[0], c[1]) == id, orElse: () => [cLat, cLon]);
    place = AssessmentPlace(lat: inside[0], lon: inside[1], title: before.title, detail: before.detail, country: before.country);
    // A building of the map chosen: the one they drew goes.
    if (id != drawnHomeId) around = [for (final x in around) if (x['id'] != drawnHomeId) x];
    for (final x in around) {
      if (x['kind'] != 'tree') x['main'] = x['id'] == id;
    }
    aroundMine = id;
    aroundPicked = null;
    _pinGoodFor = id == drawnHomeId ? null : id;
    if (id != drawnHomeId) _awayDrawing = null;
    aroundChoosing = false;
  }

  /// Choosing their own building, the person tapped a spot with none of the buildings listed
  /// (the map shows more buildings than are near the place): the place moves there, and the map
  /// reads the buildings again with the one at that spot as theirs.
  void choosePlaceAt(double lat, double lon) {
    final before = place;
    if (before == null) return;
    place = AssessmentPlace(lat: lat, lon: lon, title: before.title, detail: before.detail, country: before.country);
    around = [for (final x in around) if (x['id'] != drawnHomeId) x];
    aroundMine = null;
    aroundPicked = null;
    _pinGoodFor = null;
    _awayDrawing = null;
    _mapHome = null;
    aroundChoosing = false;
  }

  /// Things marked further than this from the place belong to an earlier place, m.
  static const markRangeM = 600.0;

  /// The address was wrong and was typed again (KAN-347, Gál Timea, 2026-12-28): the place moves there
  /// and the map reads what is around it; the other answers stay. What was drawn or marked around the
  /// old address goes, as it is not around the new one.
  void setNewAddress(AssessmentPlace to) {
    if (place == null) return;
    endDrawingHome();
    choosePlaceAt(to.lat, to.lon);
    place = to;
    for (var i = things.length - 1; i >= 0; i--) {
      final lat = (things[i]['newLat'] as num?)?.toDouble(), lon = (things[i]['newLon'] as num?)?.toDouble();
      if (lat != null && lon != null && metresBetween(to.lat, to.lon, lat, lon) > markRangeM) removeThing(i);
    }
  }

  /// Rough distance between two points, m (fine for a few hundred metres).
  static double metresBetween(double lat1, double lon1, double lat2, double lon2) {
    const metresPerDegree = 111195.0;
    final dy = (lat2 - lat1) * metresPerDegree;
    final dx = (lon2 - lon1) * metresPerDegree * math.cos((lat1 + lat2) / 2 * math.pi / 180);
    return math.sqrt(dx * dx + dy * dy);
  }

  /// The building under a point, if any.
  String? aroundAt(double lat, double lon) {
    for (final b in around) {
      final ring = [
        for (final p in (b['outline'] as List?) ?? const [])
          if (p is List && p.length >= 2) [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
      ];
      var inside = false;
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        final xi = ring[i][0], yi = ring[i][1], xj = ring[j][0], yj = ring[j][1];
        if ((yi > lat) != (yj > lat) && lon < (xj - xi) * (lat - yi) / (yj - yi) + xi) inside = !inside;
      }
      if (inside) return b['id'] as String;
    }
    return null;
  }

  /// The thing being worked on has all it needs.
  bool get editingComplete => editing != null && thingComplete(_editorJson());

  /// Every thing marked is complete (and at least one is marked).
  bool get thingsComplete =>
      things.isNotEmpty && !drawingNew && [for (var i = 0; i < things.length; i++) i == editing ? _editorJson() : things[i]].every(thingComplete);

  /// Every thing marked as GeoJSON for the map: outlines, and a point for each tree. The
  /// thing being worked on is drawn by [newOutlineGeoJson] instead.
  /// A tree's height for drawing, m: the middle of its band (the top band: 22 m).
  static double treeBandM(TreeHeight h) => switch (h) {
        TreeHeight.low => 4,
        TreeHeight.medium => 7.5,
        TreeHeight.tall => 15,
        TreeHeight.veryTall => 22,
      };

  /// Space between the trees of a row, m, when it is drawn in 3D.
  static const rowSpacingM = 5.0;

  /// The trees the person marked, to stand in 3D on the map once their height is set: each
  /// single tree, and a row's trees every 5 m along the middle of the outline drawn around it.
  List<MapTree> get markedTrees {
    final out = <MapTree>[];
    for (var i = 0; i < things.length; i++) {
      final t = i == editing ? _editorJson() : things[i];
      final band = _enum(TreeHeight.values, t['newTreeHeight']);
      if (band == null) continue;
      final h = treeBandM(band);
      final kind = t['newKind'] == 'trees' ? 'tree' : t['newKind'];
      if (kind == NewThingKind.tree.name) {
        final lat = (t['newLat'] as num?)?.toDouble(), lon = (t['newLon'] as num?)?.toDouble();
        if (lat != null && lon != null) out.add(MapTree(id: 'thing-$i', lat: lat, lon: lon, heightM: h));
      } else if (kind == NewThingKind.treeRow.name) {
        final outline = [
          if (t['newOutline'] is List)
            for (final c in t['newOutline'] as List)
              if (c is List && c.length == 2) [(c[0] as num).toDouble(), (c[1] as num).toDouble()],
        ];
        if (outline.length == 2) {
          // A line: a tree every 5 m along it.
          final points = linePoints(outline[0], outline[1]);
          for (var k = 0; k < points.length; k++) {
            out.add(MapTree(id: 'thing-$i-$k', lat: points[k][0], lon: points[k][1], heightM: h));
          }
          continue;
        }
        if (outline.length < 3) continue;
        final shift = t['newShift'] is List && (t['newShift'] as List).length == 2
            ? [for (final v in t['newShift'] as List) (v as num).toDouble()]
            : const [0.0, 0.0];
        // [lat, lon] corners as drawn (turned and moved).
        final ring = [
          for (final c in turned(outline, (t['newRotation'] as num?)?.toDouble() ?? 0)) [c[0] + shift[0], c[1] + shift[1]],
        ];
        final points = rowPoints(ring);
        for (var k = 0; k < points.length; k++) {
          out.add(MapTree(id: 'thing-$i-$k', lat: points[k][0], lon: points[k][1], heightM: h));
        }
      }
    }
    return out;
  }

  /// A line's length, m ([latitude, longitude] ends).
  static double lineLengthM(List<double> a, List<double> b) {
    final k = math.cos((a[0] + b[0]) / 2 * math.pi / 180);
    final x = (b[1] - a[1]) * 111320.0 * k, y = (b[0] - a[0]) * 111320.0;
    return math.sqrt(x * x + y * y);
  }

  /// The row drawn as a line: its length, m; none for anything else.
  double? get newLineLengthM => newOutline.length == 2 ? lineLengthM(newOutline[0], newOutline[1]) : null;

  /// Points every [rowSpacingM] along a line ([latitude, longitude] ends); at least one.
  static List<List<double>> linePoints(List<double> a, List<double> b) {
    final count = math.max(1, (lineLengthM(a, b) / rowSpacingM).round());
    return [
      for (var i = 0; i < count; i++)
        [a[0] + (b[0] - a[0]) * (i + 0.5) / count, a[1] + (b[1] - a[1]) * (i + 0.5) / count],
    ];
  }

  /// Points every [rowSpacingM] along the middle of a drawn outline ([lat, lon] corners),
  /// along its longer side; at least one.
  static List<List<double>> rowPoints(List<List<double>> ring) {
    final n = ring.length;
    var cLat = 0.0, cLon = 0.0;
    for (final c in ring) {
      cLat += c[0];
      cLon += c[1];
    }
    cLat /= n;
    cLon /= n;
    final k = math.cos(cLat * math.pi / 180);
    const m = 111320.0;
    // The longest side gives the direction of the row.
    var best = 0.0, dirX = 1.0, dirY = 0.0;
    for (var i = 0; i < n; i++) {
      final a = ring[i], b = ring[(i + 1) % n];
      final x = (b[1] - a[1]) * m * k, y = (b[0] - a[0]) * m;
      final len = math.sqrt(x * x + y * y);
      if (len > best) {
        best = len;
        dirX = x / len;
        dirY = y / len;
      }
    }
    // How far the outline reaches along that direction, from its centre.
    var lo = 0.0, hi = 0.0;
    for (final c in ring) {
      final d = (c[1] - cLon) * m * k * dirX + (c[0] - cLat) * m * dirY;
      lo = math.min(lo, d);
      hi = math.max(hi, d);
    }
    final length = hi - lo;
    final count = math.max(1, (length / rowSpacingM).round());
    final step = length / count;
    return [
      for (var i = 0; i < count; i++)
        () {
          final d = lo + step * (i + 0.5);
          return [cLat + d * dirY / m, cLon + d * dirX / (m * k)];
        }(),
    ];
  }

  String? get thingsGeoJson {
    final features = <Map<String, Object?>>[];
    for (var i = 0; i < things.length; i++) {
      if (i == editing) continue;
      final t = things[i];
      final lat = (t['newLat'] as num?)?.toDouble(), lon = (t['newLon'] as num?)?.toDouble();
      final outline = [
        if (t['newOutline'] is List)
          for (final c in t['newOutline'] as List)
            if (c is List && c.length == 2) [(c[0] as num).toDouble(), (c[1] as num).toDouble()],
      ];
      final shift = t['newShift'] is List && (t['newShift'] as List).length == 2
          ? [for (final v in t['newShift'] as List) (v as num).toDouble()]
          : const [0.0, 0.0];
      final ring = [
        for (final c in turned(outline, (t['newRotation'] as num?)?.toDouble() ?? 0)) [c[1] + shift[1], c[0] + shift[0]],
      ];
      if (ring.length >= 3) {
        features.add({
          'type': 'Feature',
          'properties': <String, Object?>{},
          'geometry': {
            'type': 'Polygon',
            'coordinates': [
              [...ring, ring.first],
            ],
          },
        });
      } else if (ring.length == 2) {
        features.add({
          'type': 'Feature',
          'properties': <String, Object?>{},
          'geometry': {'type': 'LineString', 'coordinates': ring},
        });
      } else if (lat != null && lon != null) {
        features.add({
          'type': 'Feature',
          'properties': <String, Object?>{},
          'geometry': {
            'type': 'Point',
            'coordinates': [lon, lat],
          },
        });
      }
    }
    final current = newOutlineGeoJson;
    if (current != null) features.addAll([for (final f in (jsonDecode(current) as Map)['features'] as List) Map<String, Object?>.from(f as Map)]);
    if (features.isEmpty) return null;
    return jsonEncode({'type': 'FeatureCollection', 'features': features});
  }

  void update(void Function(HomeAnswers a) change) {
    changes++;
    change(this);
    _keepEditing();
    notifyListeners();
    _scheduleSave();
  }

  // ------------------------------------------------------------- the uses ticked as new

  /// Ticked to power with green energy and not powered by anything today.
  bool isNewUse(Use u) => uses.contains(u) && (powers[u]?.isEmpty ?? true);

  /// The uses that have questions of their own (heating and hot water come from the building and the
  /// people), in the order of their cards: the new ones, and cooking also when it is done today, as how
  /// often they cook is asked of everyone who cooks (KAN-340, Gál Timea, 2026-12-20).
  List<Use> get newUseCards => [
        ...[Use.car, Use.cooling, Use.pool, Use.pumping].where(isNewUse),
        if (uses.contains(Use.cooking)) Use.cooking,
      ];

  bool get asksNewUses => newUseCards.isNotEmpty;

  /// The card of [u] is answered.
  bool newUseDone(Use u) => switch (u) {
        // Only planned: "coming soon", and no going on with it, as with a planned house (Gál Timea,
        // 2026-12-05): it is taken out on the step before.
        Use.car => carHave == true && carKmYear != null && carCharge != null,
        Use.cooling => coolWhat == CoolWhat.whole || (coolWhat == CoolWhat.some && coolRooms != null),
        Use.pool => poolM2 != null && poolCover != null && poolMonths != null && poolTempC != null,
        Use.pumping => pumpSource != null &&
            pumpDepthM != null &&
            (pumpByPower ? pumpWatts != null && pumpHours != null : pumpLitresDay != null),
        Use.cooking => cookOften != null,
        _ => true,
      };

  // ------------------------------------------------------------- the building, from the survey

  /// The attic, of the footprint, while the person does not give it (Gál Timea, 2026-12-04).
  static const atticShare = 0.7;

  /// The floors of their building, as set in the 3D step.
  int? get surveyFloors => (mainBuilding?['floors'] as num?)?.toInt();

  /// The type, floors and area come from the survey of the plot or the flat (Gál Timea,
  /// 2026-12-04): a house drawn with its floors, or a flat drawn in its block.
  bool get fromSurvey => noPlot
      ? flatAreaM2 != null && flatAreaM2! > 0
      : mainBuilding != null && (surveyFloors ?? 0) > 0 && houseFootprintM2 > 0;

  /// A house with a roof that is not flat has an attic.
  bool get hasAttic => fromSurvey && !noPlot && roofDrawn != RoofShape.flat;

  /// The attic's area, m²: given, else 70% of the footprint; never more than the footprint.
  double get atticAreaM2 => (atticM2 ?? (houseFootprintM2 * atticShare).roundToDouble()).clamp(0.0, houseFootprintM2);

  /// The floors lived on, m²: the flat, or the footprint times the floors.
  double get livingM2 => noPlot ? (flatAreaM2 ?? 0) : houseFootprintM2 * (surveyFloors ?? 0);

  double _extraM2(bool Function(ExtraHeat?) counts) => noPlot
      ? 0
      : (cellar == true && counts(cellarHeat) ? houseFootprintM2 : 0) +
          (hasAttic && counts(atticHeat) ? atticAreaM2 : 0);

  /// Heated now, m².
  double get heatedNowM2 => livingM2 + _extraM2((h) => h == ExtraHeat.now);

  /// To be heated with the green energy, m²: what is heated now and what they want heated.
  double get heatedWantM2 => livingM2 + _extraM2((h) => h == ExtraHeat.now || h == ExtraHeat.want);

  /// The building step from the survey is answered.
  bool get surveyComplete =>
      (!asksPeople || people != null) &&
      (noPlot ||
          (cellar != null && (cellar == false || cellarHeat != null) && (!hasAttic || atticHeat != null)));

  /// Every change, also the drawing's own (which does not go through [update]), keeps the type,
  /// floors and area in step with the survey.
  @override
  void notifyListeners() {
    _syncSpaces();
    _syncSurvey();
    super.notifyListeners();
  }

  /// "Where do you have free room?" is no longer asked (Gál Timea, 2026-12-05): the last step marks
  /// where nothing should go. The places follow the drawing: a house its roof and, with its plot,
  /// the garden; a flat its own yard (never the block's roof); a balcony when one is drawn. Not
  /// drawn: the roof and the land around are looked at ("not sure") and their sizes asked.
  void _syncSpaces() {
    final next = <Space>{
      if (fromSurvey && !isFlat) Space.roof,
      if (fromSurvey && !isFlat && gardenFromPlot) Space.garden,
      if (fromSurvey && isFlat && (yardAreaM2 ?? 0) > 0) Space.garden,
      if (!fromSurvey) Space.notSure,
      if (balconyDrawn) Space.balcony,
    };
    spaces = next.isEmpty ? {Space.nowhere} : next;
  }

  /// The type, floors and heated area follow the survey.
  void _syncSurvey() {
    // A flat: the block's roof is not counted, nor asked (Gál Timea, 2026-12-05).
    if (isFlat) {
      spaces.remove(Space.roof);
      zones.removeWhere((z) => !flatZones.contains(z));
    } else {
      zones.removeWhere(flatZones.contains);
    }
    if (!fromSurvey) return;
    _surveySizes();
    final t = noPlot ? BuildingType.flat : BuildingType.house;
    if (type != t) type = t;
    if (!noPlot) floors = surveyFloors!.clamp(1, 3);
    area = heatedNowM2.round().clamp(10, 2000);
    areaSet = true;
  }

  /// Drawn on the map: the sizes step is not asked (Gál Timea, 2026-12-05). A house's garden is
  /// its plot less the house, all of it free unless the last step keeps some free; a flat's is
  /// its own yard as drawn, or none.
  void _surveySizes() {
    if (!spaces.contains(Space.garden) && !spaces.contains(Space.notSure)) return;
    if (noPlot) {
      final y = yardAreaM2;
      final size = sizeOf(Space.garden);
      if (y != null && y > 0) {
        size
          ..size = null
          ..exactM2 = y.roundToDouble();
      } else {
        size
          ..size = AreaSize.none
          ..exactM2 = null;
      }
    } else if (gardenFromPlot) {
      gardenFree ??= GardenFree.all;
      _gardenToSize();
    }
  }

  /// There is a basement or not; and how it, or the attic, is heated.
  void setCellar(bool v) => update((a) {
        a.cellar = v;
        // No basement: nothing to say about its insulation (Gál Timea, 2026-12-05).
        if (!v) a.floorInsulation = null;
      });
  void setCellarHeat(ExtraHeat v) => update((a) => a.cellarHeat = v);
  void setAtticHeat(ExtraHeat v) => update((a) => a.atticHeat = v);
  void setAtticM2(double? v) => update((a) => a.atticM2 = v?.clamp(1.0, a.houseFootprintM2));

  // ------------------------------------------------------------- insulation

  /// The roof's area as shown: typed, else from the drawing, m².
  double get roofAreaShownM2 => roofM2 ?? roofAreaM2.roundToDouble();
  void setRoofM2(double? v) => update((a) => a.roofM2 = v?.clamp(1.0, 99999.0));

  /// The R-values on US packs: walls take R-13 or R-19, attics R-30 or R-38 (Knauf, Johns Manville
  /// product sheets).
  static const rWall = [13.0, 19.0];
  static const rRoof = [13.0, 19.0, 30.0, 38.0];

  /// 1 R (US, ft²·°F·h/BTU) is 0.1761 m²·K/W (ASHRAE Handbook – Fundamentals, unit conversions).
  static const rSiPerUs = 0.1761;

  /// The level an R-value matches, until the engineer's figures (open in docs/REPORT-PROGRESS.md):
  /// mineral wool (λ ≈ 0.04 W/m·K, EN ISO 10456) of 50 mm is about R 1.25 m²·K/W and of 100 mm about 2.5.
  static InsulationLevel levelForR(double rUs) {
    final si = rUs * rSiPerUs;
    return si <= 1.25 ? InsulationLevel.thin : (si <= 2.5 ? InsulationLevel.medium : InsulationLevel.thick);
  }

  /// Whether the thickness is given by R-value: as chosen here, else by the units ([us]).
  bool insByR(bool roof, bool us) => (roof ? roofByR : wallByR) ?? us;

  void _ins(bool roof, {InsulationLevel? level, bool keepLevel = false}) {
    if (!keepLevel) {
      if (roof) {
        roofInsulation = level;
      } else {
        wallInsulation = level;
      }
    }
    if (roof) {
      roofMaterial = null;
      roofR = null;
      roofROther = false;
    } else {
      wallMaterial = null;
      wallR = null;
      wallROther = false;
    }
  }

  static bool _settled(InsulationPlace? p) => p == InsulationPlace.none || p == InsulationPlace.unknown;

  /// Where it is. None or not known settles it; a place asks how thick next.
  void setInsPlace(bool roof, InsulationPlace v) => update((a) {
        final was = roof ? a.roofPlace : a.wallPlace;
        if (roof) {
          a.roofPlace = v;
        } else {
          a.wallPlace = v;
        }
        if (_settled(v)) {
          a._ins(roof, level: v == InsulationPlace.none ? InsulationLevel.none : InsulationLevel.unknown);
        } else if (was == null || _settled(was)) {
          a._ins(roof);
        }
      });

  /// mm or R-value: the thickness is asked again.
  void setInsByR(bool roof, bool v) => update((a) {
        if (roof) {
          a.roofByR = v;
        } else {
          a.wallByR = v;
        }
        final place = roof ? a.roofPlace : a.wallPlace;
        if (!_settled(place)) a._ins(roof);
      });

  /// A thickness level (in mm), or none / not known.
  void setInsLevel(bool roof, InsulationLevel v) => update((a) {
        final keepMaterial = v != InsulationLevel.none && v != InsulationLevel.unknown;
        final m = roof ? a.roofMaterial : a.wallMaterial;
        a._ins(roof, level: v);
        if (keepMaterial) {
          if (roof) {
            a.roofMaterial = m;
          } else {
            a.wallMaterial = m;
          }
        }
      });

  void setInsMaterial(bool roof, InsulationMaterial v) => update((a) {
        if (roof) {
          a.roofMaterial = v;
        } else {
          a.wallMaterial = v;
        }
      });

  /// An R-value picked from the pack's list, or typed after "another number".
  void setInsR(bool roof, double? r, {bool other = false}) => update((a) {
        a._ins(roof, level: r == null ? null : levelForR(r));
        final v = r?.clamp(1.0, 99.0);
        if (roof) {
          a.roofR = v;
          a.roofROther = other;
        } else {
          a.wallR = v;
          a.wallROther = other;
        }
      });

  /// Wall or roof answered: where (when asked), then how thick, then (in mm) what of.
  bool insDone(bool roof, {required bool askPlace, required bool us}) {
    final place = roof ? roofPlace : wallPlace;
    final level = roof ? roofInsulation : wallInsulation;
    if (askPlace && place == null) return false;
    if (level == null) return false;
    if (level == InsulationLevel.none || level == InsulationLevel.unknown) return true;
    if (insByR(roof, us)) return true;
    return (roof ? roofMaterial : wallMaterial) != null;
  }

  // ------------------------------------------------------------- rules

  bool get heats => uses.contains(Use.heating) || uses.contains(Use.hotWater);

  /// The number of people is what hot water and cooking are worked out from: asked with either (KAN-341,
  /// Gál Timea, 2026-12-15).
  bool get asksPeople => uses.contains(Use.hotWater) || uses.contains(Use.cooking);

  /// The animals question is answered: something picked, and the numbers each answer needs.
  bool get animalsComplete {
    if (animals.isEmpty) return false;
    if (animals.contains(Animals.few) && !animalCounts.values.any((n) => n > 0)) return false;
    if (animals.contains(Animals.foodWaste) && (foodWastePerWeek == null || foodWasteUnit == null)) return false;
    if (animals.contains(Animals.crops) &&
        (cropArea.isEmpty || cropArea.values.any((v) => v == null) || cropUnit == null)) {
      return false;
    }
    return true;
  }

  /// "None" stands alone, and the other way round.
  void toggleAnimals(Animals v) => update((a) {
        if (v == Animals.none) {
          a.animals = a.animals.contains(v) ? {} : {v};
        } else {
          a.animals.remove(Animals.none);
          a.animals.contains(v) ? a.animals.remove(v) : a.animals.add(v);
        }
      });

  /// Full independence of the grid can be offered unless the power goes out most days for hours or
  /// longer (backend `Battery.offGridPossible`, docs/decisions/2026-11-19-question-changes.md).
  bool get offGridPossible =>
      !(cuts == PowerCuts.mostDays && (cutLength == CutLength.hours || cutLength == CutLength.overDay));

  /// "Fully independent of the grid?" is asked once the cuts (and their length) are answered, and only
  /// where it is possible.
  bool get asksIndependence =>
      cuts != null && (cuts == PowerCuts.never || cutLength != null) && offGridPossible;
  /// Panels may go on the roof: the roof is picked as a free space, or the person is not sure.
  /// Then the building's type, age, material and renovation are asked even without heating, for
  /// the roof's load (decided with Gál Timea, 2026-11-21).
  bool get roofInPlay => !isFlat && (spaces.contains(Space.roof) || spaces.contains(Space.notSure));

  bool get oldBuilding => era == BuildEra.before1960 || era == BuildEra.from1960 || era == BuildEra.unknown;
  bool get hasFuels =>
      sources.contains(Source.wood) ||
      sources.contains(Source.pellets) ||
      sources.contains(Source.gasBottles) ||
      sources.contains(Source.district) ||
      sources.contains(Source.generator);
  /// Marks a part as kept free, or (with [isMissing]) as not there; a part is never both.
  void markZone(Zone z, {required bool isMissing}) => update((a) {
        final target = isMissing ? a.missing : a.zones;
        final other = isMissing ? a.zones : a.missing;
        if (isMissing && !groundZones.contains(z)) return;
        target.contains(z) ? target.remove(z) : target.add(z);
        other.remove(z);
      });

  /// A new roof shape drops the marks on roof parts it does not have.
  void setRoofShape(RoofShape shape) => update((a) {
        a.roofShape = shape;
        a.zones.removeWhere((z) => roofZones.values.any((l) => l.contains(z)) && !roofZones[shape]!.contains(z));
      });

  /// Whether there is a yard or land around the building: open land, or a garden that is
  /// not "I don't have a garden or yard". Without one, the last questions show no yard.
  bool get hasYard =>
      type != BuildingType.flat &&
      (spaces.contains(Space.land) ||
          ((spaces.contains(Space.garden) || spaces.contains(Space.notSure)) && sizes[Space.garden]?.size != AreaSize.none));

  /// Places whose size is asked: a balcony is not among them, it is drawn on the building (Gál Timea,
  /// 2026-12-04).
  bool get hasPlaces => spaces.any((s) => s != Space.nowhere && s != Space.balcony);

  /// A balcony is drawn on their building: only then does it count (Gál Timea, 2026-12-04).
  bool get balconyDrawn => balconiesShown.isNotEmpty;

  void setFloors(int value) => update((a) {
        a.floors = value;
        // Their drawn building is as tall as its floors.
        if (a.drawnHome != null) a.setDrawnHomeFloors(value);
      });

  /// A house and a flat have different places: the places picked go with the type.
  void setType(BuildingType value) => update((a) {
        if (a.type != value) a.spaces = {};
        a.type = value;
      });

  /// "Nothing yet" and "Nowhere" exclude every other answer, and the other way round.
  void toggleSource(Source s) => update((a) {
        if (s == Source.nothing) {
          a.sources = a.sources.contains(s) ? {} : {s};
        } else {
          a.sources.remove(Source.nothing);
          a.sources.contains(s) ? a.sources.remove(s) : a.sources.add(s);
        }
      });

  void toggleSpace(Space s) => update((a) {
        if (s == Space.nowhere) {
          a.spaces = a.spaces.contains(s) ? {} : {s};
        } else {
          a.spaces.remove(Space.nowhere);
          a.spaces.contains(s) ? a.spaces.remove(s) : a.spaces.add(s);
        }
      });

  void toggleRenovation(Renovation r) => update((a) {
        if (r == Renovation.none || r == Renovation.unknown) {
          a.renovations = a.renovations.contains(r) ? {} : {r};
        } else {
          a.renovations.remove(Renovation.none);
          a.renovations.remove(Renovation.unknown);
          if (a.renovations.contains(r)) {
            a.renovations.remove(r);
          } else {
            a.renovations.add(r);
            // A renovated wall or roof is insulated: an earlier "not insulated" is asked again.
            if (r == Renovation.walls && a.wallInsulation == InsulationLevel.none) a.wallInsulation = null;
            if (r == Renovation.roof && a.roofInsulation == InsulationLevel.none) a.roofInsulation = null;
            if (r == Renovation.walls && a.wallPlace == InsulationPlace.none) a.wallPlace = null;
            if (r == Renovation.roof && a.roofPlace == InsulationPlace.none) a.roofPlace = null;
          }
        }
      });

  // ------------------------------------------------------------- saving

  Timer? _save;

  void _scheduleSave() {
    if (startedOn == null && started) startedOn = DateTime.now();
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 600), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        // Kept for next time only once their own building is chosen (or there was none around
        // to choose): a place picked on the map and nothing more is not kept (Gál Timea, 2026-11-30).
        if (!worthKeeping) {
          await prefs.remove(_storageKey);
          return;
        }
        await prefs.setString(_storageKey, jsonEncode(toJson()));
      } catch (_) {
        // Storage can be off (private window): the answers still live for this visit.
      }
    });
  }

  /// Whether the answers hold anything worth keeping on this device (Gál Timea, 2026-11-30): something
  /// that can shade them, put in by the person (their own building chosen, or new things
  /// marked around it), or, with no building around to choose, the next question answered. A
  /// place picked on the map and nothing more is not kept: anyone can pick it again.
  bool get worthKeeping =>
      mainBuilding != null ||
      things.isNotEmpty ||
      (newThing != null && !aroundLoading && !around.any((b) => b['kind'] != 'tree'));

  /// "I made a mistake": every answer back to its starting value, and the first question.
  void reset() {
    _pinGoodFor = null;
    _pinDoneFor = null;
    _awayDrawing = null;
    _mapHome = null;
    final fresh = HomeAnswers();
    _fromJson(jsonDecode(jsonEncode(fresh.toJson())) as Map<String, dynamic>);
    fresh.dispose();
    notifyListeners();
    _scheduleSave();
  }

  /// Answers read back from [toJson], as [restore] does with the saved ones.
  @visibleForTesting
  static HomeAnswers fromJsonForTest(Map<String, Object?> json) =>
      HomeAnswers().._fromJson(jsonDecode(jsonEncode(json)) as Map<String, dynamic>);

  /// Brings back the answers saved on this device, if any.
  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      _fromJson(jsonDecode(raw) as Map<String, dynamic>);
      notifyListeners();
    } catch (_) {
      // A broken or older save: start fresh.
    }
  }

  @override
  void dispose() {
    _save?.cancel();
    super.dispose();
  }

  Map<String, Object?> toJson() => {
        'screen': screen,
        'startedOn': startedOn?.toIso8601String(),
        'unitSystem': unitSystem?.name,
        'audience': audience?.name,
        'place': place?.toJson(),
        'uses': [for (final u in uses) u.name],
        'type': type?.name,
        'floors': floors,
        'people': people,
        'area': area,
        // Within what the backend takes, like the area: a very small flat still counts as 10 m².
        'areaWanted': fromSurvey ? heatedWantM2.round().clamp(10, 4000) : null,
        // The drawn home's parts, so the backend can weigh a heated basement (0.6) and attic (1.0) apart from the
        // floors lived on (KAN-215, Gál Timea, 2026-12-19).
        'livingM2': fromSurvey && !noPlot ? livingM2.round() : null,
        'cellarM2': fromSurvey && !noPlot && cellar == true ? houseFootprintM2.round() : null,
        'atticAreaM2': fromSurvey && hasAttic ? atticAreaM2.round() : null,
        'cellar': cellar,
        'carHave': carHave,
        'carKmYear': carKmYear,
        'carCharge': carCharge?.name,
        'coolWhat': coolWhat?.name,
        'coolRooms': coolRooms,
        'poolM2': poolM2,
        'poolCover': poolCover?.name,
        'poolMonths': poolMonths,
        'poolTempC': poolTempC,
        'pumpSource': pumpSource?.name,
        'pumpDepthM': pumpDepthM,
        'pumpLitresDay': pumpLitresDay,
        'pumpByPower': pumpByPower,
        'pumpWatts': pumpWatts,
        'pumpHours': pumpHours,
        'cookOften': cookOften?.name,
        'cellarHeat': cellarHeat?.name,
        'atticHeat': atticHeat?.name,
        'atticM2': atticM2,
        'areaSet': areaSet,
        'era': era?.name,
        'material': material?.name,
        'renovations': [for (final r in renovations) r.name],
        'renovationAge': {for (final e in renovationAge.entries) e.key.name: e.value.name},
        'wallInsulation': wallInsulation?.name,
        'roofInsulation': roofInsulation?.name,
        'floorInsulation': floorInsulation?.name,
        'flatSmallOk': flatSmallOk,
        'wallPlace': wallPlace?.name,
        'roofPlace': roofPlace?.name,
        'wallMaterial': wallMaterial?.name,
        'roofMaterial': roofMaterial?.name,
        'wallByR': wallByR,
        'roofByR': roofByR,
        'wallR': wallR,
        'roofR': roofR,
        'wallROther': wallROther,
        'roofROther': roofROther,
        'roofM2': roofM2,
        'windows': windows?.name,
        'outerDoors': outerDoors,
        'doorKind': doorKind?.name,
        'porch': porch,
        'innerDoors': innerDoors?.name,
        'sources': [for (final s in sources) s.name],
        'powers': {for (final e in powers.entries) e.key.name: [for (final p in e.value) p.name]},
        'usesChosen': usesChosen,
        'months': months,
        'useAverage': useAverage,
        'useYear': useYear,
        'electricityYearKwh': electricityYearKwh,
        'paidYear': paidYear,
        'gasUseYear': gasUseYear,
        'gasYearAmount': gasYearAmount,
        'gasYearPaid': gasYearPaid,
        'electricityKwh': electricityKwh,
        'electricityAverageKwh': electricityAverageKwh,
        'paid': paid,
        'paidAverage': paidAverage,
        'currency': currency,
        'gasUnit': gasUnit.name,
        'gasAmount': gasAmount,
        'gasPaid': gasPaid,
        'cuts': cuts?.name,
        'cutLength': cutLength?.name,
        'independent': independent,
        'independentUnsure': independentUnsure ? true : null,
        'firewoodAmount': firewoodAmount,
        'firewoodUnit': firewoodUnit?.name,
        'firewoodKind': firewoodKind?.name,
        'firewoodPrice': firewoodPrice,
        'pelletsAmount': pelletsAmount,
        'pelletsUnit': pelletsUnit?.name,
        'pelletBagKg': pelletBagKg,
        'pelletsPrice': pelletsPrice,
        'gasBottlesWinter': gasBottlesWinter,
        'gasBottlesSummer': gasBottlesSummer,
        'bottlePrice': bottlePrice,
        'generatorFuelPerMonth': generatorFuelPerMonth,
        'generatorFuelPrice': generatorFuelPrice,
        'generatorFuelPriceUnit': generatorFuelPriceUnit,
        'generatorFuelType': generatorFuelType,
        'bottleSize': bottleSize,
        'bottleUnit': bottleUnit?.name,
        'bottleLitres': bottleLitres?.name,
        'districtPerMonth': districtPerMonth,
        'districtWholeYear': districtWholeYear,
        'districtHeatAmount': districtHeatAmount,
        'districtUnit': districtUnit.name,
        'districtNotOnBill': districtNotOnBill,
        'spaces': [for (final s in spaces) s.name],
        'sizes': {for (final e in sizes.entries) e.key.name: e.value.toJson()},
        'facing': facing?.name,
        'balconyFacing': balconyFacing?.name,
        'ownership': ownership?.name,
        'priority': priority?.name,
        'animals': [for (final v in animals) v.name],
        'animalCounts': {for (final e in animalCounts.entries) e.key.name: e.value},
        'foodWastePerWeek': foodWastePerWeek,
        'foodWasteUnit': foodWasteUnit?.name,
        'cropArea': {for (final e in cropArea.entries) e.key.name: e.value},
        'cropUnit': cropUnit?.name,
        'river': river?.name,
        'wind': wind?.name,
        'excludeSomewhere': excludeSomewhere,
        'roofShape': roofShape?.name,
        'roofPitch': roofPitch?.name,
        'roofThings': roofThingsShown,
        'balconies': balconiesShown,
        'homeFor': homeFor,
        'flatSpot': flatSpotShown,
        'flatFloor': noPlot ? flatFloor : null,
        'flatFloorAreaM2': noPlot && !flatFloorAreaUnknown ? flatFloorAreaM2 : null,
        'flatFloorAreaUnknown': noPlot && flatFloorAreaUnknown ? true : null,
        'yardShare': noPlot ? yardShare?.name : null,
        'yard': yardShown,
        'zones': [for (final z in zones) z.name],
        'missing': [for (final z in missing) z.name],
        'newThing': newThing,
        'things': [for (var i = 0; i < things.length; i++) i == editing ? _editorJson() : things[i]],
        'around': around,
        'aroundMine': aroundMine,
        if (smallTreesGone.isNotEmpty) 'smallTreesGone': smallTreesGone.toList(),
        'plot': plotShown,
        'plotByPerson': plotByPerson,
        'plotFor': plotFor,
        'noPlot': noPlot,
        'gardenFree': gardenFree?.name,
        'gardenParts': gardenParts,
        'editing': editing,
        'keeps': {for (final e in keeps.entries) e.key.name: e.value.toJson()},
        'flatKeeps': {for (final e in flatKeeps.entries) e.key: e.value.toJson()},
      };

  void _fromJson(Map<String, dynamic> j) {
    screen = j['screen'] as String? ?? screen;
    startedOn = j['startedOn'] is String ? DateTime.tryParse(j['startedOn'] as String) : null;
    unitSystem = _enum(UnitSystem.values, j['unitSystem']);
    audience = _enum(Audience.values, j['audience']);
    place = AssessmentPlace.fromJson(j['place']);
    uses = _enumSet(Use.values, j['uses']);
    type = _enum(BuildingType.values, j['type']);
    floors = j['floors'] as int?;
    people = j['people'] as int?;
    area = j['area'] as int?;
    cellar = j['cellar'] as bool?;
    T? named<T extends Enum>(List<T> values, Object? v) => values.where((e) => e.name == v).firstOrNull;
    double? number(String k) => (j[k] as num?)?.toDouble();
    carHave = j['carHave'] as bool?;
    carKmYear = number('carKmYear');
    carCharge = named(CarCharge.values, j['carCharge']);
    coolWhat = named(CoolWhat.values, j['coolWhat']);
    coolRooms = (j['coolRooms'] as num?)?.toInt();
    poolM2 = number('poolM2');
    poolCover = named(PoolCover.values, j['poolCover']);
    poolMonths = (j['poolMonths'] as num?)?.toInt();
    poolTempC = number('poolTempC');
    pumpSource = named(PumpSource.values, j['pumpSource']);
    pumpDepthM = number('pumpDepthM');
    pumpLitresDay = number('pumpLitresDay');
    pumpByPower = j['pumpByPower'] == true;
    pumpWatts = number('pumpWatts');
    pumpHours = number('pumpHours');
    cookOften = named(CookOften.values, j['cookOften']);
    cellarHeat = ExtraHeat.values.where((e) => e.name == j['cellarHeat']).firstOrNull;
    atticHeat = ExtraHeat.values.where((e) => e.name == j['atticHeat']).firstOrNull;
    atticM2 = (j['atticM2'] as num?)?.toDouble();
    areaSet = j['areaSet'] as bool? ?? areaSet;
    era = _enum(BuildEra.values, j['era']);
    material = j['material'] == 'stoneAdobe' ? BuildMaterial.stone : _enum(BuildMaterial.values, j['material']);
    renovations = _enumSet(Renovation.values, j['renovations']);
    renovationAge = {
      if (j['renovationAge'] is Map)
        for (final e in (j['renovationAge'] as Map).entries)
          if ((_enum(Renovation.values, e.key), _enum(RenovationAge.values, e.value)) case (final Renovation r, final RenovationAge a)) r: a,
    };
    wallInsulation = _enum(InsulationLevel.values, j['wallInsulation']);
    roofInsulation = _enum(InsulationLevel.values, j['roofInsulation']);
    floorInsulation = _enum(FloorInsulation.values, j['floorInsulation']);
    flatSmallOk = j['flatSmallOk'] == true;
    wallPlace = _enum(InsulationPlace.values, j['wallPlace']);
    roofPlace = _enum(InsulationPlace.values, j['roofPlace']);
    wallMaterial = _enum(InsulationMaterial.values, j['wallMaterial']);
    roofMaterial = _enum(InsulationMaterial.values, j['roofMaterial']);
    wallByR = j['wallByR'] as bool?;
    roofByR = j['roofByR'] as bool?;
    wallR = (j['wallR'] as num?)?.toDouble();
    roofR = (j['roofR'] as num?)?.toDouble();
    wallROther = j['wallROther'] == true;
    roofROther = j['roofROther'] == true;
    roofM2 = (j['roofM2'] as num?)?.toDouble();
    windows = _enum(WindowKind.values, j['windows']);
    outerDoors = (j['outerDoors'] as num?)?.toInt();
    doorKind = _enum(DoorKind.values, j['doorKind']);
    porch = j['porch'] as bool?;
    innerDoors = _enum(InnerDoors.values, j['innerDoors']);
    sources = _enumSet(Source.values, j['sources']);
    powers = {
      for (final e in ((j['powers'] as Map?) ?? const {}).entries)
        if (Use.values.where((u) => u.name == e.key).firstOrNull case final u?) u: _enumSet(Power.values, e.value),
    }..removeWhere((_, v) => v.isEmpty);
    // A draft from before: what it wants to power was chosen by the person.
    usesChosen = j['usesChosen'] as bool? ?? uses.isNotEmpty;
    if (j['months'] is List && (j['months'] as List).length == 3) months = [for (final m in j['months'] as List) (m as num).toInt()];
    useAverage = j['useAverage'] as bool? ?? useAverage;
    useYear = j['useYear'] as bool? ?? false;
    electricityYearKwh = (j['electricityYearKwh'] as num?)?.toDouble();
    paidYear = (j['paidYear'] as num?)?.toDouble();
    gasUseYear = j['gasUseYear'] as bool? ?? false;
    gasYearAmount = (j['gasYearAmount'] as num?)?.toDouble();
    gasYearPaid = (j['gasYearPaid'] as num?)?.toDouble();
    electricityKwh = _doubles(j['electricityKwh'], 3);
    electricityAverageKwh = (j['electricityAverageKwh'] as num?)?.toDouble();
    paid = _doubles(j['paid'], 3);
    paidAverage = (j['paidAverage'] as num?)?.toDouble();
    currency = j['currency'] as String?;
    gasUnit = _enum(GasUnit.values, j['gasUnit']) ?? GasUnit.m3;
    gasAmount = _doubles(j['gasAmount'], 3);
    gasPaid = _doubles(j['gasPaid'], 3);
    cuts = _enum(PowerCuts.values, j['cuts']);
    cutLength = _enum(CutLength.values, j['cutLength']);
    independent = j['independent'] as bool?;
    independentUnsure = j['independentUnsure'] == true;
    // Saved before the unit could be picked: stacked m³.
    firewoodAmount = (j['firewoodAmount'] as num?)?.toDouble() ?? (j['firewoodM3'] as num?)?.toDouble();
    firewoodUnit = _enum(WoodUnit.values, j['firewoodUnit']) ?? (j['firewoodM3'] == null ? null : WoodUnit.stacked);
    firewoodKind = _enum(WoodKind.values, j['firewoodKind']);
    firewoodPrice = (j['firewoodPrice'] as num?)?.toDouble();
    // Saved before the unit could be picked: tonnes.
    pelletsAmount = (j['pelletsAmount'] as num?)?.toDouble() ?? (j['pelletsTonnes'] as num?)?.toDouble();
    pelletsUnit = _enum(PelletUnit.values, j['pelletsUnit']) ?? (j['pelletsTonnes'] == null ? null : PelletUnit.tonne);
    pelletBagKg = (j['pelletBagKg'] as num?)?.toDouble();
    // Saved when pellets were part of "firewood, pellets or charcoal": pellets typed mean pellets used.
    if (sources.contains(Source.wood) && (pelletsAmount ?? 0) > 0) sources = {...sources, Source.pellets};
    pelletsPrice = (j['pelletsPrice'] as num?)?.toDouble();
    // Saved when one number was asked for every month: it stands for winter and summer alike.
    final perMonth = (j['gasBottlesPerMonth'] as num?)?.toDouble();
    gasBottlesWinter = (j['gasBottlesWinter'] as num?)?.toDouble() ?? perMonth;
    gasBottlesSummer = (j['gasBottlesSummer'] as num?)?.toDouble() ?? perMonth;
    bottlePrice = (j['bottlePrice'] as num?)?.toDouble();
    generatorFuelPerMonth = (j['generatorFuelPerMonth'] as num?)?.toDouble();
    generatorFuelPrice = (j['generatorFuelPrice'] as num?)?.toDouble();
    generatorFuelPriceUnit = j['generatorFuelPriceUnit'] as String?;
    generatorFuelType = j['generatorFuelType'] as String?;
    bottleSize = (j['bottleSize'] as num?)?.toDouble();
    bottleUnit = _enum(BottleUnit.values, j['bottleUnit']);
    bottleLitres = _enum(BottleLitres.values, j['bottleLitres']);
    districtPerMonth = (j['districtPerMonth'] as num?)?.toDouble();
    districtWholeYear = j['districtWholeYear'] as bool?;
    districtHeatAmount = (j['districtHeatAmount'] as num?)?.toDouble();
    districtUnit = _enum(DistrictUnit.values, j['districtUnit']) ?? DistrictUnit.kwh;
    districtNotOnBill = j['districtNotOnBill'] as bool? ?? false;
    spaces = _enumSet(Space.values, j['spaces']);
    sizes = {
      if (j['sizes'] is Map)
        for (final e in (j['sizes'] as Map).entries)
          if (_enum(Space.values, e.key) case final Space s) s: SpaceSize.fromJson(e.value),
    };
    facing = _enum(Facing.values, j['facing']);
    balconyFacing = _enum(Facing.values, j['balconyFacing']);
    ownership = _enum(Ownership.values, j['ownership']);
    priority = _enum(Priority.values, j['priority']);
    // An older save kept one answer as a string.
    animals = j['animals'] is String ? _enumSet(Animals.values, [j['animals']]) : _enumSet(Animals.values, j['animals']);
    animalCounts = {
      if (j['animalCounts'] is Map)
        for (final e in (j['animalCounts'] as Map).entries)
          if ((_enum(AnimalKind.values, e.key), e.value) case (final AnimalKind k, final num n)) k: n.toInt(),
    };
    foodWastePerWeek = (j['foodWastePerWeek'] as num?)?.toDouble();
    foodWasteUnit = _enum(MassUnit.values, j['foodWasteUnit']);
    cropArea = {
      if (j['cropArea'] is Map)
        for (final e in (j['cropArea'] as Map).entries)
          if (_enum(CropKind.values, e.key) case final CropKind k) k: (e.value as num?)?.toDouble(),
    };
    cropUnit = _enum(AreaUnit.values, j['cropUnit']);
    river = _enum(RiverAccess.values, j['river']);
    wind = _enum(WindExposure.values, j['wind']);
    excludeSomewhere = j['excludeSomewhere'] as bool?;
    roofShape = _enum(RoofShape.values, j['roofShape']);
    roofPitch = _enum(RoofPitch.values, j['roofPitch']);
    roofThings = [
      if (j['roofThings'] is List)
        for (final t in j['roofThings'] as List)
          if (t is Map && roofThingKinds.contains(t['kind']) && t['x'] is num && t['y'] is num) Map<String, dynamic>.from(t),
    ];
    balconies = [
      if (j['balconies'] is List)
        for (final b in j['balconies'] as List)
          if (b is Map && b['wall'] is num && b['along'] is num && b['level'] is num && b['widthM'] is num)
            Map<String, dynamic>.from(b),
    ];
    homeFor = j['homeFor'] as String?;
    homeTool = null;
    homePage = 0;
    final spot = j['flatSpot'];
    flatSpot = spot is Map && spot['wall'] is num && spot['along'] is num && spot['level'] is num
        ? (Map<String, dynamic>.from(spot)..['windows'] = flatWindowsOf(Map<String, dynamic>.from(spot)))
        : null;
    yardShare = _enum(YardShare.values, j['yardShare']);
    final y = j['yard'];
    yard = y is Map && y['x'] is num && y['y'] is num ? Map<String, dynamic>.from(y) : null;
    flatFloor = (j['flatFloor'] as num?)?.toInt();
    flatFloorAreaM2 = (j['flatFloorAreaM2'] as num?)?.toDouble();
    flatFloorAreaUnknown = j['flatFloorAreaUnknown'] == true;
    zones = _enumSet(Zone.values, j['zones']);
    missing = _enumSet(Zone.values, j['missing']);
    newThing = j['newThing'] as bool?;
    things = [
      if (j['things'] is List)
        for (final t in j['things'] as List)
          if (t is Map) Map<String, dynamic>.from(t),
    ];
    aroundMine = j['aroundMine'] as String?;
    smallTreesGone = {for (final id in (j['smallTreesGone'] as List?) ?? const []) id as String};
    // Only a plot the person shaped is kept; the estimate is worked out again.
    plot = j['plotByPerson'] == true && j['plot'] is List
        ? [
            for (final c in j['plot'] as List)
              if (c is List && c.length >= 2) [(c[0] as num).toDouble(), (c[1] as num).toDouble()],
          ]
        : null;
    plotFor = plot == null ? null : j['plotFor'] as String?;
    noPlot = j['noPlot'] == true;
    gardenFree = _enum(GardenFree.values, j['gardenFree']);
    gardenParts = [
      if (j['gardenParts'] is List)
        for (final p in j['gardenParts'] as List)
          if (p is List)
            [
              for (final c in p)
                if (c is List && c.length >= 2) [(c[0] as num).toDouble(), (c[1] as num).toDouble()],
            ],
    ];
    around = [
      if (j['around'] is List)
        for (final b in j['around'] as List)
          if (b is Map) Map<String, dynamic>.from(b),
    ];
    // Saved before several things could be marked: the one thing becomes the first.
    if (j['things'] == null && j['newKind'] != null) things = [Map<String, dynamic>.from(j)];
    final e = j['editing'] is int ? j['editing'] as int : (j['things'] == null && things.isNotEmpty ? 0 : null);
    editing = e != null && e >= 0 && e < things.length ? e : null;
    _readEditor(editing == null ? const {} : things[editing!]);
    _keepEditing();
    drawingNew = false;
    _beforeDrawing = null;
    keeps = {
      if (j['keeps'] is Map)
        for (final e in (j['keeps'] as Map).entries)
          if (_enum(Zone.values, e.key) case final Zone z) z: ZoneKeep.fromJson(e.value),
    };
    flatKeeps = {
      if (j['flatKeeps'] is Map)
        for (final e in (j['flatKeeps'] as Map).entries)
          if (e.key is String) e.key as String: FlatKeep.fromJson(e.value),
    };
  }
}

/// What a gap from their drawn building leads to.
enum HomeGapKind { building, tree, road }

/// A gap from their drawn building to something around it: what, its number in the list (for a
/// building or tree), how long, m, and where it starts and ends, [latitude, longitude].
class HomeGap {
  const HomeGap(this.kind, this.number, this.metres, this.from, this.to);

  final HomeGapKind kind;
  final int? number;
  final double metres;
  final List<double> from;
  final List<double> to;
}
