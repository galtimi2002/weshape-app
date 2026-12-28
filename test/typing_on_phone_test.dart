import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:weshape_app/core/api/api_client.dart';
import 'package:weshape_app/core/auth/demo_auth_service.dart';
import 'package:weshape_app/core/i18n/app_localizations.dart';
import 'package:weshape_app/core/settings/settings_controller.dart';
import 'package:weshape_app/core/theme/weshape_theme.dart';
import 'package:weshape_app/features/assessment/assessment_flow.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';
import 'package:weshape_app/features/home/map/resource_map.dart';

/// KAN-356: typing on a phone in the step over the map. The field jumped away when the keyboard
/// opened: the page was squeezed into a strip (its [Scaffold] hid the keyboard from it), and the
/// map under it, being smaller, read its surroundings again, which took the fields away meanwhile.
/// So the page is inside a [Scaffold] and over the map here, as in the app.
void main() {
  const lat = 46.77, lon = 23.6;
  const keyboard = 330.0;
  // Wide enough for the square letters of the test font; still a phone for the app (under 700).
  const screen = Size(620, 860);

  /// How many times the buildings around the place were read.
  late int reads;

  setUp(() {
    WeShapeTheme.useGoogleFonts = false;
    reads = 0;
  });

  Map<String, dynamic> building(int i) {
    final west = lon + i * 0.0005;
    return {
      'id': 'b$i',
      'outline': [
        [west, lat],
        [west + 0.0002, lat],
        [west + 0.0002, lat + 0.0002],
        [west, lat + 0.0002],
      ],
      'areaM2': 100.0 + i,
    };
  }

  Future<http.Response> backend(http.Request request) async {
    if (request.url.path.endsWith('/buildings/at')) {
      reads++;
      // Not at once, as from a real backend: the loading rows show meanwhile.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return http.Response(
          jsonEncode({
            'building': building(0),
            'nearby': [for (var i = 1; i < 5; i++) building(i)],
            'attribution': '',
          }),
          200);
    }
    if (request.url.path.endsWith('/trees/near')) return http.Response('{"trees": []}', 200);
    return http.Response('{}', 404);
  }

  Widget app(HomeAnswers a) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsController()),
          Provider<ApiClient>(
            create: (_) => ApiClient(
              authService: DemoAuthService(),
              httpClient: MockClient(backend),
            ),
          ),
        ],
        child: MaterialApp(
          theme: WeShapeTheme.light(),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: Column(
              children: [
                const SizedBox(height: 145), // the header and the tabs
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ListenableBuilder(
                          listenable: a,
                          builder: (context, _) => ResourceMap(
                            countryCode: 'RO',
                            active: false,
                            peek: a.place,
                            peekSelected: a.aroundPicked,
                            onPeekBuildings: (found) => a.update((x) => x.setAround(found)),
                            onPeekTrees: (trees) => a.update((x) => x.setAroundTrees(trees)),
                            onPeekLoad: ({bool started = false, bool buildings = false, bool trees = false, bool failed = false}) =>
                                started
                                    ? a.aroundLoadStarted()
                                    : a.aroundLoadDone(buildings: buildings, trees: trees, failed: failed),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: AssessmentFlow(answers: a, countryCode: 'RO', onPickOnMap: () {}, onBackToMap: () {}),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  // The first field is their building's number of floors, the second its wall height.
  for (final (index, name, typed) in [(0, 'number of floors', '3'), (1, 'wall height', '12')]) {
    testWidgets('the $name stays in place and keeps what is typed while the keyboard is open', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = screen;
      addTearDown(tester.view.reset);
      final a = HomeAnswers()
        ..place = const AssessmentPlace(lat: lat, lon: lon, country: 'RO')
        ..screen = 'newThing';
      addTearDown(a.dispose);
      await tester.pumpWidget(app(a));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(reads, 1);
      a.update((x) {
        x.confirmPin();
        x.setPinDone(true);
      });
      await tester.pump(const Duration(seconds: 1));

      final field = find.byType(TextField).at(index);
      final next = find.text(AppLocalizations.byLanguageCode['en']!.assessContinue);
      await Scrollable.ensureVisible(tester.element(field), alignment: 0.6);
      await tester.pump();
      final before = tester.getRect(field);
      expect(next.hitTestable(), findsOneWidget);
      await tester.tap(field);
      await tester.pump(const Duration(milliseconds: 100));

      // The keyboard slides up in steps, as on a phone.
      for (final height in [80.0, 160.0, 240.0, keyboard]) {
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(reads, 1, reason: 'the surroundings were read again');
      expect(tester.getRect(field).top, closeTo(before.top, 2), reason: 'the field jumped away');
      expect(tester.widget<EditableText>(find.byType(EditableText).at(index)).focusNode.hasFocus, isTrue);
      expect(tester.getRect(field).bottom, lessThan(screen.height - keyboard));
      expect(next.hitTestable(), findsNothing, reason: 'the buttons wait until the keyboard closes');

      tester.testTextInput.enterText(typed);
      await tester.pump(const Duration(seconds: 1));
      expect(field.hitTestable(), findsOneWidget);
      final text = tester.widget<TextField>(field).controller!;
      expect(text.text, typed);

      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump(const Duration(seconds: 1));
      expect(reads, 1, reason: 'the surroundings were read again when the keyboard closed');
      expect(text.text, typed);
      expect(next.hitTestable(), findsOneWidget);
      expect(a.mainBuilding![index == 0 ? 'floors' : 'heightM'], num.parse(typed));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });
  }
}
