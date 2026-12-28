import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/app_localizations.dart';
import '../../core/i18n/countries.dart';
import '../../core/models/user_profile.dart';
import '../../core/theme/weshape_palette.dart';
import '../../core/units/units.dart';
import '../../core/widgets/auth_layout.dart';
import '../../core/widgets/error_line.dart';
import '../../core/widgets/language_menu.dart';
import '../../core/widgets/theme_switch.dart';
import '../../core/widgets/units_field.dart';
import '../../core/widgets/weshape_logo.dart';
import '../profile/profile_controller.dart';
import '../assessment/assessment_flow.dart';
import '../assessment/home_answers.dart';
import '../assessment/saved_assessments_page.dart';
import '../installers/installers_page.dart';
import 'map/resource_map.dart';
import 'nav_tabs.dart';
import 'tab_memory.dart';

/// The signed-in home: the header with the tabs (map, assessment, saved assessments,
/// installers) and under it the resource map. The others are full pages that slide
/// in over the map; the map stays alive underneath, so it keeps its place and selection.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// After a reload, the tab the person was on (Gál Timea, 2026-12-15); otherwise the map.
  HomeTab _tab = HomeTab.values.where((t) => t.name == TabMemory.read()).firstOrNull ?? HomeTab.map;

  /// The home assessment's answers live here, so they survive switching tabs.
  final _answers = HomeAnswers();

  /// A new visit opens on the map; a reload of the page goes back to the tab it was on ([TabMemory]). The
  /// assessment remembers its own place: opening it goes on at the question where the person stopped.
  static const _oldTabKey = 'home.tab';

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    // Someone who left to find a bill continues where they stopped, once they open the assessment.
    await _answers.restore();
    try {
      // The tab used to be kept; it no longer is.
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_oldTabKey);
    } catch (_) {
      // Storage can be off (private window).
    }
  }

  @override
  void dispose() {
    _answers.dispose();
    super.dispose();
  }

  /// The assessment's place step sent the person to the map to click a point.
  bool _picking = false;

  void _go(HomeTab tab) {
    // Another tab: a red error line from before goes (Gál Timea, 2026-12-05).
    if (tab != _tab) ErrorLine.clear();
    if (tab != _tab || _picking) {
      setState(() {
        _tab = tab;
        _picking = false;
      });
    }
    TabMemory.write(tab.name);
  }

  /// "Assess this place" on the map card: the place becomes the assessment's, and the
  /// assessment opens at the place step so the person sees it and continues from there.
  ///
  /// With an assessment of another place under way, it asks first (Gál Timea, 2026-11-21): finish that
  /// one (back to where it stopped, this place left out), or start a new one here (the old one is
  /// deleted). Closing the question stays on the map. Picking a point for the assessment's own
  /// place step is not a new assessment, so it does not ask.
  Future<void> _assess(AssessmentPlace place) async {
    final a = _answers;
    final old = a.place;
    final samePlace = old != null && (old.lat - place.lat).abs() < 1e-6 && (old.lon - place.lon).abs() < 1e-6;
    if (!_picking && a.started && !samePlace && (old != null || a.screen != 'place')) {
      final choice = await _askBusy();
      if (!mounted || choice == null) return;
      if (choice == _Busy.finish) {
        _go(HomeTab.assessment);
        return;
      }
      a.reset();
    }
    a.update((x) {
      x.place = place;
      if (x.screen == 'audience') x.screen = 'place';
    });
    _go(HomeTab.assessment);
  }

  Future<_Busy?> _askBusy() {
    final t = context.t;
    final p = context.palette;
    return showDialog<_Busy>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: p.error, size: 32),
        title: Text(t.assessBusyTitle),
        content: Text(t.assessBusyBody, style: TextStyle(color: p.error, fontSize: 14, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(_Busy.finish), child: Text(t.assessBusyContinue)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(context).pop(_Busy.startNew),
            child: Text(t.assessBusyNew),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileController>().profile!;
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < 700;
    // The tabs go in the header when they fit next to the language, theme and log-out
    // controls; otherwise they get a strip of their own under it.
    final inHeader = !phone && width >= HeaderTabs.widthFor(context) + 640;

    final Widget page = switch (_tab) {
      HomeTab.map => const SizedBox.shrink(key: ValueKey('map')),
      HomeTab.assessment => AssessmentFlow(
          key: const ValueKey('assessment'),
          answers: _answers,
          countryCode: profile.country,
          // Picking a point on the map: the map shows, and confirming the point goes back to the assessment.
          // A reload while picking goes back to the assessment, where the picking started.
          onPickOnMap: () => setState(() {
            _tab = HomeTab.map;
            _picking = true;
            TabMemory.write(HomeTab.assessment.name);
          }),
          onBackToMap: () => _go(HomeTab.map),
        ),
      HomeTab.saved => SavedAssessmentsPage(key: const ValueKey('saved'), onNew: () => _go(HomeTab.assessment)),
      HomeTab.installers => InstallersPage(key: const ValueKey('installers'), countryCode: profile.country),
    };

    return Stack(
      children: [
        Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              profile: profile,
              answers: _answers,
              phone: phone,
              tabs: inHeader ? HeaderTabs(current: _tab, onSelect: _go) : null,
            ),
            if (!inHeader)
              Container(
                color: context.palette.surface,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                alignment: Alignment.center,
                child: StripTabs(current: _tab, onSelect: _go),
              ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ListenableBuilder(
                      listenable: _answers,
                      builder: (context, _) => ResourceMap(
                        countryCode: profile.country,
                        active: _tab == HomeTab.map,
                        onAssess: _assess,
                        picking: _picking,
                        onCancelPick: () => _go(HomeTab.assessment),
                        // The question about something new shows the map under its page.
                        peek: _tab == HomeTab.assessment &&
                                (_answers.screen == 'newThing' || _answers.screen == 'plot' || _answers.screen == 'gardenFree')
                            ? _answers.place
                            : null,
                        // The plot step: our estimate of the plot, its corners dragged by the person.
                        peekPlot: _answers.screen == 'plot' || _answers.screen == 'gardenFree' ? _answers.plotShown : null,
                        peekPlotEditable: _answers.screen == 'plot',
                        onPeekPlot: (corners) => _answers.update((x) => x.setPlot(corners)),
                        peekMark: _answers.newThing == true &&
                                _answers.editing != null &&
                                _answers.newLat != null &&
                                _answers.newLon != null
                            ? (_answers.newLat!, _answers.newLon!)
                            : null,
                        // Every thing marked; the one being worked on with its outline.
                        // The free part of the garden: the parts drawn, and drawing more by dragging.
                        // Their building, when they drew it (the map's data does not have it).
                        peekShape: _answers.withDrawnHome(
                            _answers.screen == 'gardenFree'
                                ? _answers.gardenPartsGeoJson
                                : _answers.newThing == true
                                    ? _answers.thingsGeoJson
                                    : null,
                            // Its sides and its gaps to what is around, while it is worked on.
                            length: _answers.screen == 'newThing'
                                ? (m) => context.units.round(m, Measure.length)
                                : null),
                        // Their building drawn: none of the map's buildings is theirs.
                        peekNoMain: _answers.drawnHome != null,
                        peekDrawing: _answers.screen == 'gardenFree' ||
                            (_answers.screen == 'newThing' && _answers.drawingHome) ||
                            (_answers.newThing == true && _answers.drawingNew),
                        // Their building stands up while it is drawn, not only once it is done.
                        peekDrawSolid: _answers.screen == 'newThing' && _answers.drawingHome
                            ? _answers.drawingHomeHeightM
                            : null,
                        // The buildings and trees around their building as they drew it, too.
                        peekMoreAt: _answers.drawnHomeReadPoints,
                        peekReload: _answers.aroundReload,
                        peekHeightGuide: _answers.screen == 'newThing' ? _answers.heightGuide : null,
                        peekFailed: _answers.aroundState == 'failed',
                        peekDrawKeep: _answers.screen == 'newThing' && _answers.drawingHome && _answers.homeAddingPart,
                        peekDrawLine: _answers.screen != 'gardenFree' &&
                            !_answers.drawingHome &&
                            _answers.newKind == NewThingKind.treeRow,
                        // A double click marks where a thing is, once the answer is "yes": it moves
                        // the one being worked on, or starts the next one.
                        onPeekMark: (lat, lon) {
                          if (_answers.screen != 'newThing' ||
                              !_answers.pinDone ||
                              _answers.newThing != true || _answers.drawingNew || _answers.drawingHome) {
                            return;
                          }
                          _answers.update((x) => x.markAt(lat, lon));
                        },
                        // Its outline, drawn as a rectangle by dragging.
                        onPeekDrawn: (corners) => _answers.update((x) => x.screen == 'gardenFree'
                            ? x.addGardenPart(corners)
                            : x.drawingHome
                                ? x.setDrawnHome(corners)
                                : x.setNewOutline(corners)),
                        onPeekRoads: (roads) => _answers.update((x) => x.setRoads(roads)),
                        // The buildings around, with their heights written on them; a tap picks one.
                        onPeekBuildings: (found) => _answers.update((x) => x.setAround(found)),
                        onPeekTrees: (trees) => _answers.update((x) => x.setAroundTrees(trees)),
                        onPeekLoad: ({bool started = false, bool buildings = false, bool trees = false, bool failed = false}) {
                          if (started) {
                            _answers.aroundLoadStarted();
                          } else {
                            _answers.aroundLoadDone(buildings: buildings, trees: trees, failed: failed);
                          }
                        },
                        onPeekTap: (lat, lon, building) {
                          // Nothing while the surroundings load, nor on the plot step.
                          if (_answers.aroundLoading || _answers.screen != 'newThing' || _answers.drawingHome) return;
                          // A tree the person marked: open it again.
                          final mark = building == null ? null : RegExp(r'^thing-(\d+)').firstMatch(building);
                          if (mark != null) {
                            _answers.update((x) => x.editThing(int.parse(mark.group(1)!)));
                            return;
                          }
                          final id = building ?? _answers.aroundAt(lat, lon);
                          // Choosing their own building: the one tapped becomes theirs.
                          final isBuilding = _answers.around.any((b) => b['id'] == id && b['kind'] != 'tree');
                          if (_answers.aroundChoosing) {
                            // One of the buildings listed, or any other spot on the map (the
                            // base map shows buildings farther than the list): theirs is there.
                            _answers.update((x) => id != null && isBuilding ? x.makeMine(id) : x.choosePlaceAt(lat, lon));
                            return;
                          }
                          if (id != null) _answers.update((x) => x.aroundPicked = id);
                        },
                        peekLabels: {
                          for (final b in _answers.around)
                            b['id'] as String: context.units.round((b['heightM'] as num).toDouble(), Measure.length),
                        },
                        peekNumbers: _answers.aroundNumbers,
                        peekHeights: {
                          for (final b in _answers.around) b['id'] as String: (b['heightM'] as num).toDouble(),
                        },
                        peekMarkedTrees: _answers.markedTrees,
                        peekGone: {
                          for (final b in _answers.around) if (b['gone'] == true) b['id'] as String,
                          ..._answers.smallTreesGone,
                        },
                        peekSelected: _answers.aroundPicked,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 450),
                      reverseDuration: const Duration(milliseconds: 300),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0, 0.025), end: Offset.zero).animate(animation),
                          child: child,
                        ),
                      ),
                      layoutBuilder: (current, previous) => Stack(
                        fit: StackFit.expand,
                        children: [...previous, if (current != null) current],
                      ),
                      child: page,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
        ),
        // Something went wrong: a red line at the bottom middle (Gál Timea, 2026-12-05).
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Material(type: MaterialType.transparency, child: ErrorLineView()),
        ),
      ],
    );
  }
}

