import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:flutter/material.dart';

import 'home_answers.dart';
import 'plot_estimate.dart';

/// A point of the 3D picture of the person's home, m: x east, y north, z up, from the middle
/// of their building.
@immutable
class V3 {
  const V3(this.x, this.y, [this.z = 0]);

  final double x;
  final double y;
  final double z;

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(x * x + y * y + z * z);
  V3 get unit {
    final l = length;
    return l < 1e-9 ? this : this * (1 / l);
  }

  V3 at(double z) => V3(x, y, z);

  @override
  String toString() => 'V3($x, $y, $z)';
}

/// What a face is made of: it picks the colour.
enum Surface {
  wall,
  roof,
  flatRoof,
  glass,
  chimney,
  dormer,
  other,
  slab,
  rail,
  balcony,
  flatMark,

  /// The floor their flat is on, in light blue round the building, until the flat is placed (Gál Timea,
  /// 2026-12-16): a tap on it puts the flat there.
  floorBand,

  /// The parts of their flat inside the building (seen through the wall, faintly).
  flatGhost,
  flatWindow,
  trunk,
  leaves,
  pool,
  neighbour,
  neighbourRoof,
  thing,
}

/// One flat side of something in the picture. [hit] names what a tap on it means: `roof:<n>`
/// and `wall:<n>` are the person's building, `roofThing:<n>` and `balcony:<n>` what they put
/// on it; null: nothing.
class Face {
  Face(this.points, this.surface, {this.hit, V3? normal, this.up = false, this.twoSided = false, this.layer = 0})
      : normal = _oriented(normal ?? _newell(points), up);

  /// Within one solid, lower layers are drawn first whatever the depth (the top of the walls,
  /// then the walls, then the roof over them).
  final int layer;

  final List<V3> points;
  final Surface surface;
  final String? hit;
  final V3 normal;
  final bool up;

  /// Seen from both sides (a railing, a thin slab): never hidden as a back face.
  final bool twoSided;

  /// Windows and the like painted on this face, right after it.
  final List<List<V3>> decals = [];

  V3 get centre {
    var x = 0.0, y = 0.0, z = 0.0;
    for (final p in points) {
      x += p.x;
      y += p.y;
      z += p.z;
    }
    return V3(x / points.length, y / points.length, z / points.length);
  }

  static V3 _newell(List<V3> pts) {
    var x = 0.0, y = 0.0, z = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      x += (a.y - b.y) * (a.z + b.z);
      y += (a.z - b.z) * (a.x + b.x);
      z += (a.x - b.x) * (a.y + b.y);
    }
    return V3(x, y, z).unit;
  }

  static V3 _oriented(V3 n, bool up) => up && n.z < 0 ? n * -1 : n;
}

/// Something standing in the picture: its faces, and whether it casts a shadow.
class Solid {
  Solid(this.faces, {this.shadow = true});

  final List<Face> faces;
  final bool shadow;

  V3 get centre {
    var x = 0.0, y = 0.0, z = 0.0, n = 0;
    for (final f in faces) {
      for (final p in f.points) {
        x += p.x;
        y += p.y;
        z += p.z;
        n++;
      }
    }
    return n == 0 ? const V3(0, 0) : V3(x / n, y / n, z / n);
  }
}

/// A thing on the roof: [kind] is `chimney`, `skylight`, `dormer` or `other`; [x], [y] m from
/// the middle of the building.
@immutable
class RoofThing {
  const RoofThing(this.kind, this.x, this.y);

  final String kind;
  final double x;
  final double y;
}

/// A balcony on side [wall] of the building's outline, [along] that side (0 at its first
/// corner, 1 at the next), on [level] (1: ground floor), [widthM] wide.
@immutable
class Balcony {
  const Balcony(this.wall, this.along, this.level, this.widthM);

  final int wall;
  final double along;
  final int level;
  final double widthM;
}

/// A flat in a block: on side [wall] of the outline, round [along] it (0–1), on [level],
/// [widthM] along the side (null: not given yet); [windows]: where the person put theirs, m
/// along that side.
@immutable
class FlatMark {
  const FlatMark(this.wall, this.along, this.level, this.widthM, this.windows,
      {this.depthM, this.heightM, this.end, this.keptWall, this.keptSide});

  /// A part of its wall, or of its side round the corner, kept free: like a window (middle along,
  /// middle above the floor, width, height), drawn as `flatKeep:wall` / `flatKeep:side`
  /// (Gál Timea, 2026-12-05).
  final (double, double, double, double)? keptWall;
  final (double, double, double, double)? keptSide;

  /// Kept in the corner at this end of its side (0 its start, 1 its end), when put there.
  final int? end;

  final int wall;
  final double along;
  final int level;
  final double? widthM;

  /// Their windows: middle along the side and above the flat's floor, width and height, m;
  /// and whether it is on the flat's side round the corner (then from the corner inwards).
  final List<(double, double, double, double, bool)> windows;

  /// How deep into the building it goes, and how high its rooms are, m (null: not given).
  final double? depthM;
  final double? heightM;
}


/// Where the person's flat is drawn: its side on the wall from [p0] to [p1] (from [from] to
/// [to] m along that wall, which starts at [a] and runs [t]; [out] away from the building),
/// [depth] m into the building ([q0], [q1]), from [z0] to [top] m high; [corner]: which end
/// (0 at [p0], 1 at [p1]) is on a corner of the building, its side there outside too.
class FlatBox {
  const FlatBox(this.a, this.t, this.out, this.len, this.from, this.to, this.depth, this.z0, this.top, this.corner);

  final V3 a, t, out;
  final double len, from, to, depth, z0, top;
  final int? corner;

  V3 get p0 => a + t * from + out * 0.02;
  V3 get p1 => a + t * to + out * 0.02;
  V3 get q0 => p0 - out * depth;
  V3 get q1 => p1 - out * depth;
}

/// Everything the picture shows, in m from the middle of the person's building.
class HomeModel {
  HomeModel({
    required List<V3> outline,
    required this.heightM,
    required this.roof,
    required this.pitchDeg,
    this.plot = const [],
    this.neighbours = const [],
    this.trees = const [],
    this.things = const [],
    this.roads = const [],
    this.roofThings = const [],
    this.balconies = const [],
    this.flat,
    this.yard = const [],
    this.windowRows = true,
    this.floors,
    this.floorBand,
  }) : outline = _ccw(outline);

  /// In a block, before the flat is placed: the floor it is on (ground floor 0), shown in light blue round the
  /// building.
  final int? floorBand;

  /// The building's levels as the person gave them (2: a ground floor and one above), so a tall
  /// level is one level, not two (Gál Timea, 2026-12-05). Null: counted from the height, 3 m each.
  final int? floors;

  /// How many levels the building is drawn with.
  int get levels => floors != null && floors! > 0 ? floors! : math.max(1, (heightM / HomeAnswers.levelM).round());

  /// Rows of windows drawn on every side; off for a block, where the person marks their own.
  final bool windowRows;

  /// In a block: where the person's flat is (a stretch of one side, one level high).
  final FlatMark? flat;

  /// The yard or garden that goes with their flat, on the ground.
  final List<V3> yard;

  /// The building's ground corners, counter-clockwise seen from above.
  final List<V3> outline;

  /// To the eaves (a flat roof: the top), m.
  final double heightM;
  final RoofShape roof;
  final double pitchDeg;
  final List<V3> plot;

  /// Other buildings: outline and height.
  final List<(List<V3>, double)> neighbours;

  /// Trees: where they stand and how tall they are.
  final List<(V3, double)> trees;

  /// What the person marked on the map: kind (`pool`, `building`, `other`), outline, height.
  final List<(String, List<V3>, double)> things;

  /// Roads: half width and line.
  final List<(double, List<V3>)> roads;
  final List<RoofThing> roofThings;
  final List<Balcony> balconies;

  static const _mPerDeg = 111195.0;

  /// The person's home as the answers have it, or null when the map found no building of theirs.
  static HomeModel? of(HomeAnswers a) {
    final main = a.mainBuilding;
    if (main == null) return null;
    final ring = _lonLat(main['outline']);
    if (ring.length < 3) return null;
    var lon0 = 0.0, lat0 = 0.0;
    for (final p in ring) {
      lon0 += p[0];
      lat0 += p[1];
    }
    lon0 /= ring.length;
    lat0 /= ring.length;
    final k = math.cos(lat0 * math.pi / 180);
    V3 ll(double lat, double lon) => V3((lon - lon0) * _mPerDeg * k, (lat - lat0) * _mPerDeg);
    List<V3> ringOf(Object? outline) => [for (final p in _lonLat(outline)) ll(p[1], p[0])];

    final plot = a.plotShown;
    final trees = <(V3, double)>[
      for (final b in a.around)
        if (b['kind'] == 'tree' && b['gone'] != true && b['lat'] is num && b['lon'] is num)
          (ll((b['lat'] as num).toDouble(), (b['lon'] as num).toDouble()), (b['heightM'] as num?)?.toDouble() ?? 8),
      for (final t in a.markedTrees) (ll(t.lat, t.lon), t.heightM ?? 8),
    ];
    // A height from the map or the satellite is mostly to the ridge: the walls are lower by the
    // roof (Gál Timea, 2026-12-05). One the person gave is the walls' already.
    var height = (main['heightM'] as num?)?.toDouble() ?? 7;
    if (main['from'] == 'map' || main['from'] == 'satellite') {
      height -= HomeScene.roofRiseM(ringOf(main['outline']), a.roofDrawn, a.roofPitchDeg);
    }
    return HomeModel(
      outline: ringOf(main['outline']),
      heightM: height.clamp(2.5, 400.0),
      floors: (main['floors'] as num?)?.toInt(),
      roof: a.roofDrawn,
      pitchDeg: a.roofPitchDeg,
      plot: plot == null ? const [] : [for (final c in plot) ll(c[0], c[1])],
      neighbours: [
        for (final b in a.around)
          if (b['kind'] != 'tree' && b['main'] != true && b['gone'] != true) (ringOf(b['outline']), (b['heightM'] as num?)?.toDouble() ?? 7),
      ],
      trees: trees,
      things: [
        for (final (kind, corners, h) in a.thingShapes) (kind, [for (final c in corners) ll(c[0], c[1])], h),
      ],
      roads: [
        for (final (half, line) in a.roads) (half, [for (final c in line) ll(c[0], c[1])]),
      ],
      roofThings: [
        for (final t in a.roofThingsShown)
          RoofThing(t['kind'] as String, (t['x'] as num).toDouble(), (t['y'] as num).toDouble()),
      ],
      windowRows: !a.inBlock,
      // The floor chosen on the slider, until the flat is placed.
      floorBand: a.inBlock && a.flatSpotShown == null && a.homeTool == 'flat' ? (a.flatFloor ?? 0) : null,
      flat: () {
        final f = a.flatSpotShown;
        return f == null
            ? null
            : FlatMark(
                (f['wall'] as num).toInt(),
                (f['along'] as num).toDouble(),
                (f['level'] as num).toInt(),
                (f['widthM'] as num?)?.toDouble(),
                [
                  for (final w in HomeAnswers.flatWindowsOf(f))
                    (w['s']!, w['z']!, w['w']!, w['h']!, w['corner'] == 1),
                ],
                depthM: (f['depthM'] as num?)?.toDouble(),
                heightM: (f['heightM'] as num?)?.toDouble(),
                end: (f['end'] as num?)?.toInt(),
                keptWall: _kept(a.flatKeeps['wall']),
                keptSide: _kept(a.flatKeeps['side']),
              );
      }(),
      yard: () {
        final y = a.yardShown;
        if (y == null) return const <V3>[];
        // As wide and long as the person says (a small square until then), turned like the
        // building.
        final w = ((y['lengthM'] as num?) ?? 3).toDouble() / 2, d = ((y['widthM'] as num?) ?? 3).toDouble() / 2;
        final outline = ringOf(main['outline']);
        final t = PlotEstimate.mainAngle([for (final p in outline) (p.x, p.y)]);
        final u = V3(math.cos(t), math.sin(t)), v = V3(-math.sin(t), math.cos(t));
        final c = V3((y['x'] as num).toDouble(), (y['y'] as num).toDouble());
        return [c - u * w - v * d, c + u * w - v * d, c + u * w + v * d, c - u * w + v * d];
      }(),
      balconies: [
        for (final b in a.balconiesShown)
          Balcony((b['wall'] as num).toInt(), (b['along'] as num).toDouble(), (b['level'] as num).toInt(),
              (b['widthM'] as num).toDouble()),
      ],
    );
  }

