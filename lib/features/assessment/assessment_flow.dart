import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/i18n/app_localizations.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/i18n/countries.dart';
import '../../core/i18n/local_calendars.dart';
import '../../core/report/report_file.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/weshape_palette.dart';
import '../../core/theme/weshape_theme.dart';
import '../../core/units/units.dart';
import '../../core/widgets/beckon.dart';
import '../../core/widgets/error_line.dart';
import '../../core/widgets/keyboard.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/search_dropdown.dart';
import '../../core/widgets/search_select.dart';
import '../../core/widgets/stage_background.dart';
import '../home/map/geocoder.dart';
import '../home/map/map_peek.dart';
import 'controls.dart';
import 'currencies.dart';
import 'floor_numbers.dart';
import 'home_3d.dart';
import 'home_answers.dart';
import 'page_frame.dart';
import 'roof_card.dart';
import 'roof_summary.dart';
import 'submission.dart';
import '../../core/widgets/shine.dart';

/// The assessment tab: the questions of the home path, one screen at a time. Which screens
/// appear depends on the answers (no gas questions without piped gas, and so on), so the
/// order is worked out again after every answer. The result comes next: its button is "Soon".
class AssessmentFlow extends StatefulWidget {
  const AssessmentFlow({
    super.key,
    required this.answers,
    required this.countryCode,
    required this.onPickOnMap,
    required this.onBackToMap,
  });

  final HomeAnswers answers;
  final String? countryCode;

  /// Switches to the map, where the person clicks a point and confirms it.
  final VoidCallback onPickOnMap;

  /// "Back to the map" on the first question: the home page with the map.
  final VoidCallback onBackToMap;

  /// Drawing their own building when the map does not have it is "coming soon" (Gál Timea, 2026-12-28).
  /// It works; false offers it again.
  static bool drawingSoon = true;

  @override
  State<AssessmentFlow> createState() => _AssessmentFlowState();
}

/// What our maps know about the chosen place, for the follow-up questions.
class _PlaceFacts {
  _PlaceFacts(this.place);

  final AssessmentPlace place;
  bool loading = true;

  /// Distance to the nearest river reach, when the river map has one.
  double? riverKm;

  /// Mean wind speed at 20 m, from the 10 m and 50 m values of the wind map.
  double? wind20;
}

/// Rivers further than this are not worth asking about for a home.
const _riverNearKm = 0.5;

/// Below this mean speed at 20 m a small turbine makes little power: no question.
const _windUseful = 3.0;

class _AssessmentFlowState extends State<AssessmentFlow> {
  _PlaceFacts? _facts;

  /// "Just one more question": shown for a moment before the last question.
  bool _oneMore = false;
  Timer? _oneMoreTimer;

  /// The step shown last: kept when its screen drops out of the steps.
  int _lastIndex = 0;

  /// The screen on show. Right after a change the new page is still sliding in, and its buttons are
  /// elsewhere: a second click meant for "Next" could land on "To the first question" (Gál Timea,
  /// 2026-12-15). The buttons take no clicks until the page is in place.
  String? _shownId;
  bool _settling = false;
  Timer? _settleTimer;
  static const _slide = Duration(milliseconds: 380);

  VoidCallback _settled(String what, VoidCallback action) => () {
        if (_settling) {
          debugPrint('Assessment: "$what" clicked while "$_shownId" was still coming in; ignored');
          return;
        }
        action();
      };

  HomeAnswers get _a => widget.answers;

  @override
  void initState() {
    super.initState();
    _a.addListener(_checkPlace);
    _checkPlace();
  }

  @override
  void dispose() {
    _a.removeListener(_checkPlace);
    _oneMoreTimer?.cancel();
    _settleTimer?.cancel();
    super.dispose();
  }

  /// A new place: ask the river and wind maps about it, in the background.
  void _checkPlace() {
    final place = _a.place;
    if (place == null) {
      _facts = null;
      return;
    }
    final known = _facts?.place;
    if (known != null && known.lat == place.lat && known.lon == place.lon) return;
    final facts = _facts = _PlaceFacts(place);
    final api = context.read<ApiClient>();
    Future.wait<double>([
      api.hydroPoint(place.lat, place.lon).then((h) => facts.riverKm = h.distanceKm).catchError((Object _) => 99.0),
      api.windPoint(place.lat, place.lon).then((w) {
        final s10 = w.speeds.where((s) => s.height == 10).firstOrNull?.speed;
        final s50 = w.speeds.where((s) => s.height == 50).firstOrNull?.speed;
        if (s10 != null && s50 != null && s10 > 0) {
          // Log-law between the two heights the map has.
          facts.wind20 = s10 * math.pow(s50 / s10, math.log(2) / math.log(5)).toDouble();
        }
        return 0.0;
      }).catchError((Object _) => 0.0),
    ]).whenComplete(() {
      facts.loading = false;
      if (mounted && identical(facts, _facts)) setState(() {});
    });
  }

  /// The last screen's button: after "check your answers?", the assessment is sent and kept with its
  /// report number (decided with Gál Timea, 2026-11-21: sent at the end with one button, every one kept).
  /// Once kept, the answers are cleared for a new assessment (Gál Timea, 2026-12-05); "Open report"
  /// shows the PDF in a new browser tab, "Close" only closes: the assessment is among the saved ones.
  Future<void> _finish() async {
    if (!await _confirmResult(context) || !mounted) return;
    // Until payment exists we pick the report type ourselves, for testing (Gál Timea, 2026-12-15).
    // Shown to everyone for now; later only to three test accounts (KAN-342).
    final tier = await showDialog<String>(context: context, builder: (context) => const _TestTierDialog());
    if (tier == null || !mounted) return;
    final t = context.t;
    final api = context.read<ApiClient>();
    final settings = context.read<SettingsController>();
    final body = submissionBody(
      answers: _a,
      language: settings.languageCode,
      country: widget.countryCode ?? settings.country ?? '',
      units: context.unitsNow.system,
      now: DateTime.now(),
    )..['tier'] = tier;
    final navigator = Navigator.of(context, rootNavigator: true);
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(width: 16),
              Expanded(child: Text(t.submitSaving)),
            ],
          ),
        ),
      ),
    ));
    try {
      final saved = await api.submitAssessment(body);
      navigator.pop();
      _a.reset();
      if (!mounted) return;
      final tab = await showDialog<PdfTab>(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: context.palette.green, size: 26),
              const SizedBox(width: 10),
              Flexible(child: Text(t.submitDoneTitle)),
            ],
          ),
          content: Text(t.submitDoneBodyFor(saved.reportNumber)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close)),
            // The tab is opened here, in the click itself: browsers block tabs opened after waiting.
            FilledButton(onPressed: () => Navigator.pop(context, openPdfTab(t.reportMaking)), child: Text(t.reportOpen)),
          ],
        ),
      );
      if (tab != null && mounted) await _openReport(saved.reportNumber, tab);
    } catch (e) {
      // Not kept: the network, the server, or (when the check refuses it) a fault in the app.
      navigator.pop();
      if (!mounted) return;
      final error = e is ApiException ? e : const ApiException(statusCode: 500);
      ErrorLine.show(error.assessmentMessage(t));
    }
  }

  /// Fetches the PDF report of a kept assessment and shows it in [tab].
  Future<void> _openReport(String reportNumber, PdfTab tab) async {
    final t = context.t;
    final api = context.read<ApiClient>();
    final navigator = Navigator.of(context, rootNavigator: true);
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(width: 16),
              Expanded(child: Text(t.reportMaking)),
            ],
          ),
        ),
      ),
    ));
    try {
      final pdf = await api.reportPdf(reportNumber);
      navigator.pop();
      tab.show(pdf, reportFileName(reportNumber));
    } catch (e) {
      navigator.pop();
      tab.close();
      if (!mounted) return;
      final error = e is ApiException ? e : const ApiException(statusCode: 500);
      ErrorLine.show(error.assessmentMessage(t));
    }
  }

  /// Next screen; the last question is announced first ("Just one more question").
  void _next(List<String> steps, int index) {
    final next = steps[index + 1];
    if (next != steps.last) {
      _a.update((a) => a.screen = next);
      return;
    }
    setState(() => _oneMore = true);
    _oneMoreTimer?.cancel();
    _oneMoreTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _oneMore = false);
      _a.update((a) => a.screen = next);
    });
  }

  Future<void> _confirmReset() async {
    final t = context.t;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.resetTitle),
        content: Text(t.resetBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(t.resetConfirm)),
        ],
      ),
    );
    if (ok ?? false) _a.reset();
  }

  bool get _land => _a.spaces.contains(Space.garden) || _a.spaces.contains(Space.land) || _a.spaces.contains(Space.notSure);

  bool get _askAnimals => _land;
  bool get _askRiver => (_facts?.riverKm ?? 99) <= _riverNearKm;
  bool get _askWind =>
      (_facts?.wind20 ?? 0) >= _windUseful && _a.type == BuildingType.house && (_land || _a.spaces.contains(Space.roof));
  bool get _askFollowUps => (_facts?.loading ?? false) || _askAnimals || _askRiver || _askWind;

  /// The screens to show, in order, for the answers so far.
  List<String> _steps() {
    final a = _a;
    final mains = a.sources.contains(Source.mains);
    return [
      'audience',
      'place',
      // Right after the place, over its map: what the map does not show yet (a new building,
      // trees, a pool), so everything after can count with how the place really is (Gál Timea,
      // 2026-11-29).
      'newThing',
      // Then their plot, round the building they said is theirs (Gál Timea, 2026-11-29).
      if (a.mainBuilding != null) 'plot',
      // And their building in 3D, with its plot and what is round it (Gál Timea, 2026-11-29).
      if (a.mainBuilding != null) 'home3d',
      // What powers what now, then what to power when going green (Gál Timea, 2026-12-04, agreed
      // with the engineer); the old "Where does the energy come from?" follows from the first.
      'powers',
      'uses',
      // A few questions on each use ticked as new (Gál Timea, 2026-12-05).
      if (a.asksNewUses) 'newUses',
      if (a.uses.contains(Use.heating)) ...[
        'building',
        'era',
        if (a.oldBuilding) 'renovation',
        'insulation',
        'windows',
        // The doors, after the windows (Gál Timea, 2026-12-05).
        'doors',
      ],
      // Hot water or cooking without heating: the building questions are not asked, but the number of
      // people is what hot water and cooking are worked out from (KAN-341).
      if (a.asksPeople && !a.uses.contains(Use.heating)) 'people',
      if (mains) ...['cuts', 'electricity', 'paid'],
      if (a.sources.contains(Source.pipedGas)) 'gas',
      if (a.hasFuels) 'fuels',
      // "Where do you have free room?" is not asked: the places follow the drawing, and the
      // last step marks where nothing should go (Gál Timea, 2026-12-05).
      // Drawn on the map (plot or flat): the sizes come from the drawing, not asked (Gál Timea,
      // 2026-12-05): the roof as drawn, the garden the plot less the house, a flat's yard as drawn.
      if (a.hasPlaces && !a.fromSurvey) 'sizes',
      // The free part of the garden, drawn on the plot.
      if (a.hasPlaces && !a.fromSurvey && a.gardenFromPlot && a.gardenFree == GardenFree.part) 'gardenFree',
      // Without heating the building questions were not asked; for panels on the roof they are, as
      // its age and material tell how much load it takes. Insulation and windows stay with heating.
      if (!a.uses.contains(Use.heating) && a.roofInPlay) ...[
        'building',
        'era',
        if (a.oldBuilding) 'renovation',
      ],
      'ownership',
      'priority',
      if (_askFollowUps) 'followUps',
      'exclude',
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _a,
      builder: (context, _) {
        // The assessment keeps the units it was started in (the report uses them too).
        _a.unitSystem ??= context.units.system;
        final steps = _steps();
        // A draft saved on the upkeep question, which is no longer asked (Gál Timea, 2026-11-22), goes on at the priority.
        var index = steps.indexOf(_a.screen == 'upkeep' ? 'priority' : _a.screen);
        if (index < 0 && _a.screen == 'followUps') index = steps.length - 2;
        if (index < 0) {
          // The screen is no longer among the steps (an answer changed which ones are asked): stay
          // where the person was instead of jumping back to the first question (Gál Timea, 2026-12-15).
          debugPrint('Assessment: screen "${_a.screen}" is not among the steps $steps; staying at step $_lastIndex');
          index = _lastIndex.clamp(0, steps.length - 1);
        }
        _lastIndex = index;
        final id = steps[index];
        if (id != _shownId) {
          // Not on the very first screen shown: nothing was clicked before it.
          if (_shownId != null) {
            _settling = true;
            _settleTimer?.cancel();
            _settleTimer = Timer(_slide, () => _settling = false);
          }
          _shownId = id;
        }
        final nav = _Nav(
          index: index,
          total: steps.length,
          onBack: index == 0 ? null : _settled('back', () => _a.update((a) => a.screen = steps[index - 1])),
          onNext: index == steps.length - 1 ? null : _settled('next', () => _next(steps, index)),
          onFirst: index == 0 ? null : _settled('first', () => _a.update((a) => a.screen = steps.first)),
          onReset: _confirmReset,
          // On every step (Gál Timea, 2026-11-21): the answers are kept, and coming back goes on where it stopped.
          onToMap: widget.onBackToMap,
          onFinish: _finish,
        );
        final a = _a;
        final Widget page = _oneMore ? const _OneMoreStep() : switch (id) {
          'audience' => _AudienceStep(answers: a, nav: nav),
          'place' => _PlaceStep(answers: a, nav: nav, countryCode: widget.countryCode, onPickOnMap: widget.onPickOnMap),
          'powers' => _PowersStep(answers: a, nav: nav),
          'uses' => _UsesStep(answers: a, nav: nav),
          'newUses' => _NewUsesStep(answers: a, nav: nav),
          'building' => _BuildingStep(answers: a, nav: nav, forRoof: !a.uses.contains(Use.heating)),
          'people' => _PeopleStep(answers: a, nav: nav),
          'era' => _EraStep(answers: a, nav: nav, forRoof: !a.uses.contains(Use.heating)),
          'renovation' => _RenovationStep(answers: a, nav: nav, forRoof: !a.uses.contains(Use.heating)),
          'insulation' => _InsulationStep(answers: a, nav: nav),
          'windows' => _WindowsStep(answers: a, nav: nav),
          'doors' => _DoorsStep(answers: a, nav: nav),
          'cuts' => _CutsStep(answers: a, nav: nav),
          'electricity' => _ElectricityStep(answers: a, nav: nav),
          'paid' => _PaidStep(answers: a, nav: nav, countryCode: widget.countryCode),
          'gas' => _GasStep(answers: a, nav: nav, countryCode: widget.countryCode),
          'fuels' => _FuelsStep(answers: a, nav: nav, countryCode: widget.countryCode),
          'spaces' => _SpacesStep(answers: a, nav: nav),
          'sizes' => _SizesStep(answers: a, nav: nav),
          'gardenFree' => _GardenDrawStep(answers: a, nav: nav),
          'ownership' => _OwnershipStep(answers: a, nav: nav),
          'priority' => _PriorityStep(answers: a, nav: nav),
          'followUps' => _FollowUpsStep(
              answers: a,
              nav: nav,
              facts: _facts,
              animals: _askAnimals,
              river: _askRiver,
              wind: _askWind,
            ),
          'exclude' => _ExcludeStep(answers: a, nav: nav),
          'plot' => _PlotStep(answers: a, nav: nav),
          'home3d' => _HomeStep(answers: a, nav: nav),
          _ => _NewThingStep(answers: a, nav: nav, countryCode: widget.countryCode),
        };
        return AnimatedSwitcher(
          duration: _slide,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(begin: const Offset(0.03, 0), end: Offset.zero).animate(animation),
              child: child,
            ),
          ),
          layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
          child: KeyedSubtree(key: ValueKey(_oneMore ? 'oneMore' : id), child: page),
        );
      },
    );
  }
}

/// Where a screen is in the flow, and how to leave it.
class _Nav {
  const _Nav({
    required this.index,
    required this.total,
    required this.onBack,
    required this.onNext,
    required this.onFirst,
    required this.onReset,
    this.onToMap,
    this.onFinish,
  });

  final int index;
  final int total;
  final VoidCallback? onBack;

  /// Back to the first question, keeping the answers; null on the first one.
  final VoidCallback? onFirst;

  /// "I made a mistake": asks, then deletes every answer and goes back to the first question.
  final VoidCallback onReset;

  /// Null on the last screen: the result comes next.
  final VoidCallback? onNext;

  /// Back to the map on the home page, on every question; the answers stay.
  final VoidCallback? onToMap;

  /// On the last screen: asks to check, then sends the assessment to be kept.
  final VoidCallback? onFinish;

  bool get last => onNext == null;
}

// ---------------------------------------------------------------- shared pieces

TextStyle _mono(BuildContext context, double size) {
  final color = context.palette.muted;
  return WeShapeTheme.useGoogleFonts
      ? GoogleFonts.jetBrainsMono(fontSize: size, color: color)
      : TextStyle(fontFamily: 'monospace', fontSize: size, color: color);
}

List<String> _monthNames(AppStrings t) => [for (final m in t.monthNames.split(',')) m.trim()];

/// Progress line on top of every page: "Step 2" with the bar filling up. The number of
/// steps changes with the answers, so no total is written.
class _Progress extends StatelessWidget {
  const _Progress({required this.nav});

  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Text(context.t.stepNumberFor(nav.index + 1), style: _mono(context, 11.5)),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              height: 3,
              child: Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: p.border)),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: (nav.index + 1) / nav.total),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => FractionallySizedBox(widthFactor: v, child: ColoredBox(color: p.primary)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Height of the "Back to the map" row on the first question.
const double _toMapHeight = 32;

/// Title, optional helper line, the screen's content, and Back / Continue at the bottom.
class _StepPage extends StatelessWidget {
  const _StepPage({
    required this.nav,
    required this.title,
    required this.children,
    this.hint,
    this.note,
    this.canContinue = true,
    this.wide,
  });

  final _Nav nav;
  final String title;
  final String? hint;

  /// One line on what we take into account with this answer, so the user sees how carefully we
  /// calculate (docs/decisions/2026-11-12-question-notes-and-climate-grid.md in the backend).
  final String? note;
  final List<Widget> children;
  final bool canContinue;

  /// On a large screen, two columns side by side instead of [children], so the page fits
  /// without scrolling.
  final (List<Widget>, List<Widget>)? wide;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final columns = MediaQuery.sizeOf(context).width >= 1000 ? wide : null;
    final toMap = nav.onToMap;
    return PageFrame(
      maxWidth: columns == null ? 680 : 1160,
      // "Back to the map" sits in the top margin, so the question stays where it is.
      topTaken: toMap == null ? 0 : _toMapHeight,
      children: [
        if (toMap != null)
          Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              height: _toMapHeight,
              child: TextButton.icon(
                onPressed: toMap,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: Text(context.t.backToMap),
                style: TextButton.styleFrom(
                  foregroundColor: p.muted,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, _toMapHeight),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ),
        _Progress(nav: nav),
        const SizedBox(height: 18),
        PageTitle(title),
        if (hint != null) ...[
          const SizedBox(height: 6),
          Text(hint!, style: TextStyle(fontSize: 14, color: p.muted)),
        ],
        if (note != null) ...[
          const SizedBox(height: 10),
          _NoteLine(note!),
        ],
        const SizedBox(height: 22),
        if (columns == null)
          ...children
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: columns.$1)),
              const SizedBox(width: 48),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: columns.$2)),
            ],
          ),
        const SizedBox(height: 28),
        _StepButtons(nav: nav, canContinue: canContinue),
      ],
    );
  }
}

/// What we take into account with the answer: a small sparkle and one line.
class _NoteLine extends StatelessWidget {
  const _NoteLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.auto_awesome, size: 16, color: p.green),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, height: 1.35, color: p.text))),
      ],
    );
  }
}

/// Continue (or "See the result" on the last screen), then Back, Back to the first question
/// and "I made a mistake".
class _StepButtons extends StatelessWidget {
  const _StepButtons({required this.nav, required this.canContinue, this.answersGoOn = false});

  final _Nav nav;
  final bool canContinue;

  /// The answers themselves go on: no "Continue" under them.
  final bool answersGoOn;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!answersGoOn)
          Center(
            child: SizedBox(
              width: nav.last ? 230 : 200,
              child: PrimaryButton(
                label: nav.last ? t.seeResult : t.assessContinue,
                onPressed: !canContinue ? null : (nav.last ? nav.onFinish : nav.onNext),
              ),
            ),
          ),
        // The result is worked out now: no "coming soon" under the last button (Gál Timea, 2026-12-05).
        if (nav.onBack != null) ...[
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            children: [
              TextButton.icon(
                onPressed: nav.onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: Text(t.back),
                style: TextButton.styleFrom(foregroundColor: p.muted),
              ),
              if (nav.onFirst != null && nav.index > 1)
                TextButton.icon(
                  onPressed: nav.onFirst,
                  icon: const Icon(Icons.first_page_rounded, size: 18),
                  label: Text(t.toFirst),
                  style: TextButton.styleFrom(foregroundColor: p.muted),
                ),
              TextButton.icon(
                onPressed: nav.onReset,
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: Text(t.resetAnswers),
                style: TextButton.styleFrom(foregroundColor: p.error),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// "Is everything filled in correctly?" before the result. The result itself is the
/// next piece of work, so for now a confirmed answer only says it is coming.
/// "Check your answers?": true to go ahead.
Future<bool> _confirmResult(BuildContext context) async {
  final t = context.t;
  final ok = await showDialog<bool>(
    context: context,
    // Not stretched across the screen; the two answers in the middle (Gál Timea, 2026-12-05).
    builder: (context) => AlertDialog(
      title: Text(t.confirmTitle),
      content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Text(t.confirmBody)),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.confirmCheck)),
        // Beckoning, like "Assess this place" on the map card (Gál Timea, 2026-12-05).
        Beckon(
          colors: Theme.of(context).brightness == Brightness.dark
              ? const [Color(0xFF9DB8E6), Color(0xFF5F86C9), Color(0xFF4A5568)]
              : const [Color(0xFF1E3A6E), Color(0xFF6F9BE0), Color(0xFFC9D1DE)],
          child: TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 16)),
            child: Text(t.confirmGo),
          ),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// "Just one more question", for a moment before the last question.
/// For testing only, until payment exists: which report type the assessment gets (Gál Timea, 2026-12-15).
/// Fixed English, not translated; one must be picked before going on. The unlimited plan is not offered.
class _TestTierDialog extends StatefulWidget {
  const _TestTierDialog();

  @override
  State<_TestTierDialog> createState() => _TestTierDialogState();
}

class _TestTierDialogState extends State<_TestTierDialog> {
  static const _tiers = {'FREE': 'Free', 'PREMIUM1': 'Premium one-time', 'PREMIUM2': 'Premium regenerable'};

  String? _tier;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    return AlertDialog(
      title: const Text('Report type'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SearchDropdown<String>(
            name: 'tier',
            selected: _tier,
            text: _tiers[_tier],
            hint: 'Choose one',
            minWidth: 260,
            items: [for (final e in _tiers.entries) DropdownChoice(e.key, e.value)],
            onPicked: (v) => setState(() => _tier = v),
          ),
          const SizedBox(height: 6),
          Text('Just for testing', style: TextStyle(fontSize: 12, color: p.muted)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        FilledButton(onPressed: _tier == null ? null : () => Navigator.pop(context, _tier), child: const Text('Continue')),
      ],
    );
  }
}

class _OneMoreStep extends StatelessWidget {
  const _OneMoreStep();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return StageBackground(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 2.5, color: p.primary)),
            const SizedBox(height: 18),
            PageTitle(context.t.oneMore),
          ],
        ),
      ),
    );
  }
}

/// Spacing between the groups of a screen.
const _gap = SizedBox(height: 22);

/// One answer out of a list, as rows with a round mark and an optional description.
class _Options<T> extends StatelessWidget {
  const _Options({required this.values, required this.title, required this.selected, required this.onSelect, this.detail});

  final List<T> values;
  final String Function(T) title;
  final String? Function(T)? detail;
  final T? selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        Container(height: 1, color: p.border),
        for (final v in values)
          _OptionRow(title: title(v), detail: detail?.call(v), selected: v == selected, onTap: () => onSelect(v)),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.title, required this.selected, required this.onTap, this.detail});

  final String title;
  final String? detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: title,
      child: InkWell(
        onTap: onTap,
        child: Shine(
          on: selected,
          radius: 0,
          // Lines between the answers, no frame: the filled round mark shows the one chosen (Gál Timea,
          // 2026-12-16).
          child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? p.primary : p.muted, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 200),
                    scale: selected ? 1 : 0,
                    child: Container(width: 8, height: 8, decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle)),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                    if (detail != null) ...[
                      const SizedBox(height: 2),
                      Text(detail!, style: TextStyle(fontSize: 13, color: p.muted)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

/// Several answers out of a list, one under the other, with a square tick and an icon.
class _CheckOptions<T> extends StatelessWidget {
  const _CheckOptions({required this.values, required this.title, required this.selected, required this.onToggle, this.icon, this.tag});

  /// A short word at the end of a row ("now", "new"), if any; `true` marks
  /// it as news (shown in green).
  final (String, bool)? Function(T)? tag;

  final List<T> values;
  final String Function(T) title;
  final IconData Function(T)? icon;
  final Set<T> selected;
  final ValueChanged<T> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget row(T v, {bool top = false}) => Semantics(
          checked: selected.contains(v),
          label: title(v),
          child: InkWell(
            onTap: () => onToggle(v),
            child: Shine(
              on: selected.contains(v),
              radius: 0,
              // Lines between the answers, no frame: the ticked square shows what is chosen (Gál Timea,
              // 2026-12-16).
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                decoration: BoxDecoration(
                  border: Border(
                    top: top ? BorderSide(color: p.border) : BorderSide.none,
                    bottom: BorderSide(color: p.border),
                  ),
                ),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: selected.contains(v) ? p.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: selected.contains(v) ? p.primary : p.muted, width: 1.5),
                      ),
                      child: selected.contains(v) ? Icon(Icons.check_rounded, size: 14, color: p.onPrimary) : null,
                    ),
                    const SizedBox(width: 14),
                    if (icon != null) ...[
                      Icon(icon!(v), size: 20, color: p.primary),
                      const SizedBox(width: 10),
                    ],
                    Expanded(child: Text(title(v), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text))),
                    if (tag?.call(v) case (final word, final isNew))
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          word,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isNew ? FontWeight.w600 : FontWeight.w400,
                            color: !isNew
                                ? p.muted
                                : Theme.of(context).brightness == Brightness.light
                                    ? Color.lerp(p.green, Colors.black, 0.3)
                                    : p.green,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
    return LayoutBuilder(
      builder: (context, box) {
        // Wide screens (laptop): two columns, so a long list is not one tall strip.
        // Phones keep one column and scroll.
        const gap = 28.0;
        if (box.maxWidth < 620 || values.length < 4) {
          return Column(children: [for (final (i, v) in values.indexed) row(v, top: i == 0)]);
        }
        final w = (box.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          children: [for (final (i, v) in values.indexed) SizedBox(width: w, child: row(v, top: i < 2))],
        );
      },
    );
  }
}

/// The flat's floor, from the ground floor to the top one (Gál Timea, 2026-12-16). Dragged, it goes where it is
/// let go; clicked without dragging, it goes one floor on: up to the top, then back down to the ground floor, then
/// up again. So a click does something even on a block of two levels.
class _FloorSlider extends StatefulWidget {
  const _FloorSlider({required this.value, required this.top, required this.label, required this.onChanged});

  final int value;
  final int top;
  final String Function(int) label;
  final ValueChanged<int> onChanged;

  @override
  State<_FloorSlider> createState() => _FloorSliderState();
}

class _FloorSliderState extends State<_FloorSlider> {
  /// Which way a click goes next: up (1) or down (-1).
  int _way = 1;
  int _before = 0;
  Offset? _down;
  bool _dragged = false;

  int _next(int from) {
    if (from >= widget.top) _way = -1;
    if (from <= 0) _way = 1;
    return (from + _way).clamp(0, widget.top);
  }

  @override
  Widget build(BuildContext context) {
    final top = widget.top;
    return Listener(
      onPointerDown: (e) {
        _down = e.position;
        _dragged = false;
        _before = widget.value;
      },
      onPointerMove: (e) {
        if (_down != null && (e.position - _down!).distance > 6) _dragged = true;
      },
      onPointerUp: (_) {
        // A click, not a drag: one floor on, whatever spot of the line was clicked.
        if (_down != null && !_dragged && top > 0) widget.onChanged(_next(_before));
        _down = null;
      },
      child: Slider(
        value: widget.value.clamp(0, math.max(1, top)).toDouble(),
        min: 0,
        max: math.max(1, top).toDouble(),
        divisions: math.max(1, top),
        label: widget.label(widget.value),
        onChanged: top == 0 ? null : (v) => widget.onChanged(v.round()),
      ),
    );
  }
}

/// Something that is coming: shown, greyed, with the "Soon" badge, and not clickable.
class _SoonAction extends StatelessWidget {
  const _SoonAction({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: p.muted.withValues(alpha: 0.7)),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: TextStyle(fontSize: 13.5, color: p.muted.withValues(alpha: 0.8)))),
        const SizedBox(width: 8),
        SoonBadge(context.t.comingSoon),
      ],
    );
  }
}

/// "Help me check" (opens short tips on what to look at) and "Take a photo" (soon).
class _HelpCheck extends StatefulWidget {
  const _HelpCheck({required this.tips});

  final List<String> tips;

  @override
  State<_HelpCheck> createState() => _HelpCheckState();
}

class _HelpCheckState extends State<_HelpCheck> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 18,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _open = !_open),
              icon: Icon(_open ? Icons.expand_less_rounded : Icons.help_outline_rounded, size: 18),
              label: Text(t.helpCheck),
            ),
            _SoonAction(icon: Icons.photo_camera_outlined, label: t.takePhoto),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: p.fieldFill, borderRadius: BorderRadius.zero, border: Border.all(color: p.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final tip in widget.tips)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(Icons.search_rounded, size: 16, color: p.primary),
                              ),
                              const SizedBox(width: 8),
                              Expanded(child: Text(tip, style: TextStyle(fontSize: 13.5, color: p.text, height: 1.4))),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- 1: who is it for

class _AudienceStep extends StatelessWidget {
  const _AudienceStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final cards = [
      (Audience.home, Icons.home_outlined, t.audHome, t.audHomeDesc),
      (Audience.farm, Icons.agriculture_outlined, t.audFarm, t.audFarmDesc),
      (Audience.business, Icons.storefront_outlined, t.audBusiness, t.audBusinessDesc),
      (Audience.community, Icons.groups_outlined, t.audCommunity, t.audCommunityDesc),
      (Audience.village, Icons.location_city_outlined, t.audVillage, t.audVillageDesc),
      (Audience.site, Icons.landscape_outlined, t.audSite, t.audSiteDesc),
    ];
    return _StepPage(
      nav: nav,
      title: t.audTitle,
      note: t.noteAudience,
      hint: t.assessIntro,
      canContinue: answers.audience != null,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 600 ? 3 : (box.maxWidth >= 340 ? 2 : 1);
            const gap = 10.0;
            final width = (box.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (value, icon, title, detail) in cards)
                  SizedBox(
                    width: width,
                    child: _AudienceCard(
                      icon: icon,
                      title: title,
                      detail: detail,
                      selected: answers.audience == value,
                      // Only the home path has its questions so far.
                      onTap: value == Audience.home ? () => answers.update((a) => a.audience = value) : null,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AudienceCard extends StatelessWidget {
  const _AudienceCard({required this.icon, required this.title, required this.detail, required this.selected, required this.onTap});

  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onTap != null;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      label: title,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.zero,
        mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        // No box unless chosen: a line under it; the chosen one framed, square corners (Gál Timea, 2026-12-16).
        child: Shine(
          on: selected,
          radius: 0,
          child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: 150),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? p.selected : null,
            border: selected ? Border.all(color: p.primary, width: 1.5) : Border(bottom: BorderSide(color: p.border)),
          ),
          child: Opacity(
            opacity: enabled ? 1 : 0.55,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                      child: Icon(icon, color: p.primary, size: 22),
                    ),
                    const Spacer(),
                    if (!enabled) SoonBadge(context.t.comingSoon),
                  ],
                ),
                const SizedBox(height: 12),
                Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text)),
                const SizedBox(height: 3),
                Text(detail, style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.35)),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 2: place

