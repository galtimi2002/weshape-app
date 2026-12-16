import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/submitted_assessment.dart';
import '../../core/i18n/app_localizations.dart';
import '../../core/report/report_file.dart';
import '../../core/theme/weshape_palette.dart';
import '../../core/widgets/error_line.dart';
import '../../core/widgets/shine.dart';
import 'page_frame.dart';

/// Saved assessments: every kept assessment with its report number, place and dates, and its report as a
/// PDF saved under the report number, WSE-….pdf (Gál Timea, 2026-11-22). Comparing was dropped (2026-12-15).
class SavedAssessmentsPage extends StatefulWidget {
  const SavedAssessmentsPage({super.key, required this.onNew});

  final VoidCallback onNew;

  @override
  State<SavedAssessmentsPage> createState() => _SavedAssessmentsPageState();
}

class _SavedAssessmentsPageState extends State<SavedAssessmentsPage> {
  /// The page on show, from 0: at most 20 on a page, only that page is loaded (Gál Timea, 2026-12-15).
  int _page = 0;

  /// What the person types in the search: the server keeps the assessments whose name or report number
  /// holds it, whatever the case, among all of them (Gál Timea, 2026-12-15).
  String _query = '';
  Timer? _typing;

  late Future<AssessmentPage> _list = _load();

  /// Above the list: a new page is shown from its top.
  final _top = GlobalKey();

  /// How many pages and assessments the last load found: the page numbers stay on screen while the next page
  /// loads, so the one clicked can shine.
  int _pages = 1;
  int _total = 0;
  int _pageSize = 20;

  Future<AssessmentPage> _load() =>
      context.read<ApiClient>().assessments(page: _page, query: _query).then((found) {
        if (mounted) {
          setState(() {
            _pages = found.pages;
            _total = found.total;
            _pageSize = found.pageSize;
          });
        }
        return found;
      });

  /// After a report is made (first opened or regenerated) or named, its dates or name change: the page is
  /// loaded again.
  void _reload() => setState(() => _list = _load());

  void _toPage(int page) {
    setState(() {
      _page = page;
      _list = _load();
    });
    final top = _top.currentContext;
    if (top != null) Scrollable.ensureVisible(top, duration: const Duration(milliseconds: 250));
  }

  /// The search asks the server once typing stops for a moment, from the first page.
  void _search(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || text.trim() == _query.trim()) return;
      setState(() {
        _query = text;
        _page = 0;
        _list = _load();
      });
    });
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;

    return PageFrame(
      // Narrow enough that little is left between the dates and the buttons (Gál Timea, 2026-12-15).
      maxWidth: 1000,
      // On a laptop everything starts on the left; on a large monitor it stays in the middle (Gál Timea, 2026-12-15).
      startOnLaptop: true,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          runSpacing: 14,
          spacing: 16,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                PageTitle(t.savedTitle),
              ],
            ),
            _NewButton(label: t.savedNew, onTap: widget.onNew),
          ],
        ),
        const SizedBox(height: 20),
        // Like the address search on the map, at the size of ordinary text: no box and no fill, the page's own
        // background behind it, only a faint line under it (Gál Timea, 2026-12-15, sketch 2).
        TextField(
          key: _top,
          onChanged: _search,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w300, color: p.text),
          decoration: InputDecoration(
            hintText: t.savedSearch,
            hintStyle: TextStyle(color: p.text.withValues(alpha: 0.4), fontWeight: FontWeight.w300),
            prefixIcon: Icon(Icons.search_rounded, size: 20, color: p.text.withValues(alpha: 0.55)),
            prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 0),
            isDense: true,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: UnderlineInputBorder(borderSide: BorderSide(color: p.text.withValues(alpha: 0.22), width: 1.5)),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.text.withValues(alpha: 0.22), width: 1.5)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.primary, width: 1.5)),
          ),
        ),
        const SizedBox(height: 14),
        FutureBuilder<AssessmentPage>(
          future: _list,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snap.hasError) {
              final e = snap.error;
              final error = e is ApiException ? e : const ApiException(statusCode: 500);
              return Text(error.message(t), style: TextStyle(fontSize: 14, color: p.muted));
            }
            final page = snap.data!;
            if (page.total == 0 && _query.trim().isEmpty) return const _Empty();
            // Past the last page (fewer assessments since): the last page instead.
            if (page.items.isEmpty && page.total > 0 && _page > 0) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _toPage(page.pages - 1);
              });
              return const SizedBox.shrink();
            }
            final shown = page.items;
            // Searched, and nothing holds it (Gál Timea, 2026-12-15).
            if (page.total == 0) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.search_off_rounded, size: 20, color: p.muted),
                    const SizedBox(width: 8),
                    Text(t.savedNoMatch, style: TextStyle(fontSize: 14, color: p.muted)),
                  ],
                ),
              );
            }
            return Column(children: [
              for (final (i, a) in shown.indexed)
                _ReportRow(key: ValueKey(a.reportNumber), assessment: a, last: i == shown.length - 1, onChanged: _reload),
            ]);
          },
        ),
        // The pages only once there are more than 20 (Gál Timea, 2026-12-15), under the list and outside its
        // loading, so they stay while the next page comes.
        if (_total > _pageSize) ...[
          const SizedBox(height: 18),
          _Pages(page: _page, pages: _pages, onPage: _toPage),
        ],
        // How long assessments are kept: under the reports, and under the page numbers when there are any
        // (Gál Timea, 2026-12-16; before, it was under the title).
        // Two lines: how long they are kept, then "download them" (Gál Timea, 2026-12-16); wide enough that each
        // fits on one line on a laptop.
        const SizedBox(height: 24),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.info_outline_rounded, size: 18, color: p.muted),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(t.savedHint, style: TextStyle(fontSize: 13.5, height: 1.45, color: p.muted))),
            ],
          ),
        ),
      ],
    );
  }
}