  static (double, double, double, double)? _kept(FlatKeep? k) =>
      k != null && k.extent == KeepExtent.part && k.s != null && k.z != null ? (k.s!, k.z!, k.w, k.h) : null;

  static List<List<double>> _lonLat(Object? outline) {
    final r = [
      for (final p in (outline as List?) ?? const [])
        if (p is List && p.length >= 2) [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
    ];
    if (r.length > 1 && r.first[0] == r.last[0] && r.first[1] == r.last[1]) r.removeLast();
    return r;
  }

  static List<V3> _ccw(List<V3> ring) {
    final r = [...ring];
    if (r.length > 1 && (r.first - r.last).length < 1e-6) r.removeLast();
    var sum = 0.0;
    for (var i = 0; i < r.length; i++) {
      final a = r[i], b = r[(i + 1) % r.length];
      sum += a.x * b.y - b.x * a.y;
    }
    return sum < 0 ? r.reversed.toList() : r;
  }
}

/// The building's pitched roof: a rectangle along [along] (its ridge) and [across], round
/// [centre], with half lengths [halfAlong] and [halfAcross] at the walls.
class _Wing {
  _Wing(this.centre, this.along, this.across, this.halfAlong, this.halfAcross);

  final V3 centre;
  final V3 along;
  final V3 across;
  final double halfAlong;
  final double halfAcross;

  V3 at(double a, double b, double z) => (centre + along * a + across * b).at(z);

  (double, double) local(double x, double y) {
    final d = V3(x - centre.x, y - centre.y);
    return (d.dot(along), d.dot(across));
  }
}

/// The heights of a gambrel roof over a building [halfAcross] m to each side of its ridge, its
/// walls [wallM] high.
class _Gambrel {
  _Gambrel(double wallM, double halfAcross)
      : breakB = halfAcross * (1 - gambrelLowerShare),
        breakZ = wallM + halfAcross * gambrelLowerShare * math.tan(gambrelLowerDeg * math.pi / 180),
        ridge = wallM +
            halfAcross * gambrelLowerShare * math.tan(gambrelLowerDeg * math.pi / 180) +
            halfAcross * (1 - gambrelLowerShare) * math.tan(gambrelUpperDeg * math.pi / 180);

  static final tanUpper = math.tan(gambrelUpperDeg * math.pi / 180);
  static final tanLower = math.tan(gambrelLowerDeg * math.pi / 180);

  double get tanUp => tanUpper;
  double get tanLow => tanLower;

  /// How far from the ridge the slope breaks, m (plan).
  final double breakB;

  /// The height at the break, and at the ridge, m.
  final double breakZ;
  final double ridge;
}

/// The 3D picture: the ground (a square of land with the plot and the roads) and everything
/// standing on it, built once per [HomeModel].
class HomeScene {
  HomeScene._(this.model, this.extent, this.ground, this.solids, this._wing, this.ridgeM);

  /// Letters written on the picture, where the person reads a size (A, B, C of their flat).
  final List<(V3, String)> labels = [];

  /// The middle of their flat, and which way its side looks (to turn the picture to it).
  V3? flatMiddle;
  V3? flatOut;

  final HomeModel model;

  /// Half the side of the square of land shown, m.
  final double extent;

  /// Flat on the land, drawn first: the plot, the roads, pools.
  final List<(List<V3>, String)> ground;
  final List<Solid> solids;
  final _Wing? _wing;

  /// The top of the building, m.
  final double ridgeM;

  /// Height of one level, m (what the floors of a building are counted in).
  static const levelM = HomeAnswers.levelM;
  static const _overhang = 0.35;

  double get _tan => math.tan(model.pitchDeg * math.pi / 180);

  /// The roof's height over a point, m; null when the point is not over the roof.
  double? roofZ(double x, double y) {
    final m = model;
    final wing = _wing;
    if (m.roof != RoofShape.flat && wing != null) {
      final (a, b) = wing.local(x, y);
      final la = wing.halfAlong + _overhang, lb = wing.halfAcross + _overhang;
      if (a.abs() <= la && b.abs() <= lb) {
        if (m.roof == RoofShape.gambrel) {
          final g = _Gambrel(m.heightM, wing.halfAcross);
          return b.abs() <= g.breakB ? g.ridge - b.abs() * g.tanUp : g.breakZ - (b.abs() - g.breakB) * g.tanLow;
        }
        final top = m.heightM + wing.halfAcross * _tan;
        var z = top - b.abs() * _tan;
        if (m.roof == RoofShape.hip) z = math.min(z, top - (a.abs() - (la - lb)) * _tan);
        if (m.roof == RoofShape.dutchGable) {
          final e = _dutchInset(wing);
          if (a.abs() > la - e) z = math.min(z, m.heightM - _overhang * _tan + (la - a.abs()) * _tan);
        }
        return math.min(z, top);
      }
    }
    return _inside(m.outline, x, y) ? m.heightM : null;
  }

  /// How far in from the eaves the hipped ends of a Dutch gable roof reach, m (plan).
  static double _dutchInset(_Wing wing) => _overhang + dutchGableHipShare * wing.halfAcross;

  /// Which way the roof slopes down at a point (a unit vector on the ground), or null when flat.
  V3? downhill(double x, double y) {
    final wing = _wing;
    if (model.roof == RoofShape.flat || wing == null) return null;
    final (a, b) = wing.local(x, y);
    final la = wing.halfAlong + _overhang, lb = wing.halfAcross + _overhang;
    final end = switch (model.roof) {
      RoofShape.hip => a.abs() - (la - lb) > b.abs(),
      RoofShape.dutchGable => a.abs() > la - _dutchInset(wing) && la - a.abs() < lb - b.abs(),
      _ => false,
    };
    if (end) return a >= 0 ? wing.along : wing.along * -1;
    return b >= 0 ? wing.across : wing.across * -1;
  }

  /// The roof's pitch at a point, degrees (a gambrel roof is steeper low down).
  double slopeDeg(double x, double y) {
    final wing = _wing;
    if (model.roof == RoofShape.gambrel && wing != null) {
      final (_, b) = wing.local(x, y);
      return b.abs() <= _Gambrel(model.heightM, wing.halfAcross).breakB ? gambrelUpperDeg : gambrelLowerDeg;
    }
    return model.pitchDeg;
  }

  /// Where the flat of [m] is drawn (also where a tap on it lands); null without one.
  /// Until its sizes are given it is about 4 × 4 m and one level high.
  static FlatBox? flatBox(HomeModel m) {
    final flat = m.flat;
    final pts = m.outline;
    final n = pts.length;
    if (flat == null || flat.wall < 0 || flat.wall >= n) return null;
    final a = pts[flat.wall], d = pts[(flat.wall + 1) % n] - a;
    final len = d.length;
    if (len <= 0.5) return null;
    final t = d.unit, out = V3(d.y, -d.x).unit;
    final w = math.min(flat.widthM ?? 4.0, len);
    final from = switch (flat.end) {
      0 => 0.0,
      1 => len - w,
      _ => (flat.along * len - w / 2).clamp(0.0, len - w).toDouble(),
    };
    final h = m.heightM;
    final levels = m.levels;
    final lv = math.min(flat.level - 1, levels - 1);
    var z0 = lv * h / levels;
    final z1 = (lv + 1) * h / levels;
    final rooms = flat.heightM ?? (z1 - z0 - 0.1);
    var top = math.min(z0 + rooms, h);
    // On the top floor the flat reaches up to the roof: its rooms counted down from there
    // (Gál Timea, 2026-11-30), not up from where the floor would be by the level's share.
    if (lv == levels - 1) {
      top = h;
      z0 = math.max(0.0, h - rooms);
    }
    final depth = flat.depthM ?? 4.0;
    // A corner of the building turning outwards at an end the flat reaches.
    bool outwards(V3 p, V3 q) => p.x * q.y - p.y * q.x > 0;
    int? corner;
    if (from + w > len - 0.3) {
      final next = pts[(flat.wall + 2) % n] - pts[(flat.wall + 1) % n];
      if (next.length > 0.5 && outwards(d, next)) corner = 1;
    }
    if (corner == null && from < 0.3) {
      final before = a - pts[(flat.wall - 1 + n) % n];
      if (before.length > 0.5 && outwards(before, d)) corner = 0;
    }
    return FlatBox(a, t, out, len, from, from + w, depth, z0, top, corner);
  }