/// The answer to "you have an assessment in progress".
enum _Busy { finish, startNew }

class _Header extends StatelessWidget {
  const _Header({required this.profile, required this.answers, required this.phone, this.tabs});

  final UserProfile profile;
  final HomeAnswers answers;
  final bool phone;

  /// The tabs, when they fit in the header (left of the language menu).
  final Widget? tabs;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.t;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: phone ? 12 : 20, vertical: 10),
      color: p.surface,
      child: Row(
        children: [
          if (phone) const WeShapeMark(size: 36) else const WeShapeLogo(height: 40, withSlogan: false),
          const Spacer(),
          if (tabs != null) ...[tabs!, const SizedBox(width: 26)],
          // No boxes round the language and the sign-out in the header (Gál Timea, 2026-12-15).
          LanguageMenu(style: phone ? LanguageMenuStyle.flagOnly : LanguageMenuStyle.compact, framed: false),
          const SizedBox(width: 8),
          const ThemeSwitch(),
          const SizedBox(width: 8),
          if (phone)
            IconButton(
              tooltip: t.signOut,
              onPressed: () => context.read<AuthController>().signOut(),
              icon: Icon(Icons.logout_rounded, size: 20, color: p.text),
            )
          else
            TextButton.icon(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: p.text,
              ),
              onPressed: () => context.read<AuthController>().signOut(),
              icon: const Icon(Icons.logout_rounded, size: 16),
              label: Text(t.signOut, style: const TextStyle(fontSize: 13)),
            ),
          const SizedBox(width: 10),
          _AccountButton(profile: profile, answers: answers),
        ],
      ),
    );
  }
}

