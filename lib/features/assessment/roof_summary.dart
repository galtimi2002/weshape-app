import 'dart:math' as math;

import 'home_answers.dart';

/// The roof as the app worked it out from the drawing (the building's outline from the map, the
/// shape, pitch and what stands on it in the 3D step), shown on the sizes step instead of asking
/// its size and the way it faces (Gál Timea, 2026-12-03).
///
/// The same working as the backend's `calc/RoofPlanes.java`, so the card and the report agree:
/// the ridge along the longer side of the smallest rectangle round the outline; a gable roof's
/// two halves, a hipped roof's two sides and two ends (W²/4 each), a flat roof one plane; each
/// plane's area its plan ÷ cos(pitch), less a 0.5 m strip along its edges and what stands on it
/// with 1 m round it [engineer, 2026-12-03]. The planes facing the best way are used.
class RoofSummary {
  const RoofSummary({
    required this.shape,
    required this.pitchDeg,
    required this.footprintM2,
    required this.ridgeDeg,
    required this.azimuthDeg,
    this.otherAzimuthDeg,
    required this.usableM2,
    required this.planes,
  });

  final RoofShape shape;
  final double pitchDeg;
  final double footprintM2;

  /// The compass way the ridge runs, 0–180 (null on a flat roof).
  final double? ridgeDeg;

  /// The way the panels' planes face, downhill (0 north, 90 east …); null on a flat roof.
  final double? azimuthDeg;

  /// When planes facing two ways count as one (east and west: both as good), the other way.
  final double? otherAzimuthDeg;

  /// The room on the planes used, m².
  final double usableM2;

  /// How many planes face that way (an east–west gable: two).
  final int planes;

  /// Kept free along the edges of a plane, m [engineer, 2026-12-03].
  static const edgeM = 0.5;

  /// Kept free round what stands on the roof, m [engineer, 2026-12-03].
  static const clearM = 1.0;

  /// A chimney with its room, m² (as the backend's `KeptFree.CHIMNEY_M2`).
  static const chimneyM2 = 2.0;

  /// Below this latitude every way counts the same [engineer, 2026-12-03].
  static const equatorBandDeg = 15.0;

  /// The roof of [a]'s building, or null when there is no drawing to work from (no building
  /// chosen, a block of flats, an outline of fewer than three corners).
  static RoofSummary? of(HomeAnswers a) {
    final main = a.mainBuilding;
    if (main == null || a.noPlot) return null;
    final lonLat = [
      for (final p in (main['outline'] as List?) ?? const [])
        if (p is List && p.length >= 2) [(p[0] as num).toDouble(), (p[1] as num).toDouble()],
    ];
    final things = [
      for (final t in a.roofThingsShown)
        (t['kind'] as String? ?? 'other', (t['x'] as num?)?.toDouble() ?? 0, (t['y'] as num?)?.toDouble() ?? 0),
    ];
    return work(lonLat, a.roofDrawn, a.roofPitchDeg, things, latitude: a.place?.lat ?? 45);
  }