  static HomeScene build(HomeModel m) {
    final solids = <Solid>[];
    final ground = <(List<V3>, String)>[];
    final pts = m.outline;

    // How much land to show: the building and its plot, with room round them.
    var far = 6.0;
    for (final p in [...pts, ...m.plot]) {
      far = math.max(far, math.max(p.x.abs(), p.y.abs()));
    }
    final extent = (far + 9).clamp(16.0, 70.0);
    bool near(V3 p, [double room = 0]) => p.x.abs() <= extent + room && p.y.abs() <= extent + room;

    // The ground: the plot, the roads (cut at the edge of the land shown), pools.
    if (m.plot.length >= 3) ground.add((m.plot, 'plot'));
    if (m.yard.length >= 3) ground.add((m.yard, 'yard'));
    for (final (half, line) in m.roads) {
      for (var i = 0; i + 1 < line.length; i++) {
        final cut = _clip(line[i], line[i + 1], extent);
        if (cut == null) continue;
        final (a, b) = cut;
        final d = (b - a);
        if (d.length < 0.05) continue;
        final side = V3(-d.y, d.x).unit * half;
        ground.add(([a + side, b + side, b - side, a - side], 'road'));
      }
    }

    // The person's building.
    final wallFaces = <Face>[];
    final h = m.heightM;
    final levels = m.levels;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      final d = b - a;
      final out = V3(d.y, -d.x).unit;
      final wall = Face([a, b, b.at(h), a.at(h)], Surface.wall, hit: 'wall:$i', normal: out);
      // Windows: a row on each level, one every 3.2 m or so (fewer on a tower).
      final len = d.length;
      final n = (len / 3.2).floor();
      if (m.windowRows && n > 0 && levels * n <= 160) {
        final t = d.unit;
        for (var lv = 0; lv < levels; lv++) {
          final z0 = lv * h / levels + math.min(0.9, h / levels * 0.25), z1 = z0 + math.min(1.3, h / levels * 0.45);
          for (var k = 0; k < n; k++) {
            final s = (k + 0.5) * len / n;
            final c = a + t * s + out * 0.03;
            wall.decals.add([(c - t * 0.55).at(z0), (c + t * 0.55).at(z0), (c + t * 0.55).at(z1), (c - t * 0.55).at(z1)]);
          }
        }
      }
      wallFaces.add(wall);
    }
    // The floor of their flat, in light blue on every side, until the flat is placed; a tap on it is a tap on
    // that wall.
    final band = m.floorBand;
    if (band != null && m.flat == null) {
      final lv = band.clamp(0, levels - 1);
      final z0 = lv * h / levels, z1 = (lv + 1) * h / levels;
      for (var i = 0; i < pts.length; i++) {
        final a = pts[i], b = pts[(i + 1) % pts.length];
        final d = b - a;
        if (d.length < 0.3) continue;
        final out = V3(d.y, -d.x).unit;
        final a1 = a + out * 0.04, b1 = b + out * 0.04;
        wallFaces.add(Face([a1.at(z0), b1.at(z0), b1.at(z1), a1.at(z1)], Surface.floorBand,
            hit: 'wall:$i', normal: out, layer: 1));
      }
    }
    final cap = Face([for (final p in pts) p.at(h)], Surface.flatRoof,
        hit: m.roof == RoofShape.flat ? 'roof:0' : null, up: true, layer: m.roof == RoofShape.flat ? 1 : -1);
    final wing = _wingOf(pts);
    final roofFaces = <Face>[];
    var ridge = h;
    if (m.roof != RoofShape.flat && wing != null) {
      final tan = math.tan(m.pitchDeg * math.pi / 180);
      final la = wing.halfAlong + _overhang, lb = wing.halfAcross + _overhang;
      final zE = h - _overhang * tan, zR = h + wing.halfAcross * tan;
      ridge = zR;
      if (m.roof == RoofShape.gambrel) {
        // Each side: a steep lower slope up to the break, a shallow upper one to the ridge.
        final g = _Gambrel(h, wing.halfAcross);
        final bk = g.breakB, zK = g.breakZ, zG = g.ridge, zL = h - _overhang * g.tanLow;
        ridge = zG;
        roofFaces
          ..add(Face([wing.at(-la, 0, zG), wing.at(la, 0, zG), wing.at(la, bk, zK), wing.at(-la, bk, zK)], Surface.roof,
              hit: 'roof:0', up: true, layer: 2))
          ..add(Face([wing.at(la, 0, zG), wing.at(-la, 0, zG), wing.at(-la, -bk, zK), wing.at(la, -bk, zK)], Surface.roof,
              hit: 'roof:1', up: true, layer: 2))
          ..add(Face([wing.at(-la, bk, zK), wing.at(la, bk, zK), wing.at(la, lb, zL), wing.at(-la, lb, zL)], Surface.roof,
              hit: 'roof:2', up: true, layer: 2))
          ..add(Face([wing.at(la, -bk, zK), wing.at(-la, -bk, zK), wing.at(-la, -lb, zL), wing.at(la, -lb, zL)], Surface.roof,
              hit: 'roof:3', up: true, layer: 2));
        for (final s in [-1.0, 1.0]) {
          final la0 = wing.halfAlong * s, hb = wing.halfAcross;
          roofFaces.add(Face([
            wing.at(la0, -hb, h),
            wing.at(la0, hb, h),
            wing.at(la0, bk, zK),
            wing.at(la0, 0, zG),
            wing.at(la0, -bk, zK),
          ], Surface.wall, normal: wing.along * s, layer: 1));
        }
      } else if (m.roof == RoofShape.dutchGable) {
        // A hipped roof whose ends stop part of the way up; above them a small gable to the ridge.
        final e = _dutchInset(wing);
        final z1 = zE + e * tan;
        V3 r(double s) => wing.at(s * (la - e), 0, zR);
        V3 k(double sa, double sb) => wing.at(sa * (la - e), sb * (lb - e), z1);
        V3 ev(double sa, double sb) => wing.at(sa * la, sb * lb, zE);
        roofFaces
          ..add(Face([r(-1), r(1), k(1, 1), ev(1, 1), ev(-1, 1), k(-1, 1)], Surface.roof, hit: 'roof:0', up: true, layer: 2))
          ..add(Face([r(1), r(-1), k(-1, -1), ev(-1, -1), ev(1, -1), k(1, -1)], Surface.roof, hit: 'roof:1', up: true, layer: 2))
          ..add(Face([k(1, 1), k(1, -1), ev(1, -1), ev(1, 1)], Surface.roof, hit: 'roof:2', up: true, layer: 2))
          ..add(Face([k(-1, -1), k(-1, 1), ev(-1, 1), ev(-1, -1)], Surface.roof, hit: 'roof:3', up: true, layer: 2));
        for (final s in [-1.0, 1.0]) {
          roofFaces.add(Face([k(s, -1), k(s, 1), r(s)], Surface.wall, normal: wing.along * s, layer: 1));
        }
      } else if (m.roof == RoofShape.gable) {
        roofFaces
          ..add(Face([wing.at(-la, 0, zR), wing.at(la, 0, zR), wing.at(la, lb, zE), wing.at(-la, lb, zE)], Surface.roof,
              hit: 'roof:0', up: true, layer: 2))
          ..add(Face([wing.at(la, 0, zR), wing.at(-la, 0, zR), wing.at(-la, -lb, zE), wing.at(la, -lb, zE)], Surface.roof,
              hit: 'roof:1', up: true, layer: 2));
        for (final s in [-1.0, 1.0]) {
          final la0 = wing.halfAlong * s;
          roofFaces.add(Face([wing.at(la0, -wing.halfAcross, h), wing.at(la0, wing.halfAcross, h), wing.at(la0, 0, zR)],
              Surface.wall, normal: wing.along * s, layer: 1));
        }
      } else {
        final r = math.max(0.0, la - lb);
        final r1 = wing.at(-r, 0, zR), r2 = wing.at(r, 0, zR);
        roofFaces
          ..add(Face([r1, r2, wing.at(la, lb, zE), wing.at(-la, lb, zE)], Surface.roof, hit: 'roof:0', up: true, layer: 2))
          ..add(Face([r2, r1, wing.at(-la, -lb, zE), wing.at(la, -lb, zE)], Surface.roof, hit: 'roof:1', up: true, layer: 2))
          ..add(Face([r2, wing.at(la, -lb, zE), wing.at(la, lb, zE)], Surface.roof, hit: 'roof:2', up: true, layer: 2))
          ..add(Face([r1, wing.at(-la, lb, zE), wing.at(-la, -lb, zE)], Surface.roof, hit: 'roof:3', up: true, layer: 2));
      }
    }
    final house = Solid([...wallFaces, cap, ...roofFaces]);
    solids.add(house);
    final scene = HomeScene._(m, extent, ground, solids, m.roof == RoofShape.flat ? null : wing, ridge);

    // On the roof.
    for (var i = 0; i < m.roofThings.length; i++) {
      final t = m.roofThings[i];
      final z0 = scene.roofZ(t.x, t.y) ?? h;
      final at = V3(t.x, t.y);
      final id = 'roofThing:$i';
      final Solid s;
      switch (t.kind) {
        case 'chimney':
          s = Solid(_box(at, 0.6, 0.6, z0 - 0.4, math.max(z0 + 1.1, ridge + 0.5), Surface.chimney, id));
        case 'skylight':
          final down = scene.downhill(t.x, t.y);
          final across = down == null ? const V3(1, 0) : V3(-down.y, down.x);
          final dn = down ?? const V3(0, 1);
          final cs = math.cos(scene.slopeDeg(t.x, t.y) * math.pi / 180);
          final half = down == null ? 0.4 : 0.4 * cs;
          final corners = [
            at + across * 0.5 + dn * half,
            at - across * 0.5 + dn * half,
            at - across * 0.5 - dn * half,
            at + across * 0.5 - dn * half,
          ];
          s = Solid([
            Face([for (final c in corners) c.at((scene.roofZ(c.x, c.y) ?? z0) + 0.05)], Surface.glass, hit: id, up: true),
          ], shadow: false);
        case 'dormer':
          final down = scene.downhill(t.x, t.y) ?? const V3(0, -1);
          final faces = _box(at, 1.5, 1.5, z0 - 1.2, z0 + 1.3, Surface.dormer, id, along: down);
          // Its window, on the side facing down the roof.
          final across = V3(-down.y, down.x);
          final front = at + down * 0.77;
          faces.first.decals.add([
            (front + across * 0.45).at(z0 + 0.1),
            (front - across * 0.45).at(z0 + 0.1),
            (front - across * 0.45).at(z0 + 1.0),
            (front + across * 0.45).at(z0 + 1.0),
          ]);
          s = Solid(faces);
        default:
          s = Solid(_box(at, 0.8, 0.5, z0 - 0.1, z0 + 0.6, Surface.other, id));
      }
      solids.add(s);
    }

    // Balconies: a slab and a railing.
    // In a block, the flat's balconies hang at its floor (on the top floor counted down from
    // the roof), and the one on its own side in front of it.
    final flatAt = flatBox(m);
    for (var i = 0; i < m.balconies.length; i++) {
      final bal = m.balconies[i];
      final ofFlat = flatAt != null && m.flat != null && bal.level == m.flat!.level;
      if (bal.wall < 0 || bal.wall >= pts.length) continue;
      final a = pts[bal.wall], b = pts[(bal.wall + 1) % pts.length];
      final d = b - a;
      final len = d.length;
      if (len < 0.5) continue;
      final t = d.unit, out = V3(d.y, -d.x).unit;
      final w = math.min(bal.widthM, len);
      final onFlat = ofFlat && bal.wall == m.flat!.wall;
      final centre = onFlat
          ? a + t * ((flatAt.from + flatAt.to) / 2).clamp(w / 2, len - w / 2).toDouble()
          : a + t * (bal.along.clamp(w / 2 / len, 1 - w / 2 / len) * len);
      final z0 = ofFlat ? math.max(0.3, flatAt.z0) : (bal.level <= 1 ? 0.3 : (bal.level - 1) * m.heightM / m.levels);
      if (z0 >= h) continue;
      const depth = 1.3, rail = 1.0;
      final id = 'balcony:$i';
      final p0 = centre - t * (w / 2), p1 = centre + t * (w / 2);
      final q0 = p0 + out * depth, q1 = p1 + out * depth;
      const surface = Surface.balcony;
      solids.add(Solid([
        ..._slab([p0, p1, q1, q0], z0 - 0.18, z0, id),
        Face([q0.at(z0), q1.at(z0), q1.at(z0 + rail), q0.at(z0 + rail)], surface, hit: id, normal: out, twoSided: true),
        Face([p0.at(z0), q0.at(z0), q0.at(z0 + rail), p0.at(z0 + rail)], surface, hit: id, normal: t * -1, twoSided: true),
        Face([q1.at(z0), p1.at(z0), p1.at(z0 + rail), q1.at(z0 + rail)], surface, hit: id, normal: t, twoSided: true),
      ]));
    }