/// The page numbers under the list (Gál Timea, 2026-12-15): ‹ 1 2 3 … 50 ›, the page on show underlined.
/// The first three and the last at the start, the last three and the first at the end, else the first, the
/// page and its two neighbours, and the last; the gaps as "…". The page clicked shines as a ticked option
/// does: green on the light theme, white on the dark one.
class _Pages extends StatelessWidget {
  const _Pages({required this.page, required this.pages, required this.onPage});

  /// From 0.
  final int page;
  final int pages;
  final ValueChanged<int> onPage;

  /// The pages to show, from 0; null is a gap.
  static List<int?> shown(int page, int pages) {
    final from = math.max(0, math.min(page - 1, pages - 3));
    final to = math.min(pages - 1, math.max(page + 1, 2));
    final keep = <int>{0, pages - 1, for (var i = from; i <= to; i++) i}.where((i) => i >= 0 && i < pages).toList()
      ..sort();
    final out = <int?>[];
    for (final i in keep) {
      if (out.isNotEmpty) {
        final before = out.last!;
        // One page between two kept ones is shown itself rather than as "…".
        if (i - before == 2) {
          out.add(before + 1);
        } else if (i - before > 2) {
          out.add(null);
        }
      }
      out.add(i);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget arrow(IconData icon, int? to) => IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: to == null ? null : () => onPage(to),
          icon: Icon(icon, size: 20),
          color: p.text,
          disabledColor: p.muted.withValues(alpha: 0.4),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        arrow(Icons.chevron_left_rounded, page > 0 ? page - 1 : null),
        for (final i in shown(page, pages))
          if (i == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text('…', style: TextStyle(fontSize: 15, color: p.muted)),
            )
          else
            Shine(
              key: ValueKey('page-$i'),
              on: i == page,
              radius: 6,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: i == page ? null : () => onPage(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Container(
                    padding: const EdgeInsets.only(bottom: 3),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: i == page ? p.text : Colors.transparent, width: 2),
                      ),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: i == page ? FontWeight.w700 : FontWeight.w400,
                        color: p.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        arrow(Icons.chevron_right_rounded, page < pages - 1 ? page + 1 : null),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: p.fieldFill,
        border: Border.all(color: p.fieldBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: p.selected, shape: BoxShape.circle),
            child: Icon(Icons.bookmark_border_rounded, color: p.primary, size: 26),
          ),
          const SizedBox(height: 14),
          Text(t.savedEmpty, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(t.savedEmptyHint, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, height: 1.45, color: p.muted)),
          ),
        ],
      ),
    );
  }
}

