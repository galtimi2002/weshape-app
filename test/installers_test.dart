import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:weshape_app/core/api/api_client.dart';
import 'package:weshape_app/core/api/installers.dart';
import 'package:weshape_app/core/auth/demo_auth_service.dart';
import 'package:weshape_app/core/i18n/app_localizations.dart';
import 'package:weshape_app/core/theme/weshape_theme.dart';
import 'package:weshape_app/features/installers/installers_page.dart';

/// The installers page (Gál Timea, 2026-11-30): the person's country first, then region and categories
/// narrow it, always alphabetical (the backend sorts); website and a phone number to copy, nothing sent.
const _two = {
  'country': 'RO',
  'regionType': 'county',
  'regions': [
    {'code': 'RO-AB', 'name': 'Alba'},
    {'code': 'RO-CJ', 'name': 'Cluj'},
    {'code': 'RO-TM', 'name': 'Timiș'},
  ],
  'companies': [
    {
      'id': 'aer-cald',
      'name': 'Aer Cald',
      'regions': <Object>[],
      'systems': ['AIR_HEAT_PUMP'],
      'website': 'https://www.aercald.ro/',
    },
    {
      'id': 'solarnord',
      'name': 'SolarNord SRL',
      'regions': [
        {'code': 'RO-AB', 'name': 'Alba'},
        {'code': 'RO-CJ', 'name': 'Cluj'},
      ],
      'systems': ['ROOFTOP_PV', 'BATTERY'],
      'phone': '+40 264 123 456',
      'about': 'Solar panels since 2015.',
    },
  ],
};