    // In a block: their flat, a box in the building, its side on the wall marked in colour
    // (and its side round the corner too, for a corner flat), with the windows put there.
    final box = flatBox(m);
    final flat = m.flat;
    if (box != null && flat != null) {
      final t = box.t, out = box.out;
      final p0 = box.p0, p1 = box.p1, q0 = box.q0, q1 = box.q1;
      final z0 = box.z0, top = box.top;
      final corner = box.corner;
      final faces = [
        Face([p0.at(z0 + 0.1), p1.at(z0 + 0.1), p1.at(top), p0.at(top)], Surface.flatMark, hit: 'flat:0', normal: out),
        // Inside the building: seen faintly through the wall, drawn before the sides on the
        // walls so the flat sits in the building and does not stand out of it.
        Face([q1.at(z0 + 0.1), q0.at(z0 + 0.1), q0.at(top), q1.at(top)], Surface.flatGhost,
            normal: out * -1, twoSided: true, layer: -1),
        Face([p1.at(z0 + 0.1), q1.at(z0 + 0.1), q1.at(top), p1.at(top)], corner == 1 ? Surface.flatMark : Surface.flatGhost,
            hit: 'flatSide:1', normal: t, twoSided: corner != 1, layer: corner == 1 ? 0 : -1),
        Face([q0.at(z0 + 0.1), p0.at(z0 + 0.1), p0.at(top), q0.at(top)], corner == 0 ? Surface.flatMark : Surface.flatGhost,
            hit: 'flatSide:0', normal: t * -1, twoSided: corner != 0, layer: corner == 0 ? 0 : -1),
        Face([p0.at(top), p1.at(top), q1.at(top), q0.at(top)], Surface.flatGhost, up: true, twoSided: true, layer: -1),
        Face([q0.at(z0 + 0.1), q1.at(z0 + 0.1), p1.at(z0 + 0.1), p0.at(z0 + 0.1)], Surface.flatGhost,
            normal: const V3(0, 0, -1), twoSided: true, layer: -1),
      ];
      scene.labels
        ..add((((p0 + p1) * 0.5).at(z0), 'A'))
        ..add((((p1 + q1) * 0.5).at(z0), 'B'))
        ..add((p1.at((z0 + top) / 2), 'C'));
      scene.flatMiddle = ((p0 + p1) * 0.5).at((z0 + top) / 2);
      scene.flatOut = out;
      // Their windows, where they put them and as big as they said.
      for (var i = 0; i < flat.windows.length; i++) {
        final (at, mid, ww, wh, round) = flat.windows[i];
        final zb = (z0 + mid - wh / 2).clamp(z0, top), zt = (z0 + mid + wh / 2).clamp(z0, top);
        late final V3 c, dir, normal;
        if (round && corner != null) {
          // On the side round the corner: from the corner inwards.
          final edge = corner == 1 ? p1 : p0;
          normal = corner == 1 ? t : t * -1;
          dir = out * -1;
          c = edge + dir * at.clamp(0.0, box.depth) + normal * 0.03;
        } else if (!round) {
          normal = out;
          dir = t;
          c = box.a + t * at.clamp(0.0, box.len) + out * 0.03;
        } else {
          continue;
        }
        faces.add(Face(
          [(c - dir * (ww / 2)).at(zb), (c + dir * (ww / 2)).at(zb), (c + dir * (ww / 2)).at(zt), (c - dir * (ww / 2)).at(zt)],
          Surface.flatWindow,
          hit: 'flatWindow:$i',
          normal: normal,
          layer: 1,
        ));
      }
      // A part of the wall kept free, over the wall and its windows.
      for (final (kept, round) in [(flat.keptWall, false), (flat.keptSide, true)]) {
        if (kept == null || (round && corner == null)) continue;
        final (at, mid, ww, wh) = kept;
        final zb = (z0 + mid - wh / 2).clamp(z0, top), zt = (z0 + mid + wh / 2).clamp(z0, top);
        final V3 c, dir, normal;
        if (round) {
          final edge = corner == 1 ? p1 : p0;
          normal = corner == 1 ? t : t * -1;
          dir = out * -1;
          c = edge + dir * at.clamp(0.0, box.depth) + normal * 0.04;
        } else {
          normal = out;
          dir = t;
          c = box.a + t * at.clamp(0.0, box.len) + out * 0.04;
        }
        faces.add(Face(
          [(c - dir * (ww / 2)).at(zb), (c + dir * (ww / 2)).at(zb), (c + dir * (ww / 2)).at(zt), (c - dir * (ww / 2)).at(zt)],
          Surface.flatMark,
          hit: round ? 'flatKeep:side' : 'flatKeep:wall',
          normal: normal,
          layer: 2,
        ));
      }
      solids.add(Solid(faces, shadow: false));
    }

    // Around: the other buildings, what the person marked, the trees.
    for (final (outline, height) in m.neighbours) {
      final ring = HomeModel._ccw(outline);
      if (ring.length < 3 || !ring.any((p) => near(p))) continue;
      solids.add(Solid(_prism(ring, 0, height.clamp(2.0, 400.0), Surface.neighbour, Surface.neighbourRoof)));
    }
    for (final (kind, outline, height) in m.things) {
      final ring = HomeModel._ccw(outline);
      if (ring.length < 3 || !ring.any((p) => near(p))) continue;
      if (kind == 'pool') {
        ground.add((ring, 'pool'));
      } else {
        solids.add(Solid(_prism(ring, 0, height.clamp(1.0, 400.0), Surface.thing, Surface.thing)));
      }
    }
    // A tree standing in a building on the map data (or so close its crown would go through
    // a wall) is left out: it cannot really be there (Gál Timea, 2026-11-30).
    final blocks = [pts, for (final (outline, _) in m.neighbours) HomeModel._ccw(outline)];
    for (final (at, height) in m.trees) {
      if (!near(at, 2)) continue;
      final crown = math.max(1.5, height * 0.3); // as the backend's shade: 0.3 × height (the engineer, 2026-12-03)
      if (blocks.any((b) => b.length >= 3 && (_inside(b, at.x, at.y) || _distanceTo(b, at) < crown))) continue;
      solids.add(Solid(_tree(at, height.clamp(2.0, 60.0))));
    }
    return scene;
  }

  /// A box round [at] ([w] along [along], [d] across), from [z0] to [z1].
  static List<Face> _box(V3 at, double w, double d, double z0, double z1, Surface s, String? hit, {V3? along}) {
    final u = (along ?? const V3(1, 0)).unit, v = V3(-u.y, u.x);
    final c = [at + u * (w / 2) + v * (d / 2), at - u * (w / 2) + v * (d / 2), at - u * (w / 2) - v * (d / 2), at + u * (w / 2) - v * (d / 2)];
    return [
      Face([c[3].at(z0), c[0].at(z0), c[0].at(z1), c[3].at(z1)], s, hit: hit, normal: u),
      Face([c[0].at(z0), c[1].at(z0), c[1].at(z1), c[0].at(z1)], s, hit: hit, normal: v),
      Face([c[1].at(z0), c[2].at(z0), c[2].at(z1), c[1].at(z1)], s, hit: hit, normal: u * -1),
      Face([c[2].at(z0), c[3].at(z0), c[3].at(z1), c[2].at(z1)], s, hit: hit, normal: v * -1),
      Face([for (final p in c) p.at(z1)], s, hit: hit, up: true),
    ];
  }

  static List<Face> _slab(List<V3> ring, double z0, double z1, String hit) => [
        Face([for (final p in ring) p.at(z1)], Surface.balcony, hit: hit, up: true),
        for (var i = 0; i < ring.length; i++)
          Face([ring[i].at(z0), ring[(i + 1) % ring.length].at(z0), ring[(i + 1) % ring.length].at(z1), ring[i].at(z1)],
              Surface.balcony, hit: hit, twoSided: true),
      ];

  static List<Face> _prism(List<V3> ring, double z0, double z1, Surface side, Surface top) => [
        for (var i = 0; i < ring.length; i++)
          () {
            final a = ring[i], b = ring[(i + 1) % ring.length], d = b - a;
            return Face([a.at(z0), b.at(z0), b.at(z1), a.at(z1)], side, normal: V3(d.y, -d.x).unit);
          }(),
        Face([for (final p in ring) p.at(z1)], top, up: true),
      ];

