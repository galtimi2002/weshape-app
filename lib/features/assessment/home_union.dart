import 'dart:math' as math;

/// The outline of a building drawn as up to three rectangles that join (a house with an extension
/// or a garage), corners [latitude, longitude] (Gál Timea, 2026-12-04). The rectangles lie along
/// the same two directions (they are drawn along the map's), so their union is an outline of
/// straight corners: worked out on the grid of their sides. Sides closer than [snapM] are taken
/// as one, so parts drawn edge to edge by hand join. Null when the parts do not make one piece:
/// it must be one building.
List<List<double>>? unionOutline(List<List<List<double>>> parts, {double snapM = 0.75}) {
  final rects = [for (final p in parts) if (p.length >= 3) p];
  if (rects.isEmpty) return null;
  var lat0 = 0.0, lon0 = 0.0, n = 0;
  for (final p in rects) {
    for (final c in p) {
      lat0 += c[0];
      lon0 += c[1];
      n++;
    }
  }
  lat0 /= n;
  lon0 /= n;
  const m = 111195.0;
  final k = math.cos(lat0 * math.pi / 180);
  (double, double) xy(List<double> c) => ((c[1] - lon0) * m * k, (c[0] - lat0) * m);
  // The directions of the first rectangle's sides.
  final a = xy(rects.first[0]), b = xy(rects.first[1]);
  var ux = b.$1 - a.$1, uy = b.$2 - a.$2;
  final len = math.sqrt(ux * ux + uy * uy);
  if (len < 1e-6) return null;
  ux /= len;
  uy /= len;
  final vx = -uy, vy = ux;
  // Each rectangle as its extent along the two directions.
  final boxes = <List<double>>[];
  for (final p in rects) {
    var s0 = double.infinity, s1 = -double.infinity, t0 = double.infinity, t1 = -double.infinity;
    for (final c in p) {
      final (x, y) = xy(c);
      final s = x * ux + y * uy, t = x * vx + y * vy;
      s0 = math.min(s0, s);
      s1 = math.max(s1, s);
      t0 = math.min(t0, t);
      t1 = math.max(t1, t);
    }
    if (s1 - s0 < 0.1 || t1 - t0 < 0.1) continue;
    boxes.add([s0, s1, t0, t1]);
  }
  if (boxes.isEmpty) return null;
  List<double> snapped(List<double> values) {
    final sorted = [...values]..sort();
    final out = <double>[];
    for (final v in sorted) {
      if (out.isEmpty || v - out.last > snapM) out.add(v);
    }
    return out;
  }

  final ss = snapped([for (final b in boxes) ...[b[0], b[1]]]);
  final ts = snapped([for (final b in boxes) ...[b[2], b[3]]]);
  int at(List<double> grid, double v) {
    var best = 0;
    for (var i = 1; i < grid.length; i++) {
      if ((grid[i] - v).abs() < (grid[best] - v).abs()) best = i;
    }
    return best;
  }

  final w = ss.length - 1, h = ts.length - 1;
  if (w < 1 || h < 1) return null;
  final covered = List.generate(w, (_) => List.filled(h, false));
  for (final b in boxes) {
    for (var i = at(ss, b[0]); i < at(ss, b[1]); i++) {
      for (var j = at(ts, b[2]); j < at(ts, b[3]); j++) {
        covered[i][j] = true;
      }
    }
  }
  bool on(int i, int j) => i >= 0 && j >= 0 && i < w && j < h && covered[i][j];
  // One piece: every covered cell reached from the first, side to side.
  final cells = [for (var i = 0; i < w; i++) for (var j = 0; j < h; j++) if (covered[i][j]) (i, j)];
  if (cells.isEmpty) return null;
  final seen = <(int, int)>{cells.first};
  final queue = [cells.first];
  while (queue.isNotEmpty) {
    final (i, j) = queue.removeLast();
    for (final (di, dj) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
      final c = (i + di, j + dj);
      if (on(c.$1, c.$2) && seen.add(c)) queue.add(c);
    }
  }
  if (seen.length != cells.length) return null;
  // The boundary, anticlockwise: each covered cell's sides that face an uncovered one.
  final next = <(int, int), (int, int)>{};
  for (final (i, j) in cells) {
    if (!on(i, j - 1)) next[(i, j)] = (i + 1, j);
    if (!on(i + 1, j)) next[(i + 1, j)] = (i + 1, j + 1);
    if (!on(i, j + 1)) next[(i + 1, j + 1)] = (i, j + 1);
    if (!on(i - 1, j)) next[(i, j + 1)] = (i, j);
  }
  // Start at the lowest, then leftmost corner: it lies on the outer boundary.
  var start = next.keys.first;
  for (final p in next.keys) {
    if (p.$2 < start.$2 || (p.$2 == start.$2 && p.$1 < start.$1)) start = p;
  }
  final loop = <(int, int)>[start];
  var p = next[start]!;
  while (p != start && loop.length <= next.length) {
    loop.add(p);
    final q = next[p];
    if (q == null) return null;
    p = q;
  }
  // Only the corners: points in a straight line with their neighbours go.
  final corners = <(int, int)>[];
  for (var i = 0; i < loop.length; i++) {
    final prev = loop[(i - 1 + loop.length) % loop.length], cur = loop[i], nxt = loop[(i + 1) % loop.length];
    final straight = (prev.$1 == cur.$1 && cur.$1 == nxt.$1) || (prev.$2 == cur.$2 && cur.$2 == nxt.$2);
    if (!straight) corners.add(cur);
  }
  return [
    for (final (i, j) in corners)
      () {
        final s = ss[i], t = ts[j];
        final x = s * ux + t * vx, y = s * uy + t * vy;
        return [lat0 + y / m, lon0 + x / (m * k)];
      }(),
  ];
}