class _PlaceStep extends StatefulWidget {
  const _PlaceStep({required this.answers, required this.nav, required this.countryCode, required this.onPickOnMap});

  final HomeAnswers answers;
  final _Nav nav;
  final String? countryCode;
  final VoidCallback onPickOnMap;

  @override
  State<_PlaceStep> createState() => _PlaceStepState();
}

class _PlaceStepState extends State<_PlaceStep> {
  late final _geocoder = Geocoder(context.read<ApiClient>());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _nameIfNeeded());
  }

  @override
  void didUpdateWidget(_PlaceStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _nameIfNeeded());
  }

  /// A point clicked on the map arrives without a name: look it up, as the map card does.
  AssessmentPlace? _naming;
  Future<void> _nameIfNeeded() async {
    final place = widget.answers.place;
    if (!mounted || place == null || place.title.isNotEmpty || identical(place, _naming)) return;
    _naming = place;
    try {
      final found = await _geocoder.reverse(place.lat, place.lon, language: context.read<SettingsController>().languageCode);
      if (!mounted || found == null || !identical(widget.answers.place, place)) return;
      widget.answers.update((a) => a.place =
          AssessmentPlace(lat: place.lat, lon: place.lon, title: found.title, detail: found.detail, country: found.countryCode));
    } catch (_) {
      // No name: the card says "Selected point".
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final place = widget.answers.place;

    return _StepPage(
      nav: widget.nav,
      title: t.placeTitle,
      note: t.notePlace,
      hint: t.placeHint,
      canContinue: place != null,
      children: [
        _AddressSearch(countryCode: widget.countryCode, onChosen: (found) => widget.answers.update((a) => a.place = found)),
        const SizedBox(height: 14),
        // Only an icon and the text, as a link; no long framed button (Gál Timea, 2026-12-16).
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: p.primary,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              minimumSize: const Size(0, 32),
            ),
            onPressed: widget.onPickOnMap,
            icon: const Icon(Icons.map_outlined, size: 18),
            label: Text(t.placePickOnMap),
          ),
        ),
        if (place != null) ...[
          const SizedBox(height: 18),
          // The place and its details, no "Chosen place" label; square corners (Gál Timea, 2026-12-16).
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.selected,
              border: Border.all(color: p.primary, width: 1.5),
            ),
            child: Row(
              children: [
                Icon(Icons.place_rounded, color: p.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(place.title.isEmpty ? t.selectedPoint : place.title,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                      if (place.detail.isNotEmpty) Text(place.detail, style: TextStyle(fontSize: 12.5, color: p.muted)),
                      Text(
                        '${place.lat.abs().toStringAsFixed(2)}° ${place.lat >= 0 ? 'N' : 'S'} · ${place.lon.abs().toStringAsFixed(2)}° ${place.lon >= 0 ? 'E' : 'W'}',
                        style: _mono(context, 10.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The address search: a field, and the places found under it to pick from.
class _AddressSearch extends StatefulWidget {
  const _AddressSearch({required this.countryCode, required this.onChosen, this.autofocus = false});

  final String? countryCode;
  final ValueChanged<AssessmentPlace> onChosen;
  final bool autofocus;

  @override
  State<_AddressSearch> createState() => _AddressSearchState();
}

class _AddressSearchState extends State<_AddressSearch> {
  late final _geocoder = Geocoder(context.read<ApiClient>());
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Place> _results = const [];
  int _request = 0;

  /// The address search could not answer: say so, and point to the map.
  bool _down = false;

  /// The search answered, but nothing matches what was typed.
  bool _none = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(text));
  }

  Future<void> _search(String text) async {
    final request = ++_request;
    final language = context.read<SettingsController>().languageCode;
    try {
      final found = await _geocoder.search(text, countryCode: widget.countryCode, language: language);
      if (!mounted || request != _request) return;
      setState(() {
        _down = false;
        _none = found.isEmpty;
        _results = found;
      });
    } catch (e) {
      // Only an unavailable search (or no connection) is "not available"; else: no match.
      final down = e is! ApiException || e.statusCode == 503 || e.isNetwork;
      if (mounted && request == _request) {
        setState(() {
          _down = down;
          _none = !down;
          _results = const [];
        });
      }
    }
  }

  void _choose(Place place) {
    setState(() {
      _results = const [];
      _controller.clear();
    });
    widget.onChosen(
        AssessmentPlace(lat: place.lat, lon: place.lon, title: place.title, detail: place.detail, country: place.countryCode));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final phone = MediaQuery.sizeOf(context).width < 700;
    final underline = p.text.withValues(alpha: 0.18);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.search_rounded, size: 22, color: p.text.withValues(alpha: 0.55)),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _controller,
                autofocus: widget.autofocus,
                onChanged: _onChanged,
                onSubmitted: _search,
                textInputAction: TextInputAction.search,
                style: TextStyle(fontSize: phone ? 19 : 22, fontWeight: FontWeight.w300, color: p.text, letterSpacing: -0.2),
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
          ],
        ),
        if (_down)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(MediaQuery.sizeOf(context).width < 700 ? t.searchDownTouch : t.searchDown,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.error)),
          )
        else if (_none && _controller.text.trim().length >= 2)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(t.noPlaceFound, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.muted)),
          ),
        if (_results.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            // A Material of its own, so the results' tap ripples show on the white box.
            child: Material(
              color: p.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero, side: BorderSide(color: p.border)),
              child: Column(
              children: [
                for (final r in _results)
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.place_outlined, size: 18, color: p.muted),
                    title: Text(r.title, style: TextStyle(fontSize: 14, color: p.text)),
                    subtitle: r.detail.isEmpty ? null : Text(r.detail, style: TextStyle(fontSize: 12, color: p.muted)),
                    onTap: () => _choose(r),
                  ),
              ],
            ),
            ),
          ),
        // A house number typed that the map does not know (villages often have none on it,
        // "Jebucu 1"): say so, the house is marked on the map later.
        if (_results.isNotEmpty &&
            RegExp(r'\d').hasMatch(_controller.text) &&
            !_results.any((r) => r.number != null))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 17, color: p.muted),
                const SizedBox(width: 8),
                Expanded(child: Text(t.addressNumberUnknown, style: TextStyle(fontSize: 13, color: p.muted))),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- 3: what to power

/// What powers each use today (Gál Timea, 2026-12-04, agreed with the engineer): a row per use, the
/// sources it can run on; an empty row is a use they do not have.
class _PowersStep extends StatelessWidget {
  const _PowersStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    String label(Use use, Power v) => switch (v) {
          Power.mains => use == Use.appliances
              ? t.srcMains
              : use == Use.hotWater
                  ? t.powElecHeater
                  : t.powElectricity,
          Power.generator => t.srcGenerator,
          Power.solarPanels => t.powSolarPanels,
          Power.pipedGas => t.srcPipedGas,
          Power.gasBottles => t.srcBottles,
          Power.wood => t.srcWood,
          Power.pellets => t.srcPellets,
          Power.district => t.srcDistrict,
          Power.stove => t.powStove,
          Power.solarWater => t.powSolarWater,
          Power.heatPump => t.powHeatPump,
          Power.byHand => t.powByHand,
        };
    return _StepPage(
      nav: nav,
      title: t.powersTitle,
      hint: t.powersHint,
      note: t.noteSrc,
      canContinue: a.powers.values.any((v) => v.isNotEmpty),
      children: [
        for (final use in Use.values)
          // A row with something ticked is outlined as chosen, as a whole, with a short shine at
          // each option ticked (Gál Timea, 2026-12-04).
          _ChosenRow(
            ticked: a.powers[use]?.length ?? 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(_useIcon(use), size: 18, color: p.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_useLabel(t, use),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                MultiChips<Power>(
                  shine: false,
                  values: HomeAnswers.powerChoices[use]!,
                  label: (v) => label(use, v),
                  selected: a.powers[use] ?? const {},
                  onToggle: (v) => a.togglePower(use, v),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A row framed as chosen (square corners) when something in it is [ticked], else only a line under it; at
/// each option ticked, a light sweeps across it once ([Shine]).
class _ChosenRow extends StatelessWidget {
  const _ChosenRow({required this.ticked, required this.child});

  /// How many options are ticked in it.
  final int ticked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = ticked > 0;
    // No box: a line under each row; a row with something ticked framed, square corners (Gál Timea, 2026-12-16).
    return Shine(
      on: on,
      pulse: ticked,
      radius: 0,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        decoration: BoxDecoration(
          color: on ? p.selected : null,
          border: on ? Border.all(color: p.primary, width: 1.5) : Border(bottom: BorderSide(color: p.border)),
        ),
        child: child,
      ),
    );
  }
}

/// What they want to power when going green: what they power now is ticked, and they add what they do
/// not have yet (hot water, a car) or take out what they would leave as it is.
class _UsesStep extends StatelessWidget {
  const _UsesStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    return _StepPage(
      nav: nav,
      title: t.wantsTitle,
      hint: t.wantsHint,
      note: t.noteUses,
      canContinue: a.uses.isNotEmpty,
      children: [
        _CheckOptions<Use>(
          values: Use.values,
          selected: a.uses,
          title: (v) => _useLabel(t, v),
          icon: _useIcon,
          // Each says whether they have it now or it would be new (Gál Timea, 2026-12-04).
          tag: (v) => (a.powers[v]?.isNotEmpty ?? false) ? (t.wantsNow, false) : (t.wantsNew, true),
          onToggle: a.toggleUse,
        ),
      ],
    );
  }
}

IconData _useIcon(Use v) => switch (v) {
      Use.appliances => Icons.lightbulb_outline_rounded,
      Use.cooking => Icons.soup_kitchen_outlined,
      Use.heating => Icons.thermostat_rounded,
      Use.cooling => Icons.ac_unit_rounded,
      Use.hotWater => Icons.shower_outlined,
      Use.car => Icons.ev_station_outlined,
      Use.pool => Icons.pool_outlined,
      Use.pumping => Icons.water_drop_outlined,
    };

// ---------------------------------------------------------------- 4: the building

class _BuildingStep extends StatelessWidget {
  const _BuildingStep({required this.answers, required this.nav, this.forRoof = false});

  final HomeAnswers answers;
  final _Nav nav;

  /// Asked for the roof's load, not for heating: the note says so.
  final bool forRoof;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    if (a.fromSurvey) return _surveyed(context);
    return _StepPage(
      nav: nav,
      title: t.buildingTitle,
      note: forRoof ? t.noteBuildingRoof : t.noteBuilding,
      hint: t.buildingHint,
      canContinue: a.type != null &&
          a.area != null &&
          (!a.asksPeople || a.people != null) &&
          (a.type == BuildingType.flat || a.floors != null),
      children: [
        FieldLabel(t.typeLabel),
        ChoiceChips<BuildingType>(
          values: BuildingType.values,
          label: (v) => v == BuildingType.house ? t.typeHouse : t.typeFlat,
          selected: a.type,
          onSelect: a.setType,
        ),
        _gap,
        FieldLabel(t.areaLabel),
        if (context.units.isUs)
          // The same 20–400 m², in steps of 50 sq ft; kept in m².
          NumberSlider(
            value: a.area == null ? null : (a.area! * sqFtPerM2 / 50).round() * 50,
            min: 200,
            max: 4300,
            step: 50,
            unit: context.units.symbol(Measure.area),
            onChanged: (v) => a.update((x) {
              x.area = (v / sqFtPerM2).round();
              x.areaSet = true;
            }),
          )
        else
          NumberSlider(
            value: a.area,
            min: 20,
            max: 400,
            step: 5,
            unit: context.units.symbol(Measure.area),
            onChanged: (v) => a.update((x) {
              x.area = v;
              x.areaSet = true;
            }),
          ),
        if (a.type == BuildingType.house) ...[
          _gap,
          FieldLabel(t.floorsLabel),
          ChoiceChips<int>(values: const [1, 2, 3], label: (v) => v == 3 ? '3+' : '$v', selected: a.floors, onSelect: a.setFloors),
        ],
        // The number of people is what hot water and cooking are worked out from (KAN-341).
        if (a.asksPeople) ...[
          _gap,
          FieldLabel(t.peopleLabel),
          _PeopleField(answers: a),
        ],
      ],
    );
  }
}

extension on _BuildingStep {
  /// The type, floors and area are known from the survey of the plot or flat (Gál Timea,
  /// 2026-12-04): they are shown, and only the people, the basement and the attic are asked.
  Widget _surveyed(BuildContext context) {
    final t = context.t;
    final a = answers;
    final u = context.units;
    final p = context.palette;
    String m2(double v) => u.round(v, Measure.area);
    Widget fact(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Icon(icon, size: 18, color: p.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: p.text))),
            Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
          ]),
        );
    Widget heat(ExtraHeat? selected, ValueChanged<ExtraHeat> onSelect) => ChoiceChips<ExtraHeat>(
          values: ExtraHeat.values,
          label: (v) => switch (v) {
            ExtraHeat.now => t.heatNowOpt,
            ExtraHeat.want => t.heatWantOpt,
            ExtraHeat.no => t.heatNoOpt,
          },
          selected: selected,
          onSelect: onSelect,
        );
    Widget box(List<Widget> children) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(12),
          // A line above instead of a box (Gál Timea, 2026-12-16).
          decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        );
    final level = (a.flatSpotShown?['level'] as num?)?.toInt();
    final floors = a.surveyFloors ?? 1;
    return _StepPage(
      nav: nav,
      title: t.buildingTitle,
      note: forRoof ? t.noteBuildingRoof : t.noteBuilding,
      canContinue: a.surveyComplete,
      children: [
        SubQuestion(a.noPlot ? t.surveyFromFlat : t.surveyFromPlot),
        if (a.noPlot) ...[
          fact(Icons.apartment_rounded, t.typeLabel, t.typeFlat),
          if (level != null)
            fact(Icons.stairs_rounded, t.flatFloorLabel, level <= 1 ? t.groundFloor : t.floorFor('${level - 1}')),
          fact(Icons.straighten_rounded, t.flatAreaLabel, m2(a.flatAreaM2!)),
        ] else ...[
          fact(Icons.house_rounded, t.typeLabel, t.typeHouse),
          fact(Icons.layers_outlined, t.livingFloorsLabel, '$floors'),
          fact(Icons.straighten_rounded, t.footprintLabel,
              floors > 1 ? '${m2(a.houseFootprintM2)} × $floors = ${m2(a.livingM2)}' : m2(a.houseFootprintM2)),
        ],
        if (a.asksPeople) ...[
          _gap,
          FieldLabel(t.peopleShortQ),
          _PeopleField(answers: a),
        ],
        if (!a.noPlot) ...[
          _gap,
          FieldLabel(t.cellarQ),
          ChoiceChips<bool>(
            values: const [true, false],
            label: (v) => v ? t.yes : t.no,
            selected: a.cellar,
            onSelect: a.setCellar,
          ),
          if (a.cellar == true)
            box([
              Text('${t.cellarLabel} · ${m2(a.houseFootprintM2)}',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
              const SizedBox(height: 8),
              heat(a.cellarHeat, a.setCellarHeat),
            ]),
          if (a.hasAttic) ...[
            _gap,
            FieldLabel(t.atticLabel),
            box([
              Row(children: [
                Text(t.atticLabel, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
                const SizedBox(width: 10),
                // Short, and never more than the footprint (Gál Timea, 2026-12-04).
                MeasureField(value: a.atticAreaM2, measure: Measure.area, width: 110, onChanged: a.setAtticM2),
              ]),
              const SizedBox(height: 4),
              Text(t.atticNote, style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 8),
              heat(a.atticHeat, a.setAtticHeat),
            ]),
          ],
        ],
      ],
    );
  }
}

/// The uses ticked as new: one card each, with a few questions for their kWh; the numbers that turn
/// them into kWh come from the engineer (Gál Timea, 2026-12-05).
class _NewUsesStep extends StatefulWidget {
  const _NewUsesStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  State<_NewUsesStep> createState() => _NewUsesStepState();
}

class _NewUsesStepState extends State<_NewUsesStep> {
  int _card = 0;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final u = context.units;
    final a = widget.answers;
    final nav = widget.nav;
    final p = context.palette;
    final uses = a.newUseCards;
    final at = uses.isEmpty ? 0 : _card.clamp(0, uses.length - 1);
    Widget q(String text) => Padding(padding: const EdgeInsets.only(top: 14), child: SubQuestion(text));
    Widget note(String text) =>
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(text, style: TextStyle(fontSize: 13, color: p.muted)));
    Widget number(double? value, String? suffix, ValueChanged<double?> set) =>
        NumberField(value: value, suffix: suffix, width: 140, onChanged: (v) => a.update((_) => set(v)));
    Widget measure(double? value, Measure m, ValueChanged<double?> set) =>
        MeasureField(value: value, measure: m, width: 140, onChanged: (v) => a.update((_) => set(v)));
    Widget chips<T>(List<T> values, String Function(T) label, T? selected, ValueChanged<T> set) =>
        ChoiceChips<T>(values: values, label: label, selected: selected, onSelect: (v) => a.update((_) => set(v)));
    double? shownLitres(double? l) => l == null ? null : (u.isUs ? ((l / litresPerGallon) * 10).round() / 10 : l);

    List<Widget> questions(Use use) => switch (use) {
          Use.car => [
              q(t.carHaveQ),
              chips<bool>(const [true, false], (v) => v ? t.yes : t.carHavePlan, a.carHave, (v) => a.carHave = v),
              if (a.carHave == false) _Unsure('${t.comingSoon}: ${t.carPlanSoon}'),
              if (a.carHave == true) ...[
                q(t.carKmQ),
                measure(a.carKmYear, Measure.distance, (v) => a.carKmYear = v),
                q(t.carChargeQ),
                chips<CarCharge>(
                  CarCharge.values,
                  (v) => switch (v) {
                    CarCharge.home => t.carChargeHome,
                    CarCharge.mixed => t.carChargeMixed,
                    CarCharge.elsewhere => t.carChargeElsewhere,
                  },
                  a.carCharge,
                  (v) => a.carCharge = v,
                ),
                if (a.carCharge == CarCharge.elsewhere) note(t.carElsewhereNote),
              ],
            ],
          Use.cooling => [
              q(t.coolWhatQ),
              chips<CoolWhat>(CoolWhat.values, (v) => v == CoolWhat.whole ? t.coolWhole : t.coolSome, a.coolWhat,
                  (v) => a.coolWhat = v),
              if (a.coolWhat == CoolWhat.some) ...[
                q(t.coolRoomsQ),
                number(a.coolRooms?.toDouble(), null, (v) => a.coolRooms = v == null || v < 1 ? null : v.round().clamp(1, 99)),
              ],
            ],
          Use.pool => [
              q(t.poolSizeQ),
              measure(a.poolM2, Measure.area, (v) => a.poolM2 = v),
              q(t.poolCoverQ),
              chips<PoolCover>(
                PoolCover.values,
                (v) => switch (v) {
                  PoolCover.covered => t.poolCovered,
                  PoolCover.open => t.poolOpen,
                  PoolCover.indoor => t.poolIndoor,
                },
                a.poolCover,
                (v) => a.poolCover = v,
              ),
              q(t.poolMonthsQ),
              number(a.poolMonths?.toDouble(), null, (v) => a.poolMonths = v == null || v < 1 ? null : v.round().clamp(1, 12)),
              q(t.poolTempQ),
              measure(a.poolTempC, Measure.temperature, (v) => a.poolTempC = v),
            ],
          Use.pumping => [
              q(t.pumpSourceQ),
              chips<PumpSource>(
                PumpSource.values,
                (v) => switch (v) {
                  PumpSource.well => t.pumpWell,
                  PumpSource.surface => t.pumpSurface,
                  PumpSource.tank => t.pumpTank,
                },
                a.pumpSource,
                (v) => a.pumpSource = v,
              ),
              q(t.pumpDepthQ),
              measure(a.pumpDepthM, Measure.length, (v) => a.pumpDepthM = v),
              if (!a.pumpByPower) ...[
                q(t.pumpLitresQ),
                number(shownLitres(a.pumpLitresDay), u.isUs ? 'gal' : 'l',
                    (v) => a.pumpLitresDay = v == null ? null : (u.isUs ? v * litresPerGallon : v)),
              ] else ...[
                q(t.pumpWattsQ),
                number(a.pumpWatts, 'W', (v) => a.pumpWatts = v),
                q(t.pumpHoursQ),
                number(a.pumpHours, 'h', (v) => a.pumpHours = v?.clamp(0.0, 24.0)),
              ],
              const SizedBox(height: 8),
              CheckRow(
                title: t.pumpByPower,
                checked: a.pumpByPower,
                onTap: () => a.update((x) => x.pumpByPower = !x.pumpByPower),
              ),
            ],
          Use.cooking => [
              q(t.cookOftenQ),
              chips<CookOften>(
                CookOften.values,
                (v) => switch (v) {
                  CookOften.rarely => t.cookRarely,
                  CookOften.once => t.cookOnce,
                  CookOften.more => t.cookMore,
                },
                a.cookOften,
                (v) => a.cookOften = v,
              ),
            ],
          _ => const <Widget>[],
        };

    final cards = [
      for (final use in uses)
        _FuelCard(null, _useLabel(t, use), a.newUseDone(use),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [...questions(use), const SizedBox(height: 14)])),
    ];
    // Back and Continue move between the cards first, then between the steps.
    final pageNav = _Nav(
      index: nav.index,
      total: nav.total,
      onBack: at > 0 ? () => setState(() => _card = at - 1) : nav.onBack,
      onNext: at < cards.length - 1 ? () => setState(() => _card = at + 1) : nav.onNext,
      onFirst: nav.onFirst,
      onReset: nav.onReset,
      onToMap: nav.onToMap,
      onFinish: nav.onFinish,
    );
    return _StepPage(
      nav: pageNav,
      title: t.newUsesTitle,
      hint: t.newUsesHint,
      canContinue: cards.isEmpty || cards[at].done,
      children: [if (cards.isNotEmpty) _FuelCardView(card: cards[at], index: at, count: cards.length)],
    );
  }
}

class _PeopleField extends StatelessWidget {
  const _PeopleField({required this.answers});

  final HomeAnswers answers;

  @override
  Widget build(BuildContext context) => PeopleCount(
        value: answers.people,
        onChanged: (v) => answers.update((x) => x.people = v),
      );
}

/// Hot water or cooking without heating: only the number of people of the building questions.
class _PeopleStep extends StatelessWidget {
  const _PeopleStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return _StepPage(
      nav: nav,
      title: t.peopleTitle,
      note: t.notePeople,
      canContinue: answers.people != null,
      children: [_PeopleField(answers: answers)],
    );
  }
}

class _EraStep extends StatelessWidget {
  const _EraStep({required this.answers, required this.nav, this.forRoof = false});

  final HomeAnswers answers;
  final _Nav nav;

  /// Asked for the roof's load, not for heating: the note says so.
  final bool forRoof;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    return _StepPage(
      nav: nav,
      title: a.type == BuildingType.flat ? t.eraTitleFlat : t.eraTitle,
      note: forRoof ? t.noteEraRoof : t.noteEra,
      canContinue: a.era != null && a.material != null,
      children: [
        _Options<BuildEra>(
          values: BuildEra.values,
          title: (v) => switch (v) {
            BuildEra.before1960 => t.eraBefore1960,
            BuildEra.from1960 => t.era1960,
            BuildEra.from1990 => t.era1990,
            BuildEra.from2010 => t.era2010,
            BuildEra.unknown => t.dontKnow,
          },
          selected: a.era,
          onSelect: (v) => a.update((x) => x.era = v),
        ),
        if (a.era == BuildEra.unknown) _Unsure('${t.unsureLead} ${t.tipEra}'),
        _gap,
        // With the age and a renovated roof it says whether the roof can carry panels (backend
        // RoofSafety, docs/decisions/2026-11-19-question-changes.md).
        FieldLabel(t.matLabel),
        // Opens under the field, with a search (Gál Timea, 2026-12-05).
        SearchSelect<BuildMaterial>(
          values: BuildMaterial.values,
          selected: a.material,
          hint: t.matHint,
          width: 320,
          listHeight: 380,
          label: (m) => _materialLabel(t, m).$1,
          detail: (m) => _materialLabel(t, m).$2,
          // Found by the names in every language of the app, and by brand names and everyday words
          // ("cellet" finds aerated concrete) (Gál Timea, 2026-12-05).
          keywords: _materialKeywords,
          onSelected: (m) => a.update((x) => x.material = m),
        ),
        // Not yet in the assessment: under the list, in the yellow note (Gál Timea, 2026-12-05).
        _Unsure('${t.comingSoon}: ${t.noteMaterialSoon}'),
      ],
    );
  }
}

class _RenovationStep extends StatelessWidget {
  const _RenovationStep({required this.answers, required this.nav, this.forRoof = false});

  final HomeAnswers answers;
  final _Nav nav;

  /// Asked for the roof's load, not for heating: the note says so.
  final bool forRoof;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    String label(Renovation r) => switch (r) {
          Renovation.walls => t.renoWalls,
          Renovation.roof => t.renoRoof,
          Renovation.windows => t.renoWindows,
          Renovation.heating => t.renoHeating,
          Renovation.none => t.renoNone,
          Renovation.unknown => t.dontKnow,
        };
    final parts = [
      for (final r in Renovation.values)
        if (r != Renovation.none && r != Renovation.unknown && a.renovations.contains(r)) r,
    ];
    return _StepPage(
      nav: nav,
      title: t.renoTitle,
      note: forRoof ? t.noteRenoRoof : t.noteReno,
      canContinue: a.renovations.isNotEmpty && parts.every(a.renovationAge.containsKey),
      children: [
        MultiChips<Renovation>(values: Renovation.values, label: label, selected: a.renovations, onToggle: a.toggleRenovation),
        if (a.renovations.contains(Renovation.unknown)) _Unsure('${t.unsureLead} ${t.tipReno}'),
        if (parts.isNotEmpty) ...[
          _gap,
          SubQuestion(t.renoWhen),
          for (final r in parts) ...[
            FieldLabel(label(r)),
            ChoiceChips<RenovationAge>(
              values: RenovationAge.values,
              label: (v) => switch (v) {
                RenovationAge.recent => t.ageRecent,
                RenovationAge.middle => t.ageMiddle,
                RenovationAge.old => t.ageOld,
              },
              selected: a.renovationAge[r],
              onSelect: (v) => a.update((x) => x.renovationAge[r] = v),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ],
    );
  }
}

class _InsulationStep extends StatelessWidget {
  const _InsulationStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final u = context.units;
    final p = context.palette;
    final a = answers;
    final us = u.isUs;
    final sub = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text);
    Widget note(String s) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(s, style: TextStyle(fontSize: 12, color: p.muted)),
        );
    // Thickness in mm (Gál Timea, 2026-12-05): what the packs say in metric countries.
    String level(InsulationLevel v) => switch (v) {
          InsulationLevel.none => t.insNone,
          InsulationLevel.thin => t.insThinFor('50 mm'),
          InsulationLevel.medium => t.insMediumFor('50–100 mm'),
          InsulationLevel.thick => t.insThickFor('100 mm'),
          InsulationLevel.unknown => t.dontKnow,
        };
    String place(InsulationPlace v) => switch (v) {
          InsulationPlace.slope => t.insRoofSlope,
          InsulationPlace.atticFloor => t.insRoofAtticFloor,
          InsulationPlace.both => t.insBoth,
          InsulationPlace.outside => t.insWallOutside,
          InsulationPlace.inside => t.insWallInside,
          InsulationPlace.cavity => t.insWallCavity,
          InsulationPlace.none => t.insNone,
          InsulationPlace.unknown => t.dontKnow,
        };
    (String, String) material(InsulationMaterial v) => switch (v) {
          InsulationMaterial.rockWool => (t.fillRock, t.fillRockDesc),
          InsulationMaterial.glassWool => (t.fillGlass, t.fillGlassDesc),
          InsulationMaterial.eps => (t.fillEps, t.fillEpsDesc),
          InsulationMaterial.graphiteEps => (t.fillGraphite, t.fillGraphiteDesc),
          InsulationMaterial.pur => (t.fillPur, t.fillPurDesc),
          InsulationMaterial.cellulose => (t.fillCellulose, t.fillCelluloseDesc),
          InsulationMaterial.woodFibre => (t.fillWood, t.fillWoodDesc),
          InsulationMaterial.traditional => (t.fillTraditional, t.fillTraditionalDesc),
          InsulationMaterial.unknown => (t.dontKnow, t.fillUnknownDesc),
        };
    // The R-value chips: the pack's numbers, then another number (-1), not known (0) and, where
    // nothing asked where it is, none (-2).
    String rLabel(double v) => switch (v) {
          -2.0 => t.insNone,
          -1.0 => t.insROther,
          0.0 => t.dontKnow,
          13.0 => 'R-13 (3½")',
          19.0 => 'R-19 (6¼")',
          30.0 => 'R-30 (10")',
          _ => 'R-${v.round()} (12")',
        };

    // Where, how thick (mm, or the R-value on a US pack: a switch, as packs come from abroad
    // too) and of what (Gál Timea, 2026-12-05).
    List<Widget> part(bool roof) {
      final where = roof ? a.roofPlace : a.wallPlace;
      final lvl = roof ? a.roofInsulation : a.wallInsulation;
      final askPlace = !roof || a.hasAttic;
      final renovated = a.renovations.contains(roof ? Renovation.roof : Renovation.walls);
      final byR = a.insByR(roof, us);
      final placed = !askPlace || (where != null && where != InsulationPlace.none && where != InsulationPlace.unknown);
      final r = roof ? a.roofR : a.wallR;
      final other = roof ? a.roofROther : a.wallROther;
      final rSel = other
          ? -1.0
          : r ?? switch (lvl) { InsulationLevel.unknown => 0.0, InsulationLevel.none => -2.0, _ => null };
      final insulated = lvl == InsulationLevel.thin || lvl == InsulationLevel.medium || lvl == InsulationLevel.thick;
      return [
        if (askPlace) ...[
          Text(t.insWhere, style: sub),
          const SizedBox(height: 8),
          ChoiceChips<InsulationPlace>(
            values: [
              if (roof) ...[InsulationPlace.slope, InsulationPlace.atticFloor, InsulationPlace.both]
              else ...[InsulationPlace.outside, InsulationPlace.inside, InsulationPlace.cavity],
              if (!renovated) InsulationPlace.none,
              InsulationPlace.unknown,
            ],
            label: place,
            selected: where,
            onSelect: (v) => a.setInsPlace(roof, v),
          ),
          // A heated attic needs it in the slope.
          if (roof && (a.atticHeat == ExtraHeat.now || a.atticHeat == ExtraHeat.want)) note(t.noteRoofHeated),
        ],
        if (placed) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(t.insThickness, style: sub),
              _InsUnitSwitch(byR: byR, rLabel: t.insRValue, onChanged: (v) => a.setInsByR(roof, v)),
            ],
          ),
          const SizedBox(height: 8),
          if (!byR)
            ChoiceChips<InsulationLevel>(
              values: [
                if (!askPlace && !renovated) InsulationLevel.none,
                InsulationLevel.thin,
                InsulationLevel.medium,
                InsulationLevel.thick,
                InsulationLevel.unknown,
              ],
              label: level,
              selected: lvl,
              onSelect: (v) => a.setInsLevel(roof, v),
            )
          else ...[
            ChoiceChips<double>(
              values: [
                ...(roof ? HomeAnswers.rRoof : HomeAnswers.rWall),
                -1,
                0,
                if (!askPlace && !renovated) -2,
              ],
              label: rLabel,
              selected: rSel,
              onSelect: (v) {
                if (v == -2) {
                  a.setInsLevel(roof, InsulationLevel.none);
                } else if (v == -1) {
                  a.setInsR(roof, null, other: true);
                } else if (v == 0) {
                  a.setInsLevel(roof, InsulationLevel.unknown);
                } else {
                  a.setInsR(roof, v);
                }
              },
            ),
            if (other) ...[
              const SizedBox(height: 8),
              NumberField(value: r, width: 110, hint: 'R', onChanged: (v) => a.setInsR(roof, v, other: true)),
            ],
            note(t.noteInsR),
          ],
          if (!byR && insulated) ...[
            const SizedBox(height: 14),
            Text(t.insMaterial, style: sub),
            const SizedBox(height: 8),
            ChoiceChips<InsulationMaterial>(
              values: InsulationMaterial.values,
              label: (v) => material(v).$1,
              sublabel: (v) => material(v).$2,
              selected: roof ? a.roofMaterial : a.wallMaterial,
              onSelect: (v) => a.setInsMaterial(roof, v),
            ),
            note(t.noteInsMaterial),
          ],
        ],
      ];
    }

    final roofAsk = a.hasAttic;
    return _StepPage(
      nav: nav,
      title: t.insTitle,
      note: t.noteIns,
      // No basement (said on the building step): its insulation is not asked (Gál Timea, 2026-12-05).
      canContinue: a.insDone(false, askPlace: true, us: us) &&
          a.insDone(true, askPlace: roofAsk, us: us) &&
          (a.cellar == false || a.floorInsulation != null),
      children: [
        FieldLabel(t.insWalls),
        ...part(false),
        _gap,
        FieldLabel(t.insRoof),
        // Not yet in the assessment, nor will it be on Tuesday: coming soon (Gál Timea, 2026-12-05).
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
              child: Text(t.comingSoon, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.primary)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(t.noteRoofSoon, style: TextStyle(fontSize: 13, color: p.muted))),
          ]),
        ),
        // A house's roof: its size from the drawing, to change if known (Gál Timea, 2026-12-05).
        if (!a.inBlock && a.roofAreaM2 > 0) ...[
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(t.roofSize, style: sub),
              MeasureField(value: a.roofAreaShownM2, measure: Measure.area, width: 110, onChanged: a.setRoofM2),
            ],
          ),
          note(t.noteRoofSize),
          const SizedBox(height: 14),
        ],
        ...part(true),
        if (a.cellar != false) ...[
          _gap,
          FieldLabel(t.insFloor),
          ChoiceChips<FloorInsulation>(
            values: FloorInsulation.values,
            label: (v) => switch (v) {
              FloorInsulation.none => t.insNone,
              FloorInsulation.insulated => t.insInsulated,
              FloorInsulation.unknown => t.dontKnow,
            },
            selected: a.floorInsulation,
            onSelect: (v) => a.update((x) => x.floorInsulation = v),
          ),
        ],
        if (a.wallInsulation == InsulationLevel.unknown ||
            a.roofInsulation == InsulationLevel.unknown ||
            (a.cellar != false && a.floorInsulation == FloorInsulation.unknown))
          _Unsure('${t.unsureLead} ${t.tipIns}'),
        const SizedBox(height: 16),
        _HelpCheck(tips: [t.insHelpWalls, t.insHelpRoof, if (a.cellar != false) t.insHelpFloor]),
      ],
    );
  }
}

