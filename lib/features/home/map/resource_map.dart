import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/i18n/app_localizations.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/widgets/beckon.dart';
import '../../../core/widgets/keyboard.dart';
import '../../../core/i18n/countries.dart';
import '../../../core/models/bio.dart';
import '../../../core/models/building.dart';
import '../../../core/models/geo.dart';
import '../../../core/models/hydro.dart';
import '../../../core/models/solar.dart';
import '../../../core/models/wind.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/weshape_palette.dart';
import '../../../core/theme/weshape_theme.dart';
import '../../../core/units/units.dart';
import '../../assessment/home_answers.dart';
import 'country_bounds.dart';
import 'geocoder.dart';
import 'map_bridge.dart';
import 'map_peek.dart';

/// The home screen's map: the person's country first, then any address or
/// any point they click, with the solar, wind, river or geothermal resource there.
///
/// All five work once the backend reports their data is there.
class ResourceMap extends StatefulWidget {
  const ResourceMap({
    super.key,
    required this.countryCode,
    this.active = true,
    this.onAssess,
    this.picking = false,
    this.onCancelPick,
    this.peek,
    this.peekMark,
    this.peekShape,
    this.peekDrawing = false,
    this.peekDrawLine = false,
    this.peekDrawSolid,
    this.peekDrawKeep = false,
    this.peekMoreAt,
    this.peekReload = 0,
    this.peekHeightGuide,
    this.peekFailed = false,
    this.onPeekMark,
    this.onPeekDrawn,
    this.onPeekRoads,
    this.onPeekBuildings,
    this.onPeekTrees,
    this.onPeekLoad,
    this.onPeekTap,
    this.peekLabels,
    this.peekNumbers,
    this.peekHeights,
    this.peekMarkedTrees = const [],
    this.peekGone = const {},
    this.peekNoMain = false,
    this.peekSelected,
    this.peekPlot,
    this.peekPlotEditable = false,
    this.onPeekPlot,
  });

  /// From the profile; the map opens on this country.
  final String? countryCode;

  /// False while another page (the assessment, the saved assessments) covers the map:
  /// the map then ignores clicks and drags, so they reach that page.
  final bool active;

  /// "Assess this place" on the card: starts the assessment with the selected point.
  final ValueChanged<AssessmentPlace>? onAssess;

  /// The assessment asked for a place: a banner says to click one, shows the point chosen
  /// (it can be clicked again as often as needed) and takes it back with "Use this place".
  final bool picking;
  final VoidCallback? onCancelPick;

  /// The assessment's question about something new at the place shows the map under its
  /// page: this place, close up, with the building outlines and none of the controls (see
  /// [MapPeek]). Null otherwise.
  final AssessmentPlace? peek;

  /// While [peek]: the point marked on it (latitude, longitude), shown with a pin.
  final (double, double)? peekMark;

  /// While [peek]: an outline being drawn (GeoJSON of its area, line and corners), if any.
  final String? peekShape;

  /// While [peek]: pressing and dragging draws a rectangle (reported to [onPeekDrawn]).
  final bool peekDrawing;

  /// While [peekDrawing]: a straight line instead of a rectangle (a row of trees).
  final bool peekDrawLine;

  /// While [peekDrawing]: the rectangle stands up this many metres while it is drawn (their own
  /// building, seen from the side as the map's buildings are), not only once it is done.
  final double? peekDrawSolid;

  /// While [peekDrawing]: what is drawn already stays on the map while a new part is drawn.
  final bool peekDrawKeep;

  /// While [peek]: another point [latitude, longitude] whose buildings and trees are read too
  /// (the middle of their building as they drew it, which may be away from the place), added to
  /// the ones around the place and reported to [onPeekBuildings] and [onPeekTrees].
  final List<(double, double)>? peekMoreAt;

  /// Raised to read the buildings and trees around the place again ("Try again"), and true while
  /// they could not be read: the map then goes back to the place, so it can be drawn on
  /// (Gál Timea, 2026-12-04: it stayed far out on a phone).
  final int peekReload;

  /// A red post from the ground to the top of a building (lat, lon, m), while its height is typed.
  final (double, double, double)? peekHeightGuide;
  final bool peekFailed;

  /// While [peek] and [peekDrawing]: the corners [latitude, longitude] of the rectangle drawn.
  final void Function(List<List<double>> corners)? onPeekDrawn;

  /// While [peek]: the roads around the place (half width kept free, m; line [lat, lon]).
  final void Function(List<(double, List<List<double>>)> roads)? onPeekRoads;

  /// While [peek]: a double click (or double tap) on the map marks a point.
  final void Function(double lat, double lon)? onPeekMark;

  /// While [peek]: the buildings at the place and within 50 m, once read.
  final void Function(BuildingsAt found)? onPeekBuildings;

  /// While [peek]: the single trees mapped within 50 m, once read.
  final void Function(List<MapTree> trees)? onPeekTrees;

  /// While [peek]: reading the surroundings started ([started]), or one read ended
  /// ([buildings] / [trees] done, [failed] when the buildings could not be read).
  final void Function({bool started, bool buildings, bool trees, bool failed})? onPeekLoad;

  /// While [peek]: a single click (or tap) on the map; [building]: the one seen there, if any.
  final void Function(double lat, double lon, String? building)? onPeekTap;

  /// While [peek]: what is written on each building (its height), by id.
  final Map<String, String>? peekLabels;

  /// While [peek]: each building's number in the list, written before its height.
  final Map<String, int>? peekNumbers;

  /// While [peek]: each building's height (m); they stand in 3D and the map tilts.
  final Map<String, double>? peekHeights;

  /// While [peek]: the trees the person marked, standing in 3D once their height is set.
  final List<MapTree> peekMarkedTrees;

  /// While [peek]: buildings pulled down and trees cut since the map was made (by id): not shown.
  final Set<String> peekGone;

  /// Their building is one they drew: none of the map's buildings is shown as theirs.
  final bool peekNoMain;

  static String _treesKey(List<MapTree> trees) => [for (final t in trees) '${t.id}@${t.lat},${t.lon}:${t.heightM}'].join('|');

  /// While [peek]: the building picked, outlined more strongly.
  final String? peekSelected;

  /// While [peek]: the person's plot, corners [latitude, longitude], if it is shown.
  final List<List<double>>? peekPlot;

  /// While [peekPlot]: its corners can be dragged (each change goes to [onPeekPlot]).
  final bool peekPlotEditable;
  final void Function(List<List<double>> corners)? onPeekPlot;

  @override
  State<ResourceMap> createState() => _ResourceMapState();
}

/// What the card shows: a place, and its values once they arrive.
class _Selection {
  const _Selection({
    required this.lat,
    required this.lon,
    this.title,
    this.detail,
    this.point,
    this.wind,
    this.hydro,
    this.geo,
    this.bio,
    this.error,
    this.zoom,
  });

  final double lat;
  final double lon;
  final String? title;
  final String? detail;
  final SolarPoint? point;
  final WindPoint? wind;
  final HydroPoint? hydro;
  final GeoPoint? geo;
  final BioPoint? bio;
  /// Says what went wrong, in whatever language is current when the card is drawn.
  final String Function(AppStrings, Units)? error;

  /// The map's zoom when the place was picked (for hydro: the rivers drawn then).
  final double? zoom;

  _Selection copyWith({String? title, String? detail, SolarPoint? point, WindPoint? wind, HydroPoint? hydro, GeoPoint? geo, BioPoint? bio, String Function(AppStrings, Units)? error}) =>
      _Selection(
        lat: lat,
        lon: lon,
        title: title ?? this.title,
        detail: detail ?? this.detail,
        point: point ?? this.point,
        wind: wind ?? this.wind,
        hydro: hydro ?? this.hydro,
        geo: geo ?? this.geo,
        bio: bio ?? this.bio,
        error: error ?? this.error,
        zoom: zoom,
      );

  /// The same place, without values (they are fetched again for another resource).
  _Selection place() => _Selection(lat: lat, lon: lon, title: title, detail: detail, zoom: zoom);
}

// Below this the desktop dock no longer fits beside the zoom buttons.
const double _phoneWidth = 900;
const double _overlayOpacity = 0.66;
const double _windOpacity = 0.72;
const double _riverOpacity = 0.95;
const double _geoOpacity = 0.72;
const double _bioOpacity = 0.75;

/// The credit PVGIS asks for in its usage conditions, linked to its home page.
const String _solarAttribution =
    'Solar data: <a href="https://joint-research-centre.ec.europa.eu/photovoltaic-geographical-information-system-pvgis_en" '
    'target="_blank" rel="noopener">PVGIS</a>, European Commission Joint Research Centre';

/// The credit for the building outlines (Overture Maps, built on OpenStreetMap and others).
const String _buildingAttribution =
    'Buildings: <a href="https://overturemaps.org" target="_blank" rel="noopener">Overture Maps Foundation</a>, '
    '© <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">OpenStreetMap</a> contributors';

class _ResourceMapState extends State<ResourceMap> {
  final MapBridge _map = MapBridge();
  late final Geocoder _geocoder = Geocoder(_api);
  late final ApiClient _api = context.read<ApiClient>();

  _Resource _resource = _Resource.solar;
  SolarLayers _layers = SolarLayers.fallback;
  SolarLayerId _layer = SolarLayerId.pvout;
  WindLayers _wind = WindLayers.fallback;
  WindLayerId _windLayer = WindLayerId.speed;
  int _height = 100;
  HydroLayers _hydro = HydroLayers.fallback;
  HydroLayerId _hydroLayer = HydroLayerId.potential;
  GeoLayers _geo = GeoLayers.fallback;
  GeoLayerId _geoLayer = GeoLayerId.ground;
  int _depth = 2;
  BioLayers _bio = BioLayers.fallback;
  BioLayerId _bioLayer = BioLayerId.density;
  List<double> _country = CountryBounds.europe;
  _Selection? _selection;
  Widget? _mapView;
  StreamSubscription<MapPoint>? _clicks;
  int _request = 0;
  int _valuesRequest = 0;
  bool _phone = false;

  bool? _dark;
  String? _language;
  /// What the map was last told; null until then, so the first sync always tells it.
  bool? _interactive;

  String? _toast;
  Timer? _toastTimer;

  // Flutter controls over the map; their areas are kept off the map (see _syncBlockers).
  final _stackKey = GlobalKey();
  final _searchKey = GlobalKey();
  final _cardKey = GlobalKey();
  final _pickKey = GlobalKey();
  final _zoomKey = GlobalKey();
  final _dockKey = GlobalKey();
  Timer? _blockerTimer;
  List<Rect> _blockers = const [];
  double _attributionLift = 0;
  double _attributionWidth = 0;

  /// Narrowest the attribution line may get beside the dock before it goes above it instead.
  static const _attributionMinWidth = 220.0;

  /// How far the dock reaches up from the bottom of the map; on phones the card sits above it.
  double _dockTop = 140;

  @override
  void initState() {
    super.initState();
    _country = CountryBounds.of(widget.countryCode) ?? CountryBounds.europe;
    _clicks = _map.clicks.listen((p) {
      if (widget.peek != null) {
        // The assessment's map: a double click marks, a single one picks a building.
        if (p.doubleClick) {
          widget.onPeekMark?.call(p.lat, p.lon);
        } else {
          widget.onPeekTap?.call(p.lat, p.lon, p.building);
        }
        return;
      }
      _select(p.lat, p.lon, zoom: p.zoom);
    });
    MapPeek.place.addListener(_peekMoved);
    _plotMoved = _map.plotMoved.listen((corners) {
      if (widget.peek != null && widget.peekPlotEditable) widget.onPeekPlot?.call(corners);
    });
    _drawn = _map.drawn.listen((corners) {
      if (widget.peek != null && widget.peekDrawing) widget.onPeekDrawn?.call(corners);
    });
    _roads = _map.roads.listen((roads) {
      if (widget.peek != null) widget.onPeekRoads?.call(roads);
    });
    _showOverlay();
    _loadLayers();
    _lookUpCountryIfUnknown();
    // Controls change size on their own (suggestions open, the card animates in),
    // so their areas are re-measured a few times a second.
    _blockerTimer = Timer.periodic(const Duration(milliseconds: 250), (_) => _syncBlockers());
  }