  /// A tree: a trunk and a round crown of 8 × 4 faces.
  static List<Face> _tree(V3 at, double h) {
    final r = math.max(1.5, h * 0.3); // 0.3 × height, no upper limit (the engineer, 2026-12-03)
    final cz = h - r;
    final faces = _box(at, 0.35, 0.35, 0, math.max(0.5, cz - r * 0.6), Surface.trunk, null);
    const seg = 8, rings = 4;
    V3 p(int i, int j) {
      final lon = i * 2 * math.pi / seg, lat = -math.pi / 2 + j * math.pi / rings;
      return V3(at.x + r * math.cos(lat) * math.cos(lon), at.y + r * math.cos(lat) * math.sin(lon), cz + r * 0.9 * math.sin(lat));
    }

    for (var j = 0; j < rings; j++) {
      for (var i = 0; i < seg; i++) {
        final quad = [p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1)];
        final pts = <V3>[];
        for (final q in quad) {
          if (pts.isEmpty || (pts.last - q).length > 1e-6) pts.add(q);
        }
        if ((pts.first - pts.last).length < 1e-6) pts.removeLast();
        if (pts.length < 3) continue;
        final mid = (pts.fold(const V3(0, 0), (s, q) => s + q) * (1 / pts.length)) - V3(at.x, at.y, cz);
        faces.add(Face(pts, Surface.leaves, normal: mid.unit));
      }
    }
    return faces;
  }

  /// The roof's main rectangle: turned like the building, the largest one inside its outline
  /// (all of it for a plain box; the main wing of an L).
  /// How much higher the ridge is than the walls, m (0 on a flat roof): a height from the map is
  /// mostly to the ridge, the walls are lower by this (Gál Timea, 2026-12-05).
  static double roofRiseM(List<V3> outline, RoofShape roof, double pitchDeg) {
    if (roof == RoofShape.flat) return 0;
    final wing = _wingOf(outline);
    if (wing == null) return 0;
    return wing.halfAcross * math.tan(pitchDeg * math.pi / 180);
  }

  static _Wing? _wingOf(List<V3> pts) {
    if (pts.length < 3) return null;
    final angle = PlotEstimate.mainAngle([for (final p in pts) (p.x, p.y)]);
    final c = math.cos(angle), s = math.sin(angle);
    final uv = [for (final p in pts) (p.x * c + p.y * s, -p.x * s + p.y * c)];
    var u0 = double.infinity, u1 = -double.infinity, v0 = double.infinity, v1 = -double.infinity;
    for (final (u, v) in uv) {
      u0 = math.min(u0, u);
      u1 = math.max(u1, u);
      v0 = math.min(v0, v);
      v1 = math.max(v1, v);
    }
    var area = 0.0;
    for (var i = 0; i < uv.length; i++) {
      final a = uv[i], b = uv[(i + 1) % uv.length];
      area += a.$1 * b.$2 - b.$1 * a.$2;
    }
    area = area.abs() / 2;
    var (a0, a1, b0, b1) = (u0, u1, v0, v1);
    if (area < (u1 - u0) * (v1 - v0) * 0.9) {
      // The largest rectangle of grid cells inside the outline.
      final cell = math.max(0.4, math.max(u1 - u0, v1 - v0) / 60);
      final nu = ((u1 - u0) / cell).ceil(), nv = ((v1 - v0) / cell).ceil();
      final heights = List<int>.filled(nu, 0);
      var best = 0.0;
      for (var j = 0; j < nv; j++) {
        final v = v0 + (j + 0.5) * cell;
        for (var i = 0; i < nu; i++) {
          final u = u0 + (i + 0.5) * cell;
          heights[i] = _insideUv(uv, u, v) ? heights[i] + 1 : 0;
        }
        // Largest rectangle under the histogram.
        final stack = <int>[];
        for (var i = 0; i <= nu; i++) {
          final hi = i == nu ? 0 : heights[i];
          while (stack.isNotEmpty && heights[stack.last] >= hi) {
            final top = stack.removeLast();
            final left = stack.isEmpty ? 0 : stack.last + 1;
            final rect = heights[top] * (i - left) * cell * cell;
            if (rect > best) {
              best = rect;
              a0 = u0 + left * cell;
              a1 = u0 + i * cell;
              b1 = v0 + (j + 1) * cell;
              b0 = b1 - heights[top] * cell;
            }
          }
          stack.add(i);
        }
      }
      if (best <= 0) return null;
    }
    final eu = V3(c, s), ev = V3(-s, c);
    final mid = eu * ((a0 + a1) / 2) + ev * ((b0 + b1) / 2);
    final lu = (a1 - a0) / 2, lv = (b1 - b0) / 2;
    // The ridge runs along the longer side.
    return lu >= lv ? _Wing(mid, eu, ev, lu, lv) : _Wing(mid, ev, eu * -1, lv, lu);
  }

  static bool _insideUv(List<(double, double)> poly, double x, double y) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i], b = poly[j];
      if ((a.$2 > y) != (b.$2 > y) && x < (b.$1 - a.$1) * (y - a.$2) / (b.$2 - a.$2) + a.$1) inside = !inside;
    }
    return inside;
  }

  /// How far [p] is from the nearest side of [poly] (on the ground), m.
  static double _distanceTo(List<V3> poly, V3 p) {
    var best = double.infinity;
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i], b = poly[(i + 1) % poly.length];
      final ab = V3(b.x - a.x, b.y - a.y), ap = V3(p.x - a.x, p.y - a.y);
      final len2 = ab.x * ab.x + ab.y * ab.y;
      final k = len2 < 1e-9 ? 0.0 : ((ap.x * ab.x + ap.y * ab.y) / len2).clamp(0.0, 1.0);
      final dx = ap.x - ab.x * k, dy = ap.y - ab.y * k;
      best = math.min(best, math.sqrt(dx * dx + dy * dy));
    }
    return best;
  }

  static bool _inside(List<V3> poly, double x, double y) => _insideUv([for (final p in poly) (p.x, p.y)], x, y);

  /// The part of the segment [a]–[b] inside the square of half side [e], if any.
  static (V3, V3)? _clip(V3 a, V3 b, double e) {
    var t0 = 0.0, t1 = 1.0;
    final dx = b.x - a.x, dy = b.y - a.y;
    for (final (p, q) in [(-dx, a.x + e), (dx, e - a.x), (-dy, a.y + e), (dy, e - a.y)]) {
      if (p == 0) {
        if (q < 0) return null;
        continue;
      }
      final r = q / p;
      if (p < 0) {
        if (r > t1) return null;
        if (r > t0) t0 = r;
      } else {
        if (r < t0) return null;
        if (r < t1) t1 = r;
      }
    }
    return (V3(a.x + dx * t0, a.y + dy * t0), V3(a.x + dx * t1, a.y + dy * t1));
  }

  /// The compass direction a face of the building looks to, 0 north, 90 east (degrees).
  static double facingDeg(V3 normal) => (math.atan2(normal.x, normal.y) * 180 / math.pi + 360) % 360;
}

/// Where the sun shines from in the picture: the south-west, 45° up.
const _sun = V3(-0.3, -0.64, 0.71);

/// How the picture is seen: turned [azimuthDeg] round the building, from [elevationDeg] up,
/// fitted into [size].
class HomeView {
  HomeView(this.scene, this.size, this.azimuthDeg, {this.elevationDeg = 34, V3? focus, double focusRadius = 7}) {
    final a = azimuthDeg * math.pi / 180, el = elevationDeg * math.pi / 180;
    _ca = math.cos(a);
    _sa = math.sin(a);
    _ce = math.cos(el);
    _se = math.sin(el);
    // Fit the land and the top of the building into the picture.
    // Or, close up, the space round [focus].
    final e = scene.extent;
    final r = focusRadius;
    final probe = focus != null
        ? [
            for (final x in [-r, r])
              for (final y in [-r, r])
                for (final z in [-r * 0.6, r * 0.6]) focus + V3(x, y, z),
          ]
        : [
            for (final x in [-e, e])
              for (final y in [-e, e]) V3(x, y, -_slabM),
            V3(0, 0, scene.ridgeM + 1.5),
          ];
    var x0 = double.infinity, x1 = -double.infinity, y0 = double.infinity, y1 = -double.infinity;
    for (final p in probe) {
      final (u, v) = _raw(p);
      x0 = math.min(x0, u);
      x1 = math.max(x1, u);
      y0 = math.min(y0, v);
      y1 = math.max(y1, v);
    }
    _scale = math.min(size.width * 0.94 / (x1 - x0), size.height * 0.9 / (y1 - y0));
    _offset = Offset(size.width / 2 - (x0 + x1) / 2 * _scale, size.height / 2 - (y0 + y1) / 2 * _scale);
  }

  final HomeScene scene;
  final Size size;
  final double azimuthDeg;
  final double elevationDeg;
  late final double _ca, _sa, _ce, _se;
  late final double _scale;
  late final Offset _offset;

  static const _slabM = 1.4;

  (double, double) _raw(V3 p) {
    final u = p.x * _ca - p.y * _sa, w = p.x * _sa + p.y * _ca;
    return (u, -(w * _se + p.z * _ce));
  }

  Offset project(V3 p) {
    final (u, v) = _raw(p);
    return Offset(u * _scale, v * _scale) + _offset;
  }

  /// Larger is farther from the eye.
  double depth(V3 p) => (p.x * _sa + p.y * _ca) * _ce - p.z * _se;

  /// From the picture towards the eye.
  V3 get toEye => V3(-_ce * _sa, -_ce * _ca, _se);

  /// The point of the ground (z = 0) under a point of the picture.
  V3 ground(Offset at) {
    final u = (at.dx - _offset.dx) / _scale, v = (at.dy - _offset.dy) / _scale;
    final w = -v / _se;
    return V3(u * _ca + w * _sa, -u * _sa + w * _ca);
  }

  /// Where north points on the screen.
  Offset get north => project(const V3(0, 1)) - project(const V3(0, 0));
}

/// The colours of the picture, by day and by night (the app's dark mode).
class HomeColors {
  const HomeColors({
    required this.skyInner,
    required this.skyOuter,
    required this.land,
    required this.landSide,
    required this.landSideDark,
    required this.plot,
    required this.plotEdge,
    required this.road,
    required this.shadow,
    required this.surfaces,
    required this.glass,
    required this.edge,
    required this.mark,
    required this.dark,
  });

  final Color skyInner, skyOuter, land, landSide, landSideDark, plot, plotEdge, road, shadow, glass, edge, mark;
  final Map<Surface, Color> surfaces;
  final bool dark;

  static const day = HomeColors(
    skyInner: Color(0xFFE3F3FB),
    skyOuter: Color(0xFFBFE3F3),
    land: Color(0xFFDCEBDD),
    landSide: Color(0xFFCBD3C4),
    landSideDark: Color(0xFFB8C1B2),
    plot: Color(0xFFC7E8CF),
    plotEdge: Color(0xFF2E9D5B),
    road: Color(0xFFE6E8EE),
    shadow: Color(0x40284070),
    glass: Color(0xFF7FA9CC),
    edge: Color(0x14303A50),
    mark: Color(0xFF2F6FED),
    dark: false,
    surfaces: {
      Surface.wall: Color(0xFFF6F0E6),
      Surface.roof: Color(0xFFE0906C),
      Surface.flatRoof: Color(0xFFBFC5CF),
      Surface.glass: Color(0xFF7FA9CC),
      Surface.chimney: Color(0xFFA9573F),
      Surface.dormer: Color(0xFFF1EADF),
      Surface.other: Color(0xFF9AA3B2),
      Surface.slab: Color(0xFFD5D9E1),
      Surface.rail: Color(0xFFDDE2EA),
      Surface.balcony: Color(0xFF9A6B45),
      Surface.flatMark: Color(0xFF2F6FED),
      Surface.floorBand: Color(0xFF2F6FED),
      Surface.flatGhost: Color(0xFF2F6FED),
      Surface.flatWindow: Color(0xFFFFC53D),
      Surface.trunk: Color(0xFF8A6A4E),
      Surface.leaves: Color(0xFF79B672),
      Surface.pool: Color(0xFF74C7EA),
      Surface.neighbour: Color(0xFFE8EBF0),
      Surface.neighbourRoof: Color(0xFFD6DAE2),
      Surface.thing: Color(0xFFD6ECDF),
    },
  );