/// mm or the R-value printed on a US pack (Gál Timea, 2026-12-05): the units chosen pick one,
/// and a pack bought abroad can be read the other way.
class _InsUnitSwitch extends StatelessWidget {
  const _InsUnitSwitch({required this.byR, required this.rLabel, required this.onChanged});

  final bool byR;
  final String rLabel;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget seg(String s, bool value) {
      final on = byR == value;
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            color: on ? p.selected : Colors.transparent,
            child: Text(s,
                style: TextStyle(fontSize: 12.5, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? p.primary : p.muted)),
          ),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.zero, border: Border.all(color: p.border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [seg('mm', false), seg(rLabel, true)]),
    );
  }
}

/// The doors (Gál Timea, 2026-12-05): the outer ones (how many, what they are like, a porch) and
/// those to the unheated parts; doors between rooms do not count. Not yet in the assessment.
class _DoorsStep extends StatelessWidget {
  const _DoorsStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final section = TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: p.muted);
    Widget note(String s) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(s, style: TextStyle(fontSize: 12.5, color: p.muted)),
        );
    return _StepPage(
      nav: nav,
      title: t.doorsTitle,
      canContinue: a.outerDoors != null && a.doorKind != null && a.porch != null && a.innerDoors != null,
      children: [
        Text(t.doorsOuter.toUpperCase(), style: section),
        const SizedBox(height: 8),
        ChoiceChips<int>(
          values: const [1, 2, 3],
          label: (v) => v == 3 ? t.doorsThree : '$v',
          selected: a.outerDoors,
          onSelect: (v) => a.update((x) => x.outerDoors = v),
        ),
        note(t.doorsOuterNote),
        _gap,
        FieldLabel(t.doorsOuterKindQ),
        ChoiceChips<DoorKind>(
          values: DoorKind.values,
          label: (v) => switch (v) {
            DoorKind.oldWood => t.doorOldWood,
            DoorKind.insulated => t.doorInsulated,
            DoorKind.metal => t.doorMetal,
            DoorKind.glass => t.doorGlass,
            DoorKind.unknown => t.dontKnow,
          },
          selected: a.doorKind,
          onSelect: (v) => a.update((x) => x.doorKind = v),
        ),
        _gap,
        FieldLabel(t.doorsPorchQ),
        ChoiceChips<bool>(
          values: const [true, false],
          label: (v) => v ? t.yes : t.no,
          selected: a.porch,
          onSelect: (v) => a.update((x) => x.porch = v),
        ),
        const SizedBox(height: 22),
        Text(t.doorsInner.toUpperCase(), style: section),
        const SizedBox(height: 8),
        FieldLabel(t.doorsInnerQ),
        note(t.doorsInnerNote),
        const SizedBox(height: 8),
        ChoiceChips<InnerDoors>(
          values: InnerDoors.values,
          label: (v) => switch (v) {
            InnerDoors.insulated => t.innerInsulated,
            InnerDoors.plain => t.innerPlain,
            InnerDoors.open => t.innerOpen,
            InnerDoors.none => t.innerNone,
            InnerDoors.unknown => t.dontKnow,
          },
          selected: a.innerDoors,
          onSelect: (v) => a.update((x) => x.innerDoors = v),
        ),
        // Not yet in the assessment (Gál Timea, 2026-12-05).
        _Unsure(t.doorsSoon),
      ],
    );
  }
}

class _WindowsStep extends StatelessWidget {
  const _WindowsStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    return _StepPage(
      nav: nav,
      title: t.winTitle,
      note: t.noteWin,
      canContinue: a.windows != null,
      children: [
        _Options<WindowKind>(
          values: WindowKind.values,
          title: (v) => switch (v) {
            WindowKind.single => t.winSingle,
            WindowKind.doubleOld => t.winDoubleOld,
            WindowKind.doubleNew => t.winDoubleNew,
            WindowKind.triple => t.winTriple,
            WindowKind.mix => t.winMix,
            WindowKind.unknown => t.dontKnow,
          },
          selected: a.windows,
          onSelect: (v) => a.update((x) => x.windows = v),
        ),
        if (a.windows == WindowKind.unknown) _Unsure('${t.unsureLead} ${t.tipWin}'),
        const SizedBox(height: 12),
        _HelpCheck(tips: [t.winHelpPanes, t.winHelpDate]),
      ],
    );
  }
}

// ---------------------------------------------------------------- 5–6: energy today


String _useLabel(AppStrings t, Use v) => switch (v) {
      Use.appliances => t.useAppliances,
      Use.cooking => t.useCooking,
      Use.heating => t.useHeating,
      Use.cooling => t.useCooling,
      Use.hotWater => t.useHotWater,
      Use.car => t.useCar,
      Use.pool => t.usePool,
      Use.pumping => t.usePumping,
    };

// ---------------------------------------------------------------- 7: use and cost

/// More than this in a month is unusual for a home: ask whether it is right.
const _highKwhMonth = 3000.0;

/// Under this a month's electricity is very little for a home (Gál Timea, 2026-11-21): a note asks.
const _lowKwhMonth = 50.0;

bool _twice(List<int> months) => months.toSet().length < months.length;

/// The three month rows: the month (a drop-down, or fixed text) and one or two number fields.
class _MonthRows extends StatelessWidget {
  const _MonthRows({required this.answers, required this.fields, this.monthsEditable = true});

  final HomeAnswers answers;

  /// The fields of each row, built for the row's index.
  final List<Widget> Function(int row) fields;
  final bool monthsEditable;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final names = _monthNames(t);
    final a = answers;
    // Iran, Ethiopia, Nepal: the local month first, as on the bill, then ours.
    final country = context.read<SettingsController>().country;
    final local = localCalendarOf(country) != null;
    String name(int m) => monthLabel(m, names.length == 12 ? names[m] : '${m + 1}', country);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (monthsEditable)
                  SmallDropdown<int>(
                    value: a.months[i],
                    values: List.generate(12, (m) => m),
                    width: local ? 230 : 150,
                    label: name,
                    onChanged: (m) => a.update((x) => x.months[i] = m),
                  )
                else
                  SizedBox(
                    width: local ? 230 : 150,
                    child: Text(name(a.months[i]), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: p.text)),
                  ),
                ...fields(i),
              ],
            ),
          ),
      ],
    );
  }
}

class _BillPhotoSoon extends StatelessWidget {
  const _BillPhotoSoon();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: _SoonAction(icon: Icons.receipt_long_outlined, label: context.t.billPhoto),
      );
}

class _CutsStep extends StatelessWidget {
  const _CutsStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    final cuts = a.cuts != null && a.cuts != PowerCuts.never;
    return _StepPage(
      nav: nav,
      title: t.cutsTitle,
      note: t.noteCuts,
      canContinue: a.cuts != null && (!cuts || a.cutLength != null) && (!a.asksIndependence || a.independent != null || a.independentUnsure),
      children: [
        _Options<PowerCuts>(
          values: PowerCuts.values,
          title: (v) => switch (v) {
            PowerCuts.never => t.cutsNever,
            PowerCuts.hardlyEver => t.cutsHardly,
            PowerCuts.monthly => t.cutsMonthly,
            PowerCuts.mostDays => t.cutsDaily,
          },
          selected: a.cuts,
          onSelect: (v) => a.update((x) => x.cuts = v),
        ),
        if (cuts) ...[
          _gap,
          SubQuestion(t.cutLengthQ),
          ChoiceChips<CutLength>(
            values: CutLength.values,
            label: (v) => switch (v) {
              CutLength.underHour => t.cutsLenShort,
              CutLength.hours => t.cutsLenHours,
              CutLength.overDay => t.cutsLenDay,
            },
            selected: a.cutLength,
            onSelect: (v) => a.update((x) => x.cutLength = v),
          ),
        ],
        // Not asked when the power goes out most days for hours or longer: full independence is not
        // possible then.
        if (a.asksIndependence) ...[
          _gap,
          SubQuestion(t.indepQ),
          // Yes, no, or a neutral "I don't know" (Gál Timea, 2026-12-04).
          ChoiceChips<_Independence>(
            values: _Independence.values,
            label: (v) => switch (v) {
              _Independence.yes => t.yes,
              _Independence.no => t.no,
              _Independence.unsure => t.dontKnow,
            },
            selected: a.independentUnsure
                ? _Independence.unsure
                : switch (a.independent) {
                    true => _Independence.yes,
                    false => _Independence.no,
                    null => null,
                  },
            onSelect: (v) => a.update((x) {
              x.independentUnsure = v == _Independence.unsure;
              x.independent = switch (v) {
                _Independence.yes => true,
                _Independence.no => false,
                _Independence.unsure => null,
              };
            }),
          ),
        ],
      ],
    );
  }
}

/// The answers to "fully independent of the grid?".
enum _Independence { yes, no, unsure }

class _ElectricityStep extends StatelessWidget {
  const _ElectricityStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    const unit = 'kWh';
    // A yearly total is checked as a twelfth; the low-month note is for months only.
    final values = a.useYear
        ? <double?>[]
        : (a.useAverage ? [a.electricityAverageKwh] : a.electricityKwh);
    final high = a.useYear
        ? (a.electricityYearKwh ?? 0) / 12 > _highKwhMonth
        : values.any((v) => (v ?? 0) > _highKwhMonth);
    // Only a warning: an empty house or a holiday home can use that little.
    final lowValue = high ? null : values.firstWhere((v) => v != null && v < _lowKwhMonth, orElse: () => null);
    final low = lowValue != null;
    final lowText = lowValue == null ? '' : t.elecTooLowFor('${formatNumber(lowValue, context.units.language)} kWh');
    return _StepPage(
      nav: nav,
      title: t.elecUseTitle,
      note: t.noteElec,
      canContinue: a.useYear
          ? a.electricityYearKwh != null
          : (a.useAverage ? a.electricityAverageKwh != null : a.electricityKwh.every((v) => v != null)),
      children: [
        if (a.useYear) ...[
          SubQuestion(t.yearElecQuestion),
          NumberField(
            value: a.electricityYearKwh,
            suffix: unit,
            width: 190,
            wholeExpected: true,
            onChanged: (v) => a.update((x) => x.electricityYearKwh = v),
          ),
          if (high) FieldWarning(t.tooHigh),
          const SizedBox(height: 8),
          LinkButton(label: t.knowExact, onTap: () => a.update((x) => x.useYear = false)),
        ] else if (!a.useAverage) ...[
          _MonthRows(
            answers: a,
            fields: (i) => [
              NumberField(
                value: a.electricityKwh[i],
                suffix: unit,
                width: 190,
                wholeExpected: true,
                onChanged: (v) => a.update((x) => x.electricityKwh[i] = v),
              ),
            ],
          ),
          if (_twice(a.months)) FieldWarning(t.sameMonthTwice),
          if (high) FieldWarning(t.tooHigh),
          if (low) FieldWarning(lowText),
          const SizedBox(height: 8),
          LinkButton(label: t.dontKnowExact, onTap: () => a.update((x) => x.useAverage = true)),
          LinkButton(label: t.billNotMonthly, onTap: () => a.update((x) => x.useYear = true)),
        ] else ...[
          SubQuestion(t.avgElecQuestion),
          NumberField(
            value: a.electricityAverageKwh,
            suffix: unit,
            width: 190,
            wholeExpected: true,
            onChanged: (v) => a.update((x) => x.electricityAverageKwh = v),
          ),
          if (high) FieldWarning(t.tooHigh),
          if (low) FieldWarning(lowText),
          const SizedBox(height: 10),
          Text(t.avgNote, style: TextStyle(fontSize: 12.5, color: p.muted)),
          const SizedBox(height: 8),
          LinkButton(label: t.knowExact, onTap: () => a.update((x) => x.useAverage = false)),
        ],
        const SizedBox(height: 10),
        // An advance is only an estimate: the yearly settlement has the real figures.
        Text(t.advanceNote, style: TextStyle(fontSize: 12.5, color: p.muted)),
        const _BillPhotoSoon(),
      ],
    );
  }
}

/// The currency of all the amounts: the country's by default, any other searchable.
(String, String?) _materialLabel(AppStrings t, BuildMaterial m) => switch (m) {
      BuildMaterial.brick => (t.bmBrick, t.bmBrickDesc),
      BuildMaterial.aerated => (t.bmAerated, t.bmAeratedDesc),
      BuildMaterial.concreteBlock => (t.bmBlock, t.bmBlockDesc),
      BuildMaterial.concrete => (t.bmConcrete, t.bmConcreteDesc),
      BuildMaterial.stone => (t.bmStone, t.bmStoneDesc),
      BuildMaterial.earth => (t.bmEarth, t.bmEarthDesc),
      BuildMaterial.wood => (t.bmWood, t.bmWoodDesc),
      BuildMaterial.metal => (t.bmMetal, t.bmMetalDesc),
      BuildMaterial.plant => (t.bmPlant, null),
      BuildMaterial.mixed => (t.bmMixed, null),
      BuildMaterial.unknown => (t.dontKnow, null),
    };

/// Every name a material has in the app's languages, with the brand names and everyday words.
String _materialKeywords(BuildMaterial m) {
  final words = StringBuffer(buildMaterialKeywords[m] ?? '');
  for (final s in AppLocalizations.byLanguageCode.values) {
    final (name, detail) = _materialLabel(s, m);
    words
      ..write(' ')
      ..write(name)
      ..write(' ')
      ..write(detail ?? '');
  }
  return words.toString();
}

class _CurrencyPicker extends StatelessWidget {
  const _CurrencyPicker({required this.answers, required this.countryCode});

  final HomeAnswers answers;
  final String? countryCode;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(context.t.currencyLabel),
        // Opens under the field, with a search, like the languages (Gál Timea, 2026-12-05).
        SearchSelect<String>(
          values: allCurrencies,
          selected: answers.currency ?? currencyOf(countryCode),
          width: 220,
          label: currencyLabel,
          onSelected: (c) => answers.update((a) => a.currency = c),
        ),
      ],
    );
  }
}

class _PaidStep extends StatelessWidget {
  const _PaidStep({required this.answers, required this.nav, required this.countryCode});

  final HomeAnswers answers;
  final _Nav nav;
  final String? countryCode;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final currency = a.currency ?? currencyOf(countryCode);
    return _StepPage(
      nav: nav,
      title: t.paidTitle,
      canContinue: a.useYear
          ? a.paidYear != null
          : (a.useAverage ? a.paidAverage != null : a.paid.every((v) => v != null)),
      children: [
        _CurrencyPicker(answers: a, countryCode: countryCode),
        _gap,
        // Follows the electricity question: yearly totals there, a yearly payment here.
        if (a.useYear) ...[
          SubQuestion(t.yearPaidQuestion),
          NumberField(value: a.paidYear, suffix: currency, width: 170, money: true, onChanged: (v) => a.update((x) => x.paidYear = v)),
        ] else if (!a.useAverage)
          _MonthRows(
            answers: a,
            monthsEditable: false,
            fields: (i) => [
              NumberField(value: a.paid[i], suffix: currency, width: 170, money: true, onChanged: (v) => a.update((x) => x.paid[i] = v)),
            ],
          )
        else ...[
          SubQuestion(t.avgPaidQuestion),
          NumberField(value: a.paidAverage, suffix: currency, width: 170, money: true, onChanged: (v) => a.update((x) => x.paidAverage = v)),
          const SizedBox(height: 10),
          Text(t.avgNote, style: TextStyle(fontSize: 12.5, color: p.muted)),
        ],
        const _BillPhotoSoon(),
      ],
    );
  }
}

String _gasUnitLabel(GasUnit v) => switch (v) {
      GasUnit.m3 => 'm³',
      GasUnit.kwh => 'kWh',
      GasUnit.mj => 'MJ',
      GasUnit.therm => 'therm',
      GasUnit.ccf => 'CCF',
    };


class _GasStep extends StatefulWidget {
  const _GasStep({required this.answers, required this.nav, required this.countryCode});

  final HomeAnswers answers;
  final _Nav nav;
  final String? countryCode;

  @override
  State<_GasStep> createState() => _GasStepState();
}

class _GasStepState extends State<_GasStep> {
  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = widget.answers;
    final currency = a.currency ?? currencyOf(widget.countryCode);
    final gasUnit = a.gasUnit;
    // m³ to start with; the person switches to what their bill says (kWh, MJ, therm, CCF).
    const gasUnits = GasUnit.values;
    // About 10.5 kWh in a cubic metre: a number in the wrong unit is off about tenfold.
    final amounts = a.gasAmount.whereType<double>();
    final looksKwh = a.gasUnit == GasUnit.m3 && amounts.any((v) => v > 1200);
    final looksM3 = a.gasUnit == GasUnit.kwh && amounts.isNotEmpty && amounts.every((v) => v > 0 && v < 40);
    // A month above about 120,000 kWh (12,000 m³, 4,100 therms, 4,200 CCF) is not a home.
    final high = amounts.any((v) => v > switch (gasUnit) {
          GasUnit.m3 => 12000,
          GasUnit.kwh => 120000,
          GasUnit.mj => 430000,
          GasUnit.therm => 4100,
          GasUnit.ccf => 4200,
        });
    return _StepPage(
      nav: widget.nav,
      title: t.gasTitle,
      note: t.noteGas,
      // Every month's amount and payment, or the yearly totals.
      canContinue: a.gasUseYear
          ? a.gasYearAmount != null && a.gasYearPaid != null
          : a.gasAmount.every((v) => v != null) && a.gasPaid.every((v) => v != null),
      children: [
        _CurrencyPicker(answers: a, countryCode: widget.countryCode),
        _gap,
        FieldLabel(t.gasUnitLabel),
        ChoiceChips<GasUnit>(
          values: gasUnits,
          label: _gasUnitLabel,
          selected: a.gasUnit,
          onSelect: (v) => a.update((x) => x.gasUnit = v),
        ),
        _gap,
        if (a.gasUseYear) ...[
          SubQuestion(t.yearGasQuestion),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              NumberField(
                value: a.gasYearAmount,
                suffix: _gasUnitLabel(gasUnit),
                width: 170,
                wholeExpected: true,
                hint: t.gasUsed,
                onChanged: (v) => a.update((x) => x.gasYearAmount = v),
              ),
              NumberField(
                value: a.gasYearPaid,
                suffix: currency,
                money: true,
                width: 170,
                hint: t.gasPaid,
                onChanged: (v) => a.update((x) => x.gasYearPaid = v),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinkButton(label: t.knowExact, onTap: () => a.update((x) => x.gasUseYear = false)),
        ] else ...[
          _MonthRows(
            answers: a,
            // The months can be changed here too (shared with the electricity questions).
            monthsEditable: true,
            fields: (i) => [
              NumberField(
                value: a.gasAmount[i],
                suffix: _gasUnitLabel(gasUnit),
                width: 150,
                wholeExpected: true,
                hint: t.gasUsed,
                onChanged: (v) => a.update((x) => x.gasAmount[i] = v),
              ),
              NumberField(
                value: a.gasPaid[i],
                suffix: currency,
                money: true,
                width: 150,
                hint: t.gasPaid,
                onChanged: (v) => a.update((x) => x.gasPaid[i] = v),
              ),
            ],
          ),
          if (looksKwh)
            FieldWarning(t.unitLooksKwh, action: t.yes, onAction: () => a.update((x) => x.gasUnit = GasUnit.kwh))
          else if (looksM3)
            FieldWarning(t.unitLooksM3, action: t.yes, onAction: () => a.update((x) => x.gasUnit = GasUnit.m3))
          else if (high)
            FieldWarning(t.tooHigh),
          const SizedBox(height: 8),
          LinkButton(label: t.billNotMonthly, onTap: () => a.update((x) => x.gasUseYear = true)),
        ],
        const SizedBox(height: 10),
        Text(t.advanceNote, style: TextStyle(fontSize: 12.5, color: context.palette.muted)),
        const _BillPhotoSoon(),
      ],
    );
  }
}

/// The units the person chose decide, not the country (decided with Gál Timea): kg, or lb in US units.
/// Where land is sold in plots measured in feet (50 × 100 ft): plots are coming there.
const _plotCountries = {'NG', 'KE'};

BottleUnit _defaultBottleUnit(UnitSystem system) => system == UnitSystem.us ? BottleUnit.lb : BottleUnit.kg;

String _woodUnitLabel(AppStrings t, WoodUnit v) => switch (v) {
      WoodUnit.stacked => t.woodUnitStacked,
      WoodUnit.loose => t.woodUnitLoose,
      WoodUnit.solid => t.woodUnitSolid,
      WoodUnit.quintal => t.woodUnitQuintal,
      WoodUnit.tonne => 't',
      WoodUnit.cord => 'cord',
    };

/// What the unit means, where it needs saying.
String? _woodUnitNote(AppStrings t, WoodUnit v) => switch (v) {
      WoodUnit.stacked => t.woodM3Note,
      WoodUnit.loose => t.woodLooseNote,
      WoodUnit.solid => t.woodSolidNote,
      WoodUnit.cord => t.woodCordNote,
      WoodUnit.quintal || WoodUnit.tonne => null,
    };

/// One of the unit, for the price question: "1 m³", "100 kg", "1 cord".
String _woodOne(AppStrings t, WoodUnit v) => switch (v) {
      WoodUnit.stacked || WoodUnit.loose || WoodUnit.solid => '1 m³ (${_woodUnitLabel(t, v)})',
      WoodUnit.quintal => '100 kg',
      WoodUnit.tonne => '1 t',
      WoodUnit.cord => '1 cord',
    };

class _FuelsStep extends StatefulWidget {
  const _FuelsStep({required this.answers, required this.nav, required this.countryCode});

  final HomeAnswers answers;
  final _Nav nav;
  final String? countryCode;

  @override
  State<_FuelsStep> createState() => _FuelsStepState();
}

class _FuelsStepState extends State<_FuelsStep> {
  /// The card shown (Gál Timea, 2026-12-04).
  int _card = 0;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final u = context.units;
    final a = widget.answers;
    final nav = widget.nav;
    // Not picked yet: the units chosen in the profile first, then what is usual in the country.
    final woodUnit = a.firewoodUnit ?? (u.isUs ? WoodUnit.cord : WoodUnit.stacked);
    final bottleUnit = a.bottleUnit ?? _defaultBottleUnit(u.system);
    // Pellets: bags unless picked otherwise; a US ton only in US units, a tonne otherwise.
    var pelletUnit = a.pelletsUnit ?? PelletUnit.bag;
    if (u.isUs && pelletUnit == PelletUnit.tonne) pelletUnit = PelletUnit.shortTon;
    if (!u.isUs && pelletUnit == PelletUnit.shortTon) pelletUnit = PelletUnit.tonne;
    final bagKg = a.pelletBagKg ?? (u.isUs ? 40 * kgPerLb : 15.0);
    final bagLabel = a.pelletBagKg == null
        ? (u.isUs ? '40 lb' : '15 kg')
        : (u.isUs ? '${formatNumber(bagKg / kgPerLb, u.language)} lb' : '${formatNumber(bagKg, u.language)} kg');
    final currency = a.currency ?? currencyOf(widget.countryCode);
    final wood = a.sources.contains(Source.wood);
    final pellets = a.sources.contains(Source.pellets);
    final hasWood = wood && (a.firewoodAmount ?? 0) > 0;
    // "Next" only once everything on the page is answered (Gál Timea, 2026-11-21; it used to let people
    // go on after a warning). "I don't know" for the kind of wood counts as an answer.
    final complete = (!a.sources.contains(Source.district) ||
            (a.districtPerMonth != null &&
                a.districtWholeYear != null &&
                (a.districtNotOnBill || a.districtHeatAmount != null))) &&
        (!wood || (a.firewoodAmount != null && (!hasWood || (a.firewoodKind != null && a.firewoodPrice != null)))) &&
        (!pellets || (a.pelletsAmount != null && ((a.pelletsAmount ?? 0) == 0 || a.pelletsPrice != null))) &&
        (!a.sources.contains(Source.gasBottles) ||
            (a.gasBottlesWinter != null &&
                a.gasBottlesSummer != null &&
                a.bottlePrice != null &&
                a.bottleSize != null &&
                (bottleUnit != BottleUnit.litre || a.bottleLitres != null))) &&
        (!a.sources.contains(Source.generator) ||
            (a.generatorFuelType != null && a.generatorFuelPerMonth != null && a.generatorFuelPrice != null));
    // Once something is filled in, what is still needed to go on is outlined in red (Gál Timea,
    // 2026-12-04: it was not clear why "Continue" did not go).
    final started = [
      a.firewoodAmount, a.firewoodPrice, a.pelletsAmount, a.pelletsPrice, a.gasBottlesWinter, a.bottleSize,
      a.bottlePrice, a.generatorFuelPerMonth, a.generatorFuelPrice, a.districtPerMonth, a.districtHeatAmount,
    ].any((v) => v != null);
    // Counts short, money a little wider (large amounts in some currencies) (Gál Timea, 2026-12-04).
    Widget field(double? value, String? suffix, ValueChanged<double?> onChanged, {bool money = false}) => NumberField(
        value: value,
        suffix: suffix,
        width: money ? 200 : 140,
        money: money,
        missing: started && value == null,
        onChanged: onChanged);
    Widget row(String question, double? value, String? suffix, ValueChanged<double?> onChanged, {bool money = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SubQuestion(question),
              field(value, suffix, onChanged, money: money),
            ],
          ),
        );
    // One card per fuel, with its picture; the currency above them all (Gál Timea, 2026-12-04).
    final cards = <_FuelCard>[
        if (wood) _FuelCard('wood', t.srcWood, (a.firewoodAmount != null && (!hasWood || (a.firewoodKind != null && a.firewoodPrice != null))), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SubQuestion(t.fuelFirewood),
          // In the unit the person measures in: stacked, loose or solid m³, 100 kg, tonnes or cords
          // (backend Firewood.Unit); it starts on the usual one.
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              NumberField(
                value: a.firewoodAmount,
                width: 140,
                missing: started && a.firewoodAmount == null,
                onChanged: (v) => a.update((x) {
                  x.firewoodAmount = v;
                  x.firewoodUnit ??= woodUnit;
                }),
              ),
              ChoiceChips<WoodUnit>(
                values: WoodUnit.values,
                label: (v) => _woodUnitLabel(t, v),
                selected: woodUnit,
                onSelect: (v) => a.update((x) => x.firewoodUnit = v),
              ),
            ],
          ),
          if (_woodUnitNote(t, woodUnit) case final note?) ...[
            const SizedBox(height: 6),
            Text(note, style: TextStyle(fontSize: 13, color: context.palette.muted)),
          ],
          const SizedBox(height: 22),
          if (hasWood) ...[
            SubQuestion(t.woodKindQ),
            ChoiceChips<WoodKind>(
              values: WoodKind.values,
              label: (v) => switch (v) {
                WoodKind.hardwood => t.woodHard,
                WoodKind.softwood => t.woodSoft,
                WoodKind.mixed => t.woodMixed,
                WoodKind.unknown => t.dontKnow,
              },
              selected: a.firewoodKind,
              onSelect: (v) => a.update((x) => x.firewoodKind = v),
            ),
            if (a.firewoodKind == WoodKind.unknown)
              _Unsure('${t.unsureLead} ${t.unsureWood}'),
            const SizedBox(height: 22),
            // The price of one of the unit the amount is in.
            SubQuestion(t.woodPriceQFor(_woodOne(t, woodUnit))),
            field(a.firewoodPrice, currency, (v) => a.update((x) => x.firewoodPrice = v), money: true),
            const SizedBox(height: 22),
          ],
        ])),
        if (pellets) _FuelCard('pellet', t.srcPellets, (a.pelletsAmount != null && ((a.pelletsAmount ?? 0) == 0 || a.pelletsPrice != null)), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Pellets as they are bought: bags (15 kg, 40 lb in US units, or the size typed), kg, tonnes,
          // or US tons (backend Pellets).
          SubQuestion(t.fuelPellets),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              NumberField(
                value: a.pelletsAmount,
                width: 140,
                missing: started && a.pelletsAmount == null,
                onChanged: (v) => a.update((x) {
                  x.pelletsAmount = v;
                  x.pelletsUnit ??= pelletUnit;
                }),
              ),
              ChoiceChips<PelletUnit>(
                values: [PelletUnit.bag, PelletUnit.kg, u.isUs ? PelletUnit.shortTon : PelletUnit.tonne],
                label: (v) => switch (v) {
                  PelletUnit.bag => t.pelletUnitBagFor(bagLabel),
                  PelletUnit.kg => 'kg',
                  PelletUnit.tonne => 't',
                  PelletUnit.shortTon => 'ton (907 kg)',
                },
                selected: pelletUnit,
                onSelect: (v) => a.update((x) => x.pelletsUnit = v),
              ),
            ],
          ),
          if (pelletUnit == PelletUnit.bag) ...[
            const SizedBox(height: 12),
            FieldLabel(t.pelletBagSizeQ),
            // Kept in kg; typed in lb in US units.
            MeasureField(
              value: bagKg,
              measure: Measure.mass,
              width: 140,
              onChanged: (v) => a.update((x) => x.pelletBagKg = v),
            ),
          ],
          if ((a.pelletsAmount ?? 0) > 0) ...[
            const SizedBox(height: 22),
            // The price of one of the unit the amount is in, like the firewood price.
            SubQuestion(t.pelletPriceQFor(switch (pelletUnit) {
              PelletUnit.bag => '1 ${t.pelletUnitBagFor(bagLabel)}',
              PelletUnit.kg => '1 kg',
              PelletUnit.tonne => '1 t',
              PelletUnit.shortTon => '1 ton (907 kg)',
            })),
            field(a.pelletsPrice, currency, (v) => a.update((x) => x.pelletsPrice = v), money: true),
          ],
          const SizedBox(height: 22),
        ])),
        if (a.sources.contains(Source.gasBottles)) _FuelCard('bottle', t.srcBottles, (a.gasBottlesWinter != null && a.gasBottlesSummer != null && a.bottlePrice != null && a.bottleSize != null && (bottleUnit != BottleUnit.litre || a.bottleLitres != null)), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Heating with them: a winter and a summer month, the months between following the place's
          // heating need (backend Baseline). Otherwise one average month, kept as both (the engineer,
          // 2026-12-04: cooking and hot water do not change with the seasons).
          if (a.bottlesHeat) ...[
            row(t.bottlesWinterQ, a.gasBottlesWinter, null, (v) => a.update((x) => x.gasBottlesWinter = v)),
            row(t.bottlesSummerQ, a.gasBottlesSummer, null, (v) => a.update((x) => x.gasBottlesSummer = v)),
          ] else ...[
            SubQuestion(t.bottlesAvgQ),
            field(a.gasBottlesWinter == a.gasBottlesSummer ? a.gasBottlesWinter : null, null,
                (v) => a.update((x) => x..gasBottlesWinter = v..gasBottlesSummer = v)),
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 22),
              child: Text(t.bottlesAvgHint, style: TextStyle(fontSize: 12.5, color: context.palette.muted)),
            ),
          ],
          // The size in the unit the person picks: litres (as European bottles are labelled), kg, or
          // US gallons (backend GasBottle).
          SubQuestion(t.bottleSizeQ),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              NumberField(
                value: a.bottleSize,
                width: 140,
                missing: started && a.bottleSize == null,
                onChanged: (v) => a.update((x) {
                  x.bottleSize = v;
                  x.bottleUnit ??= bottleUnit;
                }),
              ),
              ChoiceChips<BottleUnit>(
                values: BottleUnit.values,
                label: (v) => switch (v) {
                  BottleUnit.litre => 'l (${t.unitLitre})',
                  BottleUnit.kg => 'kg',
                  BottleUnit.gallon => 'gal (${t.unitGallon})',
                  BottleUnit.lb => 'lb',
                },
                selected: bottleUnit,
                onSelect: (v) => a.update((x) => x.bottleUnit = v),
              ),
            ],
          ),
          // Litres can be the bottle's size (filled only to about 80%) or the liquid gas put in.
          if (bottleUnit == BottleUnit.litre) ...[
            const SizedBox(height: 14),
            FieldLabel(t.bottleLitresQ),
            ChoiceChips<BottleLitres>(
              values: BottleLitres.values,
              label: (v) => v == BottleLitres.bottle ? t.bottleLitresBottle : t.bottleLitresGas,
              selected: a.bottleLitres,
              onSelect: (v) => a.update((x) => x.bottleLitres = v),
            ),
            const SizedBox(height: 6),
            Text(t.bottleLitresWhy, style: TextStyle(fontSize: 13, color: context.palette.muted)),
          ],
          const SizedBox(height: 6),
          Text(bottleUnit == BottleUnit.lb || bottleUnit == BottleUnit.gallon ? t.bottleSizeNoteFor('20 lb', '4.7 gal') : t.bottleSizeNoteFor('11 kg', '26 l'),
              style: TextStyle(fontSize: 13, color: context.palette.muted)),
          const SizedBox(height: 22),
          row(t.bottlePriceQ, a.bottlePrice, currency, (v) => a.update((x) => x.bottlePrice = v), money: true),
        ])),
        // A generator: what its fuel costs a month (Gál Timea, 2026-12-04).
        if (a.sources.contains(Source.generator)) _FuelCard('generator', t.srcGenerator, (a.generatorFuelType != null && a.generatorFuelPerMonth != null && a.generatorFuelPrice != null), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // What it runs on, first: diesel, petrol or "I don't know", which the backend counts as petrol
          // and says so in the report (KAN-216, Gál Timea, 2026-12-19, sketch 5).
          SubQuestion(t.generatorFuelTypeQ),
          ChoiceChips<String>(
            values: const ['diesel', 'petrol', 'unknown'],
            label: (v) => switch (v) {
              'diesel' => t.fuelDiesel,
              'petrol' => t.fuelPetrol,
              _ => t.dontKnow,
            },
            selected: a.generatorFuelType,
            onSelect: (v) => a.update((x) => x.generatorFuelType = v),
          ),
          if (a.generatorFuelType == 'unknown') ...[
            const SizedBox(height: 6),
            Text(t.generatorFuelUnknownNote, style: TextStyle(fontSize: 13, color: context.palette.muted)),
          ],
          const SizedBox(height: 22),
          row(t.generatorFuelQ, a.generatorFuelPerMonth, currency, (v) => a.update((x) => x.generatorFuelPerMonth = v),
              money: true),
          // And what a litre (a gallon with US units) costs, so we know how much it burns (Gál Timea, 2026-12-04).
          row(u.isUs ? t.generatorPriceGallonQ : t.generatorPriceLitreQ, a.generatorFuelPrice,
              u.isUs ? '$currency/gal (${t.unitGallon})' : '$currency/l (${t.unitLitre})', (v) => a.update((x) {
            x.generatorFuelPrice = v;
            x.generatorFuelPriceUnit = u.isUs ? 'gallon' : 'litre';
          }), money: true),
        ])),
        if (a.sources.contains(Source.district)) _FuelCard(null, t.srcDistrict, (a.districtPerMonth != null && a.districtWholeYear != null && (a.districtNotOnBill || a.districtHeatAmount != null)), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          row(t.fuelDistrict, a.districtPerMonth, currency, (v) => a.update((x) => x.districtPerMonth = v), money: true),
          // All year, or only in the heating season (whose length comes from the place's climate).
          SubQuestion(t.districtSeasonQ),
          ChoiceChips<bool>(
            values: const [true, false],
            label: (v) => v ? t.districtAllYear : t.districtHeatingSeason,
            selected: a.districtWholeYear,
            onSelect: (v) => a.update((x) => x.districtWholeYear = v),
          ),
          const SizedBox(height: 22),
          // The heat on the bill, in its unit (kWh, MWh, GJ, Gcal), unless the bill does not say.
          SubQuestion(t.districtHeatQ),
          if (!a.districtNotOnBill)
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                NumberField(
                  value: a.districtHeatAmount,
                  width: 140,
                  missing: started && a.districtHeatAmount == null,
                  onChanged: (v) => a.update((x) => x.districtHeatAmount = v),
                ),
                ChoiceChips<DistrictUnit>(
                  values: DistrictUnit.values,
                  label: (v) => switch (v) {
                    DistrictUnit.kwh => 'kWh',
                    DistrictUnit.mwh => 'MWh',
                    DistrictUnit.gj => 'GJ',
                    DistrictUnit.gcal => 'Gcal',
                  },
                  selected: a.districtUnit,
                  onSelect: (v) => a.update((x) => x.districtUnit = v),
                ),
              ],
            ),
          const SizedBox(height: 8),
          CheckRow(
            title: t.districtNotOnBill,
            checked: a.districtNotOnBill,
            onTap: () => a.update((x) => x.districtNotOnBill = !x.districtNotOnBill),
          ),
          const SizedBox(height: 22),
        ])),
    ];
    final at = cards.isEmpty ? 0 : _card.clamp(0, cards.length - 1);
    final card = cards.isEmpty ? null : cards[at];
    // Back and Continue move between the cards first, then between the steps.
    final pageNav = _Nav(
      index: nav.index,
      total: nav.total,
      onBack: at > 0 ? () => setState(() => _card = at - 1) : nav.onBack,
      onNext: at < cards.length - 1 ? () => setState(() => _card = at + 1) : nav.onNext,
      onFirst: nav.onFirst,
      onReset: nav.onReset,
      onToMap: nav.onToMap,
      onFinish: nav.onFinish,
    );
    return _StepPage(
      nav: pageNav,
      canContinue: card == null ? complete : card.done,
      title: t.fuelsTitle,
      note: t.noteFuels,
      hint: t.buildingHint,
      children: [
        if (a.sources.contains(Source.district) || hasWood || cards.isNotEmpty) ...[
          _CurrencyPicker(answers: a, countryCode: widget.countryCode),
          _gap,
        ],
        if (card != null) _FuelCardView(card: card, index: at, count: cards.length),
      ],
    );
  }
}