  void _syncBlockers() {
    final stack = _stackKey.currentContext?.findRenderObject();
    if (!mounted || stack is! RenderBox || !stack.hasSize) return;
    final rects = <Rect>[];
    if (widget.peek != null) {
      // The assessment's page lies over the map: its panels block it.
      final rects = MapPeek.blockers.value;
      if (!_sameRects(rects, _blockers) || _resendBlockers()) {
        _blockers = rects;
        _map.setBlockers(rects);
      }
      return;
    }
    for (final key in [_searchKey, _cardKey, _zoomKey, _dockKey, _pickKey]) {
      final box = key.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize && box.attached) {
        final topLeft = box.localToGlobal(Offset.zero, ancestor: stack);
        rects.add(topLeft & box.size);
      }
    }
    // Keep the attribution line readable and at the bottom: beside the dock, as wide as the room
    // left of it allows (wrapping if need be); above the dock only when there is no such room (phones).
    final dock = _dockKey.currentContext?.findRenderObject();
    if (dock is RenderBox && dock.hasSize && dock.attached) {
      final dockRect = dock.localToGlobal(Offset.zero, ancestor: stack) & dock.size;
      final room = dockRect.left - 10 - 12;
      final beside = room >= _attributionMinWidth;
      var lift = beside ? 0.0 : stack.size.height - dockRect.top + 6;
      // On a phone the place card sits above the dock across the whole width: lift past it too.
      final card = _cardKey.currentContext?.findRenderObject();
      if (!beside && card is RenderBox && card.hasSize && card.attached) {
        final cardTop = card.localToGlobal(Offset.zero, ancestor: stack).dy;
        lift = math.max(lift, stack.size.height - cardTop + 6);
      }
      final width = beside ? room : 0.0;
      if ((width - _attributionWidth).abs() > 0.5) {
        _attributionWidth = width;
        _map.setAttributionWidth(width);
      }
      // The dock grows when a row of heights or depths opens: keep the card above it.
      final dockTop = stack.size.height - dockRect.top;
      if ((dockTop - _dockTop).abs() > 0.5) setState(() => _dockTop = dockTop);
      if ((lift - _attributionLift).abs() > 0.5) {
        _attributionLift = lift;
        _map.setAttributionBottom(lift);
      }
    }
    if (_sameRects(rects, _blockers) && !_resendBlockers()) return;
    _blockers = rects;
    _map.setBlockers(rects);
  }

  int _blockerTicks = 0;

  /// Every second the blockers go again even unchanged (Gál Timea, 2026-12-05): when the map's page
  /// element is made anew (back from another tab, a restart) it starts with none, and clicks on
  /// the controls went through to the map.
  bool _resendBlockers() => ++_blockerTicks % 4 == 0;

  static bool _sameRects(List<Rect> a, List<Rect> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i].left - b[i].left).abs() > 0.5 ||
          (a[i].top - b[i].top).abs() > 0.5 ||
          (a[i].width - b[i].width).abs() > 0.5 ||
          (a[i].height - b[i].height).abs() > 0.5) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _clicks?.cancel();
    MapPeek.place.removeListener(_peekMoved);
    _drawn?.cancel();
    _plotMoved?.cancel();
    _roads?.cancel();
    _moreWait?.cancel();
    _toastTimer?.cancel();
    _blockerTimer?.cancel();
    _map.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_dark != null && dark != _dark) _map.setDark(dark);
    _dark = dark;

    _language ??= context.read<SettingsController>().languageCode;

    _syncInteractive();
  }

  @override
  void didUpdateWidget(ResourceMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active || (oldWidget.peek == null) != (widget.peek == null)) _syncInteractive();
    if (widget.peek != null && widget.peekMark != oldWidget.peekMark) _showPeekMark();
    if (widget.peek != null && widget.peekShape != oldWidget.peekShape) _showPeekShape();
    if (widget.peek != null && !listEquals(widget.peekMoreAt, oldWidget.peekMoreAt)) _readMoreAround();
    if (widget.peek != null &&
        (!_samePlot(widget.peekPlot, oldWidget.peekPlot) || widget.peekPlotEditable != oldWidget.peekPlotEditable)) {
      _showPeekPlot();
    }
    if (widget.peek != null &&
        (widget.peekDrawing != oldWidget.peekDrawing ||
            widget.peekDrawLine != oldWidget.peekDrawLine ||
            widget.peekDrawSolid != oldWidget.peekDrawSolid ||
            widget.peekDrawKeep != oldWidget.peekDrawKeep)) {
      _setDrawMode();
    }
    if (widget.peek != null &&
        (!mapEquals(widget.peekLabels, oldWidget.peekLabels) ||
            !mapEquals(widget.peekNumbers, oldWidget.peekNumbers) ||
            !mapEquals(widget.peekHeights, oldWidget.peekHeights) ||
            ResourceMap._treesKey(widget.peekMarkedTrees) != ResourceMap._treesKey(oldWidget.peekMarkedTrees) ||
            !setEquals(widget.peekGone, oldWidget.peekGone) ||
            widget.peekNoMain != oldWidget.peekNoMain ||
            widget.peekSelected != oldWidget.peekSelected)) {
      _showPeekBuildings();
    }
    final peek = widget.peek, old = oldWidget.peek;
    if (peek != null && widget.peekFailed && !oldWidget.peekFailed) _backToPeekPlace();
    if (widget.peekHeightGuide != oldWidget.peekHeightGuide) {
      final g = widget.peekHeightGuide;
      if (g == null) {
        _map.setHeightGuide(0, 0, 0);
      } else {
        _map.setHeightGuide(g.$1, g.$2, g.$3);
      }
    }
    if (peek != null && widget.peekReload != oldWidget.peekReload && peek.lat == old?.lat && peek.lon == old?.lon) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.peek != null) _startPeek(widget.peek!);
      });
    }
    if (peek?.lat != old?.lat || peek?.lon != old?.lon) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (peek == null) {
          _endPeek();
        } else {
          _startPeek(peek);
        }
      });
    }
  }

  // ------------------------------------------------------------------ peek (the assessment's map)

  StreamSubscription<List<List<double>>>? _drawn;
  StreamSubscription<List<List<double>>>? _plotMoved;
  StreamSubscription<List<(double, List<List<double>>)>>? _roads;

  /// The map's size when it last flew to the peek place; the place is placed by it.
  Size? _peekSize;
  int _peekRequest = 0;

  /// The page moved the strip of map between its question and its buttons: the place
  /// follows at once (no flight, or the tap and the map would disagree for a moment).
  void _peekMoved() {
    final peek = widget.peek, size = _stackSize;
    // Once something is marked, the person has the map where they want it.
    if (peek == null || size == null || _peekSize == null || widget.peekMark != null) return;
    _map.jumpTo(peek.lat, peek.lon, zoom: MapPeek.zoom, offset: MapPeek.offsetFor(size));
  }

  /// Straight back to the place, at the assessment's zoom.
  void _backToPeekPlace() {
    final peek = widget.peek, size = _stackSize;
    if (peek == null || size == null || widget.peekMark != null) return;
    _map.jumpTo(peek.lat, peek.lon, zoom: MapPeek.zoom, offset: MapPeek.offsetFor(size));
  }

  void _startPeek(AssessmentPlace place) {
    final size = _stackSize;
    if (size == null) return;
    final request = ++_peekRequest;
    _peekSize = size;
    _map.setPeek(true);
    _map.setOverlayVisible(false);
    _map.setAttribution(_buildingAttribution);
    _map.setBuildings(BuildingsAt.pointGeoJson(place.lat, place.lon), context.palette.primary);
    _showPeekMark();
    _showPeekShape();
    _showPeekPlot();
    _setDrawMode();
    _map.flyTo(place.lat, place.lon, zoom: MapPeek.zoom, offset: MapPeek.offsetFor(size));
    // The roads, so nothing drawn reaches onto them (read once the tiles are there).
    _map.requestRoads(place.lat, place.lon, 250);
    _roadsAsked = (place.lat, place.lon, 250);
    _placeFound = null;
    _placeTrees = const [];
    _moreAt = null;
    _morePending = 0;
    _moreWait?.cancel();
    _moreFound = null;
    _moreTrees = null;
    _treeAttribution = '';
    _peekBuildingAttribution = '';
    setState(() {
      _peekBuildingsIn = false;
      _peekTreesIn = false;
    });
    _syncInteractive();
    widget.onPeekLoad?.call(started: true);
    _api.treesNear(place.lat, place.lon).then((found) {
      if (!mounted || request != _peekRequest || widget.peek == null) return;
      setState(() => _peekTreesIn = true);
      _syncInteractive();
      widget.onPeekLoad?.call(trees: true);
      _placeTrees = _near(found.trees, [(place.lat, place.lon)]);
      _reportPeek();
      if (found.trees.isNotEmpty && found.attribution.isNotEmpty) {
        _treeAttribution = found.attribution;
        _map.setAttribution(_peekAttribution());
      }
    }, onError: (Object _) {
      // No trees from the map: the person can still mark them.
      if (!mounted || request != _peekRequest) return;
      setState(() => _peekTreesIn = true);
      _syncInteractive();
      widget.onPeekLoad?.call(trees: true);
    });
    _api.buildingsAt(place.lat, place.lon).then((found) {
      if (!mounted || request != _peekRequest || widget.peek == null) return;
      _placeFound = found;
      setState(() => _peekBuildingsIn = true);
      _syncInteractive();
      widget.onPeekLoad?.call(buildings: true);
      _reportPeek();
      if (found.attribution.isNotEmpty) {
        _peekBuildingAttribution = found.attribution;
        _map.setAttribution(_peekAttribution());
      }
    }, onError: (Object _) {
      // No outlines: the base map still shows the buildings it has.
      if (!mounted || request != _peekRequest) return;
      setState(() => _peekBuildingsIn = true);
      _syncInteractive();
      widget.onPeekLoad?.call(buildings: true, failed: true);
      _backToPeekPlace();
    });
  }

  /// The buildings and trees read around the assessment's place.
  BuildingsAt? _placeFound;
  List<MapTree> _placeTrees = const [];

  /// The buildings and trees read around [peekMoreAt] (the middle and the corners of their
  /// building as they drew it), and the points they were read for.
  List<(double, double)>? _moreAt;
  BuildingsAt? _moreFound;
  List<MapTree>? _moreTrees;

  /// What the map shows and the assessment counts: only what is near their building and so
  /// matters (shade, distances) (Gál Timea, 2026-12-04). Once it is drawn, the ones around the
  /// drawing replace the place's (all of them neighbours: theirs is the drawing), and a drawing
  /// moved replaces those, so nothing read for an earlier spot stays.
  BuildingsAt? get _peekFound {
    if (_moreAt == null) return _placeFound;
    // Still loading: nothing rather than the place's, which may be far from the drawing.
    final more = _moreFound ?? const BuildingsAt(building: null, nearby: [], attribution: '');
    return BuildingsAt(building: null, nearby: const [], attribution: more.attribution).withMore(more);
  }

  List<MapTree> get _peekTrees => _moreAt != null ? (_moreTrees ?? const []) : _placeTrees;

  /// Reads what is around each point of [peekMoreAt] (the backend gives the buildings within
  /// 50 m of a point, so a big drawing is read at its corners too); none: back to the place's.
  void _readMoreAround() {
    final at = widget.peekMoreAt;
    if (widget.peek == null) return;
    if (at == null || at.isEmpty) {
      _moreWait?.cancel();
      if (_moreAt == null) return;
      setState(() => _morePending = 0);
      _moreAt = null;
      _moreFound = null;
      _moreTrees = null;
      // After this frame: it tells the assessment, which must not change while it is being built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.peek != null && _moreAt == null) _reportPeek();
      });
      return;
    }
    if (listEquals(at, _moreAt)) return;
    // Sizes typed in change the drawing at each key: read once the typing stops.
    _moreWait?.cancel();
    _moreWait = Timer(const Duration(milliseconds: 500), () => _readMore(at));
  }

  Timer? _moreWait;

  /// Reads still under way around their drawing: the map says so, and still takes clicks.
  int _morePending = 0;

  void _readMore(List<(double, double)> at) {
    if (!mounted || widget.peek == null || !listEquals(widget.peekMoreAt, at)) return;
    _moreAt = at;
    _moreFound = null;
    _moreTrees = null;
    _reportPeek();
    final request = _peekRequest;
    bool still() => mounted && request == _peekRequest && widget.peek != null && identical(_moreAt, at);
    void done() {
      if (!mounted || !identical(_moreAt, at)) return;
      setState(() => _morePending = math.max(0, _morePending - 1));
    }

    setState(() => _morePending = at.length * 2);
    // The middle first: it holds most of what matters, and shows soonest.
    for (final p in at) {
      _api.buildingsAt(p.$1, p.$2).then((more) {
        if (!still()) return;
        final had = _moreFound;
        _moreFound = had == null ? more : had.withMore(more);
        _reportPeek();
      }, onError: (Object _) {}).whenComplete(done);
      _api.treesNear(p.$1, p.$2).then((more) {
        if (!still()) return;
        final ids = {for (final t in _moreTrees ?? const <MapTree>[]) t.id};
        _moreTrees = [...?_moreTrees, for (final t in _near(more.trees, at)) if (ids.add(t.id)) t];
        _reportPeek();
      }, onError: (Object _) {}).whenComplete(done);
    }
  }

  /// The trees that matter around a point (Gál Timea, 2026-12-04): within 50 m, as the
  /// neighbouring buildings, or farther only if their shadow reaches that far (height ÷ tan 15°,
  /// the sun's lowest useful height, as for buildings).
  static List<MapTree> _near(List<MapTree> trees, List<(double, double)> points) {
    const m = 111195.0, nearM = 50.0, reachPerM = 3.732;
    bool near(MapTree t, (double, double) at) {
      final k = math.cos(at.$1 * math.pi / 180);
      return math.sqrt(math.pow((t.lat - at.$1) * m, 2) + math.pow((t.lon - at.$2) * m * k, 2)) <=
          math.max(nearM, (t.heightM ?? 8) * reachPerM);
    }

    return [for (final t in trees) if (points.any((p) => near(t, p))) t];
  }

  /// The map and the assessment take what is shown now.
  void _reportPeek() {
    _showPeekBuildings();
    final found = _peekFound;
    if (found != null) widget.onPeekBuildings?.call(found);
    widget.onPeekTrees?.call(_peekTrees);
  }


  /// Whether the buildings and the trees around the assessment's place have come in.
  bool _peekBuildingsIn = true, _peekTreesIn = true;

  /// What the assessment's map credits: the buildings', and the trees' when there are any.
  String _peekBuildingAttribution = '';
  String _treeAttribution = '';
  String _peekAttribution() => [
        _peekBuildingAttribution.isEmpty ? _buildingAttribution : _peekBuildingAttribution,
        if (_treeAttribution.isNotEmpty) _treeAttribution,
      ].join(' | ');

  /// The buildings on the assessment's map, with their heights written on them.
  void _showPeekBuildings() {
    final found = _peekFound, peek = widget.peek;
    if (found == null || peek == null) return;
    _map.setBuildings(
        found.toGeoJson(
          pointLat: peek.lat,
          pointLon: peek.lon,
          labels: widget.peekLabels,
          numbers: widget.peekNumbers,
          heights: widget.peekHeights,
          selected: widget.peekSelected,
          trees: [..._peekTrees, ...widget.peekMarkedTrees],
          gone: widget.peekGone,
          noMain: widget.peekNoMain,
        ),
        context.palette.primary);
  }

  /// The outline being drawn on the assessment's map, if any.
  /// The person's plot, with handles on its corners while it can be changed.
  void _setDrawMode() => _map.setDrawMode(widget.peekDrawing,
      line: widget.peekDrawLine, solid: widget.peekDrawSolid, keep: widget.peekDrawKeep);

  void _showPeekPlot() {
    _map.setPlot(widget.peekPlot ?? const [], context.palette.green, editable: widget.peekPlotEditable);
  }

  static bool _samePlot(List<List<double>>? a, List<List<double>>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i][0] != b[i][0] || a[i][1] != b[i][1]) return false;
    }
    return true;
  }

  void _showPeekShape() {
    _map.setDrawing(widget.peekShape ?? '', context.palette.green);
    _roadsAroundShape();
  }

  /// Centre and radius (m) the roads were last asked for.
  (double, double, double)? _roadsAsked;

  /// The roads around the whole outline, not only near the point: a large outline reaches
  /// roads far from it. Asked again only when the outline grows or moves a lot.
  void _roadsAroundShape() {
    final shape = widget.peekShape;
    if (widget.peek == null || shape == null || shape.isEmpty) return;
    final numbers = <double>[];
    void walk(Object? v) {
      if (v is List) {
        if (v.length == 2 && v[0] is num && v[1] is num) {
          numbers..add((v[0] as num).toDouble())..add((v[1] as num).toDouble());
        } else {
          v.forEach(walk);
        }
      } else if (v is Map) {
        v.values.forEach(walk);
      }
    }
    try {
      walk(jsonDecode(shape));
    } catch (_) {
      return;
    }
    if (numbers.length < 6) return;
    var w = double.infinity, e = -double.infinity, s = double.infinity, n = -double.infinity;
    for (var i = 0; i + 1 < numbers.length; i += 2) {
      w = math.min(w, numbers[i]);
      e = math.max(e, numbers[i]);
      s = math.min(s, numbers[i + 1]);
      n = math.max(n, numbers[i + 1]);
    }
    final lat = (s + n) / 2, lon = (w + e) / 2;
    final dy = (n - s) / 2 * 111195, dx = (e - w) / 2 * 111195 * math.cos(lat * math.pi / 180);
    final radius = math.max(250.0, math.sqrt(dx * dx + dy * dy) + 60);
    final asked = _roadsAsked;
    if (asked != null) {
      final moved = math.sqrt(math.pow((lat - asked.$1) * 111195, 2) +
          math.pow((lon - asked.$2) * 111195 * math.cos(lat * math.pi / 180), 2));
      if (radius <= asked.$3 && moved + radius <= asked.$3 + 20) return;
    }
    _roadsAsked = (lat, lon, radius);
    _map.requestRoads(lat, lon, radius);
  }

  /// The pin of what was marked on the assessment's map, if anything.
  void _showPeekMark() {
    final mark = widget.peekMark;
    if (mark == null) {
      _map.clearMarker();
    } else {
      _map.setMarker(mark.$1, mark.$2, context.palette.green);
    }
  }

  void _endPeek() {
    _peekRequest++;
    _peekSize = null;
    _map.setPeek(false);
    _map.setDrawMode(false);
    _map.clearMarker();
    _map.setDrawing('', context.palette.green);
    _map.setPlot(const [], context.palette.green);
    _map.setBuildings('', context.palette.primary);
    _map.setOverlayVisible(true);
    _overlayUrl = null;
    _showOverlay();
    _recolorMarker();
  }

  Size? get _stackSize {
    final box = _stackKey.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box.size : null;
  }

  /// A menu, a dialog or a page above the map: clicks on it must not also land on the map.
  void _syncInteractive() {
    // The assessment's question about something new uses the map too.
    // While the surroundings of the assessment's place load, the map takes no clicks (a second
    // pick would start another read; Gál Timea, 2026-11-29).
    final loading = widget.peek != null && (!_peekBuildingsIn || !_peekTreesIn);
    final interactive =
        (ModalRoute.of(context)?.isCurrent ?? true) && (widget.active || widget.peek != null) && !loading;
    if (interactive != _interactive) {
      _interactive = interactive;
      _map.setInteractive(interactive);
    }
  }

  // ------------------------------------------------------------------ data

  /// Resources whose layer description has arrived (or definitely failed). Until then
  /// their dock button is neither "Soon" nor clickable: the answer is not known yet.
  final Set<_Resource> _checked = {};

  Future<void> _loadLayers() async {
    // All at once: biomass should not wait for four other answers before it can open.
    await Future.wait([
      _fetchLayers(_Resource.solar, _api.solarLayers, (v) => _layers = v),
      _fetchLayers(_Resource.wind, _api.windLayers, (v) => _wind = v),
      _fetchLayers(_Resource.hydro, _api.hydroLayers, (v) => _hydro = v),
      _fetchLayers(_Resource.geothermal, _api.geoLayers, (v) => _geo = v),
      _fetchLayers(_Resource.biomass, _api.bioLayers, (v) => _bio = v),
    ]);
  }

  /// Asks the backend for one resource's layers. A server that is waking up (no answer,
  /// or a 5xx) is asked again a few times; any other answer is final. Without an answer
  /// the built-in description stays: solar and wind still work, the others show "Soon".
  Future<void> _fetchLayers<T>(_Resource resource, Future<T> Function() call, void Function(T) apply) async {
    for (var attempt = 0;; attempt++) {
      try {
        final value = await call();
        if (!mounted) return;
        setState(() {
          apply(value);
          _checked.add(resource);
        });
        _showOverlay();
        return;
      } on ApiException catch (e) {
        final waking = e.isNetwork || e.statusCode >= 500;
        if (!waking || attempt >= 5) {
          if (mounted) setState(() => _checked.add(resource));
          return;
        }
        await Future<void>.delayed(Duration(seconds: 4 + 4 * attempt));
        if (!mounted) return;
      }
    }
  }

  String? _overlayUrl;

  void _showOverlay() {
    if (_resource == _Resource.biomass) {
      final url = _api.urlOf(_bio[_bioLayer].tiles);
      if (url == _overlayUrl) return;
      _overlayUrl = url;
      _map.setTileOverlay(url, _bio.bounds, _bioOpacity, maxZoom: _bio.maxZoom);
      _map.setAttribution(_bio.attribution);
    } else if (_resource == _Resource.geothermal) {
      final url = _api.urlOf(_geo[_geoLayer].tiles.replaceAll('{d}', '$_depth'));
      if (url == _overlayUrl) return;
      _overlayUrl = url;
      _map.setTileOverlay(url, _geo.bounds, _geoOpacity, maxZoom: _geo.maxZoom);
      _map.setAttribution(_geo.attribution);
    } else if (_resource == _Resource.hydro) {
      final info = _hydro[_hydroLayer];
      final url = _api.urlOf(_hydro.tiles);
      final key = '$url|${info.property}';
      if (key == _overlayUrl) return;
      _overlayUrl = key;
      _map.setRiverOverlay(
        url,
        _hydro.bounds,
        _riverOpacity,
        RiverStyle(
          sourceLayer: _hydro.sourceLayer,
          property: info.property,
          min: info.min,
          max: info.max,
          logarithmic: info.logarithmic,
          colors: info.colors,
          widthProperty: _hydro.widthProperty,
        ),
        maxZoom: _hydro.maxZoom,
      );
      _map.setAttribution(_hydro.attribution);
    } else if (_resource == _Resource.wind) {
      final url = _api.urlOf(_wind[_windLayer].tiles.replaceAll('{h}', '$_height'));
      if (url == _overlayUrl) return;
      _overlayUrl = url;
      _map.setTileOverlay(url, _wind.bounds, _windOpacity, maxZoom: _wind.maxZoom);
      _map.setAttribution(_wind.attribution);
    } else {
      final url = _api.urlOf(_layers[_layer].imagePath);
      if (url == _overlayUrl) return;
      _overlayUrl = url;
      _map.setOverlay(url, _layers.bounds, _overlayOpacity);
      _map.setAttribution(_solarAttribution);
    }
  }

  /// The colour of the current layer, for the pin.
  Color get _accent => switch (_resource) {
        _Resource.wind => _wind[_windLayer].accent,
        _Resource.hydro => _hydro[_hydroLayer].accent,
        _Resource.geothermal => _geo[_geoLayer].accent,
        _Resource.biomass => _bio[_bioLayer].accent,
        _ => _layers[_layer].accent,
      };

  Future<void> _lookUpCountryIfUnknown() async {
    final code = widget.countryCode;
    if (code == null || CountryBounds.of(code) != null) return;
    try {
      final bounds = await _geocoder.countryBounds(Countries.nameOf(code, 'en'));
      if (bounds == null || !mounted) return;
      _country = bounds;
      if (_selection == null) _map.fitBounds(bounds, _fitPadding(_phone));
    } catch (_) {
      // Europe stays in view.
    }
  }

  Future<void> _select(double lat, double lon, {Place? place, double? zoom}) async {
    final request = ++_request;
    // A searched address: the map flies to zoom 12, where most streams are drawn.
    setState(() => _selection =
        _Selection(lat: lat, lon: lon, title: place?.title, detail: place?.detail, zoom: place != null ? 12 : zoom));
    _map.setMarker(lat, lon, _accent);
    if (place != null) {
      _map.flyTo(lat, lon, zoom: 12, offset: _phone ? const Offset(0, -110) : const Offset(-170, 0));
    } else {
      _nameSelection(request);
    }
    await _fetchValues(lat, lon);
  }

  /// Looks up the selected place's name in the current language. An empty title means "no
  /// name found": the card then says "Selected point" in whatever language is current.
  void _nameSelection(int request) {
    final s = _selection;
    if (s == null) return;
    _geocoder.reverse(s.lat, s.lon, language: _language ?? 'en').then((found) {
      if (!mounted || request != _request) return;
      setState(() => _selection = _selection?.copyWith(title: found?.title ?? '', detail: found?.detail ?? ''));
    }, onError: (Object _) {
      if (!mounted || request != _request) return;
      setState(() => _selection = _selection?.copyWith(title: '', detail: ''));
    });
  }

  /// The values of the current resource for the selected place.
  Future<void> _fetchValues(double lat, double lon) async {
    final request = ++_valuesRequest;
    final resource = _resource;
    try {
      if (resource == _Resource.biomass) {
        final point = await _api.bioPoint(lat, lon);
        if (!mounted || request != _valuesRequest) return;
        setState(() => _selection = _selection?.copyWith(bio: point));
      } else if (resource == _Resource.geothermal) {
        final point = await _api.geoPoint(lat, lon);
        if (!mounted || request != _valuesRequest) return;
        setState(() => _selection = _selection?.copyWith(geo: point));
      } else if (resource == _Resource.hydro) {
        final point = await _api.hydroPoint(lat, lon, zoom: _selection?.zoom);
        if (!mounted || request != _valuesRequest) return;
        setState(() => _selection = _selection?.copyWith(hydro: point));
      } else if (resource == _Resource.wind) {
        final point = await _api.windPoint(lat, lon);
        if (!mounted || request != _valuesRequest) return;
        setState(() => _selection = _selection?.copyWith(wind: point));
      } else {
        final point = await _api.solarPoint(lat, lon);
        if (!mounted || request != _valuesRequest) return;
        setState(() => _selection = _selection?.copyWith(point: point));
      }
    } on ApiException catch (e) {
      if (!mounted || request != _valuesRequest) return;
      String noData(AppStrings t, Units u) => switch (resource) {
            _Resource.wind => t.noWindDataHere,
            _Resource.hydro => t.noHydroDataHereFor(u.round(2, Measure.distance), touch: MediaQuery.sizeOf(context).width < 700),
            _Resource.geothermal => t.noGeoDataHere,
            _Resource.biomass => t.noBioDataHere,
            _ => t.noSolarDataHere,
          };
      final String Function(AppStrings, Units) error = e.statusCode == 404 ? noData : (t, _) => e.message(t);
      setState(() => _selection = _selection?.copyWith(error: error));
    }
  }

  void _closeCard() {
    _request++;
    _valuesRequest++;
    setState(() => _selection = null);
    _map.clearMarker();
    _map.fitBounds(_country, _fitPadding(_phone));
  }

  void _setLayer(SolarLayerId layer) {
    if (layer == _layer) return;
    setState(() => _layer = layer);
    _showOverlay();
    _recolorMarker();
  }

  void _setWindLayer(WindLayerId layer) {
    if (layer == _windLayer) return;
    setState(() => _windLayer = layer);
    _showOverlay();
    _recolorMarker();
  }

  void _setBioLayer(BioLayerId layer) {
    if (layer == _bioLayer) return;
    setState(() => _bioLayer = layer);
    _showOverlay();
    _recolorMarker();
  }

  void _setGeoLayer(GeoLayerId layer) {
    if (layer == _geoLayer) return;
    setState(() => _geoLayer = layer);
    _showOverlay();
    _recolorMarker();
  }

  void _setDepth(int depth) {
    if (depth == _depth && _geoLayer == GeoLayerId.depth) return;
    setState(() {
      _depth = depth;
      _geoLayer = GeoLayerId.depth;
    });
    _showOverlay();
    _recolorMarker();
  }

  void _setHydroLayer(HydroLayerId layer) {
    if (layer == _hydroLayer) return;
    setState(() => _hydroLayer = layer);
    _showOverlay();
    _recolorMarker();
  }

  void _setHeight(int height) {
    if (height == _height && _windLayer == WindLayerId.height) return;
    setState(() {
      _height = height;
      _windLayer = WindLayerId.height;
    });
    _showOverlay();
    _recolorMarker();
  }

  void _setResource(_Resource resource) {
    if (resource == _resource) return;
    final toWind = resource == _Resource.wind;
    setState(() {
      _resource = resource;
      final s = _selection;
      if (s != null) _selection = s.place();
    });
    _showOverlay();
    if (toWind) _map.playBreeze();
    _recolorMarker();
    final s = _selection;
    if (s != null) _fetchValues(s.lat, s.lon);
  }

  void _recolorMarker() {
    if (widget.peek != null) return;
    final s = _selection;
    if (s != null) _map.setMarker(s.lat, s.lon, _accent);
  }

  void _showToast(String message) {
    _toastTimer?.cancel();
    setState(() => _toast = message);
    _toastTimer = Timer(const Duration(milliseconds: 1900), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  static EdgeInsets _fitPadding(bool phone) => phone
      ? const EdgeInsets.fromLTRB(20, 110, 20, 190)
      : const EdgeInsets.fromLTRB(60, 120, 60, 140);

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final language = context.watch<SettingsController>().languageCode;
    final units = context.units;
    if (language != _language) {
      final changed = _language != null;
      _language = language;
      _map.setLanguage(language);
      // The card's place name follows the new language too.
      if (changed && _selection != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final s = _selection;
          if (!mounted || s == null) return;
          _nameSelection(_request);
          // An error message was written in the old language: ask again.
          if (s.error != null) {
            setState(() => _selection = s.place());
            _fetchValues(s.lat, s.lon);
          }
        });
      }
    }

    return LayoutBuilder(builder: (context, constraints) {
      final phone = constraints.maxWidth < _phoneWidth;
      _phone = phone;
      _mapView ??= _map.buildView(
        dark: _dark ?? false,
        language: language,
        bounds: _country,
        padding: _fitPadding(phone),
        attribution: _solarAttribution,
      );
      final countryName = widget.countryCode == null ? null : Countries.nameOf(widget.countryCode!, language);
      // Phone-sized: "tap" instead of "click" (Gál Timea, 2026-11-29).
      final touch = MediaQuery.sizeOf(context).width < 700;
      final hint = _selection != null || countryName == null
          ? (touch ? t.mapClickHintTouch : t.mapClickHint)
          : t.mapCountryHintFor(countryName, touch: touch);

      final peek = widget.peek;
      if (peek != null) {
        // Only the map: the page above shows the question. A new size only moves the place: what is
        // around it stays as read. Reading it again put the loading rows where the page has its
        // fields, so opening the keyboard on a phone took away the field being typed in (KAN-356).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || widget.peek != peek) return;
          if (_peekSize == null) {
            _startPeek(peek);
          } else if (_peekSize != constraints.biggest && !keyboardOpen(context)) {
            _peekSize = constraints.biggest;
            _backToPeekPlace();
          }
        });
        return Stack(key: _stackKey, fit: StackFit.expand, children: [
          Positioned.fill(child: _mapView!),
          // Reading what is around their drawing: said in a corner; the map still takes clicks.
          if (_morePending > 0 && _peekBuildingsIn && _peekTreesIn)
            Positioned(
              top: 12,
              right: 12,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: context.palette.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: context.palette.primary),
                      ),
                      const SizedBox(width: 8),
                      Text(context.t.map3dLoading,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.palette.text)),
                    ],
                  ),
                ),
              ),
            ),
          // Until the buildings and trees are in: the map is dimmed and takes no clicks.
          if (!_peekBuildingsIn || !_peekTreesIn)
            Positioned.fill(
              child: AbsorbPointer(
                child: ColoredBox(
                  color: context.palette.surface.withValues(alpha: 0.45),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      decoration: BoxDecoration(
                        color: context.palette.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: context.palette.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: context.palette.primary),
                          ),
                          const SizedBox(width: 10),
                          Text(context.t.map3dLoading,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.palette.text)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]);
      }

      WidgetsBinding.instance.addPostFrameCallback((_) => _syncBlockers());
      return Stack(
        key: _stackKey,
        // Fill the space given; without this the map would take the width of
        // its smallest unpositioned child, which is zero.
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: _mapView!),
          // Fades the map into the header so the search reads as part of it.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 150,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [p.surface, p.surface.withValues(alpha: 0.7), p.surface.withValues(alpha: 0)],
                    stops: const [0, 0.43, 1],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: ValueListenableBuilder<String?>(
            valueListenable: _map.loadError,
            builder: (context, error, _) => error == null
                ? const SizedBox.shrink()
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(t.mapLoadFailed, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    ),
                  ),
            ),
          ),
          Positioned(
            top: phone ? 6 : 8,
            left: phone ? 16 : 24,
            width: math.min(470.0, constraints.maxWidth - (phone ? 32 : 48)),
            child: KeyedSubtree(
              key: _searchKey,
              child: _SearchBox(
                geocoder: _geocoder,
                countryCode: widget.countryCode,
                near: CountryBounds.centerOf(_country),
                language: language,
                hint: hint,
                phone: phone,
                onPlace: (place) => _select(place.lat, place.lon, place: place),
                onNothingFound: () => _showToast(t.noPlaceFound),
              ),
            ),
          ),
          if (widget.picking)
            Positioned(
              top: phone ? 78 : 14,
              left: 0,
              right: 0,
              child: Center(
                child: KeyedSubtree(
                  key: _pickKey,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.border),
                      boxShadow: const [BoxShadow(color: Color(0x30102040), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -6)],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_selection == null ? Icons.touch_app_outlined : Icons.place_rounded, size: 18, color: p.primary),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            _selection == null
                                ? (MediaQuery.sizeOf(context).width < 700 ? t.pickOnMapHintTouch : t.pickOnMapHint)
                                : ((_selection!.title ?? '').isEmpty ? t.selectedPoint : _selection!.title!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w500),
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: widget.onCancelPick,
                          style: TextButton.styleFrom(foregroundColor: p.muted, visualDensity: VisualDensity.compact),
                          child: Text(t.cancel),
                        ),
                        if (_selection != null) ...[
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: () {
                              final s = _selection!;
                              widget.onAssess?.call(AssessmentPlace(lat: s.lat, lon: s.lon, title: s.title ?? '', detail: s.detail ?? ''));
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: p.primary,
                              foregroundColor: p.onPrimary,
                              visualDensity: VisualDensity.compact,
                              textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                            ),
                            child: Text(t.pickConfirm),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_selection != null)
            Positioned(
              right: phone ? 10 : 16,
              left: phone ? 10 : null,
              top: phone ? null : 70,
              bottom: phone ? _dockTop + 10 : null,
              width: phone ? null : 310,
              child: KeyedSubtree(
                key: _cardKey,
                child: _ResultCard(
                  units: units,
                  key: ValueKey('${_selection!.lat},${_selection!.lon}'),
                  selection: _selection!,
                  resource: _resource,
                  layers: _layers,
                  layer: _layer,
                  wind: _wind,
                  windLayer: _windLayer,
                  height: _height,
                  hydro: _hydro,
                  hydroLayer: _hydroLayer,
                  geo: _geo,
                  geoLayer: _geoLayer,
                  depth: _depth,
                  bio: _bio,
                  bioLayer: _bioLayer,
                  phone: phone,
                  language: language,
                  onLayer: _setLayer,
                  onWindLayer: _setWindLayer,
                  onHeight: _setHeight,
                  onHydroLayer: _setHydroLayer,
                  onGeoLayer: _setGeoLayer,
                  onDepth: _setDepth,
                  onBioLayer: _setBioLayer,
                  onClose: _closeCard,
                  onAssess: widget.onAssess == null
                      ? null
                      : () {
                          final s = _selection!;
                          widget.onAssess!(AssessmentPlace(lat: s.lat, lon: s.lon, title: s.title ?? '', detail: s.detail ?? ''));
                        },
                ),
              ),
            ),
          Positioned(
            right: phone ? 10 : 16,
            bottom: phone ? null : 16,
            // On narrow screens the dock fills the bottom, so the buttons sit on the right side.
            top: phone ? constraints.maxHeight * 0.36 : null,
            child: KeyedSubtree(key: _zoomKey, child: _ZoomButtons(onIn: _map.zoomIn, onOut: _map.zoomOut)),
          ),
          Positioned(
            left: phone ? 10 : 0,
            right: phone ? 10 : 0,
            bottom: phone ? 10 : 16,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: KeyedSubtree(
                key: _dockKey,
                child: _Dock(
                  phone: phone,
                  resource: _resource,
                  layer: _layer,
                  layers: _layers,
                  windLayer: _windLayer,
                  wind: _wind,
                  height: _height,
                  hydro: _hydro,
                  hydroLayer: _hydroLayer,
                  geo: _geo,
                  geoLayer: _geoLayer,
                  depth: _depth,
                  bio: _bio,
                  bioLayer: _bioLayer,
                  language: language,
                  onResource: _setResource,
                  onLayer: _setLayer,
                  onWindLayer: _setWindLayer,
                  onHeight: _setHeight,
                  onHydroLayer: _setHydroLayer,
                  onGeoLayer: _setGeoLayer,
                  onDepth: _setDepth,
                  onBioLayer: _setBioLayer,
                  checked: _checked,
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: phone ? _dockTop + 20 : 130,
            child: IgnorePointer(
              child: Center(
                child: AnimatedOpacity(
                  opacity: _toast == null ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(8)),
                    child: Text(_toast ?? '', style: TextStyle(color: p.background, fontSize: 12.5)),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

// ==================================================================== search

class _SearchBox extends StatefulWidget {
  const _SearchBox({
    required this.geocoder,
    required this.countryCode,
    required this.near,
    required this.language,
    required this.hint,
    required this.phone,
    required this.onPlace,
    required this.onNothingFound,
  });

  final Geocoder geocoder;
  final String? countryCode;
  final (double, double) near;
  final String language;
  final String hint;
  final bool phone;
  final ValueChanged<Place> onPlace;
  final VoidCallback onNothingFound;

  @override
  State<_SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<_SearchBox> {
  final _controller = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  Timer? _debounce;
  List<Place> _results = const [];
  int _active = -1;
  int _query = 0;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) {
        // Let a click on a suggestion land first.
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted && !_focus.hasFocus) setState(() => _open = false);
        });
      } else if (_results.isNotEmpty) {
        setState(() => _open = true);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    if (text.trim().length < 2) {
      setState(() {
        _results = const [];
        _open = false;
        _active = -1;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () => _search(text));
  }

  /// The address search could not answer: a notice instead of the hint.
  bool _down = false;

  /// The search answered, but nothing matches what was typed.
  bool _none = false;

  Future<List<Place>> _search(String text) async {
    final query = ++_query;
    try {
      final results = await widget.geocoder.search(
        text,
        countryCode: widget.countryCode,
        near: widget.near,
        language: widget.language,
      );
      if (mounted && query == _query) {
        setState(() {
          _down = false;
          _none = results.isEmpty;
          _results = results;
          _active = -1;
          _open = results.isNotEmpty && _focus.hasFocus;
        });
      }
      return results;
    } catch (e) {
      // Only an unavailable search (or no connection) is "not available"; anything else it
      // could not read is simply no match.
      final down = e is! ApiException || e.statusCode == 503 || e.isNetwork;
      if (mounted && query == _query) {
        setState(() {
          _down = down;
          _none = !down;
        });
      }
      return const [];
    }
  }

  void _choose(Place place) {
    _controller.text = place.fullName;
    setState(() {
      _open = false;
      _results = const [];
    });
    _focus.unfocus();
    widget.onPlace(place);
  }

  Future<void> _submit() async {
    if (_open && _results.isNotEmpty) {
      _choose(_results[_active >= 0 ? _active : 0]);
      return;
    }
    _debounce?.cancel();
    final results = await _search(_controller.text);
    if (!mounted) return;
    if (results.isEmpty) {
      widget.onNothingFound();
    } else {
      _choose(results.first);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_open || _results.isEmpty || event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _active = (_active + 1) % _results.length);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() => _active = (_active - 1 + _results.length) % _results.length);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _open = false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final phone = widget.phone;
    final underline = p.text.withValues(alpha: 0.22);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.search_rounded, size: 22, color: p.text.withValues(alpha: 0.55)),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  onChanged: _onChanged,
                  onSubmitted: (_) => _submit(),
                  textInputAction: TextInputAction.search,
                  style: TextStyle(fontSize: phone ? 19 : 24, fontWeight: FontWeight.w300, color: p.text, letterSpacing: -0.2),
                  cursorColor: p.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    hintText: t.searchAddress,
                    hintStyle: TextStyle(color: p.text.withValues(alpha: 0.4), fontWeight: FontWeight.w300),
                    contentPadding: const EdgeInsets.only(top: 6, bottom: 10),
                    border: UnderlineInputBorder(borderSide: BorderSide(color: underline, width: 1.5)),
                    enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: underline, width: 1.5)),
                    focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.primary, width: 1.5)),
                  ),
              ),
            ),
            const SizedBox(width: 12),
            _GradientButton(
              size: phone ? 36 : 40,
              tooltip: t.searchAddress,
              onTap: _submit,
              child: Icon(Icons.arrow_forward_rounded, size: 18, color: p.onPrimary),
            ),
          ],
        ),
        if (_open && _results.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(left: phone ? 0 : 32, right: phone ? 0 : 52, top: 6),
            child: _Suggestions(
              results: _results,
              active: _active,
              query: _controller.text,
              phone: phone,
              onTap: _choose,
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(left: 32, top: 8),
            child: Text(
                _down
                    ? (MediaQuery.sizeOf(context).width < 700 ? context.t.searchDownTouch : context.t.searchDown)
                    : _none && _controller.text.trim().length >= 2
                        ? context.t.noPlaceFound
                        : widget.hint,
                style: TextStyle(
                  fontSize: phone ? 11.5 : 12.5,
                  color: _down ? p.error : p.muted,
                  fontWeight: _down || _none ? FontWeight.w600 : FontWeight.w400,
                )),
          ),
      ],
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({
    required this.results,
    required this.active,
    required this.query,
    required this.phone,
    required this.onTap,
  });

  final List<Place> results;
  final int active;
  final String query;
  final bool phone;
  final ValueChanged<Place> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      elevation: 0,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.border),
          boxShadow: const [BoxShadow(color: Color(0x40102040), blurRadius: 30, offset: Offset(0, 14), spreadRadius: -16)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < results.length; i++)
              InkWell(
                borderRadius: BorderRadius.circular(7),
                onTap: () => onTap(results[i]),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: i == active ? p.selected : null,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.place_outlined, size: 17, color: i == active ? p.primary : p.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            ..._highlight(results[i].title, query),
                            if (results[i].detail.isNotEmpty)
                              TextSpan(text: '  ${results[i].detail}', style: TextStyle(color: p.muted, fontSize: 12)),
                          ]),
                          maxLines: phone ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, color: p.text),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The typed part in bold, matched without case or accents.
  static List<TextSpan> _highlight(String text, String query) {
    String fold(String s) => Countries.fold(s);
    final q = fold(query.trim().split(',').first.trim());
    final i = q.isEmpty ? -1 : fold(text).indexOf(q);
    if (i < 0) return [TextSpan(text: text)];
    return [
      TextSpan(text: text.substring(0, i)),
      TextSpan(text: text.substring(i, i + q.length), style: const TextStyle(fontWeight: FontWeight.w700)),
      TextSpan(text: text.substring(i + q.length)),
    ];
  }
}

