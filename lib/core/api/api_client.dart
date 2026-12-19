import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../auth/auth_service.dart';
import '../config/app_config.dart';
import '../models/bio.dart';
import '../models/building.dart';
import '../models/geo.dart';
import '../models/hydro.dart';
import '../models/solar.dart';
import '../models/user_profile.dart';
import '../models/wind.dart';
import 'api_exception.dart';
import 'installers.dart';
import 'submitted_assessment.dart';

/// Thin REST client for weshape-backend.
///
/// Attaches the current ID token to every call and retries once with a
/// refreshed token on 401, which covers a token expiring while the app is open.
class ApiClient {
  ApiClient({required AuthService authService, http.Client? httpClient, String? baseUrl})
      : _auth = authService,
        _http = httpClient ?? http.Client(),
        _baseUrl = (baseUrl ?? AppConfig.apiBaseUrl).replaceAll(RegExp(r'/+$'), '');

  final AuthService _auth;
  final http.Client _http;
  final String _baseUrl;

  /// Until the server has answered once it may still be booting, so calls get
  /// the cold-start budget instead of the normal one.
  bool _serverHasAnswered = false;

  Duration get _timeout => _serverHasAnswered ? AppConfig.requestTimeout : AppConfig.coldStartTimeout;

  Future<UserProfile> me() async =>
      UserProfile.fromJson(await _send('GET', '/api/v1/users/me') as Map<String, dynamic>);

  Future<UserProfile> completeProfile(ProfileDraft draft) async => UserProfile.fromJson(
      await _send('PUT', '/api/v1/users/me', body: draft.toJson()) as Map<String, dynamic>);

  /// [unitSystem] 'METRIC' or 'US'; 'AUTO' clears a choice so the country's usual units apply.
  Future<UserProfile> updatePreferences({String? language, String? themeMode, String? unitSystem}) async =>
      UserProfile.fromJson(await _send('PUT', '/api/v1/users/me/preferences', body: <String, dynamic>{
        if (language != null) 'preferredLanguage': language,
        if (themeMode != null) 'themeMode': themeMode,
        if (unitSystem != null) 'unitSystem': unitSystem,
      }) as Map<String, dynamic>);

  /// Irradiation, PV output and optimum tilt for one place.
  Future<SolarPoint> solarPoint(double lat, double lon) async => SolarPoint.fromJson(
      await _send('GET', '/api/v1/solar/point?lat=${lat.toStringAsFixed(5)}&lon=${lon.toStringAsFixed(5)}')
          as Map<String, dynamic>);

  /// How the solar map layers are drawn and where they cover.
  Future<SolarLayers> solarLayers() async =>
      SolarLayers.fromJson(await _send('GET', '/api/v1/solar/layers') as Map<String, dynamic>);

  /// Mean wind speed by height and power density for one place.
  Future<WindPoint> windPoint(double lat, double lon) async => WindPoint.fromJson(
      await _send('GET', '/api/v1/wind/point?lat=${lat.toStringAsFixed(5)}&lon=${lon.toStringAsFixed(5)}')
          as Map<String, dynamic>);

  /// How the wind map layers are drawn and where their tiles are.
  Future<WindLayers> windLayers() async =>
      WindLayers.fromJson(await _send('GET', '/api/v1/wind/layers') as Map<String, dynamic>);

  /// The nearest river reach to a place: potential, available flow, head. With [zoom],
  /// only among the rivers the map draws at that zoom (the one the person clicked on).
  Future<HydroPoint> hydroPoint(double lat, double lon, {double? zoom}) async => HydroPoint.fromJson(await _send(
          'GET',
          '/api/v1/hydro/point?lat=${lat.toStringAsFixed(5)}&lon=${lon.toStringAsFixed(5)}'
              '${zoom == null ? '' : '&zoom=${zoom.toStringAsFixed(1)}'}')
      as Map<String, dynamic>);

  /// The building at a place (or the nearest within 20 m) and the buildings within 50 m of it.
  Future<BuildingsAt> buildingsAt(double lat, double lon) async => BuildingsAt.fromJson(
      await _send('GET', '/api/v1/buildings/at?lat=${lat.toStringAsFixed(6)}&lon=${lon.toStringAsFixed(6)}')
          as Map<String, dynamic>);