/// One fuel's questions on the fuels step: its picture, its name and whether it is answered.
class _FuelCard {
  const _FuelCard(this.picture, this.title, this.done, this.child);

  /// The file in assets/fuels/ (without .png); null: no picture.
  final String? picture;
  final String title;
  final bool done;
  final Widget child;
}

/// A fuel card: the picture on top, the questions under it, and dots for where we are
/// (Gál Timea, 2026-12-04: one card per fuel, on a phone and a laptop alike).
class _FuelCardView extends StatelessWidget {
  const _FuelCardView({required this.card, required this.index, required this.count});

  final _FuelCard card;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final picture = card.picture;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          // No box: a line under each card (Gál Timea, 2026-12-16).
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                // Without a picture (the new uses' cards) only as tall as its title needs.
                height: picture == null ? null : 140,
                width: double.infinity,
                color: p.selected,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(card.title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text)),
                          const SizedBox(height: 4),
                          Text('${index + 1} / $count', style: TextStyle(fontSize: 13, color: p.muted)),
                        ],
                      ),
                    ),
                    if (picture != null) Image.asset('assets/fuels/$picture.png', height: 112, fit: BoxFit.contain),
                  ],
                ),
              ),
              Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 4), child: card.child),
            ],
          ),
        ),
        if (count > 1) ...[
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < count; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == index ? 18 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == index ? p.primary : p.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The soft yellow note after "Don't know" or an empty field: the result will be less precise.
class _Unsure extends StatelessWidget {
  const _Unsure(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF5B83D).withValues(alpha: 0.14),
          border: Border.all(color: const Color(0xFFF5B83D).withValues(alpha: 0.55)),
          borderRadius: BorderRadius.zero,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(Icons.info_outline_rounded, size: 17, color: Color(0xFFD99A1E)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, height: 1.35, color: p.text))),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- 8: free space

class _SpacesStep extends StatelessWidget {
  const _SpacesStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    return _StepPage(
      nav: nav,
      title: t.spacesTitle,
      note: t.noteSpaces,
      hint: t.spacesHint,
      canContinue: a.spaces.isNotEmpty,
      children: [
        MultiChips<Space>(
          // Open land is no longer offered: land of their own elsewhere is to be marked on the map,
          // coming soon (Gál Timea, 2026-12-03). A garden that is part of the plot stays.
          // A flat: nothing goes on the block's roof, so it is not offered (Gál Timea, 2026-12-05).
          values: [
            for (final s in Space.values)
              if ((s != Space.land || a.spaces.contains(Space.land)) && !(s == Space.roof && a.isFlat)) s,
          ],
          selected: a.spaces,
          label: (v) => switch (v) {
            Space.roof => t.spRoof,
            Space.garden => t.spGarden,
            Space.land => t.spLand,
            Space.balcony => t.spBalcony,
            Space.notSure => t.spNotSure,
            Space.nowhere => t.spNowhere,
          },
          icon: (v) => switch (v) {
            Space.roof => Icons.roofing_rounded,
            Space.garden => Icons.yard_outlined,
            Space.land => Icons.landscape_outlined,
            Space.balcony => Icons.balcony_outlined,
            Space.notSure => Icons.travel_explore_rounded,
            Space.nowhere => Icons.block_rounded,
          },
          onToggle: a.toggleSpace,
        ),
        // A balcony counts only drawn on the building, in the 3D step (Gál Timea, 2026-12-04).
        if (a.spaces.contains(Space.balcony) && !a.balconyDrawn) ...[
          _Unsure(t.balconyNotDrawn),
          if (a.mainBuilding != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => a.update((x) => x.screen = 'home3d'),
                icon: const Icon(Icons.balcony_outlined, size: 18),
                label: Text(t.balconyDrawIt),
              ),
            ),
        ],
        const SizedBox(height: 14),
        _SoonAction(icon: Icons.landscape_outlined, label: t.landElsewhereSoon),
      ],
    );
  }
}

class _SizesStep extends StatelessWidget {
  const _SizesStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final notSure = a.spaces.contains(Space.notSure);
    // A flat: its block's roof is neither counted nor asked (Gál Timea, 2026-12-05).
    final roofAsked = !a.isFlat && (a.spaces.contains(Space.roof) || notSure);

    // Picking a size clears the exact area, and typing an area clears the size.
    Widget exact(Space s) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(t.exactSize, style: TextStyle(fontSize: 13, color: p.muted)),
              // m² (sq ft in US units), and for gardens and land the country's own units too.
              AreaField(
                value: a.sizeOf(s).exactM2,
                units: s == Space.roof || s == Space.balcony
                    ? plotAreaUnits(context.units.system, null)
                    : plotAreaUnits(context.units.system, context.read<SettingsController>().country, land: s == Space.land),
                width: 130,
                onChanged: (v) => a.update((x) {
                  final size = x.sizeOf(s);
                  size.exactM2 = v;
                  if (v != null) size.size = null;
                }),
              ),
              // Plots as land is sold where feet are used (Nigeria, Kenya): coming soon (Gál Timea,
              // 2026-12-05), shown but not to be picked yet.
              if (s != Space.roof && s != Space.balcony && _plotCountries.contains(context.read<SettingsController>().country?.toUpperCase()))
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                    child: Text(t.comingSoon, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.primary)),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: Text(t.plotSoon, style: TextStyle(fontSize: 13, color: p.muted))),
                ]),
            ],
          ),
        );

    Widget sizes(Space s, List<AreaSize> values, String Function(AreaSize) label, {String? Function(AreaSize)? sublabel}) =>
        ChoiceChips<AreaSize>(
          values: values,
          label: label,
          sublabel: sublabel,
          selected: a.sizeOf(s).size,
          onSelect: (v) => a.update((x) {
            x.sizeOf(s)
              ..size = v
              ..exactM2 = null;
          }),
        );

    String land(AreaSize v) => switch (v) {
          AreaSize.small => t.landSmallFor(context.units.round(20, Measure.area)),
          AreaSize.medium => t.landMedium,
          AreaSize.large => t.landLarge,
          AreaSize.none => t.noGarden,
        };

    const measured = [AreaSize.small, AreaSize.medium, AreaSize.large];

    // The garden also offers "I don't have a garden or yard" (asked when someone was not
    // sure where there is room); then there is nothing to measure.
    Widget landSection(Space s, String title, {bool canBeNone = false}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SubQuestion(title),
            sizes(s, [...measured, if (canBeNone) AreaSize.none], land),
            if (a.sizeOf(s).size != AreaSize.none) ...[
              exact(s),
              const SizedBox(height: 10),
              _SoonAction(icon: Icons.draw_outlined, label: t.drawOnMap),
            ],
            _gap,
          ],
        );

    // With the roof drawn (their building's outline and the 3D step), its size and the way it
    // faces come from the drawing: they are shown, not asked (Gál Timea, 2026-12-03).
    final drawn = RoofSummary.of(a);
    final roofPart = [
      if (roofAsked && drawn != null) ...[
        RoofCard(
          answers: a,
          summary: drawn,
          onFix: () => a.update((x) => x.screen = 'home3d'),
          // Only a roof they picked can be left out; with "not sure" we look at it anyway.
          onNoPanels: !a.spaces.contains(Space.roof)
              ? null
              : () => a.update((x) {
                    x.spaces.remove(Space.roof);
                    // Nothing left to size: back to where the places are picked.
                    if (!x.hasPlaces) x.screen = 'spaces';
                  }),
        ),
        _gap,
      ] else if (roofAsked) ...[
        SubQuestion(t.sizeRoofLabel),
        sizes(
          Space.roof,
          measured,
          (v) => switch (v) {
            AreaSize.small => t.roofSmall,
            AreaSize.medium => t.roofMedium,
            AreaSize.large || AreaSize.none => t.roofLarge,
          },
          sublabel: (v) => t.aboutM2For(context.units.round(switch (v) {
            AreaSize.small => 30,
            AreaSize.medium => 60,
            AreaSize.large || AreaSize.none => 100,
          }, Measure.area)),
        ),
        exact(Space.roof),
        const SizedBox(height: 18),
        FieldLabel(t.facingQuestion),
        ChoiceChips<Facing>(
          values: Facing.values,
          label: (v) => switch (v) {
            Facing.south => t.faceSouth,
            Facing.eastWest => t.faceEastWest,
            Facing.north => t.faceNorth,
            Facing.flat => t.faceFlat,
          },
          selected: a.facing,
          onSelect: (v) => a.update((x) => x.facing = v),
        ),
        _gap,
      ],
    ];
    final groundPart = [
      // A house with its plot: the garden is the plot less the house; how much of it is free is
      // asked instead of a size (Gál Timea, 2026-12-03).
      if ((a.spaces.contains(Space.garden) || notSure) && a.gardenFromPlot)
        _GardenFree(answers: a)
      else if (a.spaces.contains(Space.garden) || notSure)
        landSection(Space.garden, t.sizeGardenLabel, canBeNone: true),
      if (a.spaces.contains(Space.land)) landSection(Space.land, t.sizeLandLabel),
      // The balcony is not asked here: drawn on the building, its wall gives the way it faces and its
      // length the panels (Gál Timea, 2026-12-04).
    ];
    final note = [
      if (notSure) ...[
        Text(t.notSureNote, style: TextStyle(fontSize: 13.5, color: p.muted)),
        _gap,
      ],
    ];
    // Every place shown needs a size: one of the choices, or the exact area.
    final shown = [
      if (roofAsked) Space.roof,
      if (a.spaces.contains(Space.garden) || notSure) Space.garden,
      if (a.spaces.contains(Space.land)) Space.land,
    ];
    final complete = shown.every((s) => (s == Space.roof && drawn != null) || a.sizeOf(s).size != null || (a.sizeOf(s).exactM2 ?? 0) > 0) &&
        (!shown.contains(Space.roof) || drawn != null || a.facing != null);
    return _StepPage(
      nav: nav,
      title: t.sizesTitle,
      note: t.noteSizes,
      canContinue: complete,
      // Large screens: the roof on the left, the ground on the right.
      wide: roofPart.isNotEmpty && groundPart.isNotEmpty ? ([...note, ...roofPart], groundPart) : null,
      children: [...note, ...roofPart, ...groundPart],
    );
  }
}

/// The garden or yard of a house with its plot: its size from the plot, and how much of it is free.
class _GardenFree extends StatelessWidget {
  const _GardenFree({required this.answers});

  final HomeAnswers answers;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    String m2(double v) => context.units.round(v, Measure.area);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SubQuestion(t.sizeGardenLabel),
        Text(
          t.gardenFromPlotFor(m2(a.gardenM2 ?? 0), m2(a.plotAreaM2 ?? 0), m2(a.houseFootprintM2)),
          style: TextStyle(fontSize: 14, color: p.text),
        ),
        const SizedBox(height: 12),
        FieldLabel(t.gardenFreeQ),
        ChoiceChips<GardenFree>(
          values: GardenFree.values,
          label: (v) => switch (v) {
            GardenFree.all => t.gardenFreeAll,
            GardenFree.part => t.gardenFreePart,
            GardenFree.none => t.gardenFreeNone,
          },
          selected: a.gardenFree,
          onSelect: (v) => a.update((x) => x.setGardenFree(v)),
        ),
        if (a.gardenFree == GardenFree.part) ...[
          const SizedBox(height: 10),
          if (a.gardenParts.isNotEmpty)
            Text(t.gardenDrawnFor(m2(a.gardenFreeM2)),
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: p.text)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => a.update((x) => x.screen = 'gardenFree'),
              icon: const Icon(Icons.draw_outlined, size: 18),
              label: Text(a.gardenParts.isEmpty ? t.gardenDrawButton : t.gardenDrawAgain),
            ),
          ),
        ],
        _gap,
      ],
    );
  }
}

/// Over the map: the person drags rectangles on their plot for the free part of the garden.
/// Only what is on the plot and off the house counts; several parts may be drawn.
class _GardenDrawStep extends StatelessWidget {
  const _GardenDrawStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final phone = MediaQuery.sizeOf(context).width < 700;
    final area = a.gardenFreeM2;
    final question = <Widget>[
      _Progress(nav: nav),
      SizedBox(height: phone ? 12 : 18),
      PageTitle(t.gardenDrawTitle),
      const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.draw_outlined, size: 18, color: p.primary),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(t.gardenDrawNote, style: TextStyle(fontSize: 14, color: p.text))),
        ],
      ),
      if (a.gardenParts.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(t.gardenDrawnFor(context.units.round(area, Measure.area)),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => a.update((x) => x.clearGardenParts()),
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: Text(t.gardenDrawClear),
          ),
        ),
      ],
    ];
    return _OverMapPage(question: question, buttons: _StepButtons(nav: nav, canContinue: area > 0));
  }
}

// ---------------------------------------------------------------- 9–10: owner, priority

class _OwnershipStep extends StatelessWidget {
  const _OwnershipStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    return _StepPage(
      nav: nav,
      title: t.ownTitle,
      note: t.noteOwn,
      canContinue: a.ownership != null,
      hint: t.ownHint,
      children: [
        _Options<Ownership>(
          values: Ownership.values,
          title: (v) => switch (v) {
            Ownership.own => t.ownYes,
            Ownership.building => t.ownBuilding,
            Ownership.rent => t.ownRent,
            Ownership.shared => t.ownShared,
          },
          selected: a.ownership,
          onSelect: (v) => a.update((x) => x.ownership = v),
        ),
      ],
    );
  }
}

class _PriorityStep extends StatelessWidget {
  const _PriorityStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final a = answers;
    return _StepPage(
      nav: nav,
      title: t.prioTitle,
      note: t.notePrio,
      canContinue: a.priority != null,
      children: [
        _Options<Priority>(
          values: Priority.values,
          title: (v) => switch (v) {
            Priority.upfront => t.prioUpfront,
            Priority.running => t.prioRunning,
            Priority.environment => t.prioEnv,
            Priority.reliable => t.prioReliable,
            Priority.balanced => t.prioBalanced,
          },
          detail: (v) => switch (v) {
            Priority.upfront => t.prioUpfrontDesc,
            Priority.running => t.prioRunningDesc,
            Priority.environment => t.prioEnvDesc,
            Priority.reliable => t.prioReliableDesc,
            Priority.balanced => t.prioBalancedDesc,
          },
          selected: a.priority,
          onSelect: (v) => a.update((x) => x.priority = v),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- 12: follow-ups

class _FollowUpsStep extends StatelessWidget {
  const _FollowUpsStep({
    required this.answers,
    required this.nav,
    required this.facts,
    required this.animals,
    required this.river,
    required this.wind,
  });

  final HomeAnswers answers;
  final _Nav nav;
  final _PlaceFacts? facts;
  final bool animals;
  final bool river;
  final bool wind;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final loading = facts?.loading ?? false;
    final metres = math.max(10, ((facts?.riverKm ?? 0) * 100).round() * 10);
    // Every question shown here needs an answer ("None", "No" count), and the map
    // check has to finish first.
    final answered = !loading &&
        (!animals || a.animalsComplete) &&
        (!river || a.river != null) &&
        (!(wind && facts?.wind20 != null) || a.wind != null);
    return _StepPage(
      nav: nav,
      title: t.followTitle,
      note: t.noteFollow,
      canContinue: answered,
      children: [
        if (animals) ...[
          SubQuestion(t.animalsQ),
          _AnimalsAnswer(answers: a),
          _gap,
        ],
        if (loading)
          Row(
            children: [
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.primary)),
              const SizedBox(width: 10),
              Text(t.checkingMap, style: TextStyle(fontSize: 13.5, color: p.muted)),
            ],
          )
        else ...[
          if (river) ...[
            _MapFound(text: t.riverFoundFor(context.units.round(metres.toDouble(), Measure.length))),
            const SizedBox(height: 8),
            _Options<RiverAccess>(
              values: RiverAccess.values,
              title: (v) => switch (v) {
                RiverAccess.through => t.riverThrough,
                RiverAccess.others => t.riverOthers,
                RiverAccess.cannot => t.riverCannot,
                RiverAccess.notSure => t.riverNotSure,
              },
              selected: a.river,
              onSelect: (v) => a.update((x) => x.river = v),
            ),
            if (a.river == RiverAccess.notSure) _Unsure('${t.unsureLead} ${t.tipRiver}'),
            _gap,
          ],
          if (wind && facts?.wind20 != null) ...[
            _MapFound(text: t.windFoundFor(context.units.speed(facts!.wind20!), context.units.round(20, Measure.length))),
            const SizedBox(height: 8),
            _Options<WindExposure>(
              values: WindExposure.values,
              title: (v) => switch (v) {
                WindExposure.open => t.windOpen,
                WindExposure.some => t.windSome,
                WindExposure.lots => t.windLots,
              },
              selected: a.wind,
              onSelect: (v) => a.update((x) => x.wind = v),
            ),
          ],
          if (!animals && !river && !wind) Text(t.nothingMore, style: TextStyle(fontSize: 13.5, color: p.muted)),
        ],
      ],
    );
  }
}

/// Animals, food waste and crop residue: pick any ("None" alone), then the numbers each needs.
/// Only the kind and number of animals are asked; the manure is worked out (backend Biogas,
/// CropResidue; docs/decisions/2026-11-19-question-changes.md).
class _AnimalsAnswer extends StatelessWidget {
  const _AnimalsAnswer({required this.answers});

  final HomeAnswers answers;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final cropUnit = a.cropUnit ?? defaultFieldAreaUnit(context.units.system);
    Widget note(String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(text, style: TextStyle(fontSize: 13, color: p.muted)),
        );
    Widget countRow(String label, Widget field) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              SizedBox(width: 190, child: Text(label, style: TextStyle(fontSize: 14.5, color: p.text))),
              field,
            ],
          ),
        );
    String animal(AnimalKind k) => switch (k) {
          AnimalKind.cattle => t.animCattle,
          AnimalKind.pigs => t.animPigs,
          AnimalKind.poultry => t.animPoultry,
          AnimalKind.horses => t.animHorses,
          AnimalKind.sheepGoats => t.animSheep,
        };
    String crop(CropKind k) => switch (k) {
          CropKind.maize => t.cropMaize,
          CropKind.wheatBarley => t.cropWheat,
          CropKind.sunflower => t.cropSunflower,
          CropKind.rapeseed => t.cropRapeseed,
          CropKind.vineyardOrchard => t.cropVineyard,
        };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MultiChips<Animals>(
          values: Animals.values,
          selected: a.animals,
          label: (v) => switch (v) {
            Animals.few => t.animFew,
            Animals.foodWaste => t.animWaste,
            Animals.crops => t.animCrops,
            Animals.none => t.animNone,
          },
          onToggle: a.toggleAnimals,
        ),
        if (a.animals.contains(Animals.few)) ...[
          _gap,
          SubQuestion(t.animKindsQ),
          for (final k in AnimalKind.values)
            countRow(
              animal(k),
              NumberField(
                value: a.animalCounts[k]?.toDouble(),
                width: 120,
                onChanged: (v) => a.update((x) {
                  final n = v?.round() ?? 0;
                  n > 0 ? x.animalCounts[k] = n : x.animalCounts.remove(k);
                }),
              ),
            ),
          note(t.animalsNote),
        ],
        if (a.animals.contains(Animals.foodWaste)) ...[
          _gap,
          SubQuestion(t.foodWasteQ),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              NumberField(
                value: a.foodWastePerWeek,
                width: 140,
                onChanged: (v) => a.update((x) => x.foodWastePerWeek = v),
              ),
              ChoiceChips<MassUnit>(
                values: MassUnit.values,
                label: (v) => v == MassUnit.kg ? 'kg' : 'lb',
                selected: a.foodWasteUnit,
                onSelect: (v) => a.update((x) => x.foodWasteUnit = v),
              ),
            ],
          ),
        ],
        if (a.animals.contains(Animals.crops)) ...[
          _gap,
          SubQuestion(t.cropsQ),
          MultiChips<CropKind>(
            values: CropKind.values,
            selected: a.cropArea.keys.toSet(),
            label: crop,
            onToggle: (k) => a.update((x) => x.cropArea.containsKey(k) ? x.cropArea.remove(k) : x.cropArea[k] = null),
          ),
          if (a.cropArea.isNotEmpty) ...[
            const SizedBox(height: 14),
            // Hectares, acres and the country's own (kat. hold, ar, сотка, 亩); it starts on the usual one.
            ChoiceChips<AreaUnit>(
              values: fieldAreaUnits(context.read<SettingsController>().country),
              label: (v) => v.label,
              selected: cropUnit,
              onSelect: (v) => a.update((x) => x.cropUnit = v),
            ),
            const SizedBox(height: 12),
            for (final k in CropKind.values)
              if (a.cropArea.containsKey(k))
                countRow(
                  crop(k),
                  NumberField(
                    value: a.cropArea[k],
                    width: 120,
                    suffix: cropUnit.label,
                    onChanged: (v) => a.update((x) {
                      x.cropArea[k] = v;
                      x.cropUnit ??= cropUnit;
                    }),
                  ),
                ),
          ],
          note(t.cropsNote),
        ],
      ],
    );
  }
}

/// "We found … on our map": the question starts from what the map shows.
class _MapFound extends StatelessWidget {
  const _MapFound({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.map_outlined, size: 18, color: p.primary)),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text, height: 1.35))),
      ],
    );
  }
}

// ---------------------------------------------------------------- 13: places to keep free

class _ExcludeStep extends StatefulWidget {
  const _ExcludeStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  State<_ExcludeStep> createState() => _ExcludeStepState();
}

class _ExcludeStepState extends State<_ExcludeStep> {
  /// What a tap on the drawing or the list marks: a part to keep free, or one that is not there.
  bool _missingMode = false;

  /// With the home drawn: the page shown, one per part (Gál Timea, 2026-12-05); and whether
  /// its note (the "i") is open.
  int _page = 0;
  bool _info = false;