// ==================================================================== card

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    super.key,
    required this.selection,
    required this.resource,
    required this.layers,
    required this.layer,
    required this.wind,
    required this.windLayer,
    required this.height,
    required this.hydro,
    required this.hydroLayer,
    required this.geo,
    required this.geoLayer,
    required this.depth,
    required this.bio,
    required this.bioLayer,
    required this.phone,
    required this.language,
    required this.units,
    required this.onLayer,
    required this.onWindLayer,
    required this.onHeight,
    required this.onHydroLayer,
    required this.onGeoLayer,
    required this.onDepth,
    required this.onBioLayer,
    required this.onClose,
    this.onAssess,
  });

  final VoidCallback? onAssess;
  final _Selection selection;
  final _Resource resource;
  final SolarLayers layers;
  final SolarLayerId layer;
  final WindLayers wind;
  final WindLayerId windLayer;
  final int height;
  final HydroLayers hydro;
  final HydroLayerId hydroLayer;
  final GeoLayers geo;
  final GeoLayerId geoLayer;
  final int depth;
  final BioLayers bio;
  final BioLayerId bioLayer;
  final bool phone;
  final String language;
  final Units units;
  final ValueChanged<SolarLayerId> onLayer;
  final ValueChanged<WindLayerId> onWindLayer;
  final ValueChanged<int> onHeight;
  final ValueChanged<HydroLayerId> onHydroLayer;
  final ValueChanged<GeoLayerId> onGeoLayer;
  final ValueChanged<int> onDepth;
  final ValueChanged<BioLayerId> onBioLayer;
  final VoidCallback onClose;

  bool get _isWind => resource == _Resource.wind;
  bool get _isHydro => resource == _Resource.hydro;
  bool get _isGeo => resource == _Resource.geothermal;
  bool get _isBio => resource == _Resource.biomass;

  /// The card has its answer: the place's data, or why there is none. Until then (still loading) the "Assess this
  /// place" button is not shown, so it appears, and starts to move, with the answer (Gál Timea, 2026-12-01).
  bool get _answered =>
      selection.error != null ||
      (_isBio
              ? selection.bio
              : _isGeo
                  ? selection.geo
                  : _isHydro
                      ? selection.hydro
                      : _isWind
                          ? selection.wind
                          : selection.point) !=
          null;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final s = selection;
    final accent = _isBio
        ? bio[bioLayer].accent
        : _isGeo
        ? geo[geoLayer].accent
        : _isHydro
            ? hydro[hydroLayer].accent
            : (_isWind ? wind[windLayer].accent : layers[layer].accent);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: phone ? Offset(0, 20 * (1 - v)) : Offset(24 * (1 - v), 0), child: child),
      ),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, 14, 10, phone ? 12 : 14),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.border),
          boxShadow: const [BoxShadow(color: Color(0x50102040), blurRadius: 40, offset: Offset(0, 18), spreadRadius: -20)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.title == null ? '…' : (s.title!.isEmpty ? t.selectedPoint : s.title!),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: p.text),
                      ),
                      if ((s.detail ?? '').isNotEmpty)
                        Text(s.detail!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted)),
                      const SizedBox(height: 3),
                      Text(_coordinates(s.lat, s.lon), style: _mono(10.5, p.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: t.close,
                  onPressed: onClose,
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  icon: Icon(Icons.close_rounded, color: p.muted),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _body(t, p, accent),
            ),
            if (onAssess != null && _answered)
              Padding(
                padding: const EdgeInsets.only(top: 0),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  // A frame with a ring growing out of it, like the place's dot on the map (Gál Timea, 2026-12-01).
                  child: Beckon(
                    key: const ValueKey('assess-place'),
                    // Dark blue, light blue, pale grey; lighter blues in the dark theme.
                    colors: Theme.of(context).brightness == Brightness.dark
                        ? const [Color(0xFF9DB8E6), Color(0xFF5F86C9), Color(0xFF4A5568)]
                        : const [Color(0xFF1E3A6E), Color(0xFF6F9BE0), Color(0xFFC9D1DE)],
                    child: TextButton(
                    onPressed: onAssess,
                    style: TextButton.styleFrom(
                      foregroundColor: p.primary,
                      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      visualDensity: VisualDensity.compact,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      // Flexible: while the card opens it is narrow for a moment.
                      children: [
                        Flexible(child: Text(t.assessThisPlace, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false)),
                        const SizedBox(width: 6),
                        const Icon(Icons.arrow_forward_rounded, size: 16),
                      ],
                    ),
                  ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body(AppStrings t, WeShapePalette p, Color accent) {
    if (selection.error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(selection.error!(t, units), style: TextStyle(color: p.error, fontSize: 13)),
      );
    }
    if (_isBio) {
      final point = selection.bio;
      return point == null ? _loading(p, accent) : _bioBody(t, p, point, accent);
    }
    if (_isGeo) {
      final point = selection.geo;
      return point == null ? _loading(p, accent) : _geoBody(t, p, point, accent);
    }
    if (_isHydro) {
      final point = selection.hydro;
      return point == null ? _loading(p, accent) : _hydroBody(t, p, point, accent);
    }
    if (_isWind) {
      final point = selection.wind;
      return point == null ? _loading(p, accent) : _windBody(t, p, point, accent);
    }
    final point = selection.point;
    return point == null ? _loading(p, accent) : _solarBody(t, p, point, accent);
  }

  Widget _loading(WeShapePalette p, Color accent) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: LinearProgressIndicator(minHeight: 2, color: accent, backgroundColor: p.border),
      );

  /// Big number: label above, value, unit and a note after it.
  Widget _headline(WeShapePalette p, String label, String value, String unit, String note) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 10),
          Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 6,
            children: [
              Text(
                value,
                style: TextStyle(fontSize: phone ? 28 : 32, fontWeight: FontWeight.w700, letterSpacing: -0.8, color: p.text, height: 1.15),
              ),
              if (unit.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(unit, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text)),
                ),
              if (note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(note, style: TextStyle(fontSize: 12, color: p.muted)),
                ),
            ],
          ),
        ],
      );

  Widget _solarBody(AppStrings t, WeShapePalette p, SolarPoint point, Color accent) {
    final info = layers[layer];
    final value = point.valueOf(layer);
    final monthly = point.monthlyOf(layer);
    final tilt = layer == SolarLayerId.opta;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headline(p, _title(t, layer), _format(value, layer, language), tilt ? '' : info.unit, tilt ? '' : t.perYear),
        if (!phone) ...[
          const SizedBox(height: 8),
          if (monthly != null) _MonthlyBars(values: monthly, color: accent) else _TiltFigure(angle: value, color: accent, south: t.south),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            for (final id in SolarLayerId.values) ...[
              if (id != SolarLayerId.gti) const SizedBox(width: 6),
              Expanded(
                child: _MetricTile(
                  label: _short(t, id),
                  value: _format(point.valueOf(id), id, language),
                  unit: id == SolarLayerId.opta ? '' : layers[id].unit,
                  selected: id == layer,
                  accent: layers[id].accent,
                  onTap: () => onLayer(id),
                ),
              ),
            ],
          ],
        ),
        if (!phone) ...[
          const SizedBox(height: 10),
          Text(
            point.example ? t.exampleValuesNote : '${point.source} · European Commission JRC',
            style: TextStyle(fontSize: 10.5, color: p.muted),
          ),
        ],
      ],
    );
  }

  Widget _windBody(AppStrings t, WeShapePalette p, WindPoint point, Color accent) {
    final atHeight = point.speedAt(height);
    final density = point.powerDensity100;
    final String label;
    final String value;
    final String unit;
    final String note;
    switch (windLayer) {
      case WindLayerId.speed:
        label = t.windSpeedTitle;
        value = _decimal(units.toDisplay(point.speed100, Measure.speed), language);
        unit = units.symbol(Measure.speed);
        note = t.atHeightFor(units.round(100, Measure.length));
      case WindLayerId.power:
        label = t.powerDensityTitle;
        value = density == null ? '–' : _group(density.round(), language);
        unit = density == null ? '' : 'W/m²';
        note = t.atHeightFor(units.round(100, Measure.length));
      case WindLayerId.height:
        label = t.windSpeedTitle;
        value = atHeight == null ? '–' : _decimal(units.toDisplay(atHeight, Measure.speed), language);
        unit = atHeight == null ? '' : units.symbol(Measure.speed);
        note = t.atHeightFor(units.round(height.toDouble(), Measure.length));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headline(p, label, value, unit, note),
        if (!phone) ...[
          const SizedBox(height: 8),
          _HeightProfile(
            speeds: point.speeds,
            selected: windLayer == WindLayerId.height ? height : null,
            color: accent,
            language: language,
            onHeight: onHeight,
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            for (final id in WindLayerId.values) ...[
              if (id != WindLayerId.speed) const SizedBox(width: 6),
              Expanded(
                child: _MetricTile(
                  label: _windShort(t, id),
                  value: switch (id) {
                    WindLayerId.speed => _decimal(units.toDisplay(point.speed100, Measure.speed), language),
                    WindLayerId.power => density == null ? '–' : _group(density.round(), language),
                    WindLayerId.height => atHeight == null ? '–' : _decimal(units.toDisplay(atHeight, Measure.speed), language),
                  },
                  unit: switch (id) {
                    WindLayerId.speed => units.symbol(Measure.speed),
                    WindLayerId.power => 'W/m²',
                    WindLayerId.height => units.round(height.toDouble(), Measure.length),
                  },
                  selected: id == windLayer,
                  accent: wind[id].accent,
                  onTap: () => onWindLayer(id),
                ),
              ),
            ],
          ],
        ),
        if (!phone) ...[
          const SizedBox(height: 10),
          Text('${point.source} · CC BY 4.0', style: TextStyle(fontSize: 10.5, color: p.muted)),
        ],
      ],
    );
  }

  Widget _bioBody(AppStrings t, WeShapePalette p, BioPoint point, Color accent) {
    String value(BioLayerId id) => switch (id) {
          BioLayerId.density => _number(point.density, language),
          BioLayerId.resource => _number(point.resourceKt, language),
          BioLayerId.energy => _number(point.energyGwh, language),
        };
    final title = switch (bioLayer) {
      BioLayerId.density => t.bioDensityTitle,
      BioLayerId.resource => t.bioResourceTitle,
      BioLayerId.energy => t.bioEnergyTitle,
    };
    final note = bioLayer == BioLayerId.density ? t.perYear : t.withinRadiusFor(units.round(point.radiusKm.toDouble(), Measure.distance));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headline(p, title, value(bioLayer), bio[bioLayer].unit, note),
        if (!phone) ...[
          const SizedBox(height: 8),
          _FlowBars(
            values: [point.cropKt, point.forestKt],
            labels: [t.cropResidues, t.forestResidues],
            color: accent,
            language: language,
            highlight: -1,
            unit: ' kt',
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            for (final id in BioLayerId.values) ...[
              if (id != BioLayerId.density) const SizedBox(width: 6),
              Expanded(
                child: _MetricTile(
                  label: _bioShort(t, id),
                  value: value(id),
                  unit: bio[id].unit,
                  selected: id == bioLayer,
                  accent: bio[id].accent,
                  onTap: () => onBioLayer(id),
                ),
              ),
            ],
          ],
        ),
        if (point.homes > 0) ...[
          const SizedBox(height: 8),
          Text(t.homesHeatedFor(_group(point.homes, language)),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text)),
        ],
        if (!phone) ...[
          const SizedBox(height: 8),
          Text('${t.bioNote} ${point.source}', style: TextStyle(fontSize: 10.5, color: p.muted)),
        ],
      ],
    );
  }

  Widget _geoBody(AppStrings t, WeShapePalette p, GeoPoint point, Color accent) {
    final atDepth = point.temperatureAt(depth);
    final q = point.heatFlow;
    String value(GeoLayerId id) => switch (id) {
          GeoLayerId.ground => _decimal(units.toDisplay(point.groundTemperature, Measure.temperature), language),
          GeoLayerId.depth => atDepth == null ? '–' : '${units.toDisplay(atDepth, Measure.temperature).round()}',
          GeoLayerId.heatflow => q == null ? '–' : '${q.round()}',
        };
    final title = switch (geoLayer) {
      GeoLayerId.ground => t.groundTempTitle,
      GeoLayerId.depth => t.depthTempTitleFor(units.round(depth.toDouble(), Measure.distance)),
      GeoLayerId.heatflow => t.heatFlowTitle,
    };
    final missing = geoLayer != GeoLayerId.ground && q == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headline(p, title, value(geoLayer), missing ? '' : (geoLayer == GeoLayerId.heatflow ? geo[geoLayer].unit : units.symbol(Measure.temperature)),
            geoLayer == GeoLayerId.ground ? t.nearSurface : ''),
        if (point.depths.isNotEmpty && !phone) ...[
          const SizedBox(height: 8),
          _DepthProfile(
            depths: point.depths,
            selected: geoLayer == GeoLayerId.depth ? depth : null,
            color: accent,
            onDepth: onDepth,
          ),
        ],
        if (q == null) ...[
          const SizedBox(height: 8),
          Text(t.noHeatFlowNearby, style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.35)),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            for (final id in GeoLayerId.values) ...[
              if (id != GeoLayerId.ground) const SizedBox(width: 6),
              Expanded(
                child: _MetricTile(
                  label: _geoShort(t, id),
                  value: value(id),
                  unit: switch (id) {
                    GeoLayerId.ground => units.symbol(Measure.temperature),
                    GeoLayerId.depth => '${units.symbol(Measure.temperature)} · ${units.round(depth.toDouble(), Measure.distance)}',
                    GeoLayerId.heatflow => geo[id].unit,
                  },
                  selected: id == geoLayer,
                  accent: geo[id].accent,
                  onTap: () => onGeoLayer(id),
                ),
              ),
            ],
          ],
        ),
        if (!phone) ...[
          const SizedBox(height: 10),
          Text(
            '${t.depthEstimateNoteFor(_decimal(point.conductivity, language))} ${point.source}',
            style: TextStyle(fontSize: 10.5, color: p.muted),
          ),
        ],
      ],
    );
  }

  Widget _hydroBody(AppStrings t, WeShapePalette p, HydroPoint point, Color accent) {
    String value(HydroLayerId id) => switch (id) {
          HydroLayerId.potential => _number(point.potentialKw, language),
          HydroLayerId.flow => _number(units.toDisplay(point.availableFlow, Measure.flow), language),
          HydroLayerId.head => _number(units.toDisplay(point.headM, Measure.length), language),
        };
    final title = switch (hydroLayer) {
      HydroLayerId.potential => t.hydroPotentialTitle,
      HydroLayerId.flow => t.riverFlowTitle,
      HydroLayerId.head => t.headTitle,
    };
    final away = units.distance(point.distanceKm < 0.05 ? 0.05 : point.distanceKm);
    final hydroUnit = switch (hydroLayer) {
      HydroLayerId.potential => hydro[hydroLayer].unit,
      HydroLayerId.flow => units.symbol(Measure.flow),
      HydroLayerId.head => units.symbol(Measure.length),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headline(p, title, value(hydroLayer), hydroUnit, t.riverAwayFor(away)),
        if (!phone) ...[
          const SizedBox(height: 8),
          _FlowBars(
            values: [
              for (final q in [point.driestMonthFlow, point.meanFlow, point.wettestMonthFlow]) units.toDisplay(q, Measure.flow),
            ],
            labels: [t.driestMonth, t.averageFlow, t.wettestMonth],
            color: hydro[HydroLayerId.flow].accent,
            language: language,
          ),
        ],
        if (point.headM < 0.5) ...[
          const SizedBox(height: 8),
          Text(t.flatReachNote, style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.35)),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            for (final id in HydroLayerId.values) ...[
              if (id != HydroLayerId.potential) const SizedBox(width: 6),
              Expanded(
                child: _MetricTile(
                  label: _hydroShort(t, id),
                  value: value(id),
                  unit: hydro[id].unit,
                  selected: id == hydroLayer,
                  accent: hydro[id].accent,
                  onTap: () => onHydroLayer(id),
                ),
              ),
            ],
          ],
        ),
        if (!phone) ...[
          const SizedBox(height: 10),
          Text(
            '${t.ecologicalFlowNoteFor((point.ecologicalShare * 100).round())} ${point.source} · CC BY 4.0',
            style: TextStyle(fontSize: 10.5, color: p.muted),
          ),
        ],
      ],
    );
  }
}

