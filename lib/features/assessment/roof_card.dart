import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/i18n/app_localizations.dart';
import '../../core/theme/weshape_palette.dart';
import '../../core/units/units.dart';
import 'home_answers.dart';
import 'roof_summary.dart';

/// The roof as worked out from the drawing, on the sizes step (Gál Timea, 2026-12-03): its shape,
/// the way the ridge runs, which side the panels go on and how much room there is, with a small
/// picture from above. No size or direction is asked; "Not right? Fix it on the drawing" goes back
/// to the 3D step, and the roof can be left out.
class RoofCard extends StatelessWidget {
  const RoofCard({
    super.key,
    required this.answers,
    required this.summary,
    required this.onFix,
    this.onNoPanels,
  });

  final HomeAnswers answers;
  final RoofSummary summary;
  final VoidCallback onFix;
  final VoidCallback? onNoPanels;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final s = summary;
    final shape = switch (s.shape) {
      RoofShape.gable => t.roofGable,
      RoofShape.hip => t.roofHip,
      RoofShape.gambrel => t.roofGambrel,
      RoofShape.dutchGable => t.roofDutchGable,
      RoofShape.flat => t.faceFlat,
    };
    final short = t.compassShort.split(',');
    final ways = t.roofSumWays.split(',');
    String way(double deg) => ways[RoofSummary.wayIndex(deg)].trim();
    String ridge(double deg) {
      final i = RoofSummary.wayIndex(deg);
      return '${short[i].trim()}–${short[(i + 4) % 8].trim()}';
    }