  /// The home as drawn, one part to a page: each side of the roof, then the yard; for a flat
  /// each of its outer walls, then each balcony. The part asked about is outlined and turned to;
  /// what is kept free is red. Marking nothing leaves a part free to use.
  Widget _paged(BuildContext context, HomeModel model, bool block, bool yard) {
    final t = context.t;
    final p = context.palette;
    final a = widget.answers;
    final nav = widget.nav;
    final faceZones = block ? const <String, Zone>{} : roofFaceZones(model);
    final end = model.flat?.end;
    final pages = <String>[
      if (block) ...[
        'wall',
        if (end != null) 'side',
        for (var i = 0; i < model.balconies.length; i++) 'balcony:$i',
      ] else ...[
        for (final z in roofZones[a.roofDrawn]!) 'roof:${z.name}',
        if (yard) 'yard',
      ],
    ];
    final at = _page.clamp(0, pages.length - 1);
    final page = pages[at];
    Zone? roofZone(String pg) => pg.startsWith('roof:') ? Zone.values.byName(pg.substring(5)) : null;
    bool done(String pg) {
      final z = roofZone(pg);
      if (z != null) return a.keeps[z]?.complete ?? true;
      if (pg == 'yard') return [for (final g in groundZones) if (a.zones.contains(g)) g].every((g) => a.keeps[g]?.complete ?? false);
      return a.flatKeeps[pg]?.done(pg.startsWith('balcony:')) ?? true;
    }

    // What the part of this page is on the drawing.
    Set<String> hitsOf(String pg) {
      final z = roofZone(pg);
      if (z != null) return {for (final e in faceZones.entries) if (e.value == z) e.key};
      if (pg == 'wall') return {'flat:0'};
      if (pg == 'side') return {'flatSide:$end'};
      if (pg.startsWith('balcony:')) return {pg};
      return const {};
    }

    final marked = <String>{
      for (final e in faceZones.entries)
        if (a.zones.contains(e.value)) e.key,
      for (final e in a.flatKeeps.entries)
        if (e.value.extent == KeepExtent.whole)
          ...hitsOf(e.key)
        else if (e.value.extent == KeepExtent.part && !e.key.startsWith('balcony:') && e.value.s != null)
          'flatKeep:${e.key}'
        else if (e.value.extent == KeepExtent.part && e.key.startsWith('balcony:'))
          e.key,
    };
    final outlined = hitsOf(page);

    void go(int i) => setState(() {
          _page = i;
          _info = false;
        });

    void onTap(String hit, V3 at3) {
      // A tap on another part goes to its page.
      for (var i = 0; i < pages.length; i++) {
        if (i != at && hitsOf(pages[i]).contains(hit)) {
          go(i);
          return;
        }
      }
      // A part of the wall: where the tap was, kept on that side.
      final keep = a.flatKeeps[page];
      if (keep?.extent != KeepExtent.part || !(page == 'wall' || page == 'side')) return;
      final onWall = page == 'wall'
          ? hit == 'flat:0' || hit == 'flatKeep:wall' || (hit.startsWith('flatWindow:') && !_windowRound(model, hit))
          : hit == 'flatSide:$end' || hit == 'flatKeep:side' || (hit.startsWith('flatWindow:') && _windowRound(model, hit));
      if (!onWall) return;
      final box = HomeScene.flatBox(model);
      if (box == null) return;
      final height = box.top - box.z0;
      a.setFlatKeep(page, (k) {
        final w = k.w, h = k.h;
        if (page == 'wall') {
          final lo = box.from + w / 2, hi = math.max(lo, box.to - w / 2);
          k.s = ((at3 - box.a).dot(box.t)).clamp(lo, hi).toDouble();
        } else {
          final edge = box.corner == 1 ? box.p1 : box.p0;
          final lo = w / 2, hi = math.max(lo, box.depth - w / 2);
          k.s = ((edge - at3).dot(box.out)).clamp(lo, hi).toDouble();
        }
        k.z = (at3.z - box.z0).clamp(h / 2, math.max(h / 2, height - h / 2)).toDouble();
      });
    }

    final drawing = [
      HomeView3D(
        model: model,
        zoomFlatRoom: block,
        maxHeight: (MediaQuery.sizeOf(context).height - 500).clamp(240.0, 448.0),
        labelText: const {'A': '', 'B': '', 'C': '', 'land': ''},
        marked: marked,
        markColor: p.error,
        outlined: outlined,
        faceHit: outlined.isEmpty ? null : outlined.first,
        onTap: onTap,
        northLabel: t.compassShort.split(',').first.trim(),
        turnLabel: t.homeTurn,
      ),
    ];

    final choice = _Options<bool>(
      values: const [false, true],
      title: (v) => v ? t.exclYes : t.exclNo,
      selected: a.excludeSomewhere,
      onSelect: (v) => a.update((x) => x.excludeSomewhere = v),
    );

    String title(String pg) {
      final z = roofZone(pg);
      if (z != null) return _zoneLabel(t, z);
      if (pg == 'yard') return t.keepYardTitle;
      if (pg == 'wall') return t.flatWallMain;
      if (pg == 'side') return t.flatWallSide;
      final n = model.balconies.length;
      return n > 1 ? t.flatBalconyNFor(int.parse(pg.substring(8)) + 1) : t.zoneFlatBalcony;
    }

    final info = roofZone(page) != null ? t.roofKeepInfo : (page == 'yard' ? null : t.flatKeepInfo);
    final header = Row(
      children: [
        Expanded(
          child: Text('${at + 1} / ${pages.length} · ${title(page)}',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text)),
        ),
        if (info != null)
          IconButton(
            tooltip: info,
            onPressed: () => setState(() => _info = !_info),
            icon: Icon(_info ? Icons.info_rounded : Icons.info_outline_rounded, size: 20, color: p.primary),
          ),
      ],
    );

    final List<Widget> body;
    final z = roofZone(page);
    if (z != null) {
      body = [
        Text(t.roofSideQ, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
        const SizedBox(height: 8),
        _KeepWhy(answers: a, zone: z, roofSide: true),
      ];
    } else if (page == 'yard') {
      final missingMode = _missingMode;
      final kept = [for (final g in groundZones) if (a.zones.contains(g)) g];
      final gone = [for (final g in groundZones) if (a.missing.contains(g)) g];
      body = [
        FieldLabel(t.markModeLabel),
        ChoiceChips<bool>(
          values: const [false, true],
          label: (v) => v ? t.markMissing : t.markKeepFree,
          selected: _missingMode,
          onSelect: (v) => setState(() => _missingMode = v),
        ),
        const SizedBox(height: 12),
        MultiChips<Zone>(
          values: groundZones,
          selected: missingMode ? a.missing : a.zones,
          label: (g) => _zoneLabel(t, g),
          onToggle: (g) => a.markZone(g, isMissing: missingMode),
        ),
        if (gone.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('${t.missingList}: ${gone.map((g) => _zoneLabel(t, g)).join(', ')}', style: TextStyle(fontSize: 13, color: p.muted)),
        ],
        if (kept.isNotEmpty) ...[
          _gap,
          SubQuestion(t.whyLabel),
          for (final g in kept) _KeepWhy(answers: a, zone: g),
        ],
      ];
    } else {
      final balcony = page.startsWith('balcony:');
      final keep = a.flatKeeps[page] ?? FlatKeep();
      final extent = keep.extent;
      body = [
        Text(t.keepNothingNote, style: TextStyle(fontSize: 13.5, color: p.muted)),
        const SizedBox(height: 10),
        ChoiceChips<KeepExtent>(
          values: KeepExtent.values,
          label: (v) => v == KeepExtent.whole ? (balcony ? t.keepWholeBalcony : t.keepWholeWall) : t.keepPart,
          selected: extent,
          // The same again: nothing kept here.
          onSelect: (v) => a.setFlatKeep(page, (k) => k.extent = k.extent == v ? null : v),
        ),
        if (extent == KeepExtent.part && !balcony) ...[
          const SizedBox(height: 10),
          Text(t.keepPartWallHint, style: TextStyle(fontSize: 13.5, color: keep.s == null ? p.error : p.muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              MeasureField(value: keep.w, measure: Measure.length, width: 110, hint: t.widthLabel,
                  onChanged: (v) => a.setFlatKeep(page, (k) => k.w = (v ?? 1.5).clamp(0.3, 30.0))),
              Text('×', style: TextStyle(fontSize: 15, color: p.muted)),
              MeasureField(value: keep.h, measure: Measure.length, width: 110, hint: t.heightLabel,
                  onChanged: (v) => a.setFlatKeep(page, (k) => k.h = (v ?? 1.2).clamp(0.3, 10.0))),
            ],
          ),
        ],
        if (extent == KeepExtent.part && balcony) ...[
          const SizedBox(height: 10),
          Text(t.keepRailingQ, style: TextStyle(fontSize: 13.5, color: keep.railing == null ? p.error : p.muted)),
          const SizedBox(height: 8),
          ChoiceChips<String>(
            values: const ['front', 'left', 'right'],
            label: (v) => switch (v) { 'left' => t.railLeft, 'right' => t.railRight, _ => t.railFront },
            selected: keep.railing,
            onSelect: (v) => a.setFlatKeep(page, (k) => k.railing = v),
          ),
        ],
        if (extent != null) ...[
          _gap,
          SubQuestion(t.whyLabel),
          MultiChips<KeepWhy>(
            values: flatKeepWhys,
            selected: keep.whys,
            label: (w) => switch (w) {
              KeepWhy.hardToReach => t.whyReach,
              KeepWhy.rules => t.whyRules,
              _ => t.keepNotWanted,
            },
            onToggle: (w) => a.setFlatKeep(page, (k) => k.whys.contains(w) ? k.whys.remove(w) : k.whys.add(w)),
          ),
        ],
      ];
    }

    final last = at == pages.length - 1;
    final pageNav = _Nav(
      index: nav.index,
      total: nav.total,
      onBack: at > 0 ? () => go(at - 1) : nav.onBack,
      onNext: last ? nav.onNext : () => go(at + 1),
      onFirst: nav.onFirst,
      onReset: nav.onReset,
      onToMap: nav.onToMap,
      onFinish: nav.onFinish,
    );
    final side = [
      choice,
      _gap,
      header,
      if (_info && info != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(info, style: TextStyle(fontSize: 13, color: p.muted)),
        ),
      const SizedBox(height: 6),
      ...body,
    ];
    return _StepPage(
      nav: pageNav,
      title: t.exclTitle,
      // Each part answered before the next; at the end, all of them.
      canContinue: last ? pages.every(done) : done(page),
      wide: (drawing, side),
      children: [...side.take(2), ...drawing, const SizedBox(height: 12), ...side.skip(2)],
    );
  }

  /// Whether a flat window (by its tap id) is on the side round the corner.
  static bool _windowRound(HomeModel model, String hit) {
    final i = int.tryParse(hit.substring(11));
    final w = model.flat?.windows;
    return i != null && w != null && i < w.length && w[i].$5;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = widget.answers;
    // With the free part of the garden drawn (or "all", "none"), its parts are not asked again
    // here (Gál Timea, 2026-12-03); the roof's still are.
    // From the drawing (Gál Timea, 2026-12-05): their own building with its roof as drawn, and
    // what is around it. In a block only the flat's walls and balcony can be marked: the block's
    // roof and the rest are shown, not theirs to mark.
    final block = a.isFlat;
    final model = a.fromSurvey ? HomeModel.of(a) : null;
    final faceZones = model == null
        ? const <String, Zone>{}
        : block
            ? <String, Zone>{
                'flat:0': Zone.flatWall,
                'flatSide:0': Zone.flatWall,
                'flatSide:1': Zone.flatWall,
                for (var i = 0; i < model.balconies.length; i++) 'balcony:$i': Zone.flatBalcony,
              }
            : roofFaceZones(model);
    // Drawn: the yard is asked here, the sizes step being left out (Gál Timea, 2026-12-05).
    final yard = !block && a.hasYard && (a.fromSurvey || !(a.gardenFromPlot && a.gardenFree != null));
    // Drawn: one page per part (Gál Timea, 2026-12-05).
    if (model != null && (a.excludeSomewhere ?? false)) return _paged(context, model, block, yard);
    final missingMode = _missingMode && yard;
    void tap(Zone z) {
      if (yard || !groundZones.contains(z)) a.markZone(z, isMissing: missingMode);
    }

    final marking = a.excludeSomewhere ?? false;
    // Without a yard only the roof can be marked, and nothing can be "not there".
    final available = block
        ? [Zone.flatWall, if (model == null || model.balconies.isNotEmpty) Zone.flatBalcony]
        : [...roofZones[a.roofDrawn]!, if (yard) ...groundZones];
    final kept = [for (final z in available) if (a.zones.contains(z)) z];
    final gone = [if (yard) for (final z in groundZones) if (a.missing.contains(z)) z];

    final choice = _Options<bool>(
      values: const [false, true],
      title: (v) => v ? t.exclYes : t.exclNo,
      selected: a.excludeSomewhere,
      onSelect: (v) => a.update((x) => x.excludeSomewhere = v),
    );
    // The roof's shape is known from the drawing; a flat has none to ask.
    final roof = model != null || block ? const <Widget>[] : [
      FieldLabel(t.roofShapeLabel),
      ChoiceChips<RoofShape>(
        values: RoofShape.values,
        label: (v) => switch (v) {
          RoofShape.gable => t.roofGable,
          RoofShape.hip => t.roofHip,
          RoofShape.gambrel => t.roofGambrel,
          RoofShape.dutchGable => t.roofDutchGable,
          RoofShape.flat => t.faceFlat,
        },
        selected: a.roofShape,
        onSelect: a.setRoofShape,
      ),
    ];
    final mode = [
      if (yard) ...[
      FieldLabel(t.markModeLabel),
      ChoiceChips<bool>(
        values: const [false, true],
        label: (v) => v ? t.markMissing : t.markKeepFree,
        selected: _missingMode,
        onSelect: (v) => setState(() => _missingMode = v),
      ),
      const SizedBox(height: 14),
      ],
    ];
    final drawing = model != null
        ? [
            Text(block ? t.exclTapHintFlat : t.exclTapHint, style: TextStyle(fontSize: 13.5, color: p.muted)),
            const SizedBox(height: 8),
            HomeView3D(
              model: model,
              // A house: all of its plot and a little round it. A flat: close on it, with its own
              // yard if it has one, and the neighbourhood (Gál Timea, 2026-12-05).
              zoomFlatRoom: block,
              // A laptop: the whole drawing in view without scrolling (Gál Timea, 2026-12-05).
              maxHeight: (MediaQuery.sizeOf(context).height - 500).clamp(240.0, 448.0),
              // No letters A, B, C on the flat here, nor the land's size (Gál Timea, 2026-12-05).
              labelText: const {'A': '', 'B': '', 'C': '', 'land': ''},
              marked: {for (final e in faceZones.entries) if (a.zones.contains(e.value)) e.key},
              markColor: p.error,
              onTap: (hit, _) {
                final z = faceZones[hit] ?? (block && hit.startsWith('flatWindow') ? Zone.flatWall : null);
                if (z != null) tap(z);
              },
              northLabel: t.compassShort.split(',').first.trim(),
              turnLabel: t.homeTurn,
            ),
          ]
        : block
            ? const <Widget>[]
            : [
      Text(t.exclTapHint, style: TextStyle(fontSize: 13.5, color: p.muted)),
      const SizedBox(height: 8),
      _House3D(shape: a.roofDrawn, selected: a.zones, missing: a.missing, onToggle: tap, yard: yard),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.info_outline_rounded, size: 16, color: p.muted)),
          const SizedBox(width: 6),
          Expanded(child: Text(yard ? t.exclSketchNote : t.exclSketchNoteHouse, style: TextStyle(fontSize: 12.5, color: p.muted))),
        ],
      ),
    ];
    Widget summary(String label, List<Zone> zones, Color color) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$label: ', style: TextStyle(fontWeight: FontWeight.w600, color: color)),
              TextSpan(text: zones.map((z) => _zoneLabel(t, z)).join(', '), style: TextStyle(color: p.text)),
            ]),
            style: const TextStyle(fontSize: 13),
          ),
        );
    final parts = [
      MultiChips<Zone>(
        values: missingMode ? groundZones : available,
        selected: missingMode ? a.missing : a.zones,
        label: (z) => _zoneLabel(t, z),
        onToggle: tap,
      ),
      if (kept.isNotEmpty) summary(t.keepFreeList, kept, p.error),
      if (gone.isNotEmpty) summary(t.missingList, gone, p.muted),
      // "Mark it on the map (coming soon)" is no longer shown here (Gál Timea, 2026-12-05).
      // "Why?" for each part kept free; a part that is not there needs no reason.
      if (kept.isNotEmpty) ...[
        _gap,
        SubQuestion(t.whyLabel),
        for (final z in kept) _KeepWhy(answers: a, zone: z),
      ],
    ];
    return _StepPage(
      nav: widget.nav,
      title: t.exclTitle,
      canContinue: a.excludeSomewhere != null && (!marking || kept.every((z) => a.keeps[z]?.complete ?? false)),
      // Large screens: the house on the left, the choices on the right.
      wide: marking && drawing.isNotEmpty ? ([...mode, ...drawing], [choice, if (roof.isNotEmpty) ...[_gap, ...roof], _gap, ...parts]) : null,
      children: [
        choice,
        if (marking) ...[
          if (roof.isNotEmpty) ...[_gap, ...roof],
          const SizedBox(height: 18),
          ...mode,
          ...drawing,
          const SizedBox(height: 12),
          ...parts,
        ],
      ],
    );
  }
}

/// Why one part is kept free (backend KeptFree). With something there, what it is and roughly how big
/// (a chimney needs no size), and a note that the rest of the part can still be used; otherwise nothing
/// goes on the part.
/// A short red line saying what is still missing before "Next" works.
class _KeepMissing extends StatelessWidget {
  const _KeepMissing(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.error_outline_rounded, size: 17, color: p.error)),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, color: p.error))),
        ],
      ),
    );
  }
}

class _KeepWhy extends StatelessWidget {
  const _KeepWhy({required this.answers, required this.zone, this.roofSide = false});

  final HomeAnswers answers;
  final Zone zone;

  /// One side of the roof on its own page (Gál Timea, 2026-12-05): no title, what is on it
  /// (panels already there among them), and marking nothing leaves it free.
  final bool roofSide;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final keep = a.keeps[zone] ?? ZoneKeep();
    void change(void Function(ZoneKeep k) f) =>
        roofSide ? a.setRoofSide(zone, f) : a.update((x) => f(x.keepOf(zone)));
    final window = keep.whys.contains(KeepWhy.window);
    final panels = keep.whys.contains(KeepWhy.panels);
    Widget size(double? w, double? h, void Function(ZoneKeep k, double? v) setW, void Function(ZoneKeep k, double? v) setH) =>
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            MeasureField(value: w, measure: Measure.length, width: 110, hint: t.widthLabel, onChanged: (v) => change((k) => setW(k, v))),
            Text('×', style: TextStyle(fontSize: 15, color: p.muted)),
            MeasureField(value: h, measure: Measure.length, width: 110, hint: t.heightLabel, onChanged: (v) => change((k) => setH(k, v))),
          ],
        );
    // Only the chimney, the window or the panels are left out; the rest of the part can still be used.
    final partly = (window || panels || keep.whys.contains(KeepWhy.chimney)) &&
        !keep.whys.any((w) => w == KeepWhy.notWanted || w == KeepWhy.hardToReach || w == KeepWhy.rules);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!roofSide) FieldLabel(_zoneLabel(t, zone)),
          MultiChips<KeepWhy>(
            values: roofSide ? roofSideWhys : [for (final w in KeepWhy.values) if (w != KeepWhy.panels) w],
            selected: keep.whys,
            label: (w) => switch (w) {
              KeepWhy.chimney => t.thingChimney,
              KeepWhy.window => t.thingWindow,
              KeepWhy.notWanted => t.keepNotWanted,
              KeepWhy.hardToReach => t.whyReach,
              KeepWhy.rules => t.whyRules,
              KeepWhy.panels => t.keepPanels,
            },
            onToggle: (w) => change((k) => k.whys.contains(w) ? k.whys.remove(w) : k.whys.add(w)),
          ),
          if (window) ...[
            const SizedBox(height: 12),
            Text(t.keepSizeQ, style: TextStyle(fontSize: 13.5, color: p.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MeasureField(
                  value: keep.windowW,
                  measure: Measure.length,
                  width: 110,
                  hint: t.widthLabel,
                  onChanged: (v) => change((k) => k.windowW = v),
                ),
                Text('×', style: TextStyle(fontSize: 15, color: p.muted)),
                MeasureField(
                  value: keep.windowH,
                  measure: Measure.length,
                  width: 110,
                  hint: t.heightLabel,
                  onChanged: (v) => change((k) => k.windowH = v),
                ),
              ],
            ),
            if (keep.windowW == null || keep.windowH == null) _KeepMissing(t.keepGiveSize),
          ],
          // Solar panels already there: how much of the side they take (Gál Timea, 2026-12-05).
          if (panels) ...[
            const SizedBox(height: 12),
            Text('${t.keepPanels} · ${t.keepSizeQ}', style: TextStyle(fontSize: 13.5, color: p.muted)),
            const SizedBox(height: 8),
            size(keep.panelsW, keep.panelsH, (k, v) => k.panelsW = v, (k, v) => k.panelsH = v),
            if (keep.panelsW == null || keep.panelsH == null) _KeepMissing(t.keepGiveSize),
          ],
          if (partly) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.check_circle_outline_rounded, size: 17, color: p.green)),
                const SizedBox(width: 6),
                Expanded(child: Text(t.keepRestNote, style: TextStyle(fontSize: 13.5, color: p.text))),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A step over the assessment's map: the question in a panel (left on wide screens, on top on
/// narrow ones, with the buttons at the bottom), the map free to use wherever the panels leave
/// room.
class _OverMapPage extends StatefulWidget {
  const _OverMapPage({super.key, required this.question, required this.buttons, this.notice});

  final List<Widget> question;
  final Widget buttons;

  /// What to do on the map now, written on the map itself, where nobody misses it.
  final String? notice;

  @override
  State<_OverMapPage> createState() => _OverMapPageState();
}

class _OverMapPageState extends State<_OverMapPage> {
  static const _fade = 36.0;

  /// From this width the question sits on the left and the map on the right.
  static const _sideBySide = 1000.0;

  final _first = GlobalKey();
  final _second = GlobalKey();

  /// Puts the place in the middle of the map left free by the panels, and tells the map
  /// where the panels are (their clicks are the page's).
  void _measure() {
    if (!mounted) return;
    // While typing on a phone the keyboard takes the bottom: the map stays where it was.
    if (keyboardOpen(context)) return;
    final page = context.findRenderObject();
    if (page is! RenderBox || !page.hasSize || page.size.isEmpty) return;
    final boxes = [
      for (final key in [_first, _second])
        if (key.currentContext?.findRenderObject() case final RenderBox box when box.hasSize) box,
    ];
    if (boxes.isEmpty) return;
    final rects = [for (final box in boxes) box.localToGlobal(Offset.zero, ancestor: page) & box.size];
    final size = page.size;
    final Rect free;
    if (size.width >= _sideBySide) {
      free = Rect.fromLTRB(rects.first.right + _fade, 0, size.width, size.height);
    } else {
      final top = rects.first.bottom + _fade;
      final bottom = rects.length > 1 ? rects[1].top - _fade : size.height;
      free = Rect.fromLTRB(0, top, size.width, math.max(top + 1, bottom));
    }
    final share = Offset(
      (free.center.dx / size.width).clamp(0.2, 0.85),
      (free.center.dy / size.height).clamp(0.25, 0.85),
    );
    if ((share - MapPeek.place.value).distance * size.shortestSide > 2) MapPeek.place.value = share;
    if (!listEquals(MapPeek.blockers.value, rects)) MapPeek.blockers.value = rects;
  }

  /// Pages over the map now (two while one step fades into the next).
  static int _open = 0;

  @override
  void initState() {
    super.initState();
    _open++;
  }

  @override
  void dispose() {
    // The panels' areas go with the last page over the map, not while the next one is there.
    if (--_open == 0) MapPeek.blockers.value = const [];
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = MediaQuery.sizeOf(context).width < 700;
    final question = widget.question;
    final buttons = widget.buttons;
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    Widget panel(Key key, List<Widget> children, EdgeInsets padding, {double maxWidth = 680}) => DecoratedBox(
          key: key,
          decoration: BoxDecoration(gradient: p.stageGradient),
          child: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Padding(
                  padding: padding,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
            ),
          ),
        );
    Widget fade(Alignment from, {double? width, double? height}) => IgnorePointer(
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: from,
                end: -from,
                colors: [p.stageMiddle, p.stageMiddle.withValues(alpha: 0)],
              ),
            ),
          ),
        );
    final side = phone ? 18.0 : 28.0;

    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest;
      // Wherever the panels leave room, the page is empty: the map under it is moved,
      // zoomed and double-clicked directly.
      if (size.width >= _sideBySide) {
        // Laptop: the question (and everything about it) on the left, the map on the right.
        final width = math.min(600.0, size.width * 0.45);
        return Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: width,
              child: panel(_first, [...question, const SizedBox(height: 28), buttons],
                  const EdgeInsets.fromLTRB(40, 36, 32, 24)),
            ),
            Positioned(left: width, top: 0, bottom: 0, child: fade(Alignment.centerLeft, width: _fade)),
            if (widget.notice case final String notice)
              Positioned(left: width + _fade, right: 12, top: 20, child: Center(child: _MapNotice(notice))),
          ],
        );
      }
      // Typing on a phone (Gál Timea, 2026-12-04: the field jumped away): the keyboard leaves
      // little room, so the question takes all of it and the buttons wait until it closes. The
      // same widgets stay in place, or the field being typed in would lose the keyboard.
      final typing = keyboardOpen(context);
      // Phone and narrow windows: the question on top, the buttons at the bottom, the map
      // between them.
      return Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: typing ? size.height : size.height * 0.48),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(child: panel(_first, question, EdgeInsets.fromLTRB(side, phone ? 14 : 28, side, 6))),
                  fade(Alignment.topCenter, height: _fade),
                  if (widget.notice case final String notice when !typing)
                    // Right under the question, half over its soft edge: the map stays free below.
                    Transform.translate(offset: const Offset(0, -_fade / 2), child: Center(child: _MapNotice(notice))),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Offstage(
              offstage: typing,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                fade(Alignment.bottomCenter, height: _fade),
                panel(_second, [buttons], EdgeInsets.fromLTRB(side, 2, side, phone ? 8 : 14)),
              ],
            ),
            ),
          ),
        ],
      );
    });
  }
}