  static const night = HomeColors(
    skyInner: Color(0xFF1B2740),
    skyOuter: Color(0xFF0F1726),
    land: Color(0xFF253A38),
    landSide: Color(0xFF1C2A2B),
    landSideDark: Color(0xFF162224),
    plot: Color(0xFF2B4A43),
    plotEdge: Color(0xFF5CC08A),
    road: Color(0xFF323B50),
    shadow: Color(0x80000000),
    glass: Color(0xFF4C6E8F),
    edge: Color(0x22000000),
    mark: Color(0xFF7FA6FF),
    dark: true,
    surfaces: {
      Surface.wall: Color(0xFFB9B3A9),
      Surface.roof: Color(0xFFB0664B),
      Surface.flatRoof: Color(0xFF7D8493),
      Surface.glass: Color(0xFF4C6E8F),
      Surface.chimney: Color(0xFF7E4130),
      Surface.dormer: Color(0xFFB0A99E),
      Surface.other: Color(0xFF6C7484),
      Surface.slab: Color(0xFF8A909C),
      Surface.rail: Color(0xFF959CA9),
      Surface.balcony: Color(0xFF7A5435),
      Surface.flatMark: Color(0xFF7FA6FF),
      Surface.floorBand: Color(0xFF7FA6FF),
      Surface.flatGhost: Color(0xFF7FA6FF),
      Surface.flatWindow: Color(0xFFE0A82E),
      Surface.trunk: Color(0xFF5E4836),
      Surface.leaves: Color(0xFF4E8A4B),
      Surface.pool: Color(0xFF3F8EB0),
      Surface.neighbour: Color(0xFF616A7A),
      Surface.neighbourRoof: Color(0xFF545C6B),
      Surface.thing: Color(0xFF4F6B5E),
    },
  );
}

/// A face as drawn, for telling what a tap is on.
class HomeDrawn {
  HomeDrawn(this.face, this.screen, this.path);

  final Face face;
  final List<Offset> screen;
  final Path path;
}

/// Paints [scene] as seen by [view]; what is drawn goes into [drawn] (front last).
class HomePainter extends CustomPainter {
  HomePainter({
    required this.scene,
    required this.view,
    required this.colors,
    required this.drawn,
    this.highlight,
    this.northLabel = 'N',
    this.labelText = const {},
    this.marked = const {},
    this.markColor,
    this.outlined = const {},
    this.outlineColor,
  });

  /// Faces (by tap id) filled in [markColor].
  final Set<String> marked;
  final Color? markColor;

  /// Faces (by tap id) outlined in [outlineColor].
  final Set<String> outlined;
  final Color? outlineColor;

  /// What to write instead of a letter on the picture (`A` → `12 m`), when known.
  final Map<String, String> labelText;

  final HomeScene scene;
  final HomeView view;
  final HomeColors colors;
  final List<HomeDrawn> drawn;

  /// `roof` or `wall`: those faces of the building are outlined (where a tap puts something).
  final String? highlight;
  final String northLabel;