/// The initials (no "online" dot, Gál Timea 2026-12-15); opens a card with the person's details.
class _AccountButton extends StatelessWidget {
  const _AccountButton({required this.profile, required this.answers});

  final UserProfile profile;
  final HomeAnswers answers;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // No tooltip on hover; the name is still read out to screen readers.
    return Semantics(
      label: profile.displayName,
      button: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => showDialog<void>(context: context, builder: (_) => _AccountDialog(profile: profile, answers: answers)),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: p.primaryGradient),
                alignment: Alignment.center,
                child: Text(
                  profile.initials,
                  style: TextStyle(color: p.onPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountDialog extends StatelessWidget {
  const _AccountDialog({required this.profile, required this.answers});

  final UserProfile profile;
  final HomeAnswers answers;

  /// An assessment under way keeps its units: switching asks first, in red, and starts it again.
  Future<bool> _confirmSwitch(BuildContext context, UnitSystem to) async {
    final from = answers.unitSystem;
    if (!answers.started || from == null || from == to) return true;
    final t = context.t;
    final p = context.palette;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: p.error, size: 32),
        title: Text(t.unitsChangeTitle, style: TextStyle(color: p.error, fontWeight: FontWeight.w700)),
        content: Text(
          t.unitsChangeBodyFor(from == UnitSystem.us ? t.unitsUs : t.unitsMetric),
          style: TextStyle(color: p.error, fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.unitsChangeConfirm),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    answers.reset();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.t;
    final language = Localizations.localeOf(context).languageCode;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(profile.displayName, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: p.text)),
              const SizedBox(height: 2),
              Text(profile.email, style: TextStyle(fontSize: 13, color: p.muted)),
              if (profile.country != null) ...[
                const SizedBox(height: 8),
                Text(
                  '${Country(profile.country!, '').flag}  ${Countries.nameOf(profile.country!, language)}',
                  style: TextStyle(fontSize: 14, color: p.text),
                ),
              ],
              const SizedBox(height: 18),
              // Metric or US units: shown in full, so it is clear what they change.
              LabeledField(label: t.unitsLabel, child: UnitsField(beforeChange: (to) => _confirmSwitch(context, to))),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () {
                  final auth = context.read<AuthController>();
                  Navigator.of(context).pop();
                  auth.signOut();
                },
                icon: const Icon(Icons.logout_rounded, size: 16),
                label: Text(t.signOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
