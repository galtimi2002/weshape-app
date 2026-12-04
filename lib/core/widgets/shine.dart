import 'package:flutter/material.dart';

import '../theme/weshape_palette.dart';

/// A soft band of light sweeping once across [child] when an option is picked (Gál Timea, 2026-12-04):
/// when [on] turns true, and each time [pulse] grows (one more option ticked inside). Light green on the
/// light theme, where white does not show; white on the dark one. Not when the system asks for less motion.
class Shine extends StatefulWidget {
  const Shine({super.key, required this.on, required this.child, this.pulse = 0, this.radius = 9, this.value});

  final bool on;
  final int pulse;

  /// A value picked from a list (a dropdown): each new one shines.
  final Object? value;
  final double radius;
  final Widget child;

  @override
  State<Shine> createState() => _ShineState();
}

class _ShineState extends State<Shine> with SingleTickerProviderStateMixin {
  late final AnimationController _shine =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 750));

  @override
  void didUpdateWidget(Shine old) {
    super.didUpdateWidget(old);
    final picked = (widget.on && !old.on) || widget.pulse > old.pulse ||
        (widget.value != null && widget.value != old.value);
    if (picked && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _shine.forward(from: 0);
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius),
              child: AnimatedBuilder(
                animation: _shine,
                builder: (context, _) {
                  final t = _shine.value;
                  if (t == 0 || t == 1) return const SizedBox.shrink();
                  final x = -1.0 + 3.0 * Curves.easeOut.transform(t);
                  final dark = Theme.of(context).brightness == Brightness.dark;
                  final glow = dark ? Colors.white : context.palette.green;
                  final strength = dark ? 0.55 : 0.35;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(x - 0.6, -0.3),
                        end: Alignment(x + 0.6, 0.3),
                        colors: [
                          glow.withValues(alpha: 0),
                          glow.withValues(alpha: strength * (1 - t)),
                          glow.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