/// What to do on the map, written on it, with the rings of "Assess this place" growing out of it so it
/// catches the eye (KAN-347, Gál Timea, 2026-12-28). Taps go through it to the map.
class _MapNotice extends StatelessWidget {
  const _MapNotice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark ? const Color(0xFF9DB8E6) : const Color(0xFF1E3A6E);
    final ink = dark ? const Color(0xFF0F141C) : Colors.white;
    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        // Pops up: a little smaller at first.
        child: TweenAnimationBuilder<double>(
          key: ValueKey(text),
          tween: Tween(begin: 0.85, end: 1),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutBack,
          builder: (context, v, child) => Transform.scale(scale: v, child: child),
          child: Beckon(
            colors: dark ? [fill, const Color(0xFF5F86C9), p.surface] : [fill, const Color(0xFF6F9BE0), const Color(0xFFC9D1DE)],
            child: Container(
              constraints: const BoxConstraints(maxWidth: 440),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(40),
                boxShadow: const [BoxShadow(color: Color(0x50102040), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -6)],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.touch_app_rounded, size: 24, color: ink),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(text, style: TextStyle(fontSize: 15.5, height: 1.3, fontWeight: FontWeight.w700, color: ink)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Places whose country was looked up already (for how floors are numbered there).
final _countryAsked = <AssessmentPlace>{};

/// The person's building in 3D (Gál Timea, 2026-11-29): its real outline and height, with the plot,
/// the roads, the trees and the buildings round it. Only the building changes: its roof (shape
/// and pitch), what is on the roof (a tap puts it there) and its balconies.
class _HomeStep extends StatelessWidget {
  const _HomeStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  /// The direction of a compass bearing (0 north), from the short names "N,NE,…,NW".
  static String _towards(String names, double deg) {
    final list = names.split(',');
    if (list.length != 8) return '';
    return list[((deg + 22.5) / 45).floor() % 8].trim();
  }

  /// Whether their flat reaches a corner of the block that turns outwards, and if so on which
  /// end of its side (1: where the side ends, 0: where it starts), the side round the corner
  /// and where on it a balcony goes (as far from the corner as half the flat's depth): a
  /// second balcony may go there (Gál Timea, 2026-11-30).
  static (int, int, double)? _cornerOf(HomeModel? model, Map<String, dynamic>? f) {
    if (model == null || f == null) return null;
    final pts = model.outline;
    final n = pts.length;
    final i = (f['wall'] as num).toInt();
    if (i < 0 || i >= n) return null;
    final d = pts[(i + 1) % n] - pts[i];
    final len = d.length;
    final w = math.min((f['widthM'] as num?)?.toDouble() ?? 4.0, len);
    final from = switch (f['end']) {
      0 => 0.0,
      1 => len - w,
      _ => ((f['along'] as num).toDouble() * len - w / 2).clamp(0.0, len - w).toDouble(),
    };
    final deep = (f['depthM'] as num?)?.toDouble() ?? 4.0;
    bool outwards(V3 p, V3 q) => p.x * q.y - p.y * q.x > 0;
    if (from + w > len - 0.3) {
      final j = (i + 1) % n;
      final next = pts[(j + 1) % n] - pts[j];
      if (next.length > 0.5 && outwards(d, next)) return (1, j, deep / 2 / next.length);
    }
    if (from < 0.3) {
      final j = (i - 1 + n) % n;
      final before = pts[i] - pts[j];
      if (before.length > 0.5 && outwards(before, d)) return (0, j, 1 - deep / 2 / before.length);
    }
    return null;
  }

  void _tap(HomeModel m, String hit, V3 at) {
    final a = answers;
    final tool = a.homeTool;
    if (tool == null) return;
    // Tapping again on something put on the picture takes that one away, only what the part
    // being done puts there (Gál Timea, 2026-12-05): a roof thing while roof things are put on,
    // a balcony while balconies are, the flat while it is placed (its windows already did).
    if (hit.startsWith('roofThing:') && roofThingKinds.contains(tool)) {
      final i = int.tryParse(hit.substring(10));
      if (i != null) a.update((x) => x.removeRoofThing(i));
      return;
    }
    if (hit.startsWith('balcony:') && tool == 'balcony') {
      final i = int.tryParse(hit.substring(8));
      if (i != null) a.update((x) => x.removeBalcony(i));
      return;
    }
    if (tool == 'flat' && (hit == 'flat:0' || hit.startsWith('flatSide:'))) {
      a.update((x) => x.takeFlatAway());
      return;
    }
    // The sizes come first, then the tap places the flat at its size (Gál Timea, 2026-12-05).
    if (tool == 'flat' && (!a.flatSizesGiven || a.flatTooTall)) return;
    // The floor first, on the slider: a tap then puts the flat on that floor, wherever on the wall it is.
    if (tool == 'flat' && a.flatFloor == null) {
      a.update((x) => x.setFlatFloor(0));
    }
    if (tool == 'flatBalconySide') {
      // One balcony on a corner flat: on the side tapped.
      final c = _cornerOf(m, a.flatSpotShown);
      final flat = m.flat;
      if (c == null || flat == null) return;
      final (end, wall, along) = c;
      final round = hit == 'flatSide:$end' || hit == 'wall:$wall';
      final own = hit == 'flat:0' || hit == 'wall:${flat.wall}';
      if (round || own) {
        a.update((x) {
          x.setFlatBalconySide(corner: round, cornerWall: wall, cornerAlong: along);
          x.homeTool = 'flatWindows';
        });
      }
      return;
    }
    if (tool == 'yard') {
      if (hit == 'ground') a.update((x) => x.setYardAt(at.x, at.y));
      return;
    }
    if (tool == 'flatWindows') {
      final flat = m.flat;
      if (flat == null) return;
      if (hit.startsWith('flatWindow:')) {
        // On one of their windows: it goes.
        final i = int.tryParse(hit.substring(11));
        if (i != null) a.update((x) => x.removeFlatWindow(i));
      } else {
        // On the flat's side on the wall, or on its side round the corner: a window of the
        // size given, its middle where the tap was, kept on that side.
        final box = HomeScene.flatBox(m);
        if (box == null) return;
        final above = at.z - box.z0;
        final height = box.top - box.z0;
        if (hit == 'flat:0') {
          a.update((x) => x.addFlatWindow((at - box.a).dot(box.t), above, from: box.from, to: box.to, height: height));
        } else if (box.corner != null && hit == 'flatSide:${box.corner}') {
          final edge = box.corner == 1 ? box.p1 : box.p0;
          a.update((x) => x.addFlatWindow((edge - at).dot(box.out), above,
              from: 0, to: box.depth, height: height, corner: true));
        }
      }
      return;
    }
    if (tool == 'balcony' || tool == 'flat') {
      if (!hit.startsWith('wall:')) return;
      final i = int.tryParse(hit.substring(5));
      if (i == null || i >= m.outline.length) return;
      final pa = m.outline[i], pb = m.outline[(i + 1) % m.outline.length];
      final d = pb - pa;
      final len2 = d.dot(d);
      if (len2 < 1e-6) return;
      final along = (at - pa).dot(d) / len2;
      // The level by the building's own levels (a tall level counts once) (Gál Timea, 2026-12-05).
      final level = ((at.z / (m.heightM / m.levels)).floor() + 1).clamp(1, m.levels);
      // Put near an end of the wall (within 1.5 m): kept in that corner (Gál Timea, 2026-11-30).
      final len = math.sqrt(len2);
      final end = along * len < 1.5 ? 0 : (1 - along) * len < 1.5 ? 1 : null;
      a.update((x) {
        if (tool == 'flat') {
          // The floor is the slider's (Gál Timea, 2026-12-16): the tap only says which wall and where on it.
          x.setFlatSpot(i, along, (x.flatFloor ?? (level - 1)) + 1, end: end);
        } else {
          x.addBalcony(i, along, level);
        }
      });
    } else if (hit.startsWith('roof:') && !a.inBlock) {
      a.update((x) => x.addRoofThing(tool, at.x, at.y));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final phone = MediaQuery.sizeOf(context).width < 700;
    final model = HomeModel.of(a);
    final scene = model == null ? null : HomeScene.build(model);
    final tool = a.homeTool;
    final roofTool = roofThingKinds.contains(tool) ? tool : null;

    String thingLabel(String kind) => switch (kind) {
          'chimney' => t.roofChimney,
          'skylight' => t.roofSkylight,
          'dormer' => t.roofDormer,
          'balcony' => t.wallBalcony,
          _ => t.roofOther,
        };
    Widget hint(String text) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.touch_app_outlined, size: 18, color: p.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text))),
            ],
          ),
        );
    // What it is, its size and "Remove" side by side, not "Remove" at the far end (Gál Timea, 2026-12-04).
    Widget row(String text, VoidCallback onRemove, {Widget? extra}) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            spacing: 10,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(text, style: TextStyle(fontSize: 14, color: p.text)),
              if (extra != null) extra,
              TextButton.icon(
                onPressed: onRemove,
                style: TextButton.styleFrom(
                  foregroundColor: p.muted,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                label: Text(t.newRemove),
              ),
            ],
          ),
        );

    // The compass side of a side of the building.
    String sideOf(int wall) {
      if (model == null || wall < 0 || wall >= model.outline.length) return '';
      final d = model.outline[(wall + 1) % model.outline.length] - model.outline[wall];
      return ' · ${_towards(t.compassShort, HomeScene.facingDeg(V3(d.y, -d.x).unit))}';
    }

    Widget toolChip(String kind, String label) => ChoiceChips<String>(
          values: [kind],
          label: (_) => label,
          selected: tool == kind ? kind : null,
          onSelect: (k) => a.update((x) {
            x.homeTool = x.homeTool == k ? null : k;
            x.homeNotice = null;
          }),
        );

    final things = a.roofThingsShown;
    final balconies = a.balconiesShown;
    final block = a.inBlock;
    // The hint under the chosen tool: where to tap; or why the last tap put nothing there.
    Widget notice(String text) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: p.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, color: p.text))),
            ],
          ),
        );
    Widget toolHint(String kind, String where) {
      if (!a.canAdd(kind)) {
        return notice(t.limitFor('${kind == 'balcony' ? (block ? balconyMaxFlat : balconyMaxHouse) : roofThingMax[kind]}'));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          hint(where),
          if (kind != 'balcony' && a.homeNotice == 'tooClose') notice(t.roofTooClose),
          if (kind != 'balcony' && a.homeNotice == 'full') notice(t.roofFull),
        ],
      );
    }
    if (block) {
      // A flat in a block: one part after the other (Gál Timea, 2026-11-30): the building, where
      // the flat is and how big, its windows and balconies close up, its yard, then all of it
      // to check.
      // The block's floors were given on the map step, and the flat's floor is where they tap on
      // its wall: the first part (both typed) is not asked then (Gál Timea, 2026-12-05).
      final first = a.blockFloors != null ? 1 : 0;
      // A laptop (wide but not tall): the picture on the left, the questions on the right.
      final screen = MediaQuery.sizeOf(context);
      final shortWide = screen.width >= 1000 && screen.height < 1000;
      final page = a.homePage.clamp(first, 4);
      final f = a.flatSpotShown;
      // How floors are numbered where the building is: its country, looked up once if the
      // place came without one.
      final place = a.place;
      if (place != null && place.country == null && _countryAsked.add(place)) {
        final api = context.read<ApiClient>();
        Future(() async {
          try {
            final found = await Geocoder(api).reverse(place.lat, place.lon);
            final code = found?.countryCode;
            if (code != null && identical(a.place, place)) a.update((x) => x.place = place.withCountry(code));
          } catch (_) {
            // Unknown: counted as most of the world counts (ground floor 0, nothing left out).
          }
        });
      }
      final numbering = FloorNumbering.of(place?.country);
      final hasYard = a.yardShare == YardShare.own;
      final corner = _cornerOf(model, f);
      String floorName(int level) => level <= 1 ? t.groundFloor : t.floorFor('${level - 1}');
      // How floors are counted where the building is, when not as here (ground floor 0, nothing left out):
      // people give the real level (Gál Timea, 2026-11-30).
      Widget? floorNote() {
        if (numbering.isPlain || place?.country == null) return null;
        final country = Countries.nameOf(place!.country!, context.read<SettingsController>().languageCode);
        const example = 15;
        final skipped = numbering.skippedUpTo(30);
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: p.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [
                    if (numbering.groundIsOne) t.floorRuleGroundOneFor(country) else t.floorRuleGroundZeroFor(country),
                    if (skipped.isNotEmpty) t.floorRuleSkipsFor(skipped.join(', ')),
                    t.floorRuleCountFor('$example', '${numbering.realOf(example)}'),
                  ].join(' '),
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
              ),
            ],
          ),
        );
      }

      void go(int to) => a.update((x) {
            x.homePage = to;
            x.homeNotice = null;
            x.homeTool = switch (to) {
              1 => 'flat',
              2 => 'flatWindows',
              3 => hasYard ? 'yard' : null,
              _ => null,
            };
          });
      // Straight to placing the flat when the first part is not asked (its tool on, too).
      if (a.homePage < first) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (a.homePage < first) go(first);
        });
      }
      Widget sizeField(String label, double? value, void Function(double?) set) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: TextStyle(fontSize: 13.5, color: p.muted)),
              const SizedBox(height: 4),
              MeasureField(value: value, measure: Measure.length, width: 120, onChanged: (v) => a.update((_) => set(v))),
            ],
          );
      String? m(double? v) => v == null ? null : context.units.round(v, Measure.length);
      final dots = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = first; i < 5; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == page ? 18 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == page ? p.primary : p.muted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ],
      );
      // Which floor the flat is on: a vertical slider right beside the building (Gál Timea, 2026-12-16,
      // sketch 5), its floor shown in light blue on the picture.
      final floorTop = math.max(0, (model?.levels ?? a.blockFloors ?? 1) - 1);
      final floorNow = (a.flatFloor ?? 0).clamp(0, floorTop);
      void pickFloor(int v) => a.update((x) {
            x.setFlatFloor(v);
            // Placed already on another floor: it moves to the new one.
            final spot = x.flatSpotShown;
            if (spot != null) {
              x.setFlatSpot((spot['wall'] as num).toInt(), (spot['along'] as num).toDouble(), v + 1,
                  end: (spot['end'] as num?)?.toInt());
            }
          });
      // The picture with the slider beside it, as tall as the picture (its width is 0.8 of its height).
      Widget besideFloors(Widget view) => LayoutBuilder(builder: (context, box) {
            const side = 76.0;
            final maxH = shortWide ? (screen.height - 500).clamp(240.0, 448.0) : null;
            final w = math.min(math.min(box.maxWidth - side, 560.0), maxH == null ? double.infinity : maxH / 0.8);
            final h = w * 0.8;
            final small = TextStyle(fontSize: 12, color: p.muted);
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: w, child: view),
                SizedBox(
                  width: side,
                  height: h,
                  child: Column(
                    children: [
                      Text(floorTop == 0 ? '' : t.floorFor('$floorTop'), style: small, textAlign: TextAlign.center),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, c) => RotatedBox(
                            quarterTurns: 3,
                            child: SizedBox(
                              width: c.maxHeight,
                              child: _FloorSlider(
                                value: floorNow,
                                top: floorTop,
                                label: (v) => v == 0 ? t.groundFloor : '$v',
                                onChanged: pickFloor,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Text(t.groundFloor, style: small, textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ],
            );
          });
      final flatNotes = <Widget>[
            // A flat on another side: the picture is turned first (Gál Timea, 2026-12-05).
            _NoteLine(t.flatTurnNote),
            const SizedBox(height: 6),

            // Coming later (Gál Timea, 2026-11-30): drawing flats that are not rectangles.
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                  child: Text(t.comingSoon, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.primary)),
                ),
                Text(t.flatShapesSoon, style: TextStyle(fontSize: 13, color: p.muted)),
              ],
            ),
      ];
      final body = switch (page) {
        0 => <Widget>[
            // Always the real levels (ground floor 0). Where floors are numbered otherwise, a
            // note tells how, so people count the real level themselves (Gál Timea, 2026-11-30: not
            // every block has a lift).
            FieldLabel(t.blockFloorsQ),
            NumberField(
              value: a.blockFloors == null ? null : (a.blockFloors! - 1).toDouble(),
              width: 110,
              onChanged: (v) => a.update((x) => x.setBlockFloors(v == null || v < 0 ? null : v.round().clamp(0, 199) + 1)),
            ),
            const SizedBox(height: 14),
            FieldLabel(t.flatFloorQ),
            NumberField(
              value: a.flatFloor?.toDouble(),
              width: 110,
              onChanged: (v) => a.update((x) => x.setFlatFloor(v == null || v < 0 ? null : v.round())),
            ),
            if (floorNote() case final note?) note,
          ],
        1 => <Widget>[
            // On a laptop the notes go under the picture, so all fits on one screen.
            if (!shortWide) ...flatNotes,
            const SizedBox(height: 12),
            // Not a rectangle: its largest sizes; its real area is asked under them (Gál Timea, 2026-12-16).
            _NoteLine(t.flatLargestNote),
            const SizedBox(height: 10),
            // First its sizes, then where it is: the tap places it at its real size (Gál Timea,
            // 2026-12-05: placed first, the box grew oddly when the sizes came).
            Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                sizeField(t.flatLengthA, a.flatSize('widthM'), a.setFlatWidth),
                sizeField(t.flatWidthB, a.flatSize('depthM'), a.setFlatDepth),
                sizeField(t.flatHeightC, a.flatSize('heightM'), a.setFlatHeight),
              ],
            ),
            // Its real floor area, from the contract or the land register (Gál Timea, 2026-12-16): the flat may not
            // be a rectangle, so the area tells how big it really is. "I don't know": length × width, estimated.
            const SizedBox(height: 16),
            FieldLabel(t.flatFloorAreaQ),
            Text(t.flatFloorAreaHelp, style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.4)),
            const SizedBox(height: 8),
            if (a.flatFloorAreaUnknown) ...[
              if (a.flatBoxM2 case final box?)
                Text(t.flatAreaFor(context.units.round(box, Measure.area)),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
              LinkButton(label: t.knowExact, onTap: () => a.update((x) => x.flatFloorAreaUnknown = false)),
            ] else ...[
              MeasureField(
                value: a.flatFloorAreaM2,
                measure: Measure.area,
                width: 140,
                onChanged: (v) => a.update((x) => x.flatFloorAreaM2 = v),
              ),
              if (a.flatAreaOverBox) FieldWarning(t.flatFloorAreaOver),
              LinkButton(label: t.dontKnow, onTap: () => a.update((x) => x.flatFloorAreaUnknown = true)),
            ],
            // Then which floor it is on, before the tap on the wall (Gál Timea, 2026-12-16): the floor shows in
            // light blue on the building, and a tap anywhere on a wall puts the flat on that floor.
            const SizedBox(height: 16),
            FieldLabel(t.flatFloorQ),
            // The slider is beside the building; here the floor chosen, in words.
            Text(
              floorNow == 0 ? t.groundFloor : t.floorFor('$floorNow'),
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w300, color: p.text),
            ),
            if (floorNote() case final note?) note,
            // A very small flat is not refused, only asked about (Gál Timea, 2026-12-05).
            if (a.flatSmall) ...[
              const SizedBox(height: 8),
              Text(t.flatSmallAskFor(context.units.round(a.flatSizeM2!, Measure.area)),
                  style: TextStyle(fontSize: 13.5, color: a.flatSmallOk ? p.muted : p.error)),
              const SizedBox(height: 6),
              ChoiceChips<bool>(
                values: const [true],
                label: (_) => t.flatSmallYes,
                selected: a.flatSmallOk ? true : null,
                onSelect: (_) => a.update((x) => x.flatSmallOk = !x.flatSmallOk),
              ),
            ],
            const SizedBox(height: 16),
            FieldLabel(t.flatWhereLabel),
            if (!a.flatSizesGiven)
              notice(t.flatSizesFirst)
            else if (a.flatTooTall)
              notice(t.flatTooTallFor(context.units.round(a.blockLevelM!, Measure.length)))
            else
              hint(phone ? t.flatHintTouch : t.flatHint),
            if (f != null)
              row('${t.flatTool}${sideOf((f['wall'] as num).toInt())} · ${floorName((f['level'] as num).toInt())}',
                  () => a.update((z) => z.takeFlatAway())),
          ],
        2 => <Widget>[
            FieldLabel(t.windowSizeLabel),
            Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                sizeField(t.widthLabel, a.nextWindowW, (v) => a.nextWindowW = v),
                sizeField(t.heightLabel, a.nextWindowH, (v) => a.nextWindowH = v),
              ],
            ),
            if (a.nextWindowW == null || a.nextWindowH == null)
              notice(t.windowSizeFirst)
            else
              hint(phone ? t.flatWindowsHintTouch : t.flatWindowsHint),
            if (a.homeNotice == 'windowTooBig') notice(t.windowTooBig),
            if (a.homeNotice == 'windowNoRoom') notice(t.windowNoRoom),
            for (final (i, w) in HomeAnswers.flatWindowsOf(f).indexed)
              row(
                t.windowRowFor('${i + 1}', '${m(w['w'])} × ${m(w['h'])}'),
                () => a.update((z) => z.removeFlatWindow(i)),
              ),
            _gap,
            // Their balcony goes on their flat by itself; only its length can be shorter. On a
            // corner, one may go round it too.
            if (corner != null) ...[
              FieldLabel(t.flatBalconyQ),
              ChoiceChips<int>(
                values: const [0, 1, 2],
                label: (n) => switch (n) {
                  0 => t.no,
                  1 => t.balconyOne,
                  _ => t.balconyTwo,
                },
                selected: tool == 'flatBalconySide' ? 1 : a.flatBalconyCount.clamp(0, 2),
                onSelect: (n) => a.update((x) {
                  if (n == 1) {
                    // One: the person taps the side it is on.
                    x.balconies = [];
                    x.homeTool = 'flatBalconySide';
                  } else {
                    x.setFlatBalconies(n, cornerWall: corner.$2, cornerAlong: corner.$3);
                    x.homeTool = 'flatWindows';
                  }
                }),
              ),
              if (tool == 'flatBalconySide') hint(phone ? t.balconySideHintTouch : t.balconySideHint),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(t.flatCornerNote, style: TextStyle(fontSize: 13, color: p.muted)),
              ),
            ] else
              CheckRow(
                title: t.flatHasBalcony,
                checked: a.flatHasBalcony,
                onTap: () => a.update((x) => x.setFlatBalcony(!x.flatHasBalcony)),
              ),
            if (a.flatHasBalcony) ...[
              const SizedBox(height: 10),
              sizeField(t.balconyLengthLabel, (balconies.first['widthM'] as num).toDouble(), a.setFlatBalconyWidth),
            ],
          ],
        3 => <Widget>[
            FieldLabel(t.yardQ),
            // A shared yard is the whole block's: it counts as none.
            ChoiceChips<YardShare>(
              values: const [YardShare.none, YardShare.own],
              label: (v) => v == YardShare.own ? t.yardOwn : t.yardNoneOrShared,
              selected: a.yardShare == null ? null : (a.yardShare == YardShare.own ? YardShare.own : YardShare.none),
              onSelect: (v) => a.update((x) {
                x.yardShare = v;
                x.homeTool = v == YardShare.own ? 'yard' : null;
              }),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(t.yardOnlyOwnNote, style: TextStyle(fontSize: 13, color: p.muted)),
            ),
            if (hasYard) ...[
              hint(phone ? t.yardHintTouch : t.yardHint),
              if (a.yardShown case final y?) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(t.yardDragHint, style: TextStyle(fontSize: 13.5, color: p.muted)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  children: [
                    sizeField(t.widthLabel, (y['widthM'] as num?)?.toDouble(), a.setYardWidth),
                    sizeField(t.yardLengthLabel, (y['lengthM'] as num?)?.toDouble(), a.setYardLength),
                  ],
                ),
                if (a.yardAreaM2 case final area?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('≈ ${context.units.round(area, Measure.area)}',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                  ),
              ],
            ],
          ],
        _ => <Widget>[
            FieldLabel(t.flatSummaryTitle),
            for (final line in [
              if (a.blockFloors != null) t.summaryBlockFor('${a.blockFloors! - 1}'),
              if (f != null) '${t.flatTool}${sideOf((f['wall'] as num).toInt())} · ${floorName((f['level'] as num).toInt())}',
              if (f != null)
                [
                  m((f['widthM'] as num?)?.toDouble()) ?? '–',
                  m((f['depthM'] as num?)?.toDouble()) ?? '–',
                  m((f['heightM'] as num?)?.toDouble()) ?? '–',
                ].join(' × '),
              if (a.flatAreaM2 case final area?) t.flatAreaFor(context.units.round(area, Measure.area)),
              t.flatWindowsCountFor('${HomeAnswers.flatWindowsOf(f).length}'),
              '${t.wallBalcony}: ${a.flatHasBalcony ? t.yes : t.no}${a.flatBalconyCount > 1 ? ' (${a.flatBalconyCount})' : ''}',
              if (a.yardShare != null)
                '${t.yardQ} ${a.yardShare == YardShare.own ? t.yardOwn : t.yardNoneOrShared}'
                    '${a.yardAreaM2 == null ? '' : ' (≈ ${context.units.round(a.yardAreaM2!, Measure.area)})'}',
            ])
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check_rounded, size: 18, color: p.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(line, style: TextStyle(fontSize: 14, color: p.text))),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => go(0),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(t.flatSummaryFix),
              ),
            ),
          ],
      };
      // What each part still needs before going on.
      final ownYard = a.yardShown;
      final String? missing = switch (page) {
        0 when a.blockFloors == null || a.flatFloor == null => t.needFloors,
        0 when a.flatFloor! >= a.blockFloors! => t.flatFloorTooHigh,
        // Too tall first: it is said even before the flat is on the wall (Gál Timea, 2026-12-05).
        1 when a.flatTooTall => t.flatTooTallFor(context.units.round(a.blockLevelM!, Measure.length)),
        1 when a.flatSizesGiven && !a.flatAreaAnswered => t.needFlatArea,
        1 when f == null || f['widthM'] == null || f['depthM'] == null || f['heightM'] == null => t.needFlat,
        1 when a.flatTooSmall => t.flatTooSmall,
        1 when a.flatSmallAsked => t.flatSmallAskFor(context.units.round(a.flatSizeM2!, Measure.area)),
        2 when HomeAnswers.flatWindowsOf(f).isEmpty => t.needWindow,
        2 when tool == 'flatBalconySide' && a.flatBalconyCount == 0 => t.balconySideHint,
        3 when a.yardShare == null => t.needYardAnswer,
        3 when a.yardShare == YardShare.own && (ownYard == null || ownYard['widthM'] == null || ownYard['lengthM'] == null) => t.needYard,
        _ => null,
      };
      // Starting this part again: only what was given in it goes; or all of it, back to the first part.
      final clearRow = Wrap(
            alignment: WrapAlignment.end,
            spacing: 4,
            children: [
              if (page < 4)
                TextButton.icon(
                  onPressed: () => a.update((x) => x.resetFlatPage(page)),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: Text(t.resetStep),
                ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: p.error),
                onPressed: () => a.update((x) {
                  x.resetHome();
                  x.homePage = 0;
                }),
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: Text(t.resetStepAll),
              ),
            ],
          );
      final picture = <Widget>[
          if (model != null)
            (page == 1 ? besideFloors : (Widget v) => v)(HomeView3D(
              model: model,
              // On a laptop it fits the screen's height with the questions beside it.
              maxHeight: shortWide ? (screen.height - 500).clamp(240.0, 448.0) : null,
              // Close up on the flat once it is placed, so its sizes are easy to tell apart.
              zoomFlat: page == 2 || (page == 1 && f != null),
              highlight: page == 1 || tool == 'flatBalconySide' ? 'wall' : null,
              // Close up, the sizes given instead of the letters.
              labelText: {
                // The land shown, in the person's units.
                if (scene != null)
                  if (m(2 * scene.extent) case final v?) 'land': v,
                if (page >= 1 && page <= 2 && f != null) ...{
                  if (m((f['widthM'] as num?)?.toDouble()) case final v?) 'A': v,
                  if (m((f['depthM'] as num?)?.toDouble()) case final v?) 'B': v,
                  if (m((f['heightM'] as num?)?.toDouble()) case final v?) 'C': v,
                },
              },
              onTap: (hit, at) => _tap(model, hit, at),
              onDragYard: page == 3 && a.yardShown != null ? (q) => a.update((x) => x.setYardAt(q.x, q.y)) : null,
              northLabel: t.compassShort.split(',').first.trim(),
              turnLabel: t.homeTurn,
            )),
          const SizedBox(height: 12),
          dots,
          if (!shortWide) clearRow,
          if (shortWide && page == 1) ...[const SizedBox(height: 16), ...flatNotes],
      ];
      final rest = <Widget>[
          // On a laptop the clearing buttons head the questions, so all fits on one screen.
          if (shortWide) clearRow,
          ...body,
          if (page < 4) ...[
            const SizedBox(height: 20),
            // What is still missing on this part: the small Tovább waits for it.
            if (missing != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(missing, style: TextStyle(fontSize: 13, color: p.error)),
              ),
            Row(
              children: [
                if (page > first)
                  TextButton.icon(
                    onPressed: () => go(page - 1),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: Text(t.back),
                  ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: missing == null ? () => go(page + 1) : null,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text(t.assessContinue),
                ),
              ],
            ),
          ],
      ];
      return _StepPage(
        nav: nav,
        title: t.blockTitle,
        note: t.blockNote,
        // The step goes on once all of it was checked, and only with what a flat must have: where
        // it is, its sizes and at least one window (a balcony is not needed). Taking the flat or
        // a window away on an earlier part stops it again (Gál Timea, 2026-12-05).
        canContinue: page == 4 &&
            f != null &&
            f['widthM'] != null &&
            f['depthM'] != null &&
            f['heightM'] != null &&
            !a.flatTooSmall &&
            !a.flatSmallAsked &&
            !a.flatTooTall &&
            HomeAnswers.flatWindowsOf(f).isNotEmpty,
        // A laptop (wide but not tall): the picture on the left, the questions on the right, so
        // both fit without scrolling; a large screen keeps them one under the other (Gál Timea,
        // 2026-12-05).
        wide: shortWide ? (picture, rest) : null,
        children: [...picture, ...rest],
      );
    }
    return _StepPage(
      nav: nav,
      title: t.homeTitle,
      note: t.homeNote,
      children: [
        if (model != null)
          HomeView3D(
            model: model,
            highlight: switch (tool) {
              null || 'yard' || 'flatWindows' => null,
              'balcony' || 'flat' => 'wall',
              _ => block ? null : 'roof',
            },
            onTap: (hit, at) => _tap(model, hit, at),
            onDragYard: tool == 'yard' && a.yardShown != null ? (p) => a.update((x) => x.setYardAt(p.x, p.y)) : null,
            northLabel: t.compassShort.split(',').first.trim(),
            turnLabel: t.homeTurn,
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => a.update((x) => x.resetHome()),
            icon: const Icon(Icons.restart_alt_rounded, size: 18),
            label: Text(t.resetStep),
          ),
        ),
        if (!block) ...[
        _gap,
        Row(
          children: [
            Flexible(child: FieldLabel(t.roofShapeLabel)),
            if (a.roofShape == null && a.roofFromMap != null) ...[
              const SizedBox(width: 8),
              Text(t.roofFromMap, style: TextStyle(fontSize: 12.5, color: p.muted)),
            ],
          ],
        ),
        ChoiceChips<RoofShape>(
          values: RoofShape.values,
          label: (v) => switch (v) {
            RoofShape.gable => t.roofGable,
            RoofShape.hip => t.roofHip,
            RoofShape.gambrel => t.roofGambrel,
            RoofShape.dutchGable => t.roofDutchGable,
            RoofShape.flat => t.faceFlat,
          },
          selected: a.roofDrawn,
          onSelect: a.setRoofShape,
        ),
        // A gambrel roof has its own two pitches (steep below, shallow above).
        if (a.roofDrawn != RoofShape.flat && a.roofDrawn != RoofShape.gambrel) ...[
          const SizedBox(height: 14),
          FieldLabel(t.roofPitchLabel),
          ChoiceChips<RoofPitch>(
            values: RoofPitch.values,
            label: (v) => switch (v) {
              RoofPitch.low => t.pitchLow,
              RoofPitch.medium => t.pitchMedium,
              RoofPitch.steep => t.pitchSteep,
            },
            selected: a.roofPitch ?? RoofPitch.medium,
            onSelect: (v) => a.update((x) => x.roofPitch = v),
          ),
        ],
        _gap,
        FieldLabel(t.onRoofLabel),
        ChoiceChips<String>(
          values: roofThingKinds,
          label: thingLabel,
          selected: roofTool,
          onSelect: (k) => a.update((x) {
            x.homeTool = x.homeTool == k ? null : k;
            x.homeNotice = null;
          }),
        ),
        if (roofTool != null) toolHint(roofTool, phone ? t.onRoofHintTouch : t.onRoofHint),
        for (var i = 0; i < things.length; i++)
          () {
            final th = things[i];
            final x = (th['x'] as num).toDouble(), y = (th['y'] as num).toDouble();
            final down = scene?.downhill(x, y);
            final side = down == null ? '' : ' · ${_towards(t.compassShort, HomeScene.facingDeg(down))}';
            return row('${thingLabel(th['kind'] as String)}$side', () => a.update((z) => z.removeRoofThing(i)));
          }(),
        ],
        _gap,
        FieldLabel(t.onWallLabel),
        toolChip('balcony', t.wallBalcony),
        if (tool == 'balcony') toolHint('balcony', phone ? t.onWallHintTouch : t.onWallHint),
        for (var i = 0; i < balconies.length; i++)
          () {
            final b = balconies[i];
            final width = (b['widthM'] as num).toDouble();
            // A house's balcony may run the whole wall it is on (Gál Timea, 2026-12-05): every
            // whole metre up to that wall's length, and the full length. A flat's stays short.
            final outline = scene?.model.outline;
            final wall = (b['wall'] as num).toInt();
            final wallLen = block || outline == null || outline.length < 2
                ? null
                : (outline[(wall + 1) % outline.length] - outline[wall % outline.length]).length;
            final lengths = wallLen == null || wallLen < 1
                ? const [2.0, 3.0, 4.0, 6.0]
                : [
                    for (var m = 1; m <= wallLen.floor() && m <= 60; m++) m.toDouble(),
                    if (wallLen - wallLen.floor() > 0.05) (wallLen * 10).round() / 10,
                  ];
            return row(
              '${t.wallBalcony}${sideOf((b['wall'] as num).toInt())} · ${t.levelFor('${(b['level'] as num).toInt()}')}',
              () => a.update((z) => z.removeBalcony(i)),
              // As every dropdown (Gál Timea, 2026-12-16): no box, the field is the search, it shines on a pick.
              extra: SearchDropdown<double>(
                name: 'balcony-$i',
                selected: lengths.contains(width) ? width : null,
                text: context.units.round(width, Measure.length),
                items: [for (final w in lengths) DropdownChoice(w, context.units.round(w, Measure.length))],
                onPicked: (w) {
                  if (w != null) a.update((z) => z.setBalconyWidth(i, w));
                },
              ),
            );
          }(),
      ],
    );
  }
}

/// The person's plot (Gál Timea, 2026-11-29): our estimate round their building shows on the map,
/// and they drag its corners to where it really ends, or say they have none of their own.
class _PlotStep extends StatelessWidget {
  const _PlotStep({required this.answers, required this.nav});

  final HomeAnswers answers;
  final _Nav nav;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = answers;
    final phone = MediaQuery.sizeOf(context).width < 700;
    final area = a.plotAreaM2;
    final question = <Widget>[
      _Progress(nav: nav),
      SizedBox(height: phone ? 12 : 18),
      PageTitle(t.plotTitle),
      const SizedBox(height: 6),
      if (!a.noPlot) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.open_with_rounded, size: 18, color: p.primary),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(t.plotNote, style: TextStyle(fontSize: 14, color: p.text))),
          ],
        ),
        if (area != null) ...[
          const SizedBox(height: 10),
          Text(t.plotAreaFor(context.units.round(area, Measure.area)),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
        ],
        if (a.plotByPerson)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => a.update((x) => x.resetPlot()),
              icon: const Icon(Icons.undo_rounded, size: 18),
              label: Text(t.plotReset),
            ),
          ),
      ],
      const SizedBox(height: 10),
      InkWell(
        borderRadius: BorderRadius.zero,
        onTap: () => a.update((x) => x.noPlot = !x.noPlot),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Checkbox(value: a.noPlot, onChanged: (v) => a.update((x) => x.noPlot = v ?? false)),
              const SizedBox(width: 4),
              Expanded(child: Text(t.plotNone, style: TextStyle(fontSize: 14, color: p.text))),
            ],
          ),
        ),
      ),
    ];
    return _OverMapPage(question: question, buttons: _StepButtons(nav: nav, canContinue: true));
  }
}

class _NewThingStep extends StatefulWidget {
  const _NewThingStep({required this.answers, required this.nav, required this.countryCode});

  final HomeAnswers answers;
  final _Nav nav;
  final String? countryCode;

  @override
  State<_NewThingStep> createState() => _NewThingStepState();
}

class _NewThingStepState extends State<_NewThingStep> {
  /// The two cards of this step fade into each other like the steps do; a second press during it
  /// (a double click) does not count.
  static const _turn = Duration(milliseconds: 380);
  bool _turning = false;
  Timer? _turnTimer;

  _Nav _cardNav(_Nav nav, {VoidCallback? onBack, required VoidCallback? onNext}) {
    VoidCallback? settled(VoidCallback? go) => go == null
        ? null
        : () {
            if (_turning) return;
            _turning = true;
            _turnTimer?.cancel();
            _turnTimer = Timer(_turn, () => _turning = false);
            go();
          };
    return _Nav(
      index: nav.index,
      total: nav.total,
      onBack: settled(onBack ?? nav.onBack),
      onNext: settled(onNext),
      onFirst: nav.onFirst,
      onReset: nav.onReset,
      onToMap: nav.onToMap,
      onFinish: nav.onFinish,
    );
  }

  /// Only how to draw goes on the map; the rest of the hint shows beside it once something is drawn.
  static String _firstSentence(String text) {
    final end = RegExp(r'[.।။።۔](\s|$)|。').firstMatch(text);
    return end == null ? text : text.substring(0, end.start + 1);
  }

  Widget _card(String name, {required List<Widget> question, required Widget buttons, String? notice}) => AnimatedSwitcher(
        duration: _turn,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
        child: _OverMapPage(key: ValueKey(name), question: question, buttons: buttons, notice: notice),
      );

  /// "The address is wrong" was pressed: the address is typed again here (KAN-347).
  bool _typingAddress = false;