  @override
  void paint(Canvas canvas, Size size) {
    drawn.clear();
    final c = colors;
    final sky = RRect.fromRectAndRadius(Offset.zero & size, Radius.zero);
    canvas.save();
    canvas.clipRRect(sky);
    canvas.drawRRect(
      sky,
      Paint()
        ..shader = RadialGradient(center: const Alignment(-0.1, -0.35), radius: 1.0, colors: [c.skyInner, c.skyOuter])
            .createShader(Offset.zero & size),
    );

    // The land: a slab, its two near sides, its top.
    final e = scene.extent;
    final top = [V3(-e, -e), V3(e, -e), V3(e, e), V3(-e, e)];
    const s = HomeView._slabM;
    canvas.drawPath(
      _path([for (final p in top) view.project(p.at(-s)) + const Offset(0, 8)]),
      Paint()
        ..color = c.shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    for (var i = 0; i < 4; i++) {
      final a = top[i], b = top[(i + 1) % 4];
      final out = V3(b.y - a.y, -(b.x - a.x)).unit;
      if (out.dot(view.toEye) <= 0) continue;
      final lit = out.dot(_sun) > 0;
      canvas.drawPath(_path([view.project(a), view.project(b), view.project(b.at(-s)), view.project(a.at(-s))]),
          Paint()..color = lit ? c.landSide : c.landSideDark);
    }
    canvas.drawPath(_path([for (final p in top) view.project(p)]), Paint()..color = c.land);
    // How long and wide the land shown is, beside its two near sides (Gál Timea, 2026-11-30): so
    // the size of the ground in the picture can be read.
    // An empty text: not written.
    final landText = labelText['land'] ?? '${(2 * e).round()} m';
    for (var i = 0; i < 4 && landText.isNotEmpty; i++) {
      final a = top[i], b = top[(i + 1) % 4];
      final out = V3(b.y - a.y, -(b.x - a.x)).unit;
      if (out.dot(view.toEye) <= 0) continue;
      final at = view.project(((a + b) * 0.5 + out * 1.2).at(-s));
      _plainLabel(canvas, size, at, landText, c);
    }

    // On the land: the plot, the roads, pools.
    for (final (ring, kind) in scene.ground) {
      final path = _path([for (final p in ring) view.project(p)]);
      switch (kind) {
        case 'plot':
          canvas.drawPath(path, Paint()..color = c.plot);
        case 'road':
          canvas.drawPath(path, Paint()..color = c.road);
        case 'yard':
          canvas.drawPath(path, Paint()..color = c.plot);
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.2
              ..strokeJoin = StrokeJoin.round
              ..color = c.mark,
          );
        default:
          canvas.drawPath(path, Paint()..color = c.surfaces[Surface.pool]!);
          canvas.drawPath(
              path,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3
                ..color = c.surfaces[Surface.slab]!);
      }
    }
    for (final (ring, kind) in scene.ground) {
      if (kind != 'plot') continue;
      canvas.drawPath(
        _path([for (final p in ring) view.project(p)]),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round
          ..color = c.plotEdge,
      );
    }

    // Shadows on the land, soft.
    final shadow = Paint()
      ..color = c.shadow
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    for (final solid in scene.solids) {
      if (!solid.shadow) continue;
      final pts = <Offset>[];
      for (final f in solid.faces) {
        for (final p in f.points) {
          final g = p.z <= 0 ? p : p - _sun * (p.z / _sun.z);
          pts.add(view.project(g.at(0)));
        }
      }
      final hull = _hull(pts);
      if (hull.length >= 3) canvas.drawPath(_path(hull), shadow);
    }
    // Where the building meets the ground: a soft darker band (light does not get in there).
    final foot = Paint()
      ..color = c.shadow
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final house = scene.model.outline;
    if (house.length >= 3) {
      canvas.drawPath(_path([for (final p in house) view.project(p)]), foot);
    }

    // Everything standing, far to near; each one's faces far to near, the back ones left out.
    final eye = view.toEye;
    final solids = _farToNear(scene.solids, view);
    // What stands on the building comes right after it.
    final building = scene.solids.first;
    final onHouse = scene.solids
        .where((s) => s.faces.any((f) => (f.hit?.startsWith('roofThing') ?? false) || f.hit == 'flat:0'))
        .toSet();
    solids.removeWhere(onHouse.contains);
    solids.insertAll(solids.indexOf(building) + 1, onHouse);
    // Soft edges: just enough to tell one side from the next.
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..strokeJoin = StrokeJoin.round
      ..color = c.edge;
    final frame = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeJoin = StrokeJoin.round
      ..color = c.dark ? const Color(0x55D8DEE8) : const Color(0xCCFFFFFF);
    for (final solid in solids) {
      final faces = [
        for (final f in solid.faces)
          if (f.twoSided || f.normal.dot(eye) > 1e-3) f,
      ]..sort((a, b) => a.layer != b.layer
          ? a.layer.compareTo(b.layer)
          : view.depth(b.centre).compareTo(view.depth(a.centre)));
      for (final f in faces) {
        final screen = [for (final p in f.points) view.project(p)];
        final path = _path(screen);
        var base = _lit(c.surfaces[f.surface]!, f.normal);
        if (f.surface == Surface.flatMark) base = base.withValues(alpha: 0.55);
        if (f.surface == Surface.floorBand) {
          // Light blue, the wall showing through, with a thin line round it.
          canvas.drawPath(path, Paint()..color = c.surfaces[Surface.floorBand]!.withValues(alpha: c.dark ? 0.30 : 0.22));
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = c.surfaces[Surface.floorBand]!.withValues(alpha: 0.6),
          );
          drawn.add(HomeDrawn(f, screen, path));
          continue;
        }
        if (f.surface == Surface.flatGhost) {
          // Only its outline and a breath of colour: it is behind the wall.
          final path = _path(screen);
          canvas.drawPath(path, Paint()..color = c.surfaces[Surface.flatGhost]!.withValues(alpha: 0.08));
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = c.surfaces[Surface.flatGhost]!.withValues(alpha: 0.45),
          );
          drawn.add(HomeDrawn(f, screen, path));
          continue;
        }
        final fill = Paint()..isAntiAlias = true;
        _shadeFace(fill, f, screen, base);
        canvas.drawPath(path, fill);
        if (f.surface == Surface.roof) _tiles(canvas, f, base);
        if (f.surface != Surface.leaves) canvas.drawPath(path, edge);
        for (final d in f.decals) {
          final ds = [for (final p in d) view.project(p)];
          final dp = _path(ds);
          final glass = _lit(c.glass, f.normal);
          final top = ds.reduce((a, b) => a.dy < b.dy ? a : b), bottom = ds.reduce((a, b) => a.dy > b.dy ? a : b);
          canvas.drawPath(
              dp,
              Paint()
                ..shader = ui.Gradient.linear(top, bottom == top ? top + const Offset(0, 1) : bottom,
                    [_tint(glass, 0.22), _tint(glass, -0.08)]));
          canvas.drawPath(dp, frame);
        }
        if (markColor != null && marked.contains(f.hit)) {
          canvas.drawPath(path, Paint()..color = markColor!.withValues(alpha: 0.45));
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..color = markColor!,
          );
        }
        if (outlineColor != null && outlined.contains(f.hit)) {
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4
              ..strokeJoin = StrokeJoin.round
              ..color = outlineColor!,
          );
        }
        if (highlight != null && solid == building && (f.hit?.startsWith(highlight!) ?? false)) {
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = c.mark.withValues(alpha: 0.45),
          );
        }
        drawn.add(HomeDrawn(f, screen, path));
      }
    }
    // The flat's sizes, as letters (or as the sizes given, close up), in pills kept inside
    // the picture.
    for (final (at, letter) in scene.labels) {
      final text = labelText[letter] ?? letter;
      if (text.isEmpty) continue;
      _plainLabel(canvas, size, view.project(at), text, c);
    }
    canvas.restore();

    // North.
    final n = view.north;
    final dir = n.distance < 1e-6 ? const Offset(0, -1) : n / n.distance;
    // Far enough in that the letter beside it stays inside the picture whichever way north is.
    const centre = Offset(46, 46);
    canvas.drawCircle(centre, 20, Paint()..color = c.dark ? const Color(0xCC1E283C) : const Color(0xE6FFFFFF));
    final tip = centre + dir * 14, tail = centre - dir * 10, side = Offset(-dir.dy, dir.dx) * 5;
    canvas.drawPath(_path([tip, tail + side, centre - dir * 4, tail - side]), Paint()..color = c.dark ? const Color(0xFFE0E6F0) : const Color(0xFF3A4660));
    final tp = TextPainter(
      text: TextSpan(
          text: northLabel,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.dark ? const Color(0xFFE0E6F0) : const Color(0xFF3A4660))),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, centre + dir * 30 - Offset(tp.width / 2, tp.height / 2));
  }

  /// A size written on the picture: plain text, dark on the light picture and light on the
  /// dark one, with only a soft shadow to keep it readable (Gál Timea, 2026-11-30: no coloured
  /// pills), kept inside the picture.
  static void _plainLabel(Canvas canvas, Size size, Offset o, String text, HomeColors c) {
    final ink = c.dark ? const Color(0xFFFFFFFF) : const Color(0xFF111827);
    final halo = c.dark ? const Color(0xCC000000) : const Color(0xE6FFFFFF);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: ink,
          shadows: [Shadow(color: halo, blurRadius: 3), Shadow(color: halo, blurRadius: 1.5)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width, hgt = tp.height;
    final centre = Offset(
      o.dx.clamp(w / 2 + 4, math.max(w / 2 + 4, size.width - w / 2 - 4)),
      o.dy.clamp(hgt / 2 + 4, math.max(hgt / 2 + 4, size.height - hgt / 2 - 4)),
    );
    tp.paint(canvas, centre - Offset(tp.width / 2, tp.height / 2));
  }

  /// A sloping or standing face fades from a little lighter at its top to a little darker at
  /// its foot, as light falls on real walls and roofs; a flat one is one colour.
  void _shadeFace(Paint paint, Face f, List<Offset> screen, Color base) {
    var hi = 0, lo = 0;
    for (var i = 1; i < f.points.length; i++) {
      if (f.points[i].z > f.points[hi].z) hi = i;
      if (f.points[i].z < f.points[lo].z) lo = i;
    }
    if (f.points[hi].z - f.points[lo].z < 0.05 || (screen[hi] - screen[lo]).distance < 1) {
      paint.color = base;
      return;
    }
    final leaves = f.surface == Surface.leaves;
    paint.shader = ui.Gradient.linear(
      screen[hi],
      screen[lo],
      [_tint(base, leaves ? 0.1 : 0.06), _tint(base, leaves ? -0.12 : -0.09)],
    );
  }

  /// Rows of tiles on a pitched roof: faint lines along it, about every 33 cm down the slope.
  void _tiles(Canvas canvas, Face f, Color base) {
    final tilt = math.sqrt(math.max(0.0, 1 - f.normal.z * f.normal.z));
    if (tilt < 0.05) return;
    final dz = 0.33 * tilt;
    final pts = f.points;
    final z0 = pts.map((p) => p.z).reduce(math.min), z1 = pts.map((p) => p.z).reduce(math.max);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = _tint(base, -0.22).withValues(alpha: 0.45);
    for (var z = z0 + dz; z < z1 - dz * 0.3; z += dz) {
      final cut = <V3>[];
      for (var i = 0; i < pts.length; i++) {
        final a = pts[i], b = pts[(i + 1) % pts.length];
        if ((a.z - z) * (b.z - z) < 0) cut.add(a + (b - a) * ((z - a.z) / (b.z - a.z)));
      }
      if (cut.length >= 2) canvas.drawLine(view.project(cut[0]), view.project(cut[1]), line);
    }
  }

  /// Lighter towards white for k > 0, darker towards black for k < 0.
  static Color _tint(Color c, double k) =>
      k >= 0 ? Color.lerp(c, const Color(0xFFFFFFFF), k)! : Color.lerp(c, const Color(0xFF000000), -k)!;

  /// Lit by the sun: brighter facing it, never black.
  static Color _lit(Color base, V3 normal) {
    final k = 0.68 + 0.32 * math.max(0.0, normal.dot(_sun));
    return Color.fromARGB(
      (base.a * 255).round(),
      (base.r * 255 * k).round().clamp(0, 255),
      (base.g * 255 * k).round().clamp(0, 255),
      (base.b * 255 * k).round().clamp(0, 255),
    );
  }

  static Path _path(List<Offset> pts) => Path()..addPolygon(pts, true);

  /// Everything standing, in the order to draw it: what is behind first. Each one stands on
  /// the ground, so two whose ground plans can be told apart by a line are ordered by which
  /// side of that line is farther from the eye (a tall block and a tree beside it no longer
  /// swap as the picture turns, as ordering by their middles did); the rest by their middles.
  static List<Solid> _farToNear(List<Solid> all, HomeView view) {
    final n = all.length;
    final far = Offset(view._sa, view._ca); // along the ground, away from the eye
    final plans = <List<Offset>>[];
    final boxes = <Rect>[];
    final depth = <double>[];
    for (final s in all) {
      final pts = [for (final f in s.faces) for (final p in f.points) Offset(p.x, p.y)];
      plans.add(pts.length >= 3 ? _hull(pts) : pts);
      final screen = [for (final f in s.faces) for (final p in f.points) view.project(p)];
      var r = Rect.fromPoints(screen.first, screen.first);
      for (final q in screen) {
        r = r.expandToInclude(Rect.fromPoints(q, q));
      }
      boxes.add(r);
      depth.add(view.depth(s.centre));
    }
    // Whether plan [a] is wholly on one side of a line and [b] on the other: then +1 if [a] is
    // the farther one, -1 if [b] is, 0 if they cannot be told apart that way.
    int apart(List<Offset> a, List<Offset> b) {
      for (final poly in [a, b]) {
        for (var i = 0; i < poly.length; i++) {
          final e = poly[(i + 1) % poly.length] - poly[i];
          if (e.distance < 1e-6) continue;
          final nrm = Offset(-e.dy, e.dx) / e.distance;
          double lo(List<Offset> q) => q.map((p) => p.dx * nrm.dx + p.dy * nrm.dy).reduce(math.min);
          double hi(List<Offset> q) => q.map((p) => p.dx * nrm.dx + p.dy * nrm.dy).reduce(math.max);
          final along = far.dx * nrm.dx + far.dy * nrm.dy;
          if (along.abs() < 1e-6) continue;
          if (hi(a) <= lo(b) + 0.05) return along < 0 ? 1 : -1;
          if (hi(b) <= lo(a) + 0.05) return along > 0 ? 1 : -1;
        }
      }
      return 0;
    }

    // Which must be drawn before which, for those that cover each other on the screen.
    final before = List.generate(n, (_) => <int>[]);
    final waiting = List.filled(n, 0);
    for (var i = 0; i < n; i++) {
      if (plans[i].length < 3) continue;
      for (var j = i + 1; j < n; j++) {
        if (plans[j].length < 3 || !boxes[i].overlaps(boxes[j])) continue;
        final k = apart(plans[i], plans[j]);
        if (k == 0) continue;
        final (first, then) = k > 0 ? (i, j) : (j, i);
        before[first].add(then);
        waiting[then]++;
      }
    }
    // Draw what nothing else must come before, farthest first; should the rules go round in a
    // circle, the farthest of what is left goes next.
    final done = List.filled(n, false);
    final out = <Solid>[];
    for (var step = 0; step < n; step++) {
      var pick = -1;
      for (var i = 0; i < n; i++) {
        if (done[i] || waiting[i] > 0) continue;
        if (pick < 0 || depth[i] > depth[pick]) pick = i;
      }
      if (pick < 0) {
        for (var i = 0; i < n; i++) {
          if (!done[i] && (pick < 0 || depth[i] > depth[pick])) pick = i;
        }
      }
      done[pick] = true;
      out.add(all[pick]);
      for (final j in before[pick]) {
        waiting[j]--;
      }
    }
    return out;
  }

  static List<Offset> _hull(List<Offset> pts) {
    if (pts.length < 3) return pts;
    final p = [...pts]..sort((a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
    double cross(Offset o, Offset a, Offset b) => (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
    final lower = <Offset>[], upper = <Offset>[];
    for (final q in p) {
      while (lower.length >= 2 && cross(lower[lower.length - 2], lower.last, q) <= 0) {
        lower.removeLast();
      }
      lower.add(q);
    }
    for (final q in p.reversed) {
      while (upper.length >= 2 && cross(upper[upper.length - 2], upper.last, q) <= 0) {
        upper.removeLast();
      }
      upper.add(q);
    }
    return [...lower.sublist(0, lower.length - 1), ...upper.sublist(0, upper.length - 1)];
  }

  @override
  bool shouldRepaint(HomePainter old) =>
      old.scene != scene ||
      old.view.azimuthDeg != view.azimuthDeg ||
      old.colors != colors ||
      old.highlight != highlight ||
      old.markColor != markColor ||
      !setEquals(old.marked, marked) ||
      !setEquals(old.outlined, outlined) ||
      !mapEquals(old.labelText, labelText);
}

/// What a tap on the picture is on: [hit] (see [Face.hit]) and the point of it, in m.
typedef HomeTap = void Function(String hit, V3 at);

/// The person's home in 3D: turned by dragging or with the arrows; a tap on the building (or on
/// what was put on it) goes to [onTap].
class HomeView3D extends StatefulWidget {
  const HomeView3D({
    super.key,
    required this.model,
    this.highlight,
    this.onTap,
    this.northLabel = 'N',
    this.turnLabel = '',
    this.onDragYard,
    this.zoomFlat = false,
    this.zoomFlatRoom = false,
    this.labelText = const {},
    this.maxHeight,
    this.marked = const {},
    this.markColor,
    this.outlined = const {},
    this.faceHit,
  });

  /// Faces (by tap id) filled in [markColor]: the parts kept free (Gál Timea, 2026-12-05).
  final Set<String> marked;
  final Color? markColor;

  /// Faces (by tap id) outlined: the part being asked about.
  final Set<String> outlined;

  /// Turned to face this face (by tap id) whenever it changes; the arrows still turn it.
  final String? faceHit;

  /// At most this tall (a laptop, with the questions beside it); null: as wide allows.
  final double? maxHeight;

  /// What to write instead of the letters A, B, C of the flat (its sizes, close up).
  final Map<String, String> labelText;

  /// Close up on the person's flat, turned to face it (to mark its windows).
  final bool zoomFlat;

  /// Closer on the person's flat, turned to face it, yet with its own yard and some of the
  /// neighbourhood in view (Gál Timea, 2026-12-05).
  final bool zoomFlatRoom;

  bool get _zoom => zoomFlat || zoomFlatRoom;

  final HomeModel model;
  final String? highlight;
  final HomeTap? onTap;

  /// Set while the yard can be moved: a drag that starts on it moves it there (its middle,
  /// in m); any other drag turns the picture.
  final void Function(V3 middle)? onDragYard;
  final String northLabel;
  final String turnLabel;

  @override
  State<HomeView3D> createState() => _HomeView3DState();
}

class _HomeView3DState extends State<HomeView3D> {
  /// Seen from the south, a little turned, so two sides show and the sunny one is in front.
  double _azimuth = 25;
  final _drawn = <HomeDrawn>[];
  HomeModel? _builtFor;
  late HomeScene _scene;

  HomeScene get scene {
    if (!identical(_builtFor, widget.model)) {
      _builtFor = widget.model;
      _scene = HomeScene.build(widget.model);
    }
    return _scene;
  }

  HomeView? _view;

  /// The side of the flat the picture was last turned to.
  V3? _turnedTo;

  /// Close up, the picture looks at the side of the building the flat is on (else it would be
  /// seen through the building): when first shown close, and whenever the flat moves to
  /// another side.
  /// How much round the flat is shown: a close-up for its windows, else room for its yard and
  /// the neighbourhood.
  double _focusRadius(HomeScene scene) {
    if (!widget.zoomFlatRoom) return 7;
    final mid = scene.flatMiddle;
    // Without a yard of its own: close enough to see the flat well, however small (Gál Timea,
    // 2026-12-05).
    final f = widget.model.flat;
    final flatM = math.max(f?.widthM ?? 6, math.max(f?.heightM ?? 3, f?.depthM ?? 6));
    var r = math.max(5.0, flatM * 1.1);
    if (mid == null) return r;
    for (final (ring, kind) in scene.ground) {
      if (kind != 'yard') continue;
      for (final p in ring) {
        r = math.max(r, V3(p.x - mid.x, p.y - mid.y).length + 4);
      }
    }
    return math.min(r, scene.extent);
  }

  String? _facedHit;

  /// Turns to face [HomeView3D.faceHit] once each time it changes.
  void _faceHit() {
    final hit = widget.faceHit;
    if (hit == _facedHit) return;
    _facedHit = hit;
    if (hit == null) return;
    for (final solid in scene.solids) {
      for (final f in solid.faces) {
        if (f.hit != hit) continue;
        final n = V3(f.normal.x, f.normal.y);
        if (n.length < 1e-6) return;
        _azimuth = (math.atan2(-n.x, -n.y) * 180 / math.pi + 20 + 360) % 360;
        return;
      }
    }
  }

  void _faceFlat() {
    final out = scene.flatOut;
    if (!widget._zoom || out == null) {
      if (!widget._zoom) _turnedTo = null;
      return;
    }
    final last = _turnedTo;
    if (last != null && (last.x - out.x).abs() < 1e-6 && (last.y - out.y).abs() < 1e-6) return;
    _turnedTo = out;
    _azimuth = (math.atan2(-out.x, -out.y) * 180 / math.pi + 20 + 360) % 360;
  }

  /// While a drag moves the yard: from the ground under the pointer to the yard's middle.
  V3? _yardGrip;

  V3? get _yardMiddle {
    final y = widget.model.yard;
    if (y.length < 3) return null;
    return y.fold<V3>(const V3(0, 0), (s, p) => s + p) * (1 / y.length);
  }

  void _dragStart(Offset at) {
    final view = _view, middle = _yardMiddle;
    _yardGrip = null;
    if (widget.onDragYard == null || view == null || middle == null) return;
    final ring = [for (final p in widget.model.yard) view.project(p)];
    if ((Path()..addPolygon(ring, true)).contains(at)) _yardGrip = middle - view.ground(at);
  }

  void _dragMove(Offset at, Offset delta) {
    final grip = _yardGrip, view = _view;
    if (grip != null && view != null) {
      widget.onDragYard?.call(view.ground(at) + grip);
    } else {
      setState(() => _azimuth = (_azimuth - delta.dx * 0.5) % 360);
    }
  }

  void _tap(Offset at) {
    final onTap = widget.onTap;
    if (onTap == null) return;
    for (final d in _drawn.reversed) {
      if (!d.path.contains(at)) continue;
      final hit = d.face.hit;
      // The flat's parts inside the building do not stop a tap on the wall behind them.
      if (hit == null && d.face.surface == Surface.flatGhost) continue;
      if (hit == null) return;
      onTap(hit, _pointOn(d, at));
      return;
    }
    // Nothing standing there: the ground, if it is on the land shown.
    final view = _view;
    if (view == null) return;
    final g = view.ground(at);
    if (g.x.abs() <= scene.extent && g.y.abs() <= scene.extent) onTap('ground', g);
  }

  /// The point of the face under [at]: the picture is flat-projected, so a triangle's own
  /// weights carry over from the screen to the scene.
  static V3 _pointOn(HomeDrawn d, Offset at) {
    final s = d.screen, p = d.face.points;
    for (var i = 1; i + 1 < s.length; i++) {
      final a = s[0], b = s[i], c = s[i + 1];
      final den = (b.dy - c.dy) * (a.dx - c.dx) + (c.dx - b.dx) * (a.dy - c.dy);
      if (den.abs() < 1e-9) continue;
      final w1 = ((b.dy - c.dy) * (at.dx - c.dx) + (c.dx - b.dx) * (at.dy - c.dy)) / den;
      final w2 = ((c.dy - a.dy) * (at.dx - c.dx) + (a.dx - c.dx) * (at.dy - c.dy)) / den;
      final w3 = 1 - w1 - w2;
      if (w1 >= -1e-6 && w2 >= -1e-6 && w3 >= -1e-6) return p[0] * w1 + p[i] * w2 + p[i + 1] * w3;
    }
    return d.face.centre;
  }

  Widget _picture(HomeScene scene, HomeView view, bool dark) => CustomPaint(
        painter: HomePainter(
          scene: scene,
          view: view,
          colors: dark ? HomeColors.night : HomeColors.day,
          drawn: _drawn,
          highlight: widget.highlight,
          northLabel: widget.northLabel,
          labelText: widget.labelText,
          marked: widget.marked,
          markColor: widget.markColor,
          outlined: widget.outlined,
          outlineColor: Theme.of(context).colorScheme.primary,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(builder: (context, box) {
      final maxH = widget.maxHeight;
      final width = math.min(math.min(box.maxWidth, 560.0), maxH == null ? double.infinity : maxH / 0.8);
      final size = Size(width, width * 0.8);
      _faceFlat();
      _faceHit();
      final view = _view = HomeView(scene, size, _azimuth,
          focus: widget._zoom ? scene.flatMiddle : null, focusRadius: _focusRadius(scene));
      Widget turn(IconData icon, double by) => Material(
            color: dark ? const Color(0xCC1E283C) : const Color(0xE6FFFFFF),
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: widget.turnLabel,
              icon: Icon(icon, size: 20),
              onPressed: () => setState(() => _azimuth = (_azimuth + by) % 360),
            ),
          );
      return Center(
        child: SizedBox.fromSize(
          size: size,
          child: Stack(
            children: [
              Positioned.fill(
                // While the yard can be moved, any drag (to move it or turn the picture);
                // otherwise sideways only, so the page still scrolls over the picture.
                child: widget.onDragYard != null
                    ? GestureDetector(
                        onTapUp: (d) => _tap(d.localPosition),
                        onPanStart: (d) => _dragStart(d.localPosition),
                        onPanUpdate: (d) => _dragMove(d.localPosition, d.delta),
                        onPanEnd: (_) => _yardGrip = null,
                        child: _picture(scene, view, dark),
                      )
                    : GestureDetector(
                  onTapUp: (d) => _tap(d.localPosition),
                  onHorizontalDragUpdate: (d) => setState(() => _azimuth = (_azimuth - d.delta.dx * 0.5) % 360),
                        child: _picture(scene, view, dark),
                      ),
              ),
              Positioned(right: 10, bottom: 10, child: Row(children: [turn(Icons.rotate_left_rounded, -45), const SizedBox(width: 8), turn(Icons.rotate_right_rounded, 45)])),
            ],
          ),
        ),
      );
    });
  }
}

/// Which roof face (by tap id) is the front, back, left or right of the roof, as seen from the
/// street: the nearest road, else the south (Gál Timea, 2026-12-05). The faces as built in
/// [HomeScene]: `roof:0` and `roof:1` the two long sides, `roof:2` and `roof:3` the ends (on a
/// gambrel roof the upper and lower slopes of the same sides).
Map<String, Zone> roofFaceZones(HomeModel m) {
  if (m.roof == RoofShape.flat) return const {'roof:0': Zone.roofWhole};
  final wing = HomeScene._wingOf(m.outline);
  if (wing == null) return const {};
  final c = wing.centre;
  V3? near;
  var best = double.infinity;
  // The nearest point of any road: along its segments, not only at their ends.
  for (final (_, line) in m.roads) {
    for (var i = 0; i + 1 < line.length; i++) {
      final a = V3(line[i].x, line[i].y), b = V3(line[i + 1].x, line[i + 1].y);
      final ab = b - a;
      final len2 = ab.dot(ab);
      final f = len2 < 1e-9 ? 0.0 : ((V3(c.x, c.y) - a).dot(ab) / len2).clamp(0.0, 1.0);
      final p = a + ab * f;
      final d = V3(p.x - c.x, p.y - c.y).length;
      if (d < best) {
        best = d;
        near = p;
      }
    }
  }
  final toStreet = near == null || best < 1e-6 ? const V3(0, -1) : V3(near.x - c.x, near.y - c.y).unit;
  final across = V3(wing.across.x, wing.across.y);
  final front = across.dot(toStreet) >= 0;
  final (fz, bz) = front ? (Zone.roofFront, Zone.roofBack) : (Zone.roofBack, Zone.roofFront);
  if (m.roof == RoofShape.gable) return {'roof:0': fz, 'roof:1': bz};
  if (m.roof == RoofShape.gambrel) return {'roof:0': fz, 'roof:2': fz, 'roof:1': bz, 'roof:3': bz};
  // Hipped: four sides. The one turned most to the street is the front, the opposite one the back;
  // of the ends, the one on the right as seen from the street is the right.
  final along = V3(wing.along.x, wing.along.y);
  final sides = {'roof:0': across, 'roof:1': across * -1, 'roof:2': along, 'roof:3': along * -1};
  final frontKey = sides.entries.reduce((a, b) => a.value.dot(toStreet) >= b.value.dot(toStreet) ? a : b).key;
  final frontN = sides[frontKey]!;
  final backKey = sides.entries.reduce((a, b) => a.value.dot(frontN) <= b.value.dot(frontN) ? a : b).key;
  // Looking at the house from the street: the right hand points this way.
  final right = V3(-toStreet.y, toStreet.x);
  final ends = [for (final k in sides.keys) if (k != frontKey && k != backKey) k];
  if (ends.length != 2) return {frontKey: Zone.roofFront, backKey: Zone.roofBack};
  final (r, l) = sides[ends[0]]!.dot(right) >= sides[ends[1]]!.dot(right) ? (ends[0], ends[1]) : (ends[1], ends[0]);
  return {frontKey: Zone.roofFront, backKey: Zone.roofBack, r: Zone.roofRight, l: Zone.roofLeft};
}