/// Mean flow of the driest month, the year and the wettest month, as three bars.
class _FlowBars extends StatelessWidget {
  const _FlowBars({
    required this.values,
    required this.labels,
    required this.color,
    required this.language,
    this.highlight = 1,
    this.unit = '',
  });

  final List<double> values;
  final List<String> labels;
  final Color color;
  final String language;

  /// The bar drawn strongest (the average month); -1 draws them all alike.
  final int highlight;

  /// Written after each number, e.g. " kt".
  final String unit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final max = values.fold<double>(0, math.max);
    return TweenAnimationBuilder<double>(
      key: ValueKey(values.join(',')),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, grow, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${_number(values[i], language)}$unit',
                      style: _mono(9.5, i == highlight || highlight < 0 ? p.text : p.muted)),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: 38,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        height: 38 * (0.08 + 0.92 * values[i] / (max == 0 ? 1 : max)) * grow,
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [color.withValues(alpha: i == highlight || highlight < 0 ? 1 : 0.7), color.withValues(alpha: 0.3)],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: _mono(9, p.muted)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Estimated temperature at each depth as bars; a bar picks that depth for the map.
class _DepthProfile extends StatelessWidget {
  const _DepthProfile({required this.depths, required this.selected, required this.color, required this.onDepth});

  final List<GeoDepth> depths;
  final int? selected;
  final Color color;
  final ValueChanged<int> onDepth;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final max = depths.fold<double>(0, (m, d) => math.max(m, d.temperature));
    return TweenAnimationBuilder<double>(
      key: ValueKey(depths.map((d) => d.temperature).join(',')),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, grow, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < depths.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onDepth(depths[i].depthKm),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${context.units.toDisplay(depths[i].temperature, Measure.temperature).round()}',
                          style: _mono(9.5, depths[i].depthKm == selected ? p.text : p.muted)),
                      const SizedBox(height: 2),
                      SizedBox(
                        height: 38,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 250),
                            opacity: selected == null || depths[i].depthKm == selected ? 1 : 0.55,
                            child: Container(
                              height: 38 * (0.12 + 0.88 * depths[i].temperature / (max <= 0 ? 1 : max)) * grow,
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [color, color.withValues(alpha: 0.35)],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(context.units.round(depths[i].depthKm.toDouble(), Measure.distance), style: _mono(9, p.muted)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Mean wind speed at each height as bars; a bar picks that height for the map.
class _HeightProfile extends StatelessWidget {
  const _HeightProfile({
    required this.speeds,
    required this.selected,
    required this.color,
    required this.language,
    required this.onHeight,
  });

  final List<WindSpeedAt> speeds;
  final int? selected;
  final Color color;
  final String language;
  final ValueChanged<int> onHeight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final max = speeds.fold<double>(0, (m, s) => math.max(m, s.speed));
    return TweenAnimationBuilder<double>(
      key: ValueKey(speeds.isEmpty ? 0 : speeds.first.speed),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, grow, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < speeds.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onHeight(speeds[i].height),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _decimal(context.units.toDisplay(speeds[i].speed, Measure.speed), language),
                        style: _mono(9.5, speeds[i].height == selected ? p.text : p.muted),
                      ),
                      const SizedBox(height: 2),
                      SizedBox(
                        height: 38,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 250),
                            opacity: selected == null || speeds[i].height == selected ? 1 : 0.55,
                            child: Container(
                              height: 38 * (0.12 + 0.88 * speeds[i].speed / (max == 0 ? 1 : max)) * grow,
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [color, color.withValues(alpha: 0.35)],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(context.units.round(speeds[i].height.toDouble(), Measure.length), style: _mono(9, p.muted)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final String value;
  final String unit;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.14) : p.text.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? accent : Colors.transparent),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: p.muted)),
              const SizedBox(height: 1),
              Text(value, maxLines: 1, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
              Text(unit.isEmpty ? ' ' : unit, maxLines: 1, style: TextStyle(fontSize: 9.5, color: p.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthlyBars extends StatelessWidget {
  const _MonthlyBars({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final max = values.fold<double>(0, math.max);
    return Column(
      children: [
        SizedBox(
          height: 34,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(values.first),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (context, grow, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < values.length; i++) ...[
                  if (i > 0) const SizedBox(width: 3),
                  Expanded(
                    child: Container(
                      height: 34 * (0.12 + 0.88 * values[i] / (max == 0 ? 1 : max)) * grow,
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [color, color.withValues(alpha: 0.35)],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text('J', style: _mono(9, p.muted)), Text('D', style: _mono(9, p.muted))],
        ),
      ],
    );
  }
}

class _TiltFigure extends StatelessWidget {
  const _TiltFigure({required this.angle, required this.color, required this.south});

  final double angle;
  final Color color;
  final String south;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: angle),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        builder: (context, a, _) => CustomPaint(
          painter: _TiltPainter(angle: a, color: color, line: p.muted, text: p.text, south: south),
        ),
      ),
    );
  }
}

class _TiltPainter extends CustomPainter {
  _TiltPainter({required this.angle, required this.color, required this.line, required this.text, required this.south});

  final double angle;
  final Color color;
  final Color line;
  final Color text;
  final String south;

  @override
  void paint(Canvas canvas, Size size) {
    final ground = size.height - 6;
    final x0 = size.width * 0.09;
    // Dashed ground line.
    final dash = Paint()
      ..color = line
      ..strokeWidth = 1.5;
    for (var x = x0; x < size.width * 0.9; x += 6) {
      canvas.drawLine(Offset(x, ground), Offset(math.min(x + 3, size.width * 0.9), ground), dash);
    }
    final rad = angle * math.pi / 180;
    final len = size.width * 0.55;
    // Angle arc.
    canvas.drawArc(
      Rect.fromCircle(center: Offset(x0, ground), radius: 42),
      -rad,
      rad,
      false,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    // The panel.
    canvas.drawLine(
      Offset(x0, ground),
      Offset(x0 + len * math.cos(rad), ground - len * math.sin(rad)),
      Paint()
        ..color = color
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    _text(canvas, '${angle.round()}°', Offset(x0 + 52, ground - 20), TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600));
    _text(canvas, '$south →', Offset(size.width * 0.9, 0), TextStyle(color: line, fontSize: 10, fontWeight: FontWeight.w600), alignRight: true);
  }

  void _text(Canvas canvas, String s, Offset at, TextStyle style, {bool alignRight = false}) {
    final tp = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, alignRight ? at - Offset(tp.width, 0) : at);
  }

  @override
  bool shouldRepaint(_TiltPainter old) =>
      old.angle != angle || old.color != color || old.line != line || old.text != text || old.south != south;
}

// ==================================================================== dock

enum _Resource { solar, wind, hydro, geothermal, biomass }

class _Dock extends StatelessWidget {
  const _Dock({
    required this.phone,
    required this.resource,
    required this.layer,
    required this.layers,
    required this.windLayer,
    required this.wind,
    required this.height,
    required this.hydro,
    required this.hydroLayer,
    required this.geo,
    required this.geoLayer,
    required this.depth,
    required this.bio,
    required this.bioLayer,
    required this.language,
    required this.onResource,
    required this.onLayer,
    required this.onWindLayer,
    required this.onHeight,
    required this.onHydroLayer,
    required this.onGeoLayer,
    required this.onDepth,
    required this.onBioLayer,
    required this.checked,
  });

  final bool phone;
  final _Resource resource;
  final SolarLayerId layer;
  final SolarLayers layers;
  final WindLayerId windLayer;
  final WindLayers wind;
  final int height;
  final HydroLayers hydro;
  final HydroLayerId hydroLayer;
  final GeoLayers geo;
  final GeoLayerId geoLayer;
  final int depth;
  final BioLayers bio;
  final BioLayerId bioLayer;
  final String language;
  final ValueChanged<_Resource> onResource;
  final ValueChanged<SolarLayerId> onLayer;
  final ValueChanged<WindLayerId> onWindLayer;
  final ValueChanged<int> onHeight;
  final ValueChanged<HydroLayerId> onHydroLayer;
  final ValueChanged<GeoLayerId> onGeoLayer;
  final ValueChanged<int> onDepth;
  final ValueChanged<BioLayerId> onBioLayer;
  final Set<_Resource> checked;

  /// Hydro and geothermal open once the backend reports their data is there.
  bool _known(_Resource r) => r == _Resource.solar || r == _Resource.wind || checked.contains(r);

  bool _ready(_Resource r) =>
      r == _Resource.solar ||
      r == _Resource.wind ||
      (r == _Resource.hydro && hydro.available) ||
      (r == _Resource.geothermal && geo.available) ||
      (r == _Resource.biomass && bio.available);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final units = context.units;
    final isWind = resource == _Resource.wind;

    final resources = [
      for (final r in _Resource.values)
        _ResourceButton(
          icon: _icon(r),
          label: _resourceName(t, r),
          // Solar and wind always work; the others wait for the backend's answer before
          // they show either "Soon" or open.
          soon: _ready(r) || !_known(r) ? null : t.comingSoon,
          selected: r == resource,
          phone: phone,
          onTap: _ready(r) ? () => onResource(r) : null,
        ),
    ];

    // Layer chips, legend and scale for the current resource.
    final List<Widget> chips;
    final String legend;
    final String low;
    final String high;
    final List<Color> colors;
    if (resource == _Resource.biomass) {
      final info = bio[bioLayer];
      chips = [
        for (final id in BioLayerId.values)
          _LayerChip(label: _bioShort(t, id), selected: id == bioLayer, accent: info.accent, onTap: () => onBioLayer(id)),
      ];
      legend = switch (bioLayer) {
        BioLayerId.density => t.legendBioDensity,
        BioLayerId.resource => t.legendBioResourceFor(units.round(25, Measure.distance)),
        BioLayerId.energy => t.legendBioEnergyFor(units.round(25, Measure.distance)),
      };
      low = _group(info.min.round(), language);
      high = '${_group(info.max.round(), language)}+';
      colors = info.colors;
    } else if (resource == _Resource.geothermal) {
      final info = geo[geoLayer];
      chips = [
        for (final id in GeoLayerId.values)
          _LayerChip(label: _geoShort(t, id), selected: id == geoLayer, accent: info.accent, onTap: () => onGeoLayer(id)),
      ];
      legend = switch (geoLayer) {
        GeoLayerId.ground => t.legendGroundTempFor(units.symbol(Measure.temperature)),
        GeoLayerId.depth => t.legendDepthTempFor(units.round(depth.toDouble(), Measure.distance), units.symbol(Measure.temperature)),
        GeoLayerId.heatflow => t.legendHeatFlow,
      };
      final (lo, hi) = info.rangeAt(depth);
      final temp = geoLayer != GeoLayerId.heatflow;
      low = '${(temp ? units.toDisplay(lo, Measure.temperature) : lo).round()}';
      high = '${(temp ? units.toDisplay(hi, Measure.temperature) : hi).round()}';
      colors = info.colors;
    } else if (resource == _Resource.hydro) {
      final info = hydro[hydroLayer];
      chips = [
        for (final id in HydroLayerId.values)
          _LayerChip(label: _hydroShort(t, id), selected: id == hydroLayer, accent: info.accent, onTap: () => onHydroLayer(id)),
      ];
      legend = switch (hydroLayer) {
        HydroLayerId.potential => t.legendHydroPotential,
        HydroLayerId.flow => t.legendRiverFlowFor(units.symbol(Measure.flow)),
        HydroLayerId.head => t.legendHeadFor(units.symbol(Measure.length)),
      };
      final measure = switch (hydroLayer) {
        HydroLayerId.flow => Measure.flow,
        HydroLayerId.head => Measure.length,
        HydroLayerId.potential => null,
      };
      double shown(double v) => measure == null ? v : units.toDisplay(v, measure);
      low = _number(shown(info.min), language);
      high = '${_number(shown(info.max), language)}+';
      colors = info.colors;
    } else if (isWind) {
      final info = wind[windLayer];
      chips = [
        for (final id in WindLayerId.values)
          _LayerChip(label: _windShort(t, id), selected: id == windLayer, accent: info.accent, onTap: () => onWindLayer(id)),
      ];
      legend = switch (windLayer) {
        WindLayerId.speed => t.legendWindSpeedFor(units.round(100, Measure.length), units.symbol(Measure.speed)),
        WindLayerId.power => t.legendPowerDensityFor(units.round(100, Measure.length)),
        WindLayerId.height => t.legendWindSpeedFor(units.round(height.toDouble(), Measure.length), units.symbol(Measure.speed)),
      };
      final speed = windLayer != WindLayerId.power;
      low = _group((speed ? units.toDisplay(info.min, Measure.speed) : info.min).round(), language);
      high = _group((speed ? units.toDisplay(info.max, Measure.speed) : info.max).round(), language);
      colors = info.colors;
    } else {
      final info = layers[layer];
      chips = [
        for (final id in SolarLayerId.values)
          _LayerChip(label: _short(t, id), selected: id == layer, accent: info.accent, onTap: () => onLayer(id)),
      ];
      legend = _legend(t, layer);
      low = _legendNumber(info.min, layer, language);
      high = _legendNumber(info.max, layer, language);
      colors = info.colors;
    }

    final dock = Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
        boxShadow: const [BoxShadow(color: Color(0x50102040), blurRadius: 40, offset: Offset(0, 18), spreadRadius: -20)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (phone)
            Row(children: [for (final b in resources) Expanded(child: b)])
          else
            // A narrow window (but wider than a phone): shrink the row a little rather than
            // cut off the last button.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < resources.length; i++) ...[if (i > 0) const SizedBox(width: 2), resources[i]],
              ]),
            ),
          const SizedBox(height: 6),
          Container(height: 1, color: p.border),
          const SizedBox(height: 5),
          Wrap(alignment: WrapAlignment.center, spacing: 2, children: chips),
          if (isWind && windLayer == WindLayerId.height) ...[
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 2,
              children: [
                for (final h in wind.heights)
                  _HeightChip(label: units.round(h.toDouble(), Measure.length), selected: h == height, accent: wind[WindLayerId.height].accent, onTap: () => onHeight(h)),
              ],
            ),
          ],
          if (resource == _Resource.geothermal && geoLayer == GeoLayerId.depth) ...[
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 2,
              children: [
                for (final d in geo.depths)
                  _HeightChip(label: units.round(d.toDouble(), Measure.distance), selected: d == depth, accent: geo[GeoLayerId.depth].accent, onTap: () => onDepth(d)),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
            child: Row(
              mainAxisSize: phone ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (!phone) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Text(legend, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: p.muted)),
                  ),
                  const SizedBox(width: 10),
                ],
                Text(low, style: _mono(10, p.muted)),
                const SizedBox(width: 8),
                SizedBox(
                  width: phone ? null : 180,
                  child: phone ? null : _LegendBar(colors: colors),
                ),
                if (phone) Expanded(child: _LegendBar(colors: colors)),
                const SizedBox(width: 8),
                Text(high, style: _mono(10, p.muted)),
              ],
            ),
          ),
        ],
      ),
    );
    return phone ? dock : IntrinsicWidth(child: dock);
  }

  static IconData _icon(_Resource r) => switch (r) {
        _Resource.solar => Icons.wb_sunny_outlined,
        _Resource.wind => Icons.air_rounded,
        _Resource.hydro => Icons.water_drop_outlined,
        _Resource.geothermal => Icons.thermostat_outlined,
        _Resource.biomass => Icons.eco_outlined,
      };

  static String _resourceName(AppStrings t, _Resource r) => switch (r) {
        _Resource.solar => t.resourceSolar,
        _Resource.wind => t.resourceWind,
        _Resource.hydro => t.resourceHydro,
        _Resource.geothermal => t.resourceGeothermal,
        _Resource.biomass => t.resourceBiomass,
      };
}