  /// "The road cannot be part of the area": shown for the change that moved the outline off
  /// a road, until the next change or for 4 seconds.
  int _noticeFor = 0;
  bool _noticeTimedOut = false;
  Timer? _noticeTimer;

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _turnTimer?.cancel();
    super.dispose();
  }

  /// Whether the notice about the road shows now (starts its 4 seconds on a new push).
  bool _roadNotice(HomeAnswers a) {
    if (a.roadPushAt == 0) return false;
    if (a.roadPushAt != _noticeFor) {
      _noticeFor = a.roadPushAt;
      _noticeTimedOut = false;
      _noticeTimer?.cancel();
      _noticeTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _noticeTimedOut = true);
      });
    }
    return !_noticeTimedOut && a.changes == a.roadPushAt;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = widget.answers;
    final nav = widget.nav;
    final place = a.place;
    final yes = a.newThing ?? false;
    final phone = MediaQuery.sizeOf(context).width < 700;

    final markLat = a.newLat, markLon = a.newLon;
    final marked = place != null &&
        markLat != null &&
        markLon != null &&
        HomeAnswers.metresBetween(place.lat, place.lon, markLat, markLon) <= HomeAnswers.markRangeM;

    // The first card: where the home is (KAN-347). The map stays beside it all along.
    if (!a.pinDone) {
      final pinNav = _cardNav(nav, onNext: () => a.update((x) => x.setPinDone(true)));
      return _card(
        'pin',
        notice: a.aroundLoading
            ? null
            : a.aroundChoosing
                ? t.pinMoveHint
                : a.drawingHome && a.drawnHome == null
                    ? _firstSentence(phone ? t.newDrawHintTouch : t.newDrawHint)
                    : null,
        question: [
          _Progress(nav: nav),
          SizedBox(height: phone ? 12 : 18),
          PageTitle(t.pinQ),
          if (place != null && !phone) ...[
            const SizedBox(height: 6),
            Text(t.newMapNote, style: TextStyle(fontSize: 14, color: p.muted)),
          ],
          SizedBox(height: phone ? 10 : 18),
          if (a.aroundLoading)
            ..._aroundLoadingRows(context)
          else ...[
        if (a.aroundState == 'failed') ...[
          SizedBox(height: phone ? 12 : 18),
          _Unsure(t.aroundLoadFailed),
          // Read again: the server may only have been waking up (Gál Timea, 2026-12-04).
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => a.update((x) => x.aroundReload++),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(t.retry),
            ),
          ),
        ],
            ..._pinCheck(context, a, goOn: pinNav.onNext!),
            if (a.drawingHome) ..._homeDrawing(context, a, phone),
        // Why "Continue" waits, right under the drawing button, so a phone shows it without
        // scrolling (Gál Timea, 2026-12-04).
        if (a.mainBuilding == null && !a.drawingHome && !a.aroundChoosing && !_typingAddress) ...[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.error_outline_rounded, size: 17, color: p.error)),
              const SizedBox(width: 8),
              Expanded(child: Text(t.needMainBuilding, style: TextStyle(fontSize: 13.5, color: p.error))),
            ],
          ),
        ],
          ],
        ],
        buttons: _StepButtons(
          nav: pinNav,
          canContinue: !a.aroundLoading && !_typingAddress && a.pinSettled,
          answersGoOn: !phone,
        ),
      );
    }

    final question = <Widget>[
      _Progress(nav: nav),
      SizedBox(height: phone ? 12 : 18),
      PageTitle(t.newTitle),
      const SizedBox(height: 10),
      _NoteLine(t.noteNew),
      SizedBox(height: phone ? 12 : 18),
      if (a.aroundLoading) ..._aroundLoadingRows(context) else ..._around(context, a),
      SizedBox(height: phone ? 12 : 18),
      FieldLabel(t.newOtherQ),
      // Answered once the surroundings are in, so the heights are seen first.
      IgnorePointer(
        ignoring: a.aroundLoading,
        child: AnimatedOpacity(
          opacity: a.aroundLoading ? 0.45 : 1,
          duration: const Duration(milliseconds: 200),
          child: _Options<bool>(
            values: const [false, true],
            title: (v) => v ? t.newYes : t.newNo,
            selected: a.newThing,
            onSelect: (v) => a.update((x) => x.newThing = v),
          ),
        ),
      ),
      if (yes && a.things.isNotEmpty) ...[
        const SizedBox(height: 16),
        FieldLabel(t.newListTitle),
        for (var i = 0; i < a.things.length; i++) _thingRow(context, a, i),
      ],
      if (yes && a.things.isNotEmpty && (a.editing == null || a.editingComplete)) ...[
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => a.update((x) => x.addThing()),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(t.newAddAnother),
          ),
        ),
      ],
      if (yes && (a.editing != null || a.things.isEmpty)) ...[
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(marked ? Icons.check_circle_rounded : Icons.touch_app_outlined, size: 18, color: p.primary),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  a.drawingNew
                      ? (a.newKind == NewThingKind.treeRow ? t.newDrawLineHint : (phone ? t.newDrawHintTouch : t.newDrawHint))
                      : (marked ? (phone ? t.newMarkedTouch : t.newMarked) : (phone ? t.newWhereHintTouch : t.newWhereHint)),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
            ),
          ],
        ),
      ],
      if (yes && a.editing != null && marked) ...[
        const SizedBox(height: 18),
        FieldLabel('${a.editing! + 1}. ${t.newKindQ}'),
        ChoiceChips<NewThingKind>(
          values: NewThingKind.values,
          label: (k) => _kindLabel(t, k),
          selected: a.newKind,
          onSelect: (k) => a.update((x) {
            // A single tree is a point, a row a line, the rest an outline: what was drawn for
            // another kind goes.
            int shape(NewThingKind? n) => n == NewThingKind.tree ? 0 : n == NewThingKind.treeRow ? 1 : 2;
            if (shape(k) != shape(x.newKind)) {
              if (x.drawingNew) x.endDrawing(keep: false);
              x.newOutlineDrawn = false;
              x.newOutline = [];
            }
            x.newKind = k;
            x.squareNew();
          }),
        ),
        if (a.newKind != null) ...[
          const SizedBox(height: 14),
          ..._newSize(context, a),
        ],
        if (a.newKind == NewThingKind.building) ...[
          const SizedBox(height: 14),
          FieldLabel(t.newHeightQ),
          MeasureField(
            value: a.newHeightM,
            measure: Measure.length,
            width: 130,
            onChanged: (v) => a.update((x) => x.newHeightM = v),
          ),
        ],
        if (a.asksNewUse) ...[
          const SizedBox(height: 14),
          SubQuestion(t.newUseQ),
          ChoiceChips<NewUse>(
            values: NewUse.values,
            label: (v) => switch (v) {
              NewUse.yes => t.yes,
              NewUse.no => t.newUseNo,
              NewUse.unsure => t.newUseUnsure,
            },
            selected: a.newUsable,
            onSelect: (v) => a.update((x) => x.newUsable = v),
          ),
        ],
      ],
    ];
    // Continue while still drawing keeps the drawing ("Done" is only needed to add more).
    // Their own building must be chosen first (Gál Timea, 2026-11-30): the plot, the 3D home and the
    // shade all start from it. Every assessment is of a home: when the map has none there, they
    // draw it (Gál Timea, 2026-12-04), so there is no going on without.
    final needsMine = !a.aroundLoading && a.mainBuilding == null;
    final detailsNav = _cardNav(
      nav,
      onBack: () => a.update((x) => x.setPinDone(false)),
      onNext: nav.onNext == null
          ? null
          : () {
              if (a.drawingNew) a.update((x) => x.endDrawing(keep: true));
              nav.onNext!();
            },
    );
    final buttons = _StepButtons(
      nav: detailsNav,
      // Waits for the buildings and trees around (at most 20 s, then goes on without them).
      canContinue: !a.aroundLoading &&
          !needsMine &&
          !a.drawingHome &&
          (a.drawnHome == null || a.drawnHomeBuilt == true) &&
          !a.mainNeedsFloors &&
          !a.aroundNeedsHeight &&
          !a.anyHeightTooLow &&
          !a.mainNeedsHeight &&
          a.drawnHomeCovers.isEmpty &&
          (a.newThing == false || (yes && a.thingsComplete)),
    );

    return _card('details', question: question, buttons: buttons);
  }

  /// The answers to "Is the pin in the right place?" (KAN-347, Gál Timea, 2026-12-28): on a phone framed,
  /// one under the other, then "Continue"; on a laptop lines with an icon, where "Everything is right"
  /// goes on at once (laptop sketch 2). Always there, also with buildings around: the pin may be on the
  /// neighbour's. "Everything is right" only with a building marked as theirs.
  List<Widget> _pinCheck(BuildContext context, HomeAnswers a, {required VoidCallback goOn}) {
    final t = context.t;
    final phone = MediaQuery.sizeOf(context).width < 700;
    final busy = a.aroundChoosing || _typingAddress || a.drawingHome;
    final soon = AssessmentFlow.drawingSoon;
    // Drawn before drawing became "coming soon", and nothing of the map's to go back to: it stays theirs.
    final keepDrawn = soon && a.drawnHome != null && !a.mapHasHome;
    final answers = [
      if (a.mapHasHome || (keepDrawn && !a.drawingHome))
        _PinAnswer(
          title: t.pinGood,
          detail: t.pinGoodDo,
          icon: Icons.check_rounded,
          // Only one answer is marked: the one pressed last (Gál Timea, 2026-12-28).
          selected: !busy && a.pinGood,
          onTap: () {
            setState(() => _typingAddress = false);
            a.update((x) {
              // Another answer than the drawing: the drawing goes off the map.
              if (!keepDrawn) x.putDrawingAway();
              x.aroundChoosing = false;
              x.confirmPin();
            });
            if (!phone) goOn();
          },
        ),
      _PinAnswer(
        title: t.pinWrong,
        detail: t.pinWrongDo,
        icon: Icons.open_with_rounded,
        selected: a.aroundChoosing,
        onTap: () {
          setState(() => _typingAddress = false);
          a.update((x) {
            x.putDrawingAway();
            x.aroundChoosing = true;
          });
        },
      ),
      _PinAnswer(
        title: t.pinRight,
        detail: t.homeNotOnMap,
        icon: Icons.edit_outlined,
        soon: soon,
        selected: a.drawingHome || (!soon && !busy && a.drawnHome != null),
        onTap: () {
          setState(() => _typingAddress = false);
          a.update((x) {
            x.aroundChoosing = false;
            // Drawn already: the buttons on the next card change it.
            if (x.drawnHome == null && !x.bringDrawingBack()) x.startDrawingHome();
          });
          if (!phone && !a.drawingHome) goOn();
        },
      ),
      _PinAnswer(
        title: t.addressWrong,
        detail: t.addressWrongDo,
        icon: Icons.search_rounded,
        selected: _typingAddress,
        onTap: () {
          setState(() => _typingAddress = true);
          a.update((x) {
            x.putDrawingAway();
            x.aroundChoosing = false;
          });
        },
      ),
    ];
    return [
      if (phone)
        // Little fits above the map: once an answer is under way, only it stays, with what to do under
        // it ("Cancel" brings back the others).
        for (final (i, w) in (busy ? answers.where((w) => w.selected) : answers).indexed) ...[
          if (i > 0) const SizedBox(height: 6),
          w,
        ]
      else ...[
        Container(height: 1, color: context.palette.border),
        ...answers,
      ],
      // What to tap is written on the map itself.
      if (a.aroundChoosing)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => a.update((x) {
              x.aroundChoosing = false;
              if (!x.pinGood) x.bringDrawingBack();
            }),
            child: Text(t.cancel),
          ),
        ),
      if (_typingAddress) ...[
        const SizedBox(height: 14),
        _AddressSearch(
          countryCode: widget.countryCode,
          autofocus: true,
          onChosen: (found) {
            setState(() => _typingAddress = false);
            a.update((x) => x.setNewAddress(found));
          },
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () {
              setState(() => _typingAddress = false);
              a.update((x) {
                if (!x.pinGood) x.bringDrawingBack();
              });
            },
            child: Text(t.cancel),
          ),
        ),
      ],
    ];
  }

  /// Drawing their building on the map: how, its size so far, and "Done".
  List<Widget> _homeDrawing(BuildContext context, HomeAnswers a, bool phone) {
    final t = context.t;
    final p = context.palette;
    final drawn = a.drawnHome;
    return [
      const SizedBox(height: 14),
      if (a.drawingHome) ...[
        // Before the first line the same is written on the map itself.
        if (drawn != null)
          Text(phone ? t.newDrawHintTouch : t.newDrawHint, style: TextStyle(fontSize: 13.5, color: p.text)),
        // A part drawn apart from the others is not taken: it must be one building.
        if (a.homePartApart) _Unsure(t.homePartApart),
      ],
      if (drawn != null) ...[
        const SizedBox(height: 12),
        FieldLabel(t.homeDrawnTitle),
        // Its sides and area, and how far it is from what is nearest, also written on the map, so
        // they can see whether they drew it right (Gál Timea, 2026-12-04).
        Text(
            [
              if (a.drawnHomeSides case (final w, final d))
                '${context.units.round(w, Measure.length)} × ${context.units.round(d, Measure.length)}',
              t.newDrawAreaFor(context.units.round((drawn['areaM2'] as num).toDouble(), Measure.area)),
            ].join(' · '),
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text)),
      ],
      if (a.drawingHome) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton.icon(
              onPressed: drawn == null
                  ? null
                  : () => a.update((x) {
                        x.endDrawingHome();
                        // On a laptop there is no "Continue" on this card: drawn, it goes on.
                        if (!phone) x.setPinDone(true);
                      }),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(t.newDrawDone),
            ),
            if (drawn == null)
              TextButton(
                onPressed: () => a.update((x) => x.endDrawingHome()),
                style: TextButton.styleFrom(foregroundColor: p.muted),
                child: Text(t.cancel),
              ),
          ],
        ),
      ],
    ];
  }

  /// Their building as they drew it, on the card with the details: its sides, what it covers, its
  /// floors, height and turn (Gál Timea, 2026-12-04). Nothing when it is one of the map's.
  List<Widget> _homeDrawn(BuildContext context, HomeAnswers a) {
    final t = context.t;
    final p = context.palette;
    // Read while building: callbacks (typing) must not look it up (provider's rule).
    final units = context.units;
    final drawn = a.drawnHome;
    final floors = (drawn?['floors'] as num?)?.toInt();
    final rotation = (drawn?['rotation'] as num?)?.toDouble() ?? 0;
    return [
      if (drawn != null) ...[
        const SizedBox(height: 12),
        FieldLabel(t.homeDrawnTitle),
        // Its sides and area, and how far it is from what is nearest, also written on the map, so
        // they can see whether they drew it right (Gál Timea, 2026-12-04).
        Text(
            [
              if (a.drawnHomeSides case (final w, final d))
                '${context.units.round(w, Measure.length)} × ${context.units.round(d, Measure.length)}',
              t.newDrawAreaFor(context.units.round((drawn['areaM2'] as num).toDouble(), Measure.area)),
            ].join(' · '),
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text)),
        // Built already, or only planned: for now only houses that stand are assessed; a planned
        // one gets "coming soon" and cannot go on (Gál Timea, 2026-12-04).
        const SizedBox(height: 12),
        Text(t.homeBuiltQ, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
        const SizedBox(height: 6),
        _Options<bool>(
          values: const [true, false],
          title: (v) => v ? t.homeBuiltYes : t.homeBuiltNo,
          selected: a.drawnHomeBuilt,
          onSelect: (v) => a.update((x) => x.setDrawnHomeBuilt(v)),
        ),
        if (a.drawnHomeBuilt == false) _Unsure('${t.homePlannedTitle}. ${t.homePlannedText}'),
        // Its sides can be typed in too, after drawing: drawing on a map is rough (Gál Timea,
        // 2026-12-04). One row per part; the map and the gaps follow.
        const SizedBox(height: 10),
        for (var i = 0; i < HomeAnswers.homeParts(drawn).length; i++)
          if (a.homePartSides(i) case (final l, final w))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (HomeAnswers.homeParts(drawn).length > 1)
                    Text('${i + 1}.', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text)),
                  for (final (label, metres, isLength) in [(t.yardLengthLabel, l, true), (t.widthLabel, w, false)])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(label, style: TextStyle(fontSize: 13.5, color: p.text)),
                        const SizedBox(width: 6),
                        NumberField(
                          key: ValueKey('home-part-$i-$isLength'),
                          // Shown to a tenth, so a typed 10 stays 10 and not 9.99999.
                          value: (context.units.toDisplay(metres, Measure.length) * 10).round() / 10,
                          suffix: context.units.symbol(Measure.length),
                          width: 110,
                          onChanged: (v) {
                            if (v == null || v <= 0) return;
                            final m = units.fromDisplay(v, Measure.length);
                            a.update((x) => isLength ? x.setHomePartSides(i, length: m) : x.setHomePartSides(i, width: m));
                          },
                        ),
                      ],
                    ),
                ],
              ),
            ),
        if (a.homeSizeApart) _Unsure(t.homeSizeApart),
        // Drawn over buildings on the map: a warning saying how many (not which), and one button
        // taking them all off; until then it cannot go on (Gál Timea, 2026-12-04).
        if (a.drawnHomeCovers.where((c) => !c.$3).toList() case final buildings when buildings.isNotEmpty) ...[
          _Unsure('${t.homeCoversFor(buildings.length)} ${t.homeCoverBlock}'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => a.update((x) {
                for (final (id, _, _) in buildings) {
                  x.setAroundGone(id, true);
                }
              }),
              icon: const Icon(Icons.layers_clear_outlined, size: 18),
              label: Text(t.homeCoverOff),
            ),
          ),
        ],
        // Drawn over trees: how many, all taken off at once; until then it cannot go on (cut, or
        // to be cut when they build) (Gál Timea, 2026-12-04).
        if (a.drawnHomeCovers.where((c) => c.$3).toList() case final trees when trees.isNotEmpty) ...[
          _Unsure(t.homeCoversTreeFor(trees.length)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => a.update((x) {
                for (final (id, _, _) in trees) {
                  x.setAroundGone(id, true);
                }
              }),
              icon: const Icon(Icons.park_outlined, size: 18),
              label: Text(t.homeCoverOff),
            ),
          ),
        ],
        // On a road of the map: a warning, which they may ignore (theirs to answer for then).
        if (a.drawnHomeOnRoad) ...[
          _Unsure(t.homeOnRoad),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => a.update((x) => x.setDrawnHomeRoadOk()),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(t.homeRoadOk),
            ),
          ),
        ],
        if (a.drawnHomeGaps() case final gaps when gaps.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(t.homeNearest, style: TextStyle(fontSize: 13, color: p.muted)),
          for (final g in gaps)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                  '${switch (g.kind) {
                    HomeGapKind.building => t.aroundBuildingFor(g.number ?? 0),
                    HomeGapKind.tree => t.aroundTreeFor(g.number ?? 0),
                    HomeGapKind.road => t.homeRoad,
                  }}: ${context.units.round(g.metres, Measure.length)}',
                  style: TextStyle(fontSize: 13.5, color: p.text)),
            ),
        ],
        const SizedBox(height: 10),
        // Floors (3 m each) and the whole height, both to set: one floor (3 m) until then
        // (Gál Timea, 2026-12-04).
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t.floorsLabel, style: TextStyle(fontSize: 13.5, color: p.text)),
                const SizedBox(width: 6),
                NumberField(
                  key: const ValueKey('home-floors'),
                  value: floors?.toDouble(),
                  missing: a.mainNeedsFloors,
                  width: 80,
                  onChanged: (v) {
                    final n = v?.round();
                    // Emptied: no floors any more ("Next" waits again).
                    a.update((x) => x.setDrawnHomeFloors(n != null && n > 0 ? n : null));
                  },
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t.wallHeightLabel, style: TextStyle(fontSize: 13.5, color: p.text)),
                const SizedBox(width: 6),
                // The red post on the map while typing: the whole height (Gál Timea, 2026-12-05).
                Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (on) => a.update((x) => x.heightGuideFor = on ? HomeAnswers.drawnHomeId : null),
                  child: NumberField(
                  key: const ValueKey('home-height'),
                  missing: a.mainNeedsHeight || HomeAnswers.heightTooLow(drawn),
                  // Empty until given (floors or a height typed): the 3 m drawn meanwhile is no answer.
                  value: a.mainNeedsHeight
                      ? null
                      : (context.units.toDisplay((drawn['heightM'] as num).toDouble(), Measure.length) * 10).round() / 10,
                  suffix: context.units.symbol(Measure.length),
                  width: 110,
                  onChanged: (v) {
                    // Emptied: no height any more ("Next" waits again).
                    a.update((x) => x.setDrawnHomeHeight(v == null || v <= 0 ? null : units.fromDisplay(v, Measure.length)));
                  },
                ),
                ),
              ],
            ),
          ],
        ),
        if (HomeAnswers.heightTooLow(drawn))
          FieldWarning(t.heightTooLowFor((drawn['floors'] as num).toInt(),
              units.round(HomeAnswers.minHeightFor(drawn)!, Measure.length))),
        // What the height is, with a picture (Gál Timea, 2026-12-05).
        _WallHeightNote(
          wallM: a.mainNeedsHeight ? null : (drawn['heightM'] as num?)?.toDouble(),
          riseM: () {
            final m = HomeModel.of(a);
            return m == null ? 0.0 : HomeScene.roofRiseM(m.outline, m.roof, m.pitchDeg);
          }(),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.rotate_right_rounded, size: 18, color: p.muted),
            const SizedBox(width: 6),
            Text('${t.newRotate}: ${rotation.round()}°', style: TextStyle(fontSize: 13.5, color: p.text)),
          ],
        ),
        Slider(
          value: rotation.clamp(-90, 90),
          min: -90,
          max: 90,
          divisions: 36,
          label: '${rotation.round()}°',
          onChanged: (v) => a.update((x) => x.setDrawnHomeRotation(v)),
        ),
        Wrap(
          spacing: 4,
          children: [
            // Up to three rectangles that join: a house with an extension or a garage.
            if (HomeAnswers.homeParts(drawn).length < HomeAnswers.maxHomeParts && !a.homeAddingPart)
              TextButton.icon(
                onPressed: () => a.update((x) => x.addHomePart()),
                icon: const Icon(Icons.add_box_outlined, size: 18),
                label: Text(t.homeAddPart),
              ),
            TextButton.icon(
              onPressed: () => a.update((x) => x.redrawHome()),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(t.gardenDrawAgain),
            ),
          ],
        ),
      ],
    ];
  }

  /// How big the new thing is: a size by comparison or in m², or drawn round on the map;
  /// for trees, how tall they are.
  List<Widget> _newSize(BuildContext context, HomeAnswers a) {
    final t = context.t;
    final p = context.palette;
    final kind = a.newKind!;
    final typical = HomeAnswers.typicalNewM2(kind);
    const sizes = [AreaSize.small, AreaSize.medium, AreaSize.large];
    final drawnArea = a.newOutlineDrawn && a.newOutline.length >= 3 ? a.newAreaM2 : null;
    return [
      if (kind == NewThingKind.tree || kind == NewThingKind.treeRow) ...[
        FieldLabel(t.newHeightQ),
        ChoiceChips<TreeHeight>(
          values: TreeHeight.values,
          label: (h) => switch (h) {
            TreeHeight.low => t.treeLowFor(context.units.round(5, Measure.length)),
            TreeHeight.medium => t.treeMediumFor(context.units.range(5, 10, Measure.length)),
            TreeHeight.tall => t.treeTallRangeFor(context.units.range(10, 20, Measure.length)),
            TreeHeight.veryTall => t.treeVeryTallFor(context.units.round(20, Measure.length)),
          },
          selected: a.newTreeHeight,
          onSelect: (h) => a.update((x) => x.newTreeHeight = h),
        ),
      ] else ...[
        FieldLabel(t.newSizeQ),
        ChoiceChips<AreaSize>(
          values: sizes,
          label: (v) => switch (v) {
            AreaSize.small => t.newSizeSmall,
            AreaSize.medium => t.newSizeMedium,
            _ => t.newSizeLarge,
          },
          sublabel: (v) => t.aboutM2For(context.units.round(typical[sizes.indexOf(v)].toDouble(), Measure.area)),
          selected: a.newSize,
          onSelect: (v) => a.update((x) => x.setNewSize(v)),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(t.exactSize, style: TextStyle(fontSize: 13, color: p.muted)),
            MeasureField(
              // A drawn area shows below, not here.
              value: drawnArea == null ? a.newAreaM2 : null,
              measure: Measure.area,
              width: 130,
              onChanged: (v) => a.update((x) => x.setNewArea(v)),
            ),
          ],
        ),
      ],
      // Or drawn on the map: press and drag from one corner to the opposite one, as often as
      // needed; "Done" keeps it. A single tree is only a point (Gál Timea, 2026-11-29).
      if (kind != NewThingKind.tree) ...[
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (!a.drawingNew)
            OutlinedButton.icon(
              onPressed: () => a.update((x) => x.startDrawing()),
              icon: Icon(kind == NewThingKind.treeRow ? Icons.timeline_rounded : Icons.crop_square_rounded, size: 18),
              label: Text(kind == NewThingKind.treeRow ? t.newDrawLine : t.newDraw),
            )
          else ...[
            FilledButton.icon(
              onPressed: a.newOutlineDrawn ? () => a.update((x) => x.endDrawing(keep: true)) : null,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(t.newDrawDone),
            ),
            TextButton(
              onPressed: () => a.update((x) => x.endDrawing(keep: false)),
              style: TextButton.styleFrom(foregroundColor: p.muted),
              child: Text(t.cancel),
            ),
          ],
        ],
      ),
      ],
      if (kind == NewThingKind.treeRow && a.newOutlineDrawn && a.newLineLengthM != null) ...[
        const SizedBox(height: 8),
        Text(t.newRowLengthFor(context.units.round(a.newLineLengthM!, Measure.length)),
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text)),
      ],
      if (drawnArea != null) ...[
        const SizedBox(height: 8),
        Text(t.newDrawAreaFor(context.units.round(drawnArea, Measure.area)),
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text)),
      ],
      if (a.newCrossesRoad) _Unsure(t.newRoadCrosses),
      if (a.newTooBig)
        _Unsure(switch (a.newKind) {
          NewThingKind.pool => t.newTooBigPool,
          NewThingKind.building => t.newTooBigBuilding,
          _ => t.newTooBigOther,
        }),
      AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        child: !_roadNotice(a)
            ? const SizedBox(width: double.infinity)
            : Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: p.errorBackground,
                  borderRadius: BorderRadius.zero,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.add_road_rounded, size: 18, color: p.error),
                    const SizedBox(width: 8),
                    Expanded(child: Text(t.newRoadPushed, style: TextStyle(fontSize: 13, color: p.text))),
                  ],
                ),
              ),
      ),
      // Turning the outline (drawn or the square of the size), for one that stands askew.
      if (a.newOutline.length >= 3) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.rotate_right_rounded, size: 18, color: p.muted),
            const SizedBox(width: 6),
            Text('${t.newRotate}: ${a.newRotation.round()}°', style: TextStyle(fontSize: 13.5, color: p.text)),
          ],
        ),
        Slider(
          value: a.newRotation.clamp(-90, 90),
          min: -90,
          max: 90,
          divisions: 36,
          label: '${a.newRotation.round()}°',
          onChanged: (v) => a.update((x) => x.setNewRotation(v)),
        ),
      ],
    ];
  }

  /// While the buildings and trees around load: a line saying so, and grey rows in their place.
  List<Widget> _aroundLoadingRows(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    return [
      FieldLabel(t.aroundTitle),
      Row(
        children: [
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.primary)),
          const SizedBox(width: 10),
          Expanded(child: Text(t.aroundLoading, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text))),
        ],
      ),
      for (var i = 0; i < 4; i++)
        _Pulse(
          delay: Duration(milliseconds: 150 * i),
          child: Container(
            margin: const EdgeInsets.only(top: 8),
            height: 50,
            decoration: BoxDecoration(
              color: p.fieldFill,
              border: Border.all(color: p.fieldBorder),
              borderRadius: BorderRadius.zero,
            ),
          ),
        ),
    ];
  }

  /// Show every building around, not only the first few.
  bool _allAround = false;

  /// The trees around, shown one by one (otherwise one line for all of them).
  bool _treesOpen = false;

  /// The buildings at the place and around it, each with its height: picked on the map or
  /// here, and corrected when it is not right.
  List<Widget> _around(BuildContext context, HomeAnswers a) {
    final t = context.t;
    final p = context.palette;
    const few = 5;
    final picked = a.aroundPicked;
    final pickedTree = a.around.any((b) => b['id'] == picked && b['kind'] == 'tree');
    // The buildings: the first few and the one picked. The trees: one group, opened on demand
    // (Gál Timea, 2026-11-29: one row per tree was too long a list).
    // Their drawn building has its own panel above: not listed a second time (Gál Timea, 2026-12-04).
    final buildingRows = <int>[
      for (var i = 0; i < a.around.length; i++)
        if (a.around[i]['kind'] != 'tree' && a.around[i]['id'] != HomeAnswers.drawnHomeId) i,
    ];
    final treeRows = <int>[
      for (var i = 0; i < a.around.length; i++)
        if (a.around[i]['kind'] == 'tree') i,
    ];
    final shownBuildings = [
      for (var k = 0; k < buildingRows.length; k++)
        if (_allAround || k < few || a.around[buildingRows[k]]['id'] == picked) buildingRows[k],
    ];
    final treesOpen = _treesOpen || pickedTree;
    final treeHeights = [for (final i in treeRows) (a.around[i]['heightM'] as num).toDouble()]..sort();

    Widget row(int i) {
          final b = a.around[i];
          final id = b['id'] as String;
          final sel = id == picked;
          final from = b['from'] as String?;
          final number = a.aroundNumbers[id];
          final tree = b['kind'] == 'tree';
          final gone = b['gone'] == true;
          return Opacity(
            opacity: gone ? 0.6 : 1,
            child: InkWell(
            onTap: () => a.update((x) {
              x.aroundPicked = id;
            }),
            // No boxes: a line under each; their own building and the one picked framed, square corners
            // (Gál Timea, 2026-12-16).
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: sel || b['main'] == true ? p.selected : null,
                border: sel || b['main'] == true
                    ? Border.all(color: p.primary, width: sel ? 1.5 : 1)
                    : Border(bottom: BorderSide(color: p.border)),
              ),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  Icon(tree ? Icons.park_rounded : b['main'] == true ? Icons.home_rounded : Icons.domain_rounded,
                      size: 20, color: tree ? p.green : p.primary),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 150,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            tree
                                ? t.aroundTreeFor(number ?? 0)
                                : number == null
                                    ? t.aroundHouse
                                    : t.aroundBuildingFor(number),
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
                        Text(
                          [
                            if (!tree) context.units.round((b['areaM2'] as num).toDouble(), Measure.area),
                            if (from != 'person')
                              switch (from) {
                                'map' => t.heightFromMap,
                                'satellite' => t.heightFromSatellite,
                                _ => t.heightSuggested,
                              },
                          ].join(' · '),
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                    ],
                  ),
                  // Levels (rows of windows) × 3 m, or the height itself; not for one gone. Wraps onto a
                  // second line where the labels are long or the screen is narrow (it overflowed by 5 px);
                  // each label stays with its field.
                  if (!gone)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: 6,
                    children: [
                  if (!tree) Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(t.floorsLabel, style: TextStyle(fontSize: 12, color: p.muted)),
                  const SizedBox(width: 6),
                  NumberField(
                    value: (b['floors'] as num?)?.toDouble(),
                    width: 70,
                    missing: b['main'] == true && a.mainNeedsFloors,
                    onChanged: (v) {
                      // Emptied: no floors (needed only for their own building).
                      if (v == null) return a.update((x) => x.setAroundFloors(id, null));
                      final n = v.round();
                      if (n < 1 || n > 200) return;
                      a.update((x) {
                        x.setAroundFloors(id, n);
                        x.aroundPicked = id;
                      });
                    },
                  ),
                    ]),
                  ),
                  // Their own building: the walls' height, the roof apart (Gál Timea, 2026-12-05).
                  Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(b['main'] == true && !tree ? t.wallHeightLabel : t.heightLabel, style: TextStyle(fontSize: 12, color: p.muted)),
                  const SizedBox(width: 8),
                  Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onFocusChange: (on) => a.update((x) {
                      if (on) {
                        x.heightGuideFor = id;
                      } else if (x.heightGuideFor == id) {
                        x.heightGuideFor = null;
                      }
                    }),
                    child: MeasureField(
                    // Their own building from the map: the walls, the map's height less the roof.
                    value: b['heightEmpty'] == true
                        ? null
                        : b['main'] == true && (from == 'map' || from == 'satellite')
                            ? HomeModel.of(a)?.heightM
                            : (b['heightM'] as num?)?.toDouble(),
                    measure: Measure.length,
                    width: 110,
                    // A height is needed for each one around too (shade): emptied, it is outlined in red.
                    missing: b['heightEmpty'] == true ||
                        (b['main'] == true && a.mainNeedsHeight) ||
                        (!tree && HomeAnswers.heightTooLow(b)),
                    // An emptied field keeps the height counted until a new one is typed, but
                    // "Next" waits for it (Gál Timea, 2026-12-04).
                    onChanged: (v) {
                      if (v == null) return a.update((x) => x.setAroundHeightEmpty(id));
                      a.update((x) {
                        x.setAroundHeight(id, v);
                        x.aroundPicked = id;
                      });
                    },
                  ),
                  ),
                  ]),
                    ],
                  ),
                  // Their own building: what the height is, with a picture (Gál Timea, 2026-12-05).
                  if (b['main'] == true && !tree && !gone)
                    SizedBox(
                      width: double.infinity,
                      child: _WallHeightNote(
                        wallM: HomeModel.of(a)?.heightM,
                        mapM: from == 'map' || from == 'satellite' ? (b['heightM'] as num?)?.toDouble() : null,
                        riseM: () {
                          final m = HomeModel.of(a);
                          return m == null ? 0.0 : HomeScene.roofRiseM(m.outline, m.roof, m.pitchDeg);
                        }(),
                      ),
                    ),
                  // More floors than its height holds: says the least height.
                  if (!tree && !gone && HomeAnswers.heightTooLow(b))
                    SizedBox(
                      width: double.infinity,
                      child: FieldWarning(t.heightTooLowFor((b['floors'] as num).toInt(),
                          context.units.round(HomeAnswers.minHeightFor(b)!, Measure.length))),
                    ),
                  // Pulled down or cut since the map was made (Gál Timea, 2026-11-30): it shades
                  // nothing any more. Not for their own building.
                  if (b['main'] != true)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: FilterChip(
                        label: Text(tree ? t.aroundGoneTree : t.aroundGoneBuilding),
                        avatar: Icon(tree ? Icons.content_cut_rounded : Icons.delete_outline_rounded, size: 16),
                        showCheckmark: false,
                        selected: gone,
                        onSelected: (v) => a.update((x) {
                          x.setAroundGone(id, v);
                          x.aroundPicked = id;
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ),
          );
    }

    return [
      FieldLabel(t.aroundTitle),
      Text(t.aroundHint, style: TextStyle(fontSize: 13, color: p.muted)),
      const SizedBox(height: 4),
      Text(t.aroundFloorsHint, style: TextStyle(fontSize: 13, color: p.muted)),
      // Until the person has given every height, say plainly that ours are estimates.
      if (a.around.any((b) => b['from'] != 'person'))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: p.sunDeep),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t.aroundEstimate,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.text)),
              ),
            ],
          ),
        ),
      const SizedBox(height: 6),
      // Their building as they drew it, when the map does not have it.
      ..._homeDrawn(context, a),
      for (final i in shownBuildings) row(i),
      if (shownBuildings.length < buildingRows.length)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _allAround = true),
            child: Text(t.showAllForCount(buildingRows.length)),
          ),
        ),
      if (treeRows.isNotEmpty) ...[
        const SizedBox(height: 6),
        InkWell(
          onTap: () => setState(() => _treesOpen = !treesOpen),
          borderRadius: BorderRadius.zero,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: p.fieldFill,
              border: Border.all(color: treesOpen ? p.primary : p.fieldBorder),
              borderRadius: BorderRadius.zero,
            ),
            child: Row(
              children: [
                Icon(Icons.park_rounded, size: 20, color: p.green),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: t.aroundTreesFor(treeRows.length),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text)),
                      TextSpan(
                          text: '  ·  ${treeHeights.first == treeHeights.last ? context.units.round(treeHeights.first, Measure.length) : context.units.range(treeHeights.first, treeHeights.last, Measure.length)}',
                          style: TextStyle(fontSize: 12.5, color: p.muted)),
                    ]),
                  ),
                ),
                Icon(treesOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: p.muted),
              ],
            ),
          ),
        ),
        if (treesOpen)
          Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Column(children: [for (final i in treeRows) row(i)]),
          ),
      ],
    ];
  }

  /// One thing marked: its number, what it is and how big or tall, with "Change" and "Remove".
  Widget _thingRow(BuildContext context, HomeAnswers a, int i) {
    final t = context.t;
    final p = context.palette;
    final j = i == a.editing ? null : a.things[i];
    final kind = j == null
        ? a.newKind
        : (j['newKind'] == 'trees' ? NewThingKind.tree : NewThingKind.values.where((k) => k.name == j['newKind']).firstOrNull);
    final complete = j == null ? a.editingComplete : HomeAnswers.thingComplete(j);
    final current = i == a.editing;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: current ? p.selected : p.fieldFill,
        border: Border.all(color: current ? p.primary : p.fieldBorder),
        borderRadius: BorderRadius.zero,
      ),
      child: Row(
        children: [
          Icon(
            switch (kind) {
              NewThingKind.tree => Icons.park_outlined,
              NewThingKind.treeRow => Icons.forest_outlined,
              NewThingKind.building => Icons.home_work_outlined,
              NewThingKind.pool => Icons.pool_outlined,
              _ => Icons.place_outlined,
            },
            size: 20,
            color: complete ? p.primary : p.muted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${i + 1}. ${kind == null ? '…' : _kindLabel(t, kind)}',
                style: TextStyle(fontSize: 14, fontWeight: current ? FontWeight.w700 : FontWeight.w500, color: p.text)),
          ),
          if (!current)
            IconButton(
              tooltip: t.newEdit,
              onPressed: () => a.update((x) => x.editThing(i)),
              icon: Icon(Icons.edit_outlined, size: 20, color: p.muted),
            ),
          IconButton(
            tooltip: t.newRemove,
            onPressed: () => a.update((x) => x.removeThing(i)),
            icon: Icon(Icons.delete_outline_rounded, size: 20, color: p.muted),
          ),
        ],
      ),
    );
  }

  static String _kindLabel(AppStrings t, NewThingKind k) => switch (k) {
        NewThingKind.building => t.newBuilding,
        NewThingKind.pool => t.newPool,
        NewThingKind.tree => t.newTree,
        NewThingKind.treeRow => t.newTreeRow,
        NewThingKind.other => t.newOther,
      };
}

