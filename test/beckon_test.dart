import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/core/widgets/beckon.dart';

/// The ring round "Assess this place" (Gál Timea, 2026-12-01): it keeps growing and fading like the map dot's ring,
/// and stands still when the system asks for less motion.
void main() {
  Widget app({bool still = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
            body: Center(
              child: Beckon(
                colors: const [Color(0xFF1E3A6E), Color(0xFF6F9BE0), Color(0xFFC9D1DE)],
                child: TextButton(onPressed: () {}, child: const Text('Assess this place')),
              ),
            ),
          ),
        ),
      );

  testWidgets('the ring keeps moving, and the button still works', (tester) async {
    await tester.pumpWidget(app());
    final painter = find.descendant(of: find.byType(Beckon), matching: find.byType(CustomPaint)).first;
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(Beckon.period * 3);
    expect(tester.hasRunningAnimations, isTrue, reason: 'it repeats, like the dot on the map');
    expect(painter, findsOneWidget);
    expect(find.text('Assess this place'), findsOneWidget);
    await tester.tap(find.text('Assess this place'));
    await tester.pump();
  });

  testWidgets('with less motion asked for, nothing moves (and pumpAndSettle ends)', (tester) async {
    await tester.pumpWidget(app(still: true));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('it leaves room for the ring round the button', (tester) async {
    await tester.pumpWidget(app(still: true));
    final outer = tester.getSize(find.byType(Beckon));
    final inner = tester.getSize(find.byType(TextButton));
    expect(outer.width - inner.width, 24);
    expect(outer.height - inner.height, 24);
  });
}
