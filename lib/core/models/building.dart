import 'dart:convert';
import 'dart:math' as math;

/// One straight wall of a building and the compass bearing it faces (0 north, 90 east).
class Wall {
  const Wall(this.lengthM, this.facingDeg);

  final double lengthM;
  final double facingDeg;

  Map<String, Object?> toJson() => {'lengthM': lengthM, 'facingDeg': facingDeg};

  factory Wall.fromJson(Map<String, dynamic> j) =>
      Wall((j['lengthM'] as num).toDouble(), (j['facingDeg'] as num).toDouble());
}

/// A building from the map (Overture Maps): its outline and what is known about it.
class BuildingShape {
  const BuildingShape({
    required this.id,
    required this.outline,
    required this.areaM2,
    this.heightM,
    this.floors,
    this.roofShape,
    this.walls = const [],
    this.mainAxisDeg,
  });

  final String id;

  /// Outer outline as [longitude, latitude] points, closed.
  final List<List<double>> outline;

  /// Ground area, m².
  final double areaM2;
  final double? heightM;
  final int? floors;

  /// Overture's roof shape (flat, gabled, hipped ...), when known.
  final String? roofShape;

  /// Only for the building at the place itself.
  final List<Wall> walls;

  /// Direction of the longest wall, 0–180 (0 north–south, 90 east–west).
  final double? mainAxisDeg;

