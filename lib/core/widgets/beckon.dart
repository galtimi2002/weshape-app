import 'package:flutter/material.dart';

/// Three rings that keep growing out of [child]'s edge one after the other, each turning from the first colour to
/// the last as it goes and fading: a soft wave that shows a person where to tap ("Assess this place", Gál Timea,
/// 2026-12-01). Each ring takes two seconds, as the ring round the place's dot on the map (wsping in
/// assets/map/weshape_map.js); nothing stands still round the child. Nothing shows when the system asks for less
/// motion.
class Beckon extends StatefulWidget {
  const Beckon({super.key, required this.colors, required this.child, this.reach = 12, this.rings = 3});

  /// The colours a ring goes through, from the child's edge outward (dark blue, light blue, pale grey).
  final List<Color> colors;
  final Widget child;

  /// How far (px) the rings grow out of the child; the widget leaves this much room round it.
  final double reach;

  /// How many rings are on their way at once, evenly spaced in time.
  final int rings;

  /// One ring's way out, as long as the map's.
  static const period = Duration(seconds: 2);

  @override
  State<Beckon> createState() => _BeckonState();
}

class _BeckonState extends State<Beckon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Beckon.period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _c.stop();
      _c.value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(widget.reach),
      child: CustomPaint(
        foregroundPainter: _RingsPainter(_c, widget.colors, widget.reach, widget.rings),
        child: widget.child,
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.t, this.colors, this.reach, this.rings) : super(repaint: t);

  final AnimationController t;
  final List<Color> colors;
  final double reach;
  final int rings;

  @override
  void paint(Canvas canvas, Size size) {
    if (!t.isAnimating && t.value == 0) return; // still: nothing
    for (var i = 0; i < rings; i++) {
      final phase = (t.value + i / rings) % 1.0; // where this ring is on its way out, 0..1
      final grow = Curves.easeOut.transform(phase);
      final rect = (Offset.zero & size).inflate(grow * reach);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = colorAt(phase).withValues(alpha: 0.9 * (1 - phase));
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)), paint);
    }
  }

  /// The ring's colour at this point of its way: from the first colour to the last, smoothly.
  Color colorAt(double phase) {
    if (colors.length == 1) return colors.first;
    final x = phase * (colors.length - 1);
    final i = x.floor().clamp(0, colors.length - 2);
    return Color.lerp(colors[i], colors[i + 1], x - i)!;
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.colors != colors || old.reach != reach || old.rings != rings;
}