/// One kept assessment: its number, place and dates, and the button that saves its report as WSE-….pdf.
class _ReportRow extends StatefulWidget {
  const _ReportRow({super.key, required this.assessment, required this.onChanged, this.last = false});

  final SubmittedAssessment assessment;

  /// The last in the list: no line under it.
  final bool last;
  final VoidCallback onChanged;

  @override
  State<_ReportRow> createState() => _ReportRowState();
}

class _ReportRowState extends State<_ReportRow> {
  bool _busy = false;

  /// Naming the assessment, in its row (Gál Timea, 2026-12-15): at most 60 characters, blank takes it away.
  bool _naming = false;
  late final TextEditingController _name = TextEditingController(text: widget.assessment.name ?? '');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// How wide the report number is as shown under the name.
  static double _numberWidth(BuildContext context, String number, {double fontSize = 12}) {
    final painter = TextPainter(
      text: TextSpan(text: number, style: DefaultTextStyle.of(context).style.merge(TextStyle(fontSize: fontSize))),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// Enter and the tick both save: the second while the first is under way is left out.
  bool _savingName = false;

  Future<void> _saveName() async {
    if (_savingName) return;
    _savingName = true;
    final t = context.t;
    try {
      await context.read<ApiClient>().renameAssessment(widget.assessment.reportNumber, _name.text);
      if (!mounted) return;
      setState(() => _naming = false);
      widget.onChanged();
    } catch (e, stack) {
      // Logged, so the browser console shows why the name was not taken.
      debugPrint('Name of ${widget.assessment.reportNumber} not saved: $e\n$stack');
      if (!mounted) return;
      final error = e is ApiException ? e : const ApiException(statusCode: 500);
      ErrorLine.show(error.message(t));
    } finally {
      _savingName = false;
    }
  }

  /// The stored report (made the first time it is opened).
  Future<void> _download() => _get((api, number) => api.reportPdf(number));

  /// Updated report only: after the warning, a new report with today's data replaces the stored one
  /// (Gál Timea, 2026-12-15).
  Future<void> _regenerate() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _RegenerateDialog(onDownload: _download));
    if (ok ?? false) await _get((api, number) => api.regenerateReport(number));
  }