    final rows = <(String, String)>[
      (
        t.roofSumShape,
        switch (s.shape) {
          RoofShape.flat => shape,
          RoofShape.gambrel => '$shape, ${gambrelLowerDeg.round()}° / ${gambrelUpperDeg.round()}°',
          _ => '$shape, ${s.pitchDeg.round()}°',
        },
      ),
      if (s.ridgeDeg != null) (t.roofSumRidge, ridge(s.ridgeDeg!)),
      (
        t.roofSumPanels,
        s.azimuthDeg == null
            ? t.roofSumFlatPanels
            : s.otherAzimuthDeg == null
                ? way(s.azimuthDeg!)
                : '${way(s.azimuthDeg!)} / ${way(s.otherAzimuthDeg!)}',
      ),
      (t.roofSumUsable, t.aboutM2For(context.units.round(s.usableM2, Measure.area))),
    ];
    final picture = SizedBox(
      width: 130,
      height: 110,
      child: CustomPaint(
        painter: _RoofPainter(
          lonLat: [
            for (final q in (answers.mainBuilding?['outline'] as List?) ?? const [])
              if (q is List && q.length >= 2) [(q[0] as num).toDouble(), (q[1] as num).toDouble()],
          ],
          summary: s,
          line: p.text.withValues(alpha: 0.55),
          fill: p.border.withValues(alpha: 0.35),
          panels: p.primary.withValues(alpha: 0.28),
          panelsLine: p.primary,
        ),
      ),
    );
    final facts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${r.$1}: ', style: TextStyle(color: p.muted)),
                TextSpan(text: r.$2, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              ]),
              style: const TextStyle(fontSize: 14),
            ),
          ),
      ],
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.roofing_rounded, size: 20, color: p.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t.sizeRoofLabel, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
              ),
              Icon(Icons.auto_awesome_rounded, size: 16, color: p.green),
              const SizedBox(width: 4),
              Text(t.roofSumFromDrawing, style: TextStyle(fontSize: 12.5, color: p.green)),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) => c.maxWidth < 330
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [picture, const SizedBox(height: 8), facts])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [picture, const SizedBox(width: 16), Expanded(child: facts)],
                  ),
          ),
          const SizedBox(height: 6),
          Text(
              t.roofSumNoteFor(context.units.round(RoofSummary.edgeM, Measure.length),
                  context.units.round(RoofSummary.clearM, Measure.length)),
              style: TextStyle(fontSize: 13, color: p.muted)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: onFix,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(t.roofSumFix),
              ),
              if (onNoPanels != null)
                TextButton(
                onPressed: onNoPanels,
                style: TextButton.styleFrom(foregroundColor: p.muted),
                child: Text(t.roofSumNoPanels),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The roof from above, north up: the outline, the ridge, and the planes the panels go on.
class _RoofPainter extends CustomPainter {
  _RoofPainter({
    required this.lonLat,
    required this.summary,
    required this.line,
    required this.fill,
    required this.panels,
    required this.panelsLine,
  });

  final List<List<double>> lonLat;
  final RoofSummary summary;
  final Color line, fill, panels, panelsLine;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = RoofSummary.metres(lonLat);
    if (ring.length < 3) return;
    var x0 = double.infinity, x1 = double.negativeInfinity, y0 = double.infinity, y1 = double.negativeInfinity;
    for (final q in ring) {
      x0 = math.min(x0, q[0]);
      x1 = math.max(x1, q[0]);
      y0 = math.min(y0, q[1]);
      y1 = math.max(y1, q[1]);
    }
    const pad = 16.0;
    final k = math.min((size.width - 2 * pad) / math.max(1, x1 - x0), (size.height - 2 * pad) / math.max(1, y1 - y0));
    final cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
    Offset at(double x, double y) => Offset(size.width / 2 + (x - cx) * k, size.height / 2 - (y - cy) * k);
    final path = Path()..moveTo(at(ring[0][0], ring[0][1]).dx, at(ring[0][0], ring[0][1]).dy);
    for (final q in ring.skip(1)) {
      final o = at(q[0], q[1]);
      path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = fill);

    final s = summary;
    final rect = RoofSummary.smallestRectangle(ring);
    final ux = math.cos(rect[0]), uy = math.sin(rect[0]);
    // The middle of the rectangle round the outline: the ridge runs through it.
    var u0 = double.infinity, u1 = double.negativeInfinity, v0 = double.infinity, v1 = double.negativeInfinity;
    for (final q in ring) {
      final u = q[0] * ux + q[1] * uy, v = -q[0] * uy + q[1] * ux;
      u0 = math.min(u0, u);
      u1 = math.max(u1, u);
      v0 = math.min(v0, v);
      v1 = math.max(v1, v);
    }
    final um = (u0 + u1) / 2, vm = (v0 + v1) / 2;
    final mx = um * ux - vm * uy, my = um * uy + vm * ux;

    // The panels' planes: the whole of a flat roof, else the half beyond the ridge that faces their way.
    canvas.save();
    canvas.clipPath(path);
    // A flat roof, or both halves used (east and west): the whole roof.
    if (s.azimuthDeg == null || s.otherAzimuthDeg != null) {
      canvas.drawPath(path, Paint()..color = panels);
    } else {
      final a = s.azimuthDeg! * math.pi / 180;
      final nx = math.sin(a), ny = math.cos(a);
      const far = 1000.0;
      final half = Path()
        ..moveTo(at(mx - ny * far, my + nx * far).dx, at(mx - ny * far, my + nx * far).dy)
        ..lineTo(at(mx + ny * far, my - nx * far).dx, at(mx + ny * far, my - nx * far).dy)
        ..lineTo(at(mx + ny * far + nx * far, my - nx * far + ny * far).dx, at(mx + ny * far + nx * far, my - nx * far + ny * far).dy)
        ..lineTo(at(mx - ny * far + nx * far, my + nx * far + ny * far).dx, at(mx - ny * far + nx * far, my + nx * far + ny * far).dy)
        ..close();
      canvas.drawPath(half, Paint()..color = panels);
    }
    canvas.restore();
    canvas.drawPath(path, Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2);
    if (s.ridgeDeg != null) {
      final h = (u1 - u0) / 2;
      final a = at(mx - ux * h, my - uy * h), b = at(mx + ux * h, my + uy * h);
      canvas.drawLine(a, b, Paint()
        ..color = line
        ..strokeWidth = 2);
    }
    // North.
    final tp = TextPainter(
      text: TextSpan(text: '↑', style: TextStyle(color: line, fontSize: 13, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, const Offset(2, 0));
  }

  @override
  bool shouldRepaint(_RoofPainter old) => old.summary != summary || old.lonLat != lonLat;
}
