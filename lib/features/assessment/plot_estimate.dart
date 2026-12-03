import 'dart:math' as math;

/// Our first guess at a person's plot, from the map: a rectangle round their building, turned
/// like it, reaching halfway to the next building and stopping at the roads (Gál Timea, 2026-11-29:
/// nobody knows how big anyone's plot is, so the person moves its corners to where it really
/// ends).
class PlotEstimate {
  PlotEstimate._();

  /// How far the plot reaches past the building on a side with nothing near, m.
  static const freeM = 8.0;

  /// The farthest it reaches past the building, whatever is around, m.
  static const maxM = 15.0;

  static const _mPerDeg = 111195.0;

  /// The corners [latitude, longitude] of the plot round [house] (its outline, [longitude,
  /// latitude]), with the [others] buildings' outlines (each [longitude, latitude]) and the
  /// [roads] (half width, m; line [latitude, longitude]) around. Empty when [house] has fewer
  /// than 3 corners.
  static List<List<double>> around({
    required List<List<double>> house,
    List<List<List<double>>> others = const [],
    List<(double, List<List<double>>)> roads = const [],
  }) {
    final ring = _open(house);
    if (ring.length < 3) return const [];
    var lon0 = 0.0, lat0 = 0.0;
    for (final p in ring) {
      lon0 += p[0];
      lat0 += p[1];
    }
    lon0 /= ring.length;
    lat0 /= ring.length;
    final k = math.cos(lat0 * math.pi / 180);
    (double, double) local(double lon, double lat) => ((lon - lon0) * _mPerDeg * k, (lat - lat0) * _mPerDeg);

    final pts = [for (final p in ring) local(p[0], p[1])];
    final angle = mainAngle(pts);
    final c = math.cos(angle), s = math.sin(angle);
    // Along the building (u) and across it (v).
    (double, double) turn((double, double) p) => (p.$1 * c + p.$2 * s, -p.$1 * s + p.$2 * c);

    var u0 = double.infinity, u1 = -double.infinity, v0 = double.infinity, v1 = -double.infinity;
    for (final p in pts.map(turn)) {
      u0 = math.min(u0, p.$1);
      u1 = math.max(u1, p.$1);
      v0 = math.min(v0, p.$2);
      v1 = math.max(v1, p.$2);
    }
    // How far the plot reaches past each side: -u, +u, -v, +v.
    final reach = [freeM, freeM, freeM, freeM];

    // Which side a point is past, and how far past it; null when it is off a corner of the
    // building (not straight out from one of its sides) or far away.
    (int, double)? past((double, double) p) {
      final (u, v) = p;
      final out = [u0 - u, u - u1, v0 - v, v - v1];
      var side = -1;
      var far = 0.0;
      for (var i = 0; i < 4; i++) {
        if (out[i] > far) {
          far = out[i];
          side = i;
        }
      }
      if (side < 0 || far > maxM * 2.5) return null;
      // Straight out from the side, not off its end.
      final at = side < 2 ? v : u;
      final from = side < 2 ? v0 : u0, to = side < 2 ? v1 : u1;
      if (at < from || at > to) return null;
      return (side, far);
    }

    // Points every metre along a line of local points.
    Iterable<(double, double)> along(List<(double, double)> line) sync* {
      for (var i = 0; i + 1 < line.length; i++) {
        final a = line[i], b = line[i + 1];
        final len = math.sqrt(math.pow(b.$1 - a.$1, 2) + math.pow(b.$2 - a.$2, 2));
        final steps = math.max(1, len.ceil());
        for (var j = 0; j <= steps; j++) {
          final f = j / steps;
          yield (a.$1 + (b.$1 - a.$1) * f, a.$2 + (b.$2 - a.$2) * f);
        }
      }
    }

    // Halfway to the next building.
    for (final other in others) {
      final ring = _open(other);
      if (ring.isEmpty) continue;
      for (final q in along([for (final p in [...ring, ring.first]) local(p[0], p[1])])) {
        final hit = past(turn(q));
        if (hit == null) continue;
        reach[hit.$1] = math.min(reach[hit.$1], hit.$2 / 2);
      }
    }
    // Up to the road's edge.
    for (final (half, line) in roads) {
      for (final q in along([for (final p in line) local(p[1], p[0])])) {
        final hit = past(turn(q));
        if (hit == null) continue;
        reach[hit.$1] = math.min(reach[hit.$1], math.max(0, hit.$2 - half));
      }
    }
    for (var i = 0; i < 4; i++) {
      reach[i] = reach[i].clamp(0.0, maxM);
    }

    final corners = [
      (u0 - reach[0], v0 - reach[2]),
      (u1 + reach[1], v0 - reach[2]),
      (u1 + reach[1], v1 + reach[3]),
      (u0 - reach[0], v1 + reach[3]),
    ];
    return [
      for (final (u, v) in corners)
        () {
          final x = u * c - v * s, y = u * s + v * c;
          return [lat0 + y / _mPerDeg, lon0 + x / (_mPerDeg * k)];
        }(),
    ];
  }

  /// The turn (radians) of the smallest rectangle round [pts] (an outline, in m): one of its
  /// sides lies along a side of the outline.
  static double mainAngle(List<(double, double)> pts) {
    var best = 0.0, bestArea = double.infinity;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
      if (dx * dx + dy * dy < 1e-6) continue;
      final t = math.atan2(dy, dx);
      final c = math.cos(t), s = math.sin(t);
      var u0 = double.infinity, u1 = -double.infinity, v0 = double.infinity, v1 = -double.infinity;
      for (final p in pts) {
        final u = p.$1 * c + p.$2 * s, v = -p.$1 * s + p.$2 * c;
        u0 = math.min(u0, u);
        u1 = math.max(u1, u);
        v0 = math.min(v0, v);
        v1 = math.max(v1, v);
      }
      final area = (u1 - u0) * (v1 - v0);
      if (area < bestArea - 1e-6) {
        bestArea = area;
        best = t;
      }
    }
    return best;
  }

  /// The outline without its closing corner (the first one repeated at the end).
  static List<List<double>> _open(List<List<double>> ring) {
    final r = [for (final p in ring) if (p.length >= 2) p];
    if (r.length > 1 && r.first[0] == r.last[0] && r.first[1] == r.last[1]) return r.sublist(0, r.length - 1);
    return r;
  }
}