  Future<void> _get(Future<Uint8List> Function(ApiClient api, String number) fetch) async {
    final t = context.t;
    final api = context.read<ApiClient>();
    final number = widget.assessment.reportNumber;
    setState(() => _busy = true);
    var saved = false;
    try {
      final pdf = await fetch(api, number);
      // Under the person's own name when there is one, else under the report number (Gál Timea, 2026-12-15).
      savePdf(pdf, widget.assessment.fileName);
      saved = true;
    } catch (e, stack) {
      // Logged, so the browser console shows what went wrong when the error line appears.
      debugPrint('Report $number not saved: $e\n$stack');
      if (!mounted) return;
      final error = e is ApiException ? e : const ApiException(statusCode: 500);
      ErrorLine.show(error.message(t));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Outside the try: loading the list again must not show the report as failed when it was saved.
    if (saved) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final a = widget.assessment;
    final dates = MaterialLocalizations.of(context);
    // Past "valid until" the report may be out of date: its last page says so in red, and so does the date here.
    final expired = a.validUntil.isBefore(DateUtils.dateOnly(DateTime.now()));
    // No frame round each report: only a thin line between them (Gál Timea, 2026-12-15, sketch 1).
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
      decoration: BoxDecoration(
        border: widget.last ? null : Border(bottom: BorderSide(color: p.fieldBorder)),
      ),
      child: Row(
        children: [
          // The report type instead of a PDF icon: free in blue, premium in green (Gál Timea, 2026-12-15).
          SizedBox(width: 92, child: Align(alignment: AlignmentDirectional.centerStart, child: _TierLabel(a.tier))),
          const SizedBox(width: 10),
          // The buttons at the end of the row, where its line and the "New assessment" button end too; the page
          // is only as wide as the name, the dates and the buttons need (Gál Timea, 2026-12-15).
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final who = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The person's own name above the report number, which stays the identifier (Gál Timea, 2026-12-15).
                    if (_naming)
                      Row(
                        children: [
                          Expanded(
                            // The title itself becomes writable, the same size, no frame: only a thin line under it
                            // (Gál Timea, 2026-12-15, sketch B).
                            child: TextField(
                              controller: _name,
                              autofocus: true,
                              maxLength: 60,
                              onSubmitted: (_) => _saveName(),
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text),
                              decoration: InputDecoration(
                                hintText: t.savedNameHint,
                                isDense: true,
                                filled: false,
                                counterText: '',
                                contentPadding: const EdgeInsets.only(bottom: 2),
                                border: UnderlineInputBorder(borderSide: BorderSide(color: p.primary)),
                                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.primary)),
                                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: p.primary, width: 1.5)),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: t.savedNameSave,
                            visualDensity: VisualDensity.compact,
                            onPressed: _saveName,
                            icon: Icon(Icons.check_rounded, size: 18, color: p.muted),
                          ),
                          IconButton(
                            tooltip: t.cancel,
                            onPressed: () => setState(() {
                              _naming = false;
                              _name.text = a.name ?? '';
                            }),
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          // The name itself is clicked to change it: a dashed line under it shows it can be (Gál Timea,
                          // 2026-12-15, sketch B: no pencil). Always on one line: a long report number shrinks a little.
                          Flexible(
                            child: Tooltip(
                              message: t.savedNameEdit,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: () => setState(() => _naming = true),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text(
                                      a.name ?? a.reportNumber,
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: p.text,
                                        decoration: TextDecoration.underline,
                                        decorationStyle: TextDecorationStyle.dashed,
                                        decorationColor: p.muted,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (a.name != null || _naming)
                      Row(
                        children: [
                          // The report number can be selected with the mouse and copied; nothing else on the row
                          // can (Gál Timea, 2026-12-15: no copy button).
                          Flexible(child: SelectableText(a.reportNumber, style: TextStyle(fontSize: 12, color: p.muted))),
                        ],
                      ),
                    if (a.address.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      // A pin in the app's blue before the place (Gál Timea, 2026-12-15, sketch 4).
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(Icons.location_on_outlined, size: 16, color: p.primary),
                          ),
                          const SizedBox(width: 4),
                          Flexible(child: Text(a.address, style: TextStyle(fontSize: 13, color: p.muted))),
                        ],
                      ),
                    ],
                  ],
                );
                // When it must wrap, it breaks right after the arrow, never inside a date (Gál Timea, 2026-12-16).
                String keep(String v) => v.replaceAll(' ', '\u00A0');
                final validity = '${keep('${t.savedValidity}: ${dates.formatShortDate(a.generatedOn ?? a.madeOn)} →')} '
                    '${keep(dates.formatShortDate(a.validUntil))}';
                final when = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The report's validity in dark green (red once it has run out); the day it was answered and the
                    // day it is deleted, 3 years on, in gray (Gál Timea, 2026-12-15).
                    _DateLine(
                      icon: expired ? Icons.event_busy_rounded : Icons.event_available_rounded,
                      text: validity,
                      // The green of "Energy" in the logo (Gál Timea, 2026-12-15).
                      color: expired ? const Color(0xFFC0432B) : energyGreen(context),
                    ),
                    _DateLine(
                      icon: Icons.assignment_turned_in_outlined,
                      text: '${t.savedAnswered}: ${dates.formatShortDate(a.madeOn)}',
                      color: p.muted,
                    ),
                    _DateLine(
                      icon: Icons.delete_outline_rounded,
                      text: '${t.savedDeletion}: ${dates.formatShortDate(a.deletedOn)}',
                      color: p.muted,
                    ),
                  ],
                );
                // On a phone everything under each other; on a wider screen the name and place on the left,
                // the dates in a second column (Gál Timea, 2026-12-15).
                if (box.maxWidth < 520) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [who, const SizedBox(height: 6), when],
                  );
                }
                final whoWidth = (_numberWidth(context, a.reportNumber) + 6).clamp(240.0, box.maxWidth * 0.55);
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The name column as wide as the report number in it, so the dates follow right after it
                    // (Gál Timea, 2026-12-15: little gap between the two). Report numbers are all about as long,
                    // so the dates still line up from row to row; a longer name or place wraps.
                    SizedBox(width: whoWidth, child: who),
                    const SizedBox(width: 20),
                    // The dates as wide as the validity line, so it stays on one line (Gál Timea, 2026-12-16: it
                    // broke in two); only when there is no room for it does it wrap.
                    SizedBox(
                      width: math.min(_numberWidth(context, validity, fontSize: 12.5) + 15 + 5 + 4,
                          math.max(160.0, box.maxWidth - whoWidth - 20)),
                      child: when,
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: 16),
          // Every report: download the stored one. The updated report (PREMIUM2) also: regenerate
          // (Gál Timea, 2026-12-15).
          if (a.regenerable) ...[
            // A plain icon like the download, in the text's colour; grey only once it cannot be used, when the
            // year of the updated report has ended (Gál Timea, 2026-12-15). The offer to buy again comes later.
            Tooltip(
              message: t.regenerate,
              waitDuration: const Duration(milliseconds: 300),
              child: IconButton(
                onPressed: _busy || !a.canRegenerate ? null : _regenerate,
                icon: const Icon(Icons.refresh_rounded, size: 24),
                color: p.text,
                disabledColor: p.muted.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(width: 2),
          ],
          // The download as its icon alone, nothing round it (Gál Timea, 2026-12-15, sketch 4).
          // On a computer the mouse over it says what it does.
          Tooltip(
            message: t.reportDownload,
            waitDuration: const Duration(milliseconds: 300),
            child: IconButton(
            onPressed: _busy ? null : _download,
            icon: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.download_rounded, size: 24, color: p.text),
          ),
          ),
        ],
      ),
    );
  }
}