/// One answer to "Is the pin in the right place?": what is wrong, and what pressing it does. Framed on a
/// phone; on a laptop a line, with an arrow, as pressing it leads on (Gál Timea, 2026-12-28).
class _PinAnswer extends StatelessWidget {
  const _PinAnswer({
    required this.title,
    required this.detail,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.soon = false,
  });

  final String title;
  final String detail;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  /// Not offered yet: greyed out with "coming soon", and it cannot be pressed.
  final bool soon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = MediaQuery.sizeOf(context).width < 700;
    final text = soon ? p.muted : p.text;
    final row = Row(
      crossAxisAlignment: phone ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Icon(icon, size: phone ? 18 : 25, color: soon ? p.muted : p.primary),
        SizedBox(width: phone ? 8 : 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(title,
                        style: TextStyle(fontSize: phone ? 14 : 16.5, fontWeight: FontWeight.w600, color: text)),
                  ),
                  // On a phone next to the title only, so the line under it keeps its full width.
                  if (soon && phone) SoonBadge(context.t.comingSoon),
                ],
              ),
              SizedBox(height: phone ? 2 : 3),
              Text(detail, style: TextStyle(fontSize: phone ? 13 : 13.5, color: p.muted)),
            ],
          ),
        ),
        if (!phone) ...[
          const SizedBox(width: 12),
          if (soon) SoonBadge(context.t.comingSoon) else Icon(Icons.chevron_right_rounded, size: 24, color: p.primary),
        ],
      ],
    );
    return Semantics(
      button: true,
      enabled: !soon,
      selected: selected,
      child: InkWell(
        onTap: soon ? null : onTap,
        child: phone
            ? Container(
                // The line is as wide as the padding gives: the text does not move when it is chosen.
                padding: EdgeInsets.symmetric(horizontal: selected ? 11 : 12, vertical: selected ? 6 : 7),
                decoration: BoxDecoration(
                  color: selected ? p.selected : null,
                  border: Border.all(color: selected ? p.primary : p.border, width: selected ? 2 : 1),
                ),
                child: row,
              )
            : Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
                decoration: BoxDecoration(
                  color: selected ? p.selected : null,
                  border: Border(bottom: BorderSide(color: p.border)),
                ),
                child: row,
              ),
      ),
    );
  }
}

/// The height asked for one's own building: to where the roof starts, the roof apart; a small
/// picture shows it in green and the whole height (what a map gives) in grey (Gál Timea, 2026-12-05).
class _WallHeightNote extends StatelessWidget {
  const _WallHeightNote({required this.wallM, required this.riseM, this.mapM});

  final double? wallM;
  final double riseM;

  /// The height the map gave, when it came from there.
  final double? mapM;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final u = context.units;
    final wall = wallM;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            height: 100,
            child: CustomPaint(
              painter: _WallHeightPainter(
                wall: wall == null ? '?' : u.round(wall, Measure.length),
                total: wall == null ? '' : u.round(mapM ?? wall + riseM, Measure.length),
                green: p.green,
                line: p.muted,
                fill: p.fieldFill,
                window: p.selected,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.wallHeightHint, style: TextStyle(fontSize: 12.5, color: p.muted)),
                const SizedBox(height: 4),
                Text(t.floorsUnderRoofHint, style: TextStyle(fontSize: 12.5, color: p.muted)),
                const SizedBox(height: 4),
                Text(t.wallHeightLegend, style: TextStyle(fontSize: 11.5, color: p.muted)),
                if (mapM case final m?) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: const BoxDecoration(color: Color(0x33F5B400)),
                    child: Text(t.wallHeightMapNoteFor(u.round(m, Measure.length)), style: TextStyle(fontSize: 12.5, color: p.text)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WallHeightPainter extends CustomPainter {
  _WallHeightPainter({required this.wall, required this.total, required this.green, required this.line, required this.fill, required this.window});

  final String wall, total;
  final Color green, line, fill, window;

  @override
  void paint(Canvas canvas, Size s) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = line;
    final ground = s.height - 8;
    final eaves = s.height * 0.45, ridge = s.height * 0.12;
    final l = s.width * 0.38, r = s.width * 0.66;
    // Ground, walls, roof and two rows of windows.
    canvas.drawLine(Offset(4, ground), Offset(s.width - 4, ground), stroke);
    final walls = Rect.fromLTRB(l, eaves, r, ground);
    canvas.drawRect(walls, Paint()..color = fill);
    canvas.drawRect(walls, stroke);
    final roof = Path()
      ..moveTo(l - 6, eaves)
      ..lineTo((l + r) / 2, ridge)
      ..lineTo(r + 6, eaves)
      ..close();
    canvas.drawPath(roof, Paint()..color = fill);
    canvas.drawPath(roof, stroke);
    for (final y in [eaves + 8, eaves + (ground - eaves) / 2 + 2]) {
      for (final x in [l + 8, r - 20]) {
        canvas.drawRect(Rect.fromLTWH(x, y, 12, 10), Paint()..color = window);
      }
    }
    // Green: ground to the eaves (asked). Grey dashed: ground to the ridge (the map).
    final g = Paint()
      ..color = green
      ..strokeWidth = 2.2;
    final gx = l - 12;
    canvas.drawLine(Offset(gx, ground), Offset(gx, eaves + 4), g);
    canvas.drawPath(
        Path()
          ..moveTo(gx, eaves)
          ..lineTo(gx - 4, eaves + 7)
          ..lineTo(gx + 4, eaves + 7)
          ..close(),
        Paint()..color = green);
    final dx = r + 12;
    for (var y = ground; y > ridge; y -= 6) {
      canvas.drawLine(Offset(dx, y), Offset(dx, math.max(ridge, y - 3)), stroke);
    }
    canvas.drawLine(Offset(dx - 4, ridge), Offset(dx + 4, ridge), stroke);
    void label(String text, Offset at, Color c, {bool right = false}) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: TextStyle(fontSize: 10, color: c, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, right ? at : at - Offset(tp.width, 0));
    }

    label(wall, Offset(gx - 3, (ground + eaves) / 2 - 6), green);
    if (total.isNotEmpty) label(total, Offset(dx + 3, (ground + ridge) / 2 - 6), line, right: true);
  }

  @override
  bool shouldRepaint(_WallHeightPainter old) => old.wall != wall || old.total != total || old.green != green;
}

String _zoneLabel(AppStrings t, Zone z) => switch (z) {
      Zone.roofFront => t.zoneRoofFront,
      Zone.roofBack => t.zoneRoofBack,
      Zone.roofLeft => t.zoneRoofLeft,
      Zone.roofRight => t.zoneRoofRight,
      Zone.roofWhole => t.zoneRoofWhole,
      Zone.frontYard => t.zoneFrontYard,
      Zone.backYard => t.zoneBackYard,
      Zone.sideLeft => t.zoneSideLeft,
      Zone.sideRight => t.zoneSideRight,
      Zone.flatWall => t.zoneFlatWall,
      Zone.flatBalcony => t.zoneFlatBalcony,
    };

/// A point of the 3D house: x along the street, y from the back (0) to the front (8),
/// z up. Metres, roughly: a 10 × 8 m house on its plot.
class _P3 {
  const _P3(this.x, this.y, [this.z = 0]);

  final double x;
  final double y;
  final double z;

  _P3 lerp(_P3 o, double t) => _P3(x + (o.x - x) * t, y + (o.y - y) * t, z + (o.z - z) * t);
}

/// One face of the drawing: its corners, the zone it marks (null for walls and the
/// street), and whether it lies on the ground.
class _Face {
  const _Face(this.points, {this.zone, this.ground = false, this.street = false});

  final List<_P3> points;
  final Zone? zone;
  final bool ground;
  final bool street;
}

const _wallH = 3.0;
const _ridgeH = 6.0;
const _centre = _P3(5, 4, _wallH / 2);

/// How far the eaves reach out past the walls.
const _overhang = 0.45;

/// The plot under the house and the street, drawn as a slab this thick.
const _slab = 0.7;
const _plotWest = -4.0, _plotEast = 14.0, _plotBack = -6.0, _plotFront = 17.0, _streetEdge = 14.0;

List<_Face> _houseFaces(RoofShape shape) {
  final eave = shape == RoofShape.flat ? _wallH + 0.3 : _wallH;
  _P3 p(double x, double y, [double z = 0]) => _P3(x, y, z);
  const o = _overhang;
  // The eaves drop with the slope as they reach out.
  const oz = _wallH - o * 0.75;
  return [
    _Face([p(-4, 14), p(14, 14), p(14, 17), p(-4, 17)], ground: true, street: true),
    _Face([p(-4, 8), p(14, 8), p(14, 14), p(-4, 14)], zone: Zone.frontYard, ground: true),
    _Face([p(-4, -6), p(14, -6), p(14, 0), p(-4, 0)], zone: Zone.backYard, ground: true),
    _Face([p(-4, 0), p(0, 0), p(0, 8), p(-4, 8)], zone: Zone.sideLeft, ground: true),
    _Face([p(10, 0), p(14, 0), p(14, 8), p(10, 8)], zone: Zone.sideRight, ground: true),
    // Walls.
    _Face([p(0, 8), p(10, 8), p(10, 8, eave), p(0, 8, eave)]),
    _Face([p(0, 0), p(10, 0), p(10, 0, eave), p(0, 0, eave)]),
    _Face([p(0, 0), p(0, 8), p(0, 8, eave), p(0, 0, eave)]),
    _Face([p(10, 0), p(10, 8), p(10, 8, eave), p(10, 0, eave)]),
    ...switch (shape) {
      RoofShape.gable || RoofShape.gambrel => [
          _Face([p(0, 0, _wallH), p(0, 8, _wallH), p(0, 4, _ridgeH)]),
          _Face([p(10, 0, _wallH), p(10, 8, _wallH), p(10, 4, _ridgeH)]),
          _Face([p(-o, 8 + o, oz), p(10 + o, 8 + o, oz), p(10 + o, 4, _ridgeH), p(-o, 4, _ridgeH)], zone: Zone.roofFront),
          _Face([p(-o, -o, oz), p(10 + o, -o, oz), p(10 + o, 4, _ridgeH), p(-o, 4, _ridgeH)], zone: Zone.roofBack),
        ],
      // The sketch shows a gambrel roof as a gable one, a Dutch gable as a hipped one: the parts
      // that can be kept free are the same.
      RoofShape.hip || RoofShape.dutchGable => [
          _Face([p(-o, 8 + o, oz), p(10 + o, 8 + o, oz), p(6.5, 4, _ridgeH), p(3.5, 4, _ridgeH)], zone: Zone.roofFront),
          _Face([p(-o, -o, oz), p(10 + o, -o, oz), p(6.5, 4, _ridgeH), p(3.5, 4, _ridgeH)], zone: Zone.roofBack),
          _Face([p(-o, -o, oz), p(-o, 8 + o, oz), p(3.5, 4, _ridgeH)], zone: Zone.roofLeft),
          _Face([p(10 + o, -o, oz), p(10 + o, 8 + o, oz), p(6.5, 4, _ridgeH)], zone: Zone.roofRight),
        ],
      RoofShape.flat => [
          _Face([p(0, 0, eave), p(10, 0, eave), p(10, 8, eave), p(0, 8, eave)], zone: Zone.roofWhole),
        ],
    },
  ];
}

/// The house turned by [quarter] quarter turns around its middle, then drawn in isometric
/// view: faces turned away from the viewer are left out, so no depth sorting is needed.
class _Projection {
  _Projection(this.size, this.quarter) : scale = size.width / 36;

  final Size size;
  final int quarter;
  final double scale;

  _P3 turn(_P3 p) {
    final a = quarter * math.pi / 2;
    final x = p.x - _centre.x;
    final y = p.y - _centre.y;
    return _P3(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a), p.z);
  }

  Offset project(_P3 p) {
    final r = turn(p);
    return Offset(size.width / 2 + (r.x - r.y) * 0.866 * scale, size.height * 0.54 + (r.x + r.y) * 0.5 * scale - r.z * scale);
  }

  List<Offset> corners(List<_P3> points) => [for (final p in points) project(p)];

  Path polygon(List<_P3> points) => Path()..addPolygon(corners(points), true);

  Path path(_Face f) => polygon(f.points);

  /// The face's unit normal after turning, pointing away from the middle of the house.
  List<double> normal(_Face f) {
    final r = [for (final p in f.points) turn(p)];
    final u = [r[1].x - r[0].x, r[1].y - r[0].y, r[1].z - r[0].z];
    final v = [r[2].x - r[0].x, r[2].y - r[0].y, r[2].z - r[0].z];
    var n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    final c = [
      r.map((p) => p.x).reduce((a, b) => a + b) / r.length,
      r.map((p) => p.y).reduce((a, b) => a + b) / r.length,
      r.map((p) => p.z).reduce((a, b) => a + b) / r.length - _centre.z,
    ];
    if (n[0] * c[0] + n[1] * c[1] + n[2] * c[2] < 0) n = [-n[0], -n[1], -n[2]];
    final length = math.sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]);
    return [n[0] / length, n[1] / length, n[2] / length];
  }

  /// Whether the face points towards the viewer (up, and towards +x +y after turning).
  bool facesViewer(_Face f) {
    if (f.ground) return true;
    final n = normal(f);
    return n[0] + n[1] + n[2] > 1e-6;
  }

  /// The faces in drawing order: the ground first, then the walls, then the roof.
  List<_Face> visible(List<_Face> faces) => [
        ...faces.where((f) => f.ground),
        ...faces.where((f) => !f.ground && f.zone == null && facesViewer(f)),
        ...faces.where((f) => !f.ground && f.zone != null && facesViewer(f)),
      ];
}

/// The house and its plot in 3D: the roof's sides and the parts of the yard can be tapped
/// to keep them free, and the arrows turn the house to reach the sides behind it.
///
/// The plot is drawn here; the house itself is a picture rendered for each roof shape and
/// quarter turn (assets/house/), in the same projection, with the marks drawn over it.
class _House3D extends StatefulWidget {
  const _House3D({
    required this.shape,
    required this.selected,
    required this.missing,
    required this.onToggle,
    this.yard = true,
  });

  final RoofShape shape;
  final Set<Zone> selected;
  final Set<Zone> missing;
  final ValueChanged<Zone> onToggle;

  /// False when the place has no yard: only the house and the street are drawn.
  final bool yard;

  @override
  State<_House3D> createState() => _House3DState();
}

/// The pictures of the sketch: a gambrel roof drawn as a gable one, a Dutch gable as a hipped one.
String _houseAsset(RoofShape shape, int quarter) => 'assets/house/${switch (shape) {
      RoofShape.gambrel => RoofShape.gable,
      RoofShape.dutchGable => RoofShape.hip,
      _ => shape,
    }.name}_$quarter.png';

class _House3DState extends State<_House3D> {
  int _quarter = 0;
  bool _cached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // All turns of all shapes, so turning or changing the shape never flickers.
    if (_cached) return;
    _cached = true;
    for (final shape in RoofShape.values) {
      for (var q = 0; q < 4; q++) {
        precacheImage(AssetImage(_houseAsset(shape, q)), context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final faces = [
      for (final f in _houseFaces(widget.shape))
        if (widget.yard || !groundZones.contains(f.zone)) f,
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth, 440.0);
        final size = Size(width, width * 0.78);
        final projection = _Projection(size, _quarter);
        final shown = projection.visible(faces);
        final hidden = faces.any((f) => f.zone != null && !f.ground && !projection.facesViewer(f));
        _HousePainter painter(bool top) => _HousePainter(
              projection: projection,
              faces: shown,
              selected: {...widget.selected},
              missing: {...widget.missing},
              yard: widget.yard,
              labels: {
                null: t.dirFront,
                Zone.frontYard: t.zoneFrontYard,
                Zone.backYard: t.zoneBackYard,
              },
              scene: dark ? _Scene.night : _Scene.day,
              top: top,
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: SizedBox(
                width: width,
                child: Stack(
                  children: [
                    GestureDetector(
                      onTapUp: (d) {
                        // The top-most face under the finger: roof before walls before ground.
                        for (final f in shown.reversed) {
                          if (projection.path(f).contains(d.localPosition)) {
                            if (f.zone != null) widget.onToggle(f.zone!);
                            return;
                          }
                        }
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: SizedBox.fromSize(
                          size: size,
                          child: Stack(
                            children: [
                              Positioned.fill(child: CustomPaint(painter: painter(false))),
                              Positioned.fill(
                                child: Image.asset(
                                  _houseAsset(widget.shape, _quarter),
                                  fit: BoxFit.fill,
                                  gaplessPlayback: true,
                                  filterQuality: FilterQuality.medium,
                                  // A touch dimmer at night, so the house does not glare.
                                  color: dark ? const Color(0x1F0E131B) : null,
                                  colorBlendMode: dark ? BlendMode.srcATop : null,
                                ),
                              ),
                              Positioned.fill(child: CustomPaint(painter: painter(true))),
                            ],
                          ),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 4,
                      end: 4,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: t.rotateLeft,
                            onPressed: () => setState(() => _quarter = (_quarter + 3) % 4),
                            icon: const Icon(Icons.rotate_left_rounded),
                          ),
                          IconButton(
                            tooltip: t.rotateRight,
                            onPressed: () => setState(() => _quarter = (_quarter + 1) % 4),
                            icon: const Icon(Icons.rotate_right_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (hidden)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.threesixty_rounded, size: 16, color: p.primary)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(t.roofHidden, style: TextStyle(fontSize: 12.5, color: p.text))),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The colours of the plot, in light and dark mode: soft and pale, without outlines.
class _Scene {
  const _Scene({
    required this.skyInner,
    required this.skyOuter,
    required this.slabTop,
    required this.slabLit,
    required this.slabShade,
    required this.grass,
    required this.grassSide,
    required this.street,
    required this.lane,
    required this.path,
    required this.plotShadow,
    required this.mark,
    required this.missing,
    required this.missingFill,
    required this.label,
    required this.labelText,
    required this.labelShadow,
    required this.divider,
    required this.dark,
  });

  final Color skyInner;
  final Color skyOuter;
  final Color slabTop;
  final Color slabLit;
  final Color slabShade;
  final Color grass;
  final Color grassSide;
  final Color street;
  final Color lane;
  final Color path;
  final Color plotShadow;
  final Color mark;
  final Color missing;
  final Color missingFill;
  final Color label;
  final Color labelText;
  final Color labelShadow;
  final Color divider;
  final bool dark;

  static const day = _Scene(
    skyInner: Color(0xFFE3F3FB),
    skyOuter: Color(0xFFBFE3F3),
    slabTop: Color(0xFFF1F3F9),
    slabLit: Color(0xFFDFE3EE),
    slabShade: Color(0xFFCDD3E3),
    grass: Color(0xFFE2F1EA),
    grassSide: Color(0xFFDCEEE5),
    street: Color(0xFFE5E8F0),
    lane: Color(0xF2FFFFFF),
    path: Color(0xFFF6F4F0),
    plotShadow: Color(0x38285A8C),
    mark: Color(0xFFEE7A62),
    missing: Color(0x597882A0),
    missingFill: Color(0xFFE9EBF1),
    label: Color(0xEBFFFFFF),
    labelText: Color(0xFF56607A),
    labelShadow: Color(0x2E3C5082),
    divider: Color(0xF2FFFFFF),
    dark: false,
  );

  static const night = _Scene(
    skyInner: Color(0xFF1B2740),
    skyOuter: Color(0xFF0F1726),
    slabTop: Color(0xFF27324A),
    slabLit: Color(0xFF1E283C),
    slabShade: Color(0xFF182133),
    grass: Color(0xFF263F3D),
    grassSide: Color(0xFF24403C),
    street: Color(0xFF2F394F),
    lane: Color(0x59FFFFFF),
    path: Color(0xFF3A4560),
    plotShadow: Color(0x8C000000),
    mark: Color(0xFFF08C78),
    missing: Color(0x38FFFFFF),
    missingFill: Color(0xFF2B3346),
    label: Color(0xE01E283C),
    labelText: Color(0xFFD5DBE8),
    labelShadow: Color(0x66000000),
    divider: Color(0x1AFFFFFF),
    dark: true,
  );
}

/// Lighter towards white for k > 0, darker towards black for k < 0.
Color _shade(Color c, double k) => k >= 0
    ? Color.lerp(c, const Color(0xFFFFFFFF), k.clamp(0.0, 1.0).toDouble())!
    : Color.lerp(c, const Color(0xFF000000), (-k).clamp(0.0, 1.0).toDouble())!;

/// Paints the plot under the house picture ([top] false), or the roof's marks and the
/// names over it ([top] true).
class _HousePainter extends CustomPainter {
  _HousePainter({
    required this.projection,
    required this.faces,
    required this.selected,
    required this.missing,
    required this.yard,
    required this.labels,
    required this.scene,
    required this.top,
  });

  final _Projection projection;
  final List<_Face> faces;
  final Set<Zone> selected;
  final Set<Zone> missing;
  final bool yard;

  /// The names written on the ground; null is the street.
  final Map<Zone?, String> labels;
  final _Scene scene;
  final bool top;

  _Projection get pr => projection;

  static Paint _fill(Color c) => Paint()..color = c;

  static Path _poly(List<Offset> corners) => Path()..addPolygon(corners, true);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 424; // blur and line widths follow the drawing's size
    final sky = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(18 * k));
    canvas.save();
    canvas.clipRRect(sky);
    if (top) {
      _paintTop(canvas, size, k);
    } else {
      _paintPlot(canvas, size, sky, k);
    }
    canvas.restore();
  }

  void _paintPlot(Canvas canvas, Size size, RRect sky, double k) {
    final s = scene;
    // A soft sky behind everything.
    canvas.drawRRect(
      sky,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.1, -0.3),
          radius: 0.95,
          colors: [s.skyInner, s.skyOuter],
        ).createShader(Offset.zero & size),
    );

    // The plot as a slab (only the street when there is no yard): its shadow, then its sides.
    final back = yard ? _plotBack : _streetEdge;
    final base = pr.corners([
      for (final (x, y) in [(_plotWest, back), (_plotEast, back), (_plotEast, _plotFront), (_plotWest, _plotFront)]) _P3(x, y, -_slab - 1),
    ]);
    canvas.drawPath(
      _poly([for (final o in base) o + Offset(0, 6 * k)]),
      _fill(s.plotShadow)..maskFilter = MaskFilter.blur(BlurStyle.normal, 14 * k),
    );
    final middle = pr.turn(_P3((_plotWest + _plotEast) / 2, (back + _plotFront) / 2));
    for (final (a, b) in [
      (const _P3(_plotWest, _plotFront), const _P3(_plotEast, _plotFront)),
      (_P3(_plotWest, back), _P3(_plotEast, back)),
      (_P3(_plotWest, back), const _P3(_plotWest, _plotFront)),
      (_P3(_plotEast, back), const _P3(_plotEast, _plotFront)),
    ]) {
      final ra = pr.turn(a), rb = pr.turn(b);
      final dx = (ra.x + rb.x) / 2 - middle.x, dy = (ra.y + rb.y) / 2 - middle.y;
      if (dx + dy <= 0) continue;
      final side = pr.corners([a, b, _P3(b.x, b.y, -_slab), _P3(a.x, a.y, -_slab)]);
      final c = dx < dy ? s.slabLit : s.slabShade;
      final ys = side.map((o) => o.dy);
      canvas.drawPath(
        _poly(side),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [c, _shade(c, s.dark ? -0.15 : -0.06)],
          ).createShader(Rect.fromLTRB(0, ys.reduce(math.min), 1, ys.reduce(math.max))),
      );
    }
    canvas.drawPath(pr.polygon([_P3(_plotWest, back), _P3(_plotEast, back), const _P3(_plotEast, _plotFront), const _P3(_plotWest, _plotFront)]), _fill(s.slabTop));

    // The ground: grass, the street with its lane, the path to the door, and the marks.
    final ground = faces.where((f) => f.ground).toList();
    for (final f in ground) {
      final path = pr.path(f);
      final side = f.zone == Zone.sideLeft || f.zone == Zone.sideRight;
      canvas.drawPath(path, _fill(f.street ? s.street : side ? s.grassSide : s.grass));
      if (f.zone == Zone.frontYard) {
        canvas.drawPath(pr.polygon(const [_P3(4.4, 8), _P3(5.6, 8), _P3(5.6, 14), _P3(4.4, 14)]), _fill(s.path));
      }
      if (f.zone != null && missing.contains(f.zone)) _hatch(canvas, path);
      if (f.zone != null && selected.contains(f.zone)) _mark(canvas, path, k);
    }
    final divider = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.5 * k
      ..color = s.divider;
    for (final f in ground) {
      canvas.drawPath(pr.path(f), divider);
    }
    _dashes(canvas, pr.project(const _P3(-3.4, 15.5)), pr.project(const _P3(13.4, 15.5)), k);
  }

  void _paintTop(Canvas canvas, Size size, double k) {
    final s = scene;
    // The roof's sides that are kept free or are not there, over the picture.
    for (final f in faces.where((f) => !f.ground && f.zone != null)) {
      final path = pr.path(f);
      if (missing.contains(f.zone)) _hatch(canvas, path);
      if (selected.contains(f.zone)) _mark(canvas, path, k);
    }

    // The names, where each part lies farthest from the house on screen.
    final house = pr.project(const _P3(5, 4, 3));
    for (final f in faces.where((f) => f.ground)) {
      if (!f.street && f.zone == null) continue;
      final name = labels[f.street ? null : f.zone];
      if (name == null) continue;
      final m = _P3(
        f.points.map((p) => p.x).reduce((a, b) => a + b) / f.points.length,
        f.points.map((p) => p.y).reduce((a, b) => a + b) / f.points.length,
      );
      final spots = [pr.project(m), for (final p in f.points) pr.project(p.lerp(m, 0.45))];
      final at = spots.reduce((a, b) => (b - house).distance > (a - house).distance ? b : a);
      final tp = TextPainter(
        text: TextSpan(text: name, style: TextStyle(fontSize: 10.5, color: s.labelText, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: size.width / 3);
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: at, width: tp.width + 16, height: tp.height + 6),
        const Radius.circular(11),
      );
      canvas.drawRRect(pill.shift(Offset(0, 2 * k)), _fill(s.labelShadow)..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * k));
      canvas.drawRRect(pill, _fill(s.label));
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    }
  }

  /// A part kept free: soft red with light stripes and a soft red edge inside it.
  void _mark(Canvas canvas, Path path, double k) {
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(path, _fill(scene.mark.withValues(alpha: 0.42)));
    _stripes(canvas, path.getBounds(), 11 * k, Paint()
      ..strokeWidth = 2.5 * k
      ..color = const Color(0x59FFFFFF));
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3 * k
      ..color = scene.mark.withValues(alpha: 0.7));
    canvas.restore();
  }

  /// A part that is not there: pale grey, crossed with thin lines.
  void _hatch(Canvas canvas, Path path) {
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(path, _fill(scene.missingFill));
    _stripes(canvas, path.getBounds(), 8, Paint()
      ..strokeWidth = 1
      ..color = scene.missing);
    canvas.restore();
  }

  static void _stripes(Canvas canvas, Rect b, double gap, Paint paint) {
    for (var x = b.left - b.height; x < b.right; x += gap) {
      canvas.drawLine(Offset(x, b.bottom), Offset(x + b.height, b.top), paint);
    }
  }

  /// The street's dashed middle line.
  void _dashes(Canvas canvas, Offset from, Offset to, double k) {
    final paint = Paint()
      ..strokeWidth = 1.6 * k
      ..strokeCap = StrokeCap.round
      ..color = scene.lane;
    final d = to - from;
    final length = d.distance;
    final step = d / length;
    for (var t = 0.0; t < length; t += 17 * k) {
      canvas.drawLine(from + step * t, from + step * math.min(t + 9 * k, length), paint);
    }
  }

  @override
  bool shouldRepaint(_HousePainter old) => true;
}


/// Fades its child gently in and out: a row still loading.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _c.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: Tween(begin: 0.45, end: 1.0).animate(_c), child: widget.child);
}
