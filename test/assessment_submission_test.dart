import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:weshape_app/core/api/api_client.dart';
import 'package:weshape_app/core/api/api_exception.dart';
import 'package:weshape_app/core/auth/demo_auth_service.dart';
import 'package:weshape_app/core/report/report_file.dart';
import 'package:weshape_app/core/units/units.dart';
import 'package:weshape_app/features/assessment/home_answers.dart';
import 'package:weshape_app/features/assessment/submission.dart';

/// Sending a finished assessment (backend POST /api/v1/assessments; decided with Gál Timea, 2026-11-21).
void main() {
  HomeAnswers sample() => HomeAnswers()
    ..unitSystem = UnitSystem.metric
    ..audience = Audience.home
    ..place = const AssessmentPlace(lat: 46.7712, lon: 23.5897, title: 'Strada X 29', detail: 'Cluj-Napoca')
    ..priority = Priority.upfront;

  group('what is sent', () {
    test('the answers, with the language, country, units, currency and the person\'s own day', () {
      final a = sample();
      final body = submissionBody(
        answers: a,
        language: 'hu',
        country: 'ro',
        units: UnitSystem.us, // the profile now; the assessment keeps the units it was answered in
        now: DateTime(2026, 3, 7, 23, 50),
      );
      expect(body['language'], 'hu');
      expect(body['country'], 'RO');
      expect(body['unitSystem'], 'METRIC');
      expect(body['currency'], 'RON', reason: 'no currency picked: the country\'s');
      expect(body['madeOn'], '2026-03-07', reason: 'the local calendar day, two digits for month and day');
      expect(body['madeAt'], '2026-03-07T23:50:00', reason: 'the local wall-clock time, for the report number');
      expect(body['startedOn'], '2026-03-07', reason: 'not known: the same day');
      expect(body['address'], 'Strada X 29, Cluj-Napoca');
      expect(body['answers'], a.toJson());
      expect(jsonDecode(jsonEncode(body)), isA<Map<String, dynamic>>(), reason: 'it must go as JSON');
      a.dispose();
    });

    test('a currency picked in the questions wins; units not yet fixed take the profile\'s', () {
      final a = sample()
        ..currency = 'EUR'
        ..unitSystem = null;
      final body = submissionBody(answers: a, language: 'en', country: 'RO', units: UnitSystem.us, now: DateTime(2026));
      expect(body['currency'], 'EUR');
      expect(body['unitSystem'], 'US');
      a.dispose();
    });

    test('the day the answers were started is sent, and kept with the answers', () {
      final a = sample()..startedOn = DateTime(2026, 3, 1, 9);
      final body = submissionBody(answers: a, language: 'en', country: 'RO', units: UnitSystem.metric, now: DateTime(2026, 3, 7));
      expect(body['startedOn'], '2026-03-01');
      expect(HomeAnswers.fromJsonForTest(a.toJson()).startedOn, DateTime(2026, 3, 1, 9));
      a.dispose();
    });

    test('a place without a name sends an empty address', () {
      final a = sample()..place = const AssessmentPlace(lat: 1, lon: 2);
      expect(submissionBody(answers: a, language: 'en', country: 'DE', units: UnitSystem.metric, now: DateTime(2026))['address'], '');
      a.dispose();
    });
  });

  group('the call', () {
    test('posts the body and reads the report number and dates', () async {
      late http.Request sent;
      final api = ApiClient(
        authService: DemoAuthService(),
        baseUrl: 'http://api.test',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({'reportNumber': 'WSE-2026-11-00417', 'madeOn': '2026-11-14', 'validUntil': '2027-10-31'}),
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final saved = await api.submitAssessment({'language': 'en', 'answers': <String, dynamic>{}});
      expect(sent.method, 'POST');
      expect(sent.url.toString(), 'http://api.test/api/v1/assessments');
      expect(jsonDecode(sent.body), {'language': 'en', 'answers': <String, dynamic>{}});
      expect(saved.reportNumber, 'WSE-2026-11-00417');
      expect(saved.madeOn, DateTime(2026, 11, 14));
      expect(saved.validUntil, DateTime(2027, 10, 31));
    });

    test('the report: the PDF of a kept assessment, asked for as PDF', () async {
      late http.Request sent;
      final pdf = utf8.encode('%PDF-1.7 test');
      final api = ApiClient(
        authService: DemoAuthService(),
        baseUrl: 'http://api.test',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response.bytes(pdf, 200, headers: {'content-type': 'application/pdf'});
        }),
      );
      final bytes = await api.reportPdf('WSE-2026-11-00417');
      expect(sent.method, 'GET');
      expect(sent.url.path, '/api/v1/assessments/WSE-2026-11-00417/report.pdf');
      // The person's own day goes with it, so the report is dated by it (KAN-345).
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      expect(sent.url.queryParameters['today'], '${now.year}-${two(now.month)}-${two(now.day)}');
      expect(sent.headers['Accept'], 'application/pdf');
      expect(bytes, pdf);
    });

    test('the kept assessments, newest first, with their place', () async {
      late http.Request sent;
      final api = ApiClient(
        authService: DemoAuthService(),
        baseUrl: 'http://api.test',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'items': [
                {'reportNumber': 'WSE-2026-11-00002', 'madeOn': '2026-11-22', 'validUntil': '2027-10-31', 'address': 'Amsterdam'},
                {'reportNumber': 'WSE-2026-11-00001', 'madeOn': '2026-11-14', 'validUntil': '2027-10-31'},
              ],
              'total': 2,
              'page': 0,
              'pageSize': 20,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final page = await api.assessments();
      final list = page.items;
      expect(sent.method, 'GET');
      expect(sent.url.toString(), 'http://api.test/api/v1/assessments');
      expect(page.total, 2);
      expect(page.pages, 1, reason: 'no pages to switch between up to 20');
      expect(list.map((a) => a.reportNumber), ['WSE-2026-11-00002', 'WSE-2026-11-00001']);
      expect(list.first.address, 'Amsterdam');
      expect(list.last.address, '');
      expect(reportFileName(list.first.reportNumber), 'WSE-2026-11-00002.pdf', reason: 'saved under its report number');
    });

    test('a later page and the search are asked of the server', () async {
      late http.Request sent;
      final api = ApiClient(
        authService: DemoAuthService(),
        baseUrl: 'http://api.test',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(jsonEncode({'items': [], 'total': 41, 'page': 2, 'pageSize': 20}), 200,
              headers: {'content-type': 'application/json'});
        }),
      );
      final page = await api.assessments(page: 2, query: ' apa farm ');
      expect(sent.url.path, '/api/v1/assessments');
      expect(sent.url.queryParameters, {'page': '2', 'q': 'apa farm'});
      expect(page.pages, 3, reason: '41 assessments, 20 on a page');
    });

    test('someone else\'s report is not found', () async {
      final api = ApiClient(
        authService: DemoAuthService(),
        baseUrl: 'http://api.test',
        httpClient: MockClient((_) async => http.Response(jsonEncode({'message': 'No assessment'}), 404)),
      );
      await expectLater(api.reportPdf('WSE-2026-11-00001'),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 404)));
    });

    test('a refused assessment comes back as an error with the faults', () async {
      final api = ApiClient(
        authService: DemoAuthService(),
        baseUrl: 'http://api.test',
        httpClient: MockClient((_) async => http.Response(
              jsonEncode({'message': 'The assessment is not complete', 'fieldErrors': {'answers.priority': 'missing'}}),
              400,
            )),
      );
      await expectLater(
        api.submitAssessment({}),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'status', 400)
            .having((e) => e.fieldErrors['answers.priority'], 'fault', 'missing')),
      );
    });
  });
}