  /// The roof over an outline of [lon, lat] corners.
  static RoofSummary? work(List<List<double>> lonLat, RoofShape shape, double pitchDeg,
      List<(String, double, double)> things, {required double latitude}) {
    final ring = metres(lonLat);
    if (ring.length < 3) return null;
    final plan = _area(ring).abs();
    if (!(plan > 0)) return null;
    final rect = smallestRectangle(ring);
    final angle = rect[0], lengthM = rect[1], widthM = rect[2];
    if (shape == RoofShape.flat) {
      var left = plan * edgeShare(lengthM, widthM);
      for (final t in things) {
        left -= room(t.$1);
      }
      return RoofSummary(
        shape: shape,
        pitchDeg: 0,
        footprintM2: plan,
        ridgeDeg: null,
        azimuthDeg: null,
        usableM2: math.max(0, left),
        planes: 1,
      );
    }
    final ux = math.cos(angle), uy = math.sin(angle);
    final vx = -uy, vy = ux;
    double cosOf(double deg) => math.cos(deg * math.pi / 180);
    // Plan area and the way it faces.
    final parts = <(double, double)>[];
    final half = widthM / 2;
    switch (shape) {
      case RoofShape.gambrel:
        // Panels on the shallow upper slopes; the steep lower ones are nearly walls (Gál Timea,
        // 2026-12-03, for the engineer).
        final up = half * (1 - gambrelLowerShare);
        final share = up / half;
        for (final az in [azimuth(vx, vy), azimuth(-vx, -vy)]) {
          parts.add((plan / 2 * share, az));
        }
      case RoofShape.hip || RoofShape.dutchGable when lengthM > 0 && widthM > 0:
        // A Dutch gable's ends stop part of the way up: a trapezoid of depth e, not a triangle.
        final scale = plan / (lengthM * widthM);
        final e = shape == RoofShape.dutchGable ? dutchGableHipShare * half : half;
        final end = e * (widthM - e) * scale;
        final side = (plan - 2 * end) / 2;
        parts.addAll([(side, azimuth(vx, vy)), (side, azimuth(-vx, -vy)), (end, azimuth(ux, uy)), (end, azimuth(-ux, -uy))]);
      default:
        parts.addAll([(plan / 2, azimuth(vx, vy)), (plan / 2, azimuth(-vx, -vy))]);
    }
    final slope = 1 / cosOf(shape == RoofShape.gambrel ? gambrelUpperDeg : pitchDeg);
    // A plane runs the length of the roof and from the eaves (a gambrel's break) to the ridge.
    final edge = edgeShare(lengthM, (shape == RoofShape.gambrel ? half * (1 - gambrelLowerShare) : half) * slope);
    final left = [for (final p in parts) p.$1 * slope * edge];
    final endDepth = shape == RoofShape.dutchGable ? dutchGableHipShare * half : half;
    for (final t in things) {
      final along = t.$2 * ux + t.$3 * uy, across = t.$2 * vx + t.$3 * vy;
      var i = across >= 0 ? 0 : 1;
      final toEnd = lengthM / 2 - along.abs();
      if (parts.length == 4 && toEnd < half - across.abs() && toEnd < endDepth) i = along >= 0 ? 2 : 3;
      // On a gambrel roof something low on the steep part takes nothing from the panels' room.
      if (shape == RoofShape.gambrel && across.abs() > half * (1 - gambrelLowerShare)) continue;
      left[i] -= room(t.$1);
    }
    // Planes facing equally far from south go together, as in the backend (`RoofPlanes.facing`):
    // both halves of an east–west gable are one group. The group making the most in a year is used.
    final groups = <int, (double, int, double, double?)>{};
    for (var i = 0; i < parts.length; i++) {
      final way = fromSouth(parts[i].$2);
      final g = groups[way];
      final az = parts[i].$2;
      groups[way] = (
        (g?.$1 ?? 0) + math.max(0, left[i]),
        (g?.$2 ?? 0) + 1,
        g?.$3 ?? az,
        g == null ? null : (g.$4 ?? (wayIndex(g.$3) != wayIndex(az) ? az : null)),
      );
    }
    var best = groups.keys.first;
    var bestEnergy = -1.0;
    for (final e in groups.entries) {
      final energy = e.value.$1 * factor(e.key, latitude);
      if (energy > bestEnergy) {
        bestEnergy = energy;
        best = e.key;
      }
    }
    final g = groups[best]!;
    return RoofSummary(
      shape: shape,
      pitchDeg: pitchDeg,
      footprintM2: plan,
      ridgeDeg: azimuth(ux, uy) % 180,
      azimuthDeg: g.$3,
      otherAzimuthDeg: g.$4,
      usableM2: g.$1,
      planes: g.$2,
    );
  }

  /// The way a plane faces as a point of the compass: 0 north, 1 north-east … 7 north-west.
  static int wayIndex(double azimuthDeg) => ((azimuthDeg % 360 + 360) % 360 / 45).round() % 8;