  /// True when the point is inside the outline.
  bool contains(double lat, double lon) {
    var inside = false;
    for (var i = 0, j = outline.length - 1; i < outline.length; j = i++) {
      final a = outline[i], b = outline[j];
      if ((a[1] > lat) != (b[1] > lat) && lon < (b[0] - a[0]) * (lat - a[1]) / (b[1] - a[1]) + a[0]) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// [west, south, east, north].
  List<double> get bounds {
    var w = 180.0, s = 90.0, e = -180.0, n = -90.0;
    for (final p in outline) {
      w = math.min(w, p[0]);
      e = math.max(e, p[0]);
      s = math.min(s, p[1]);
      n = math.max(n, p[1]);
    }
    return [w, s, e, n];
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'outline': outline,
        'areaM2': areaM2,
        'heightM': heightM,
        'floors': floors,
        'roofShape': roofShape,
        'walls': [for (final w in walls) w.toJson()],
        'mainAxisDeg': mainAxisDeg,
      };

  factory BuildingShape.fromJson(Map<String, dynamic> j) => BuildingShape(
        id: j['id'] as String? ?? '',
        outline: [
          for (final p in j['outline'] as List) [for (final v in p as List) (v as num).toDouble()],
        ],
        areaM2: (j['areaM2'] as num).toDouble(),
        heightM: (j['heightM'] as num?)?.toDouble(),
        floors: (j['floors'] as num?)?.toInt(),
        roofShape: j['roofShape'] as String?,
        walls: [for (final w in (j['walls'] as List?) ?? const []) Wall.fromJson(w as Map<String, dynamic>)],
        mainAxisDeg: (j['mainAxisDeg'] as num?)?.toDouble(),
      );
}

/// The building at a place and the ones within 50 m of it.
class BuildingsAt {
  const BuildingsAt({required this.building, required this.nearby, required this.attribution});

  /// Null when there is no building at or right next to the place.
  final BuildingShape? building;
  final List<BuildingShape> nearby;
  final String attribution;

  /// These and, as neighbours, the ones read around another point ([more]): their building may
  /// be drawn away from the place, among buildings not read before (Gál Timea, 2026-12-04).
  BuildingsAt withMore(BuildingsAt more) {
    final ids = {if (building != null) building!.id, for (final b in nearby) b.id};
    return BuildingsAt(
      building: building,
      nearby: [
        ...nearby,
        for (final b in [if (more.building != null) more.building!, ...more.nearby])
          if (ids.add(b.id)) b,
      ],
      attribution: attribution.isNotEmpty ? attribution : more.attribution,
    );
  }

  factory BuildingsAt.fromJson(Map<String, dynamic> j) => BuildingsAt(
        building: j['building'] == null ? null : BuildingShape.fromJson(j['building'] as Map<String, dynamic>),
        nearby: [for (final b in (j['nearby'] as List?) ?? const []) BuildingShape.fromJson(b as Map<String, dynamic>)],
        attribution: j['attribution'] as String? ?? '',
      );

  /// GeoJSON for the map: the building with `main: 1`, the others with `main: 0`, and
  /// the place itself as a point when given. [labels] (by id) are written on the buildings
  /// (their heights), after their [numbers] in the list; [heights] (m) raise them in 3D;
  /// [selected] is outlined more strongly; what is [gone] (pulled down, cut) is left out.
  String toGeoJson({
    double? pointLat,
    double? pointLon,
    Map<String, String>? labels,
    Map<String, int>? numbers,
    Map<String, double>? heights,
    String? selected,
    List<MapTree> trees = const [],
    Set<String> gone = const {},
    bool noMain = false,
  }) =>
      jsonEncode({
        'type': 'FeatureCollection',
        'features': [
          // [noMain]: their building is one they drew, not this one (2026-12-04).
          if (building != null) _feature(building!, noMain ? 0 : 1, labels, numbers, heights, selected),
          for (final b in nearby)
            if (!gone.contains(b.id)) _feature(b, 0, labels, numbers, heights, selected),
          for (final t in trees)
            if (!gone.contains(t.id))
            ...t.features(
              heightM: heights?[t.id] ?? t.heightM ?? 8,
              label: labels?[t.id],
              number: numbers?[t.id],
              selected: t.id == selected,
            ),
          if (pointLat != null && pointLon != null) pointFeature(pointLat, pointLon),
        ],
      });

  /// Only the place, as a point (when the buildings could not be read).
  static String pointGeoJson(double lat, double lon) => jsonEncode({
        'type': 'FeatureCollection',
        'features': [pointFeature(lat, lon)],
      });

  static Map<String, Object?> pointFeature(double lat, double lon) => {
        'type': 'Feature',
        'properties': {'place': 1},
        'geometry': {
          'type': 'Point',
          'coordinates': [lon, lat],
        },
      };

  static Map<String, Object?> _feature(BuildingShape b, int main, Map<String, String>? labels,
          Map<String, int>? numbers, Map<String, double>? heights, String? selected) =>
      {
        'type': 'Feature',
        'properties': {
          'main': main,
          'id': b.id,
          if (labels?[b.id] != null) 'label': labels![b.id],
          if (numbers?[b.id] != null) 'num': '${numbers![b.id]} · ',
          if (heights?[b.id] != null) 'h': heights![b.id],
          'sel': b.id == selected ? 1 : 0,
        },
        'geometry': {
          'type': 'Polygon',
          'coordinates': [b.outline],
        },
      };
}

/// A single tree mapped around a place (OpenStreetMap): it casts shade like a building.
class MapTree {
  const MapTree({required this.id, required this.lat, required this.lon, this.heightM, this.source = 'osm'});

  /// "osm" (mapped by someone) or "satellite" (a tree top seen in the canopy height map).
  final String source;

  final String id;
  final double lat;
  final double lon;

  /// From the map, when the mapper gave one.
  final double? heightM;

  /// How wide a tree is drawn, m (its crown, roughly).
  static const crownM = 5.0;

  /// A small octagon around the tree, [longitude, latitude], closed: drawn and tapped like a building.
  List<List<double>> get outline {
    const r = crownM / 2;
    const dLat = r / 111320.0;
    final dLon = r / (111320.0 * math.cos(lat * math.pi / 180));
    return [
      for (var i = 0; i <= 8; i++)
        [lon + dLon * math.cos(i % 8 * math.pi / 4), lat + dLat * math.sin(i % 8 * math.pi / 4)],
    ];
  }

  /// The tree in 3D, as the map draws it (Gál Timea chose a round crown, 2026-11-29): a trunk,
  /// and a round crown built from thin round slices stacked on each other. Each slice is a
  /// feature with its base `b` and top `h` (m) and its colour `col`; all carry the tree's id,
  /// and the trunk its label.
  List<Map<String, Object?>> features({
    required double heightM,
    String? label,
    int? number,
    bool selected = false,
  }) {
    final h = heightM.clamp(1.0, 60.0);
    // The crown takes the upper two thirds; it is about as wide as it is tall, up to 12 m.
    final a = h * 0.34;
    final centre = h - a;
    final radius = (h * 0.3).clamp(1.0, 6.0);
    const slices = 8;
    Map<String, Object?> part(double r, double base, double top, String colour, {bool trunk = false}) => {
          'type': 'Feature',
          'properties': {
            'main': 0,
            'id': id,
            'tree': 1,
            if (trunk) 'trunk': 1,
            if (trunk && label != null) 'label': label,
            if (trunk && number != null) 'num': '$number · ',
            'b': base,
            'h': top,
            'col': colour,
            'sel': selected ? 1 : 0,
          },
          'geometry': {
            'type': 'Polygon',
            'coordinates': [_circle(r, trunk ? 8 : 16)],
          },
        };
    const leaves = ['#3F7A3A', '#467F40', '#4E8C46', '#559450', '#5E9E58', '#67A660', '#71AF68', '#7BB870'];
    return [
      part(math.max(0.25, radius * 0.12), 0, centre - a * 0.6, '#7A5230', trunk: true),
      for (var i = 0; i < slices; i++)
        () {
          final z0 = -a + 2 * a * i / slices, z1 = -a + 2 * a * (i + 1) / slices;
          final mid = (z0 + z1) / 2;
          final r = radius * math.sqrt(math.max(0.08, 1 - (mid / a) * (mid / a)));
          return part(r, centre + z0, centre + z1, selected ? '#7FA6F2' : leaves[i]);
        }(),
    ];
  }

  /// A circle of [r] m around the tree with [sides] corners, [longitude, latitude], closed.
  List<List<double>> _circle(double r, int sides) {
    final dLat = r / 111320.0;
    final dLon = r / (111320.0 * math.cos(lat * math.pi / 180));
    return [
      for (var i = 0; i <= sides; i++)
        [lon + dLon * math.cos(i % sides * 2 * math.pi / sides), lat + dLat * math.sin(i % sides * 2 * math.pi / sides)],
    ];
  }

  factory MapTree.fromJson(Map<String, dynamic> j) => MapTree(
        id: j['id'] as String,
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
        heightM: (j['heightM'] as num?)?.toDouble(),
        source: j['source'] as String? ?? 'osm',
      );

  static List<MapTree> listFromJson(Map<String, dynamic> j) =>
      [for (final t in (j['trees'] as List?) ?? const []) MapTree.fromJson(t as Map<String, dynamic>)];
}