/// FREE or PREMIUM in capitals, on a pale ground of its colour: blue for the free report, green for the
/// premium ones, one-time or updated alike (Gál Timea, 2026-12-15, sketch 1).
class _TierLabel extends StatelessWidget {
  const _TierLabel(this.tier);

  final String tier;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final free = tier == 'FREE';
    final color = free
        ? (dark ? const Color(0xFF85B7EB) : const Color(0xFF185FA5))
        : energyGreen(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: dark ? 0.18 : 0.12), borderRadius: BorderRadius.circular(6)),
      child: Text(
        (free ? t.tierFree : t.tierPremium).toUpperCase(),
        maxLines: 1,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: color),
      ),
    );
  }
}

/// The warning before regenerating: the new report replaces the stored one; the current one can be
/// downloaded first without closing it (Gál Timea, 2026-12-15, option B).
class _RegenerateDialog extends StatelessWidget {
  const _RegenerateDialog({required this.onDownload});

  final Future<void> Function() onDownload;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(t.regenerateTitle),
      content: Text(t.regenerateBody),
      // The three buttons sit in the middle, under the text (Gál Timea, 2026-12-15).
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancel)),
        TextButton(onPressed: onDownload, child: Text(t.regenerateDownloadCurrent)),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.regenerate)),
      ],
    );
  }
}

/// The green of "Energy" in the logo (read from assets/brand/wordmark-*.png, Gál Timea 2026-12-15): the premium
/// label and a report's validity. On the dark theme the brighter green of the dark wordmark.
Color energyGreen(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF62E446) : const Color(0xFF14A848);

class _DateLine extends StatelessWidget {
  const _DateLine({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Flexible(child: Text(text, style: TextStyle(fontSize: 12.5, color: color))),
          ],
        ),
      );
}

class _NewButton extends StatelessWidget {
  const _NewButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: p.primaryGradient,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [BoxShadow(color: p.buttonShadow, blurRadius: 18, offset: const Offset(0, 6), spreadRadius: -10)],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, size: 18, color: p.onPrimary),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(color: p.onPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