void main() {
  late List<Uri> asked;
  late Map<String, dynamic> answer;

  ApiClient api() => ApiClient(
        authService: DemoAuthService(),
        baseUrl: 'http://api.test',
        httpClient: MockClient((request) async {
          asked.add(request.url);
          return http.Response(jsonEncode(answer), 200, headers: {'content-type': 'application/json; charset=utf-8'});
        }),
      );

  Widget page({Brightness brightness = Brightness.light}) => Provider<ApiClient>.value(
        value: api(),
        child: MaterialApp(
          theme: brightness == Brightness.light ? WeShapeTheme.light() : WeShapeTheme.dark(),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: InstallersPage(countryCode: 'ro')),
        ),
      );

  setUp(() {
    WeShapeTheme.useGoogleFonts = false;
    asked = [];
    answer = _two;
  });

  group('the call', () {
    test('asks for the country, region, systems and language, and reads the answer', () async {
      final list = await api().installers(
        country: 'RO',
        region: 'RO-CJ',
        systems: {InstallerSystem.rooftopPv, InstallerSystem.battery},
        language: 'hu',
      );
      final url = asked.single;
      expect(url.path, '/api/v1/installers');
      expect(url.queryParametersAll['country'], ['RO']);
      expect(url.queryParametersAll['region'], ['RO-CJ']);
      expect(url.queryParametersAll['system'], ['ROOFTOP_PV', 'BATTERY']);
      expect(url.queryParametersAll['lang'], ['hu']);
      expect(list.regionType, RegionType.county);
      expect(list.regions, const [Region('RO-AB', 'Alba'), Region('RO-CJ', 'Cluj'), Region('RO-TM', 'Timiș')]);
      expect(list.companies[1].regions, const [Region('RO-AB', 'Alba'), Region('RO-CJ', 'Cluj')]);
      expect(list.companies.map((c) => c.name), ['Aer Cald', 'SolarNord SRL']);
      expect(list.companies[1].systems, [InstallerSystem.rooftopPv, InstallerSystem.battery]);
      expect(list.companies[0].regions, isEmpty);
    });

    test('only the country when nothing else is set', () async {
      await api().installers(country: 'RO');
      expect(asked.single.queryParametersAll.keys, ['country']);
    });

    test('a system the app does not know yet is skipped, not a crash', () {
      final c = Installer.fromJson({
        'id': 'x',
        'name': 'X',
        'systems': ['ROOFTOP_PV', 'FUSION'],
      });
      expect(c.systems, [InstallerSystem.rooftopPv]);
    });

    test('every kind of region has a name in every language; an unknown kind reads as region', () {
      AppLocalizations.byLanguageCode.forEach((code, t) {
        for (final r in RegionType.values) {
          expect(r.label(t).trim(), isNotEmpty, reason: '$code ${r.name}');
        }
      });
      expect(RegionType.fromCode('voivodeship'), RegionType.region);
      expect(RegionType.fromCode(null), isNull);
      expect(RegionType.fromCode('land')!.label(AppLocalizations.byLanguageCode['hu']!), 'Tartomány');
      expect(RegionType.fromCode('state')!.label(AppLocalizations.byLanguageCode['hu']!), 'Állam');
      expect(RegionType.fromCode('county')!.label(AppLocalizations.byLanguageCode['hu']!), 'Megye');
    });

    test('every system has its own name in every language', () {
      AppLocalizations.byLanguageCode.forEach((code, t) {
        final names = {for (final s in InstallerSystem.values) s.label(t)};
        expect(names, hasLength(InstallerSystem.values.length), reason: code);
      });
    });
  });

  group('the page', () {
    testWidgets('at first only the country: every company in it, and how many', (tester) async {
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(asked.single.queryParametersAll.keys, containsAll(['country', 'lang']));
      expect(asked.single.queryParameters['country'], 'RO');
      expect(asked.single.queryParameters.containsKey('region'), isFalse);
      expect(asked.single.queryParameters.containsKey('system'), isFalse);
      expect(find.text('Results: 2'), findsOneWidget);
      expect(find.text('Aer Cald'), findsOneWidget);
      expect(find.text('SolarNord SRL'), findsOneWidget);
      expect(find.text('Whole country'), findsOneWidget, reason: 'a company with no regions works in the whole country');
      expect(find.text('Alba, Cluj'), findsOneWidget);
      expect(find.text('aercald.ro'), findsOneWidget, reason: 'the website shows as its plain address');
    });

    testWidgets('Call shows the number to copy; nothing is sent anywhere', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('+40 264 123 456'), findsNothing);
      await tester.ensureVisible(find.text('Call'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Call'));
      await tester.pumpAndSettle();
      expect(find.text('+40 264 123 456'), findsOneWidget);
      await tester.ensureVisible(find.text('Copy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copied, '+40 264 123 456');
      expect(find.text('Copied'), findsOneWidget);
      expect(asked, hasLength(1), reason: 'only the list was asked for');
    });

    testWidgets('a category narrows the list: asked for again with that system', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('system-AIR_HEAT_PUMP')));
      await tester.pumpAndSettle();
      expect(asked.last.queryParametersAll['system'], ['AIR_HEAT_PUMP']);
      await tester.tap(find.byKey(const ValueKey('system-AIR_HEAT_PUMP')));
      await tester.pumpAndSettle();
      expect(asked.last.queryParameters.containsKey('system'), isFalse, reason: 'ticked off again: every company');
    });

    testWidgets('a region narrows the list; every region of the country is offered', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('County'), findsWidgets, reason: 'Romania\'s regions are counties, and the field says so');
      await tester.tap(find.byKey(const ValueKey('region')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('region-item-RO-TM')), findsOneWidget,
          reason: 'a county with no company of its own is offered too');
      expect(tester.getTopLeft(find.byKey(const ValueKey('region-item-all'))).dy,
          greaterThan(tester.getBottomLeft(find.byKey(const ValueKey('region'))).dy),
          reason: 'the list opens downward, under the field');
      expect(tester.getSize(find.byKey(const ValueKey('region-item-all'))).width,
          moreOrLessEquals(tester.getSize(find.byKey(const ValueKey('region'))).width, epsilon: 2),
          reason: 'the list as wide as the field');
      await tester.tap(find.byKey(const ValueKey('region-item-RO-CJ')));
      await tester.pumpAndSettle();
      expect(asked.last.queryParameters['region'], 'RO-CJ', reason: 'asked for by its code');
      expect(find.byKey(const ValueKey('region-item-RO-TM')), findsNothing, reason: 'closed after picking');
      expect(find.text('Cluj'), findsOneWidget, reason: 'the field shows the county picked');
    });

    testWidgets('the region field itself is the search, without accents; the first row clears the choice',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('region')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('region-search')), 'timis');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('region-item-RO-TM')), findsOneWidget);
      expect(find.byKey(const ValueKey('region-item-RO-CJ')), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('region-search')), 'xyz');
      await tester.pumpAndSettle();
      expect(find.text('No matches'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('region-search')), '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('region-item-RO-TM')));
      await tester.pumpAndSettle();
      expect(asked.last.queryParameters['region'], 'RO-TM');
      await tester.tap(find.byKey(const ValueKey('region')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('region-item-all')));
      await tester.pumpAndSettle();
      expect(asked.last.queryParameters.containsKey('region'), isFalse, reason: 'every county again');
    });

    testWidgets('the country list opens downward and can be searched too; a tap outside closes it', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('country')));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(ListView)).dy,
          greaterThan(tester.getBottomLeft(find.byKey(const ValueKey('country'))).dy));
      await tester.tapAt(const Offset(1100, 900));
      await tester.pumpAndSettle();
      expect(find.byType(ListView), findsNothing, reason: 'a tap outside closes it');
      await tester.tap(find.byKey(const ValueKey('country')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('country-search')), 'hungary');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('country-item-HU')), findsOneWidget);
      expect(find.byKey(const ValueKey('country-item-RO')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('country-item-HU')));
      await tester.pumpAndSettle();
      expect(asked.last.queryParameters['country'], 'HU');
    });

    testWidgets('the field is named after the country\'s regions; a country with none has no region field',
        (tester) async {
      answer = {
        'country': 'RO',
        'regionType': 'state',
        'regions': [
          {'code': 'US-CA', 'name': 'California'},
        ],
        'companies': <Object>[],
      };
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('State'), findsWidgets);
      answer = {'country': 'RO', 'regions': <Object>[], 'companies': <Object>[]};
      await tester.tap(find.byKey(const ValueKey('system-BIOGAS')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('region')), findsNothing);
    });

    testWidgets('on a phone the categories stand in two columns, ticked as on a computer', (tester) async {
      tester.view.physicalSize = const Size(380, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      final first = tester.getTopLeft(find.byKey(const ValueKey('system-ROOFTOP_PV')));
      final second = tester.getTopLeft(find.byKey(const ValueKey('system-PLUG_IN_PV')));
      final third = tester.getTopLeft(find.byKey(const ValueKey('system-BATTERY')));
      expect(second.dy, first.dy, reason: 'two on a row');
      expect(third.dx, first.dx, reason: 'the third starts the next row, under the first');
      await tester.tap(find.byKey(const ValueKey('system-ROOFTOP_PV')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('system-BATTERY')));
      await tester.pumpAndSettle();
      expect(asked.last.queryParametersAll['system'], ['ROOFTOP_PV', 'BATTERY']);
    });

    testWidgets('no company in the country, and none for the filters, say so differently', (tester) async {
      answer = {'country': 'RO', 'regions': <Object>[], 'companies': <Object>[]};
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page());
      await tester.pumpAndSettle();
      expect(find.text('Results: 0'), findsOneWidget);
      expect(find.text('No installer in this country is on our list yet.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('system-BIOGAS')));
      await tester.pumpAndSettle();
      expect(find.text('No company matches these filters.'), findsOneWidget);
    });

    for (final b in Brightness.values) {
      testWidgets('a thin green frame round each company (${b.name})', (tester) async {
        await tester.pumpWidget(page(brightness: b));
        await tester.pumpAndSettle();
        final box = tester.widget<Container>(find.byKey(const ValueKey('installer-solarnord')));
        final border = (box.decoration! as BoxDecoration).border! as Border;
        expect(border.top.color, b == Brightness.light ? installerFrameLight : installerFrameDark);
        expect(border.top.width, 1);
      });
    }
  });
}