  /// Address search and place names (see Geocoder): GeoJSON features at /api/v1/places[path].
  Future<List<Map<String, dynamic>>> placeFeatures(String path, Map<String, String> params) async {
    final query = Uri(queryParameters: params).query;
    final j = await _send('GET', '/api/v1/places$path?$query') as Map<String, dynamic>;
    return [for (final f in j['features'] as List? ?? const []) f as Map<String, dynamic>];
  }

  /// Single trees within 50 m of a place: mapped ones (OpenStreetMap) and tree tops seen in the
  /// satellite-based canopy height map; with what the map must credit.
  Future<({List<MapTree> trees, String attribution})> treesNear(double lat, double lon) async {
    final j = await _send('GET', '/api/v1/trees/near?lat=${lat.toStringAsFixed(6)}&lon=${lon.toStringAsFixed(6)}')
        as Map<String, dynamic>;
    return (trees: MapTree.listFromJson(j), attribution: j['attribution'] as String? ?? '');
  }

  /// Ground temperature, heat flow and the estimated temperature at depth for one place.
  Future<GeoPoint> geoPoint(double lat, double lon) async => GeoPoint.fromJson(
      await _send('GET', '/api/v1/geo/point?lat=${lat.toStringAsFixed(5)}&lon=${lon.toStringAsFixed(5)}')
          as Map<String, dynamic>);

  /// Available biomass, crop and forest residues within 25 km and their energy for one place.
  Future<BioPoint> bioPoint(double lat, double lon) async => BioPoint.fromJson(
      await _send('GET', '/api/v1/bio/point?lat=${lat.toStringAsFixed(5)}&lon=${lon.toStringAsFixed(5)}')
          as Map<String, dynamic>);

  /// How the biomass map layers are drawn and where their tiles are.
  Future<BioLayers> bioLayers() async =>
      BioLayers.fromJson(await _send('GET', '/api/v1/bio/layers') as Map<String, dynamic>);

  /// How the geothermal map layers are drawn and where their tiles are.
  Future<GeoLayers> geoLayers() async =>
      GeoLayers.fromJson(await _send('GET', '/api/v1/geo/layers') as Map<String, dynamic>);

  /// How the river map layers are drawn and where their tiles are.
  Future<HydroLayers> hydroLayers() async =>
      HydroLayers.fromJson(await _send('GET', '/api/v1/hydro/layers') as Map<String, dynamic>);

  /// After a failed email sign-in: whether this address signs in with Google only. Any failure
  /// (no network, limit reached) counts as "no", so the usual message shows.
  /// Sends a finished assessment; the backend checks it, keeps it and gives it its report number.
  Future<SubmittedAssessment> submitAssessment(Map<String, dynamic> body) async => SubmittedAssessment.fromJson(
      await _send('POST', '/api/v1/assessments', body: body) as Map<String, dynamic>);

  /// One page of the person's kept assessments, newest first, 20 at most (GET /api/v1/assessments). With [query],
  /// only those whose report number or name holds it; the server searches all of them, not only this page.
  Future<AssessmentPage> assessments({int page = 0, String query = ''}) async {
    final q = query.trim();
    final path = Uri(path: '/api/v1/assessments', queryParameters: {
      if (page > 0) 'page': '$page',
      if (q.isNotEmpty) 'q': q,
    }).toString().replaceFirst(RegExp(r'\?$'), '');
    return AssessmentPage.fromJson(await _send('GET', path) as Map<String, dynamic>);
  }

  /// The installing companies in a country, narrowed by region and systems, alphabetical
  /// (GET /api/v1/installers).
  Future<InstallerList> installers({
    required String country,
    String? region,
    Set<InstallerSystem> systems = const {},
    String? language,
  }) async {
    final query = Uri(queryParameters: {
      'country': country,
      if (region != null) 'region': region,
      if (systems.isNotEmpty) 'system': [for (final s in systems) s.code],
      if (language != null) 'lang': language,
    }).query;
    return InstallerList.fromJson(await _send('GET', '/api/v1/installers?$query') as Map<String, dynamic>);
  }

