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

/// KAN-347 (Gál Timea, 2026-12-28, sketch 6): "Is the pin in the right place?" with three answers, always
/// there in the step over the map: move the pin, draw the building, type the address again.
void main() {
  const lat = 46.77, lon = 23.6;
  final t = AppLocalizations.byLanguageCode['en']!;

  setUp(() => WeShapeTheme.useGoogleFonts = false);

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

  for (final building in [true, false]) {
    testWidgets('the three answers show ${building ? 'with a building at the pin' : 'with nothing around the pin'}', (tester) async {
      await pump(tester, answers(building: building), const Size(1300, 900));
      for (final text in [t.pinQ, t.pinWrong, t.pinRight, t.homeNotOnMap, t.addressWrong]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      final x = [for (final text in [t.pinWrong, t.pinRight, t.addressWrong]) tester.getTopLeft(find.text(text)).dx];
      expect(x[0] < x[1] && x[1] < x[2], isTrue, reason: 'side by side on a laptop');
    });
  }

  testWidgets('on a phone they go one under another', (tester) async {
    await pump(tester, answers(building: false), const Size(420, 900));
    final at = [for (final text in [t.pinWrong, t.pinRight, t.addressWrong]) tester.getTopLeft(find.text(text))];
    expect(at[0].dy < at[1].dy && at[1].dy < at[2].dy, isTrue);
    expect(at[0].dx, at[2].dx);
  });

  testWidgets('each answer opens its own way on, and puts the others away', (tester) async {
    final a = answers(building: false);
    await pump(tester, a, const Size(1300, 900));

    await press(tester, t.pinWrong);
    expect(a.aroundChoosing, isTrue);
    expect(find.text(t.pinMoveHint), findsOneWidget);

    await press(tester, t.pinRight);
    expect(a.aroundChoosing, isFalse);
    expect(a.drawingHome, isTrue);
    expect(find.text(t.pinMoveHint), findsNothing);

    await press(tester, t.addressWrong);
    expect(a.drawingHome, isFalse);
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
