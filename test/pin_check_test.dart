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
import 'package:weshape_app/core/models/building.dart';
import 'package:weshape_app/core/settings/settings_controller.dart';
import 'package:weshape_app/core/theme/weshape_theme.dart';
import 'package:weshape_app/features/assessment/assessment_flow.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';

/// KAN-347 (Gál Timea, 2026-12-28, sketch 6): "Is the pin in the right place?" on a card of its own
/// in the step over the map: all is right, move the pin, draw the building, type the address again. The
/// details (floors, heights) come on the next card of the same step.
void main() {
  const lat = 46.77, lon = 23.6;
  final t = AppLocalizations.byLanguageCode['en']!;

  setUp(() {
    WeShapeTheme.useGoogleFonts = false;
    // Drawing is "coming soon" for people; it still has to work for the day it is offered again.
    AssessmentFlow.drawingSoon = false;
  });
  tearDown(() => AssessmentFlow.drawingSoon = true);

  HomeAnswers answers({required bool building}) {
    final a = HomeAnswers()
      ..place = const AssessmentPlace(lat: lat, lon: lon, title: 'Old street 1', country: 'RO')
      ..screen = 'newThing'
      ..uses = {Use.heating}
      ..people = 4;
    a.setAround(BuildingsAt.fromJson({
      'building': !building
          ? null
          : {
              'id': 'b0',
              'outline': [
                [lon, lat],
                [lon + 0.0002, lat],
                [lon + 0.0002, lat + 0.0002],
                [lon, lat + 0.0002],
              ],
              'areaM2': 120.0,
            },
      'nearby': const [],
      'attribution': '',
    }));
    addTearDown(a.dispose);
    return a;
  }

  Future<void> pump(WidgetTester tester, HomeAnswers a, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsController()),
        Provider<ApiClient>(
          create: (_) => ApiClient(
            authService: DemoAuthService(),
            httpClient: MockClient((request) async => request.url.path.contains('/places')
                ? http.Response(
                    jsonEncode({
                      'features': [
                        {
                          'type': 'Feature',
                          'geometry': {
                            'type': 'Point',
                            'coordinates': [21.23, 45.75],
                          },
                          'properties': {
                            'name': 'New street 2',
                            'formatted': 'New street 2, Timisoara, Romania',
                            'address_line1': 'New street 2',
                            'address_line2': 'Timisoara, Romania',
                            'street': 'New street',
                            'housenumber': '2',
                            'city': 'Timisoara',
                            'country': 'Romania',
                            'country_code': 'ro',
                            'countrycode': 'RO',
                            'lat': 45.75,
                            'lon': 21.23,
                            'osm_id': 1,
                            'osm_type': 'N',
                            'type': 'house',
                          },
                        },
                      ],
                    }),
                    200)
                : http.Response('{}', 404)),
          ),
        ),
      ],
      child: MaterialApp(
        theme: WeShapeTheme.light(),
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: AssessmentFlow(answers: a, countryCode: 'RO', onPickOnMap: () {}, onBackToMap: () {}),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> press(WidgetTester tester, String text) async {
    await Scrollable.ensureVisible(tester.element(find.text(text)), alignment: 0.3);
    await tester.pump();
    await tester.tap(find.text(text));
    await tester.pump(const Duration(milliseconds: 400));
  }

  final next = t.assessContinue;

  /// The answers marked as chosen.
  List<String> marked(WidgetTester tester) => [
        for (final x in [t.pinGood, t.pinWrong, t.pinRight, t.addressWrong])
          if (find.text(x).evaluate().isNotEmpty &&
              tester
                  .widgetList<Semantics>(find.ancestor(of: find.text(x), matching: find.byType(Semantics)))
                  .any((w) => w.properties.button == true && w.properties.selected == true))
            x,
      ];


  for (final (building, size) in [(true, const Size(1300, 900)), (true, const Size(420, 900)), (false, const Size(1300, 900))]) {
    testWidgets('the answers go one under another at ${size.width.round()} wide, ${building ? 'four' : 'three without a building'}; no details yet',
        (tester) async {
      await pump(tester, answers(building: building), size);
      expect(find.text(t.pinGood), building ? findsOneWidget : findsNothing);
      final at = [
        for (final x in [if (building) t.pinGood, t.pinWrong, t.pinRight, t.addressWrong]) tester.getTopLeft(find.text(x)),
      ];
      for (var i = 1; i < at.length; i++) {
        expect(at[i - 1].dy < at[i].dy, isTrue);
        expect(at[i].dx, at[0].dx);
      }
      expect(find.text(t.floorsLabel), findsNothing);
      expect(find.text(t.newOtherQ), findsNothing);
      // A laptop goes on with the answer itself, a phone with "Continue".
      expect(find.text(next), size.width < 700 ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('on a phone the answer under way stays alone, and Cancel brings back the others', (tester) async {
    final a = answers(building: true);
    await pump(tester, a, const Size(420, 900));
    await press(tester, t.pinWrong);
    // Written on the map, in sight without scrolling: under the question, over the buttons.
    final notice = tester.getRect(find.text(t.pinMoveHint));
    expect(notice.top, greaterThan(tester.getRect(find.text(t.pinWrongDo)).bottom));
    expect(notice.bottom, lessThan(tester.getRect(find.text(next)).top));
    expect(notice.left >= 0 && notice.right <= 420, isTrue);
    expect(find.text(t.pinGood), findsNothing);
    await press(tester, t.cancel);
    expect(a.aroundChoosing, isFalse);
    expect(find.text(t.pinGood), findsOneWidget);
    await press(tester, t.addressWrong);
    expect(find.text(t.pinWrong), findsNothing);
    expect(find.text(t.searchAddress), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  // Wide enough for the square letters of the test font; still a phone for the app (under 700).
  for (final size in [const Size(1300, 1400), const Size(620, 900)]) {
    testWidgets('all is right, ${size.width.round()} wide: the next card has the details, and Back returns', (tester) async {
      final phone = size.width < 700;
      final a = answers(building: true);
      await pump(tester, a, size);
      if (phone) {
        await press(tester, next);
        expect(a.pinDone, isFalse, reason: 'an answer is needed first');
      }
      await press(tester, t.pinGood);
      if (phone) {
        expect(a.pinDone, isFalse);
        await press(tester, next);
      }
      await tester.pump(const Duration(seconds: 1));
      expect(a.pinDone, isTrue);
      expect(a.screen, 'newThing', reason: 'still the same step');
      expect(find.text(t.pinQ), findsNothing);
      expect(find.text(t.newOtherQ), findsOneWidget);

      await press(tester, t.back);
      await tester.pump(const Duration(seconds: 1));
      expect(a.screen, 'newThing');
      expect(find.text(t.pinQ), findsOneWidget);
      expect(find.text(t.newOtherQ), findsNothing);
      expect(marked(tester), [t.pinGood], reason: 'the answer is kept');
    });
  }

  testWidgets('a building drawn: the drawing on the first card, its floors on the next', (tester) async {
    final a = answers(building: false);
    await pump(tester, a, const Size(980, 1600));
    await press(tester, t.pinRight);
    expect(a.drawingHome, isTrue);
    a.update((x) => x.setDrawnHome([
          [lat, lon],
          [lat, lon + 0.0002],
          [lat + 0.0001, lon + 0.0002],
          [lat + 0.0001, lon],
        ]));
    await tester.pump();
    expect(find.byKey(const ValueKey('home-floors')), findsNothing);
    await press(tester, t.newDrawDone);
    await tester.pump(const Duration(seconds: 1));
    expect(a.pinDone, isTrue);
    expect(find.byKey(const ValueKey('home-floors')), findsOneWidget);

    await press(tester, t.back);
    await tester.pump(const Duration(seconds: 1));
    expect(marked(tester), [t.pinRight]);
    expect(find.text(t.pinGood), findsNothing, reason: 'the map has no building here');
    await press(tester, t.pinRight);
    await tester.pump(const Duration(seconds: 1));
    expect(a.pinDone, isTrue, reason: 'the drawn one is kept');

    await press(tester, t.gardenDrawAgain);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(t.pinQ), findsOneWidget, reason: 'drawing again is on the first card');
  });

  testWidgets('another answer takes the drawing off the map; "I\'ll draw it" or Cancel brings it back', (tester) async {
    final a = answers(building: true);
    await pump(tester, a, const Size(980, 1600));
    Future<void> comeBack() async {
      await tester.pump(const Duration(seconds: 1));
      await press(tester, t.back);
      await tester.pump(const Duration(seconds: 1));
    }

    await press(tester, t.pinRight);
    // Over the map's building, which is then taken off.
    a.update((x) => x.setDrawnHome([
          [lat, lon],
          [lat, lon + 0.0002],
          [lat + 0.0002, lon + 0.0002],
          [lat + 0.0002, lon],
        ]));
    a.update((x) => x.setAroundGone('b0', true));
    await tester.pump();
    await press(tester, t.newDrawDone);
    await comeBack();
    expect(a.drawnHome, isNotNull);
    expect(marked(tester), [t.pinRight]);

    // Everything is right: the map's building is theirs, the drawing is gone, nothing is taken off.
    await press(tester, t.pinGood);
    expect(a.drawnHome, isNull);
    expect(a.mainBuilding!['id'], 'b0');
    expect(a.mainBuilding!['gone'], isNull);
    await comeBack();
    expect(a.drawnHome, isNull);
    expect(marked(tester), [t.pinGood]);

    // Drawing again: the same drawing is back.
    await press(tester, t.pinRight);
    expect(a.drawnHome, isNotNull);
    await comeBack();
    expect(marked(tester), [t.pinRight]);

    // Moving the pin or typing the address: off the map, and Cancel brings it back.
    for (final answer in [t.pinWrong, t.addressWrong]) {
      await press(tester, answer);
      expect(a.drawnHome, isNull, reason: answer);
      expect(marked(tester), [answer]);
      await press(tester, t.cancel);
      expect(a.drawnHome, isNotNull, reason: answer);
      expect(marked(tester), [t.pinRight]);
      expect(a.drawnHomeCovers, isEmpty, reason: 'what was taken off under it stays off');
    }

    // Moved for good: the drawing does not come back.
    await press(tester, t.pinWrong);
    a.update((x) => x.makeMine('b0'));
    await tester.pump();
    expect(a.drawnHome, isNull);
    expect(marked(tester), [t.pinGood]);
    await press(tester, t.pinRight);
    expect(a.drawingHome, isTrue, reason: 'a new drawing');
    await tester.pump(const Duration(seconds: 1));
  });

  test('their building tapped on the map is confirmed; a spot without one asks again', () {
    final a = answers(building: true);
    a.update((x) {
      x.aroundChoosing = true;
      x.makeMine('b0');
    });
    expect(a.pinGood, isTrue);
    a.update((x) => x.setPinDone(true));
    expect(a.pinDone, isTrue);
    a.update((x) => x.choosePlaceAt(lat + 0.001, lon));
    expect(a.pinDone, isFalse);
    expect(a.pinGood, isFalse);
  });

  for (final size in [const Size(1300, 900), const Size(620, 900)]) {
    testWidgets('drawing is "coming soon", ${size.width.round()} wide: shown, but it cannot be pressed', (tester) async {
      AssessmentFlow.drawingSoon = true;
      final a = answers(building: true);
      await pump(tester, a, size);
      expect(find.text(t.homeNotOnMap), findsOneWidget);
      expect(find.text(t.comingSoon.toUpperCase()), findsOneWidget);
      await press(tester, t.pinRight);
      expect(a.drawingHome, isFalse);
      expect(a.pinDone, isFalse);
      expect(marked(tester), isEmpty);
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('a building drawn before drawing was "coming soon" stays theirs', (tester) async {
    AssessmentFlow.drawingSoon = true;
    final a = answers(building: false);
    a.update((x) => x.setDrawnHome([
          [lat, lon],
          [lat, lon + 0.0002],
          [lat + 0.0001, lon + 0.0002],
          [lat + 0.0001, lon],
        ]));
    await pump(tester, a, const Size(980, 1600));
    await press(tester, t.pinGood);
    await tester.pump(const Duration(seconds: 1));
    expect(a.pinDone, isTrue);
    expect(a.drawnHome, isNotNull);
  });

  testWidgets('each answer opens its own way on, and puts the others away', (tester) async {
    final a = answers(building: false);
    await pump(tester, a, const Size(1300, 900));

    await press(tester, t.pinWrong);
    expect(a.aroundChoosing, isTrue);
    expect(marked(tester), [t.pinWrong]);
    expect(find.text(t.pinMoveHint), findsOneWidget);

    await press(tester, t.pinRight);
    expect(a.aroundChoosing, isFalse);
    expect(a.drawingHome, isTrue);
    expect(marked(tester), [t.pinRight]);
    expect(find.text(t.pinMoveHint), findsNothing);

    await press(tester, t.addressWrong);
    expect(a.drawingHome, isFalse);
    expect(marked(tester), [t.addressWrong]);
    expect(find.text(t.searchAddress), findsOneWidget);

    await press(tester, t.pinWrong);
    expect(find.text(t.searchAddress), findsNothing);
    expect(a.aroundChoosing, isTrue);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a new address moves the pin there and stays on the step; the other answers are kept', (tester) async {
    final a = answers(building: true);
    await pump(tester, a, const Size(1300, 900));
    await press(tester, t.addressWrong);
    await tester.enterText(find.widgetWithText(TextField, t.searchAddress), 'New street 2');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.widgetWithText(ListTile, 'New street 2'));
    await tester.pump(const Duration(seconds: 1));
    expect(a.place!.lat, closeTo(45.75, 1e-6));
    expect(a.place!.lon, closeTo(21.23, 1e-6));
    expect(a.place!.title, contains('New street'));
    expect(a.screen, 'newThing');
    expect(a.uses, {Use.heating});
    expect(a.people, 4);
    expect(find.text(t.searchAddress), findsNothing);
  });

  test('what was marked or drawn around the old address goes with it, what is near the new one stays', () {
    final a = answers(building: false);
    a.update((x) {
      x.newThing = true;
      x.addThing(lat: lat, lon: lon);
    });
    a.update((x) => x.addThing(lat: lat + 0.02, lon: lon));
    a.update((x) {
      x.startDrawingHome();
      x.setDrawnHome([
        [lat, lon],
        [lat, lon + 0.0002],
        [lat + 0.0001, lon + 0.0002],
        [lat + 0.0001, lon],
      ]);
      x.endDrawingHome();
    });
    expect(a.things, hasLength(2));
    expect(a.drawnHome, isNotNull);
    a.update((x) => x.setNewAddress(const AssessmentPlace(lat: lat + 0.02, lon: lon, title: 'New', country: 'RO')));
    expect(a.things, hasLength(1));
    expect(a.things.single['newLat'], closeTo(lat + 0.02, 1e-9));
    expect(a.drawnHome, isNull);
    expect(a.place!.title, 'New');
    expect(a.uses, {Use.heating});
  });
}