  Future<bool> signInHint(String email) async {
    try {
      final r = await _send('POST', '/api/v1/auth/sign-in-hint', body: {'email': email.trim()});
      return r is Map && r['google'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Full address of a backend path, for things the map loads by itself (layer pictures).
  String urlOf(String path) => '$_baseUrl$path';

  /// Wakes the backend early (fire and forget) so it is up by the time the
  /// person has typed their password.
  Future<void> warmUp() async {
    try {
      await _http.get(Uri.parse('$_baseUrl/api/v1/ping')).timeout(AppConfig.coldStartTimeout);
      _serverHasAnswered = true;
    } catch (_) {
      // Only a head start; the real calls report their own errors.
    }
  }

  /// The PDF report of one of the person's own kept assessments
  /// (GET /api/v1/assessments/{number}/report.pdf). Making it can take a while, so it gets the
  /// cold-start budget.
  Future<Uint8List> reportPdf(String reportNumber) async {
    final response = await _raw('GET', '/api/v1/assessments/${Uri.encodeComponent(reportNumber)}/report.pdf?today=${_today()}',
        accept: 'application/pdf', timeout: AppConfig.coldStartTimeout);
    return response.bodyBytes;
  }

  /// Gives a kept assessment the person's own name (at most 60 characters), or takes it away when blank
  /// (PUT /api/v1/assessments/{number}/name).
  /// Only whether it worked matters: the list is loaded again afterwards, so the answer is not read.
  Future<void> renameAssessment(String reportNumber, String name) async {
    await _raw('PUT', '/api/v1/assessments/${Uri.encodeComponent(reportNumber)}/name', body: <String, dynamic>{'name': name});
  }

  /// Makes the report of an updated (PREMIUM2) assessment again with today's data; the new one replaces
  /// the stored one (POST /api/v1/assessments/{number}/report/regenerate).
  Future<Uint8List> regenerateReport(String reportNumber) async {
    final response = await _raw('POST', '/api/v1/assessments/${Uri.encodeComponent(reportNumber)}/report/regenerate?today=${_today()}',
        accept: 'application/pdf', timeout: AppConfig.coldStartTimeout);
    return response.bodyBytes;
  }

  /// The person's own calendar day (yyyy-MM-dd): the backend dates a report by it, not by the UTC day, so a
  /// report made just after local midnight is not dated the day before (KAN-345, Gál Timea, 2026-12-19).
  static String _today([DateTime? now]) {
    final d = now ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
  }

  Future<dynamic> _send(String method, String path, {Map<String, dynamic>? body}) async {
    final response = await _raw(method, path, body: body);
    if (response.bodyBytes.isEmpty) return null;
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  /// One call with the ID token; a 401 is tried once more with a refreshed token. Returns only a
  /// successful response; anything else is thrown as an [ApiException].
  Future<http.Response> _raw(String method, String path,
      {Map<String, dynamic>? body, String accept = 'application/json', Duration? timeout, bool isRetry = false}) async {
    final token = await _auth.idToken(forceRefresh: isRetry);
    final request = http.Request(method, Uri.parse('$_baseUrl$path'))..headers['Accept'] = accept;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(timeout ?? _timeout));
      _serverHasAnswered = true;
    } catch (_) {
      // Socket errors, DNS failures, timeouts and CORS rejections all land here.
      throw const ApiException.network();
    }

    if (response.statusCode == 401 && !isRetry && token != null) {
      return _raw(method, path, body: body, accept: accept, timeout: timeout, isRetry: true);
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return response;
    throw _errorFrom(response);
  }

  ApiException _errorFrom(http.Response response) {
    String? message;
    var fieldErrors = const <String, String>{};
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        message = decoded['message'] as String?;
        final raw = decoded['fieldErrors'];
        if (raw is Map) fieldErrors = raw.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {
      // Not JSON; the status code alone will do.
    }
    return ApiException(statusCode: response.statusCode, serverMessage: message, fieldErrors: fieldErrors);
  }
}