/// One of the heights (10 … 200 m) under the "By height" layer.
class _HeightChip extends StatelessWidget {
  const _HeightChip({required this.label, required this.selected, required this.accent, required this.onTap});

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.24) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(label, style: _mono(11, selected ? p.text : p.muted).copyWith(fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _LegendBar extends StatelessWidget {
  const _LegendBar({required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        height: 6,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), gradient: LinearGradient(colors: colors)),
      );
}

class _ResourceButton extends StatelessWidget {
  const _ResourceButton({
    required this.icon,
    required this.label,
    required this.soon,
    required this.selected,
    required this.phone,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? soon;
  final bool selected;
  final bool phone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = selected ? p.onPrimary : (soon != null ? p.muted.withValues(alpha: 0.6) : p.muted);
    final badge = soon == null
        ? null
        : Container(
            padding: EdgeInsets.symmetric(horizontal: phone ? 3 : 4, vertical: 1),
            decoration: BoxDecoration(border: Border.all(color: p.border), borderRadius: BorderRadius.circular(4)),
            child: Text(
              soon!.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: phone ? 7 : 8.5, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: p.muted),
            ),
          );
    final text = Text(label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: phone ? 10 : 13, fontWeight: FontWeight.w600, color: color));

    final content = phone
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(height: 3),
            text,
            if (badge != null) ...[const SizedBox(height: 2), badge],
          ])
        : Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 7),
            text,
            if (badge != null) ...[const SizedBox(width: 6), badge],
          ]);

    return Tooltip(
      message: soon ?? '',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          mouseCursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            padding: phone ? const EdgeInsets.fromLTRB(2, 8, 2, 7) : const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              gradient: selected ? p.primaryGradient : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

class _LayerChip extends StatelessWidget {
  const _LayerChip({required this.label, required this.selected, required this.accent, required this.onTap});

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.22) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: selected ? p.text : p.muted),
          ),
        ),
      ),
    );
  }
}

