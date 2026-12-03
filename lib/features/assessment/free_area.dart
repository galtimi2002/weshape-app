import 'dart:math' as math;

/// The free room on the ground, from what the person drew (Gál Timea, 2026-12-03): the parts
/// they drew on their plot (or their land), counted only where they are inside it and not on a
/// building. Corners are [latitude, longitude].
///
/// The area is counted on a fine grid (about 20,000 points over the parts drawn, at least every
/// 25 cm): exact enough for a garden or a field, and free of the corner cases of cutting shapes.
class FreeArea {
  FreeArea._();

  /// The m² of [parts] that lie inside [within] (when given) and outside every one of [out].
  static double of(
    List<List<List<double>>> parts, {
    List<List<double>>? within,
    List<List<List<double>>> out = const [],
  }) {
    final drawn = [for (final p in parts) if (p.length >= 3) p];
    if (drawn.isEmpty) return 0;
    var lat0 = 0.0, lon0 = 0.0, n = 0;
    for (final p in drawn) {
      for (final c in p) {
        lat0 += c[0];
        lon0 += c[1];
        n++;
      }
    }
    lat0 /= n;
    lon0 /= n;
    final k = math.cos(lat0 * math.pi / 180);
    List<(double, double)> m(List<List<double>> ring) =>
        [for (final c in ring) ((c[1] - lon0) * _mPerDeg * k, (c[0] - lat0) * _mPerDeg)];
    final ps = [for (final p in drawn) m(p)];
    final w = within == null || within.length < 3 ? null : m(within);
    final os = [for (final o in out) if (o.length >= 3) m(o)];
    var x0 = double.infinity, x1 = double.negativeInfinity, y0 = double.infinity, y1 = double.negativeInfinity;
    for (final p in ps) {
      for (final (x, y) in p) {
        x0 = math.min(x0, x);
        x1 = math.max(x1, x);
        y0 = math.min(y0, y);
        y1 = math.max(y1, y);
      }
    }
    final box = (x1 - x0) * (y1 - y0);
    if (!(box > 0)) return 0;
    final step = math.max(0.25, math.sqrt(box / 20000));
    var count = 0;
    for (var x = x0 + step / 2; x < x1; x += step) {
      for (var y = y0 + step / 2; y < y1; y += step) {
        if (!ps.any((p) => inside(p, x, y))) continue;
        if (w != null && !inside(w, x, y)) continue;
        if (os.any((o) => inside(o, x, y))) continue;
        count++;
      }
    }
    return count * step * step;
  }

  /// Whether ([x], [y]) is inside the ring (even–odd rule).
  static bool inside(List<(double, double)> ring, double x, double y) {
    var c = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final (xi, yi) = ring[i];
      final (xj, yj) = ring[j];
      if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) c = !c;
    }
    return c;
  }

  /// Whether a corner [latitude, longitude] lies inside a ring of such corners (for a building
  /// or a tree found on the land drawn).
  static bool cornerInside(List<List<double>> ring, List<double> corner) =>
      inside([for (final c in ring) (c[1], c[0])], corner[1], corner[0]);

  static const _mPerDeg = 111195.0;
}
