import 'dart:math' as math;

import '../../../core/api/api_client.dart';

/// A place found by the address search.
class Place {
  const Place(
      {required this.title, required this.detail, required this.lat, required this.lon, this.countryCode, this.number});

  /// What the person would call it: "Strada Memorandumului 12" or "Cluj-Napoca".
  final String title;

  /// Where it is: "Cluj-Napoca, Romania".
  final String detail;
  final double lat;
  final double lon;

  /// ISO 3166-1 alpha-2, upper case, when known.
  final String? countryCode;

  /// Its house number, when the map knows one (else the place is a street or a settlement).
  final String? number;

  /// Title and detail together, without repeating the same name.
  String get fullName => detail.isEmpty ? title : '$title, $detail';
}

/// Address search and place names (OpenStreetMap data), asked of our backend, which asks
/// Geoapify: its free plan allows commercial use (Gál Timea, 2026-11-29). The answers keep the shape
/// read below, so the provider can change on the backend alone.
class Geocoder {
  Geocoder(this._api);

  final ApiClient _api;

  /// Matches for [query], places in [countryCode] first, at most [limit].
  /// [near] is a (lat, lon) the results should lean towards.
  Future<List<Place>> search(
    String query, {
    String? countryCode,
    (double, double)? near,
    String language = 'en',
    int limit = 5,
  }) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final features = await _get('/search', {
      'q': q,
      'lang': language,
      if (near != null) 'lat': near.$1.toStringAsFixed(4),
      if (near != null) 'lon': near.$2.toStringAsFixed(4),
    });
    final places = features.map(_place).whereType<Place>().toList();
    final code = countryCode?.toUpperCase();
    if (code != null) {
      // Stable sort: the person's own country first, the search's order otherwise.
      final mine = places.where((p) => p.countryCode == code);
      final others = places.where((p) => p.countryCode != code);
      return [...mine, ...others].take(limit).toList();
    }
    return places.take(limit).toList();
  }

  /// The name of what is at a point, or null when nothing useful is there.
  Future<Place?> reverse(double lat, double lon, {String language = 'en'}) async {
    final features = await _get('/reverse', {
      'lat': lat.toStringAsFixed(5),
      'lon': lon.toStringAsFixed(5),
      'lang': language,
    });
    // The answer is the nearest named thing, which can be a church far off, or a
    // stream or road whose box covers half the valley. A name is used only when the point
    // is on that thing (or right by it); otherwise the place is named after the nearest
    // village or town.
    for (final feature in features) {
      final props = feature['properties'] as Map<String, dynamic>? ?? const {};
      if (const {'waterway', 'natural', 'landuse', 'boundary', 'place'}.contains(props['osm_key'])) continue;
      if (_isAt(feature, lat, lon)) return _place(feature);
    }
    final near = await _settlements(lat, lon, language);
    if (near.isEmpty) return null;
    final place = _place(near.first);
    if (place == null) return null;
    return Place(title: place.title, detail: place.detail, lat: lat, lon: lon, countryCode: place.countryCode);
  }

  /// The village, town or city at a point.
  Future<List<Map<String, dynamic>>> _settlements(double lat, double lon, String language) => _get('/reverse', {
        'lat': lat.toStringAsFixed(5),
        'lon': lon.toStringAsFixed(5),
        'lang': language,
        'settlement': 'true',
      });

  /// Within about 40 m of the feature: inside its box when that is small (a building, a
  /// short street), otherwise near its point.
  static bool _isAt(Map<String, dynamic> feature, double lat, double lon) {
    const metres = 40.0;
    const dLat = metres / 111195;
    final dLon = dLat / math.max(0.05, math.cos(lat * math.pi / 180));
    final extent = (feature['properties'] as Map<String, dynamic>?)?['extent'];
    if (extent is List && extent.length == 4) {
      // The extent is [minLon, maxLat, maxLon, minLat].
      final e = [for (final v in extent) (v as num).toDouble()];
      final small = (e[1] - e[3]) < 8 * dLat && (e[2] - e[0]) < 8 * dLon;
      if (small) return lon >= e[0] - dLon && lon <= e[2] + dLon && lat >= e[3] - dLat && lat <= e[1] + dLat;
    }
    final coords = (feature['geometry'] as Map<String, dynamic>?)?['coordinates'];
    if (coords is! List || coords.length < 2) return false;
    return ((coords[1] as num).toDouble() - lat).abs() <= dLat && ((coords[0] as num).toDouble() - lon).abs() <= dLon;
  }

  /// A country's extent as west, south, east, north, looked up by name.
  Future<List<double>?> countryBounds(String countryName) async {
    final features = await _get('/country', {'name': countryName});
    if (features.isEmpty) return null;
    final extent = (features.first['properties'] as Map<String, dynamic>?)?['extent'];
    if (extent is! List || extent.length != 4) return null;
    // The extent is [minLon, maxLat, maxLon, minLat].
    final e = [for (final v in extent) (v as num).toDouble()];
    return [e[0], e[3], e[2], e[1]];
  }

  Future<List<Map<String, dynamic>>> _get(String path, Map<String, String> params) =>
      _api.placeFeatures(path, params);

  static Place? _place(Map<String, dynamic> feature) {
    final coords = (feature['geometry'] as Map<String, dynamic>?)?['coordinates'];
    final props = feature['properties'] as Map<String, dynamic>? ?? const {};
    if (coords is! List || coords.length < 2) return null;
    String? s(String key) {
      final v = props[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    final street = s('street');
    final number = s('housenumber');
    final name = s('name');
    // A village that belongs to a commune comes as the district, the commune as the city
    // (Sfăraș in Almașu): the village is where the place is, so it goes first.
    final village = s('district');
    final city = s('city') ?? s('town') ?? s('village');
    final region = s('county') ?? s('state');
    final country = s('country');

    final title =
        name ?? (street != null ? [street, if (number != null) number].join(' ') : null) ?? village ?? city ?? region;
    if (title == null) return null;
    final detail = <String>[];
    for (final part in [
      if (name != null && street != null) [street, if (number != null) number].join(' '),
      village,
      city,
      region,
      country,
    ]) {
      if (part != null && part != title && !detail.contains(part)) detail.add(part);
    }
    // Keep it short: the nearest levels and the country.
    final short = detail.length > 3 ? [detail[0], detail[1], detail.last] : detail;
    return Place(
      title: title,
      detail: short.join(', '),
      lat: (coords[1] as num).toDouble(),
      lon: (coords[0] as num).toDouble(),
      countryCode: s('countrycode')?.toUpperCase(),
      number: number,
    );
  }
}