  /// How far a plane facing [azimuthDeg] is from south, in eighths of the compass: 0 south,
  /// 1 south-east or south-west, 2 east or west, 3 north-east or north-west, 4 north.
  static int fromSouth(double azimuthDeg) => (wayIndex(azimuthDeg) - 4).abs();

  /// What a year's sun gives on a plane [fromSouthWay] eighths from south against one facing the
  /// equator (the middle of the expert's ranges): 100%, 93.5%, 80%, 60%, 47.5%. North and south
  /// swap in the southern hemisphere; near the equator every way is the same.
  static double factor(int fromSouthWay, double latitude) {
    if (latitude.abs() < equatorBandDeg) return 1;
    return switch (latitude < 0 ? 4 - fromSouthWay : fromSouthWay) {
      0 => 1.0,
      1 => 0.935,
      2 => 0.80,
      3 => 0.60,
      _ => 0.475,
    };
  }

  /// The share of a plane [lengthM] × [depthM] left after [edgeM] along each edge.
  static double edgeShare(double lengthM, double depthM) {
    if (!(lengthM > 0) || !(depthM > 0)) return 1;
    return math.max(0, lengthM - 2 * edgeM) * math.max(0, depthM - 2 * edgeM) / (lengthM * depthM);
  }

  /// The room a thing on the roof takes with [clearM] round it, m².
  static double room(String kind) {
    if (kind == 'chimney') return chimneyM2;
    final (w, d) = switch (kind) {
      'skylight' => (1.0, 0.8),
      'dormer' => (1.5, 1.5),
      _ => (0.8, 0.5),
    };
    return (w + 2 * clearM) * (d + 2 * clearM);
  }

  /// The outline [lon, lat] as metres east and north of its corners' middle.
  static List<List<double>> metres(List<List<double>> lonLat) {
    final ring = [...lonLat];
    if (ring.length > 1 && ring.first[0] == ring.last[0] && ring.first[1] == ring.last[1]) ring.removeLast();
    if (ring.isEmpty) return const [];
    var lon0 = 0.0, lat0 = 0.0;
    for (final p in ring) {
      lon0 += p[0];
      lat0 += p[1];
    }
    lon0 /= ring.length;
    lat0 /= ring.length;
    final k = math.cos(lat0 * math.pi / 180);
    const m = 111195.0;
    return [for (final p in ring) [(p[0] - lon0) * m * k, (p[1] - lat0) * m]];
  }

  /// Compass degrees of a direction (x east, y north): 0 north, 90 east.
  static double azimuth(double x, double y) => (math.atan2(x, y) * 180 / math.pi + 360) % 360;

  static double _area(List<List<double>> ring) {
    var s = 0.0;
    for (var i = 0; i < ring.length; i++) {
      final a = ring[i], b = ring[(i + 1) % ring.length];
      s += a[0] * b[1] - b[0] * a[1];
    }
    return s / 2;
  }

  /// The smallest rectangle round the points: [angle of its longer side (radians), length, width].
  static List<double> smallestRectangle(List<List<double>> pts) {
    var best = double.infinity;
    var out = [0.0, 0.0, 0.0];
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      final ex = b[0] - a[0], ey = b[1] - a[1];
      final len = math.sqrt(ex * ex + ey * ey);
      if (len < 1e-9) continue;
      final ux = ex / len, uy = ey / len;
      var u0 = double.infinity, u1 = double.negativeInfinity, v0 = double.infinity, v1 = double.negativeInfinity;
      for (final p in pts) {
        final u = p[0] * ux + p[1] * uy, v = -p[0] * uy + p[1] * ux;
        u0 = math.min(u0, u);
        u1 = math.max(u1, u);
        v0 = math.min(v0, v);
        v1 = math.max(v1, v);
      }
      final l = u1 - u0, w = v1 - v0;
      if (l * w < best - 1e-9) {
        best = l * w;
        final ang = math.atan2(uy, ux);
        out = l >= w ? [ang, l, w] : [ang + math.pi / 2, w, l];
      }
    }
    return out;
  }
}