class _ZoomButtons extends StatelessWidget {
  const _ZoomButtons({required this.onIn, required this.onOut});

  final VoidCallback onIn;
  final VoidCallback onOut;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    Widget button(String label, String tip, VoidCallback onTap) => Tooltip(
          message: tip,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Center(child: Text(label, style: TextStyle(fontSize: 18, color: p.text))),
            ),
          ),
        );
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: p.border), borderRadius: BorderRadius.circular(10)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            button('+', t.zoomIn, onIn),
            Container(height: 1, width: 36, color: p.border),
            button('−', t.zoomOut, onOut),
          ],
        ),
      ),
    );
  }
}

// ==================================================================== helpers

class _GradientButton extends StatelessWidget {
  const _GradientButton({required this.size, required this.tooltip, required this.onTap, required this.child});

  final double size;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            width: size,
            height: size,
            decoration: BoxDecoration(gradient: p.primaryGradient, borderRadius: BorderRadius.circular(8)),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

String _title(AppStrings t, SolarLayerId id) => switch (id) {
      SolarLayerId.gti => t.irradiationTitle,
      SolarLayerId.pvout => t.pvProductionTitle,
      SolarLayerId.opta => t.optimumTiltTitle,
    };

String _short(AppStrings t, SolarLayerId id) => switch (id) {
      SolarLayerId.gti => t.layerIrradiation,
      SolarLayerId.pvout => t.layerPvProduction,
      SolarLayerId.opta => t.layerOptimumTilt,
    };

String _legend(AppStrings t, SolarLayerId id) => switch (id) {
      SolarLayerId.gti => t.legendIrradiation,
      SolarLayerId.pvout => t.legendPvProduction,
      SolarLayerId.opta => t.legendOptimumTilt,
    };

String _windShort(AppStrings t, WindLayerId id) => switch (id) {
      WindLayerId.speed => t.layerWindSpeed,
      WindLayerId.power => t.layerPowerDensity,
      WindLayerId.height => t.layerByHeight,
    };

String _bioShort(AppStrings t, BioLayerId id) => switch (id) {
      BioLayerId.density => t.layerBioDensity,
      BioLayerId.resource => t.layerBioResource,
      BioLayerId.energy => t.layerBioEnergy,
    };

String _geoShort(AppStrings t, GeoLayerId id) => switch (id) {
      GeoLayerId.ground => t.layerGroundTemp,
      GeoLayerId.depth => t.layerAtDepth,
      GeoLayerId.heatflow => t.layerHeatFlow,
    };

String _hydroShort(AppStrings t, HydroLayerId id) => switch (id) {
      HydroLayerId.potential => t.layerHydroPotential,
      HydroLayerId.flow => t.layerRiverFlow,
      HydroLayerId.head => t.layerHead,
    };

/// Numbers as each language writes them (core/units/units.dart).
String _number(double v, String language) => formatNumber(v, language);
String _decimal(double v, String language) => formatDecimal(v, language);

String _format(double v, SolarLayerId id, String language) =>
    id == SolarLayerId.opta ? '${v.round()}°' : _group((v / 5).round() * 5, language);

String _legendNumber(double v, SolarLayerId id, String language) =>
    id == SolarLayerId.opta ? '${v.round()}°' : _group(v.round(), language);

String _group(int v, String language) => groupDigits(v, language);

String _coordinates(double lat, double lon) =>
    '${lat.abs().toStringAsFixed(2)}° ${lat >= 0 ? 'N' : 'S'} · ${lon.abs().toStringAsFixed(2)}° ${lon >= 0 ? 'E' : 'W'}';

TextStyle _mono(double size, Color color) => WeShapeTheme.useGoogleFonts
    ? GoogleFonts.jetBrainsMono(fontSize: size, color: color)
    : TextStyle(fontFamily: 'monospace', fontSize: size, color: color);
