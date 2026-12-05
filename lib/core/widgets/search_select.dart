import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../theme/weshape_palette.dart';
import 'language_picker.dart' show foldForSearch;

/// A field that opens a list for longer choices (what a house is built of, currencies), searched as
/// the language list is (Gál Timea, 2026-12-05): tapped, the field itself takes the typing and the
/// list shows what matches, under the field when there is room, else over it. As wide as its
/// words, not the whole row.
class SearchSelect<T> extends StatefulWidget {
  const SearchSelect({
    super.key,
    required this.values,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.hint,
    this.detail,
    this.keywords,
    this.width = 260,
    this.listHeight = 320,
  });

  final List<T> values;
  final String Function(T) label;

  /// A second, quieter line under an option (what it looks like), searched too.
  final String? Function(T)? detail;

  /// More words a search finds an option by, not shown (other names, other languages).
  final String Function(T)? keywords;
  final T? selected;
  final ValueChanged<T> onSelected;
  final String? hint;

  /// The field's width at most; the list is at least this wide.
  final double width;
  final double listHeight;

  @override
  State<SearchSelect<T>> createState() => _SearchSelectState<T>();
}

class _SearchSelectState<T> extends State<SearchSelect<T>> {
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  final _search = TextEditingController();
  final _focus = FocusNode();
  String _query = '';

  /// Where the list opens and how tall it may be, worked out on opening: under the field when there
  /// is room, else over it (a laptop at the bottom of the page).
  bool _above = false;
  double _maxHeight = 320;

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    _search.clear();
    _query = '';
    // First bring the field up the screen if the page can scroll, so the list fits under it.
    await Scrollable.ensureVisible(context, alignment: 0.15, duration: const Duration(milliseconds: 200));
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      final mq = MediaQuery.of(context);
      final top = box.localToGlobal(Offset.zero).dy;
      final bottom = top + box.size.height;
      final below = mq.size.height - mq.viewInsets.bottom - bottom - 16;
      final above = top - mq.padding.top - 16;
      final want = widget.listHeight;
      _above = below < math.min(want, 260) && above > below;
      _maxHeight = (_above ? above : below).clamp(160.0, want);
    }
    _portal.show();
    setState(() {});
    _focus.requestFocus();
  }

  void _close() {
    if (_portal.isShowing) {
      _portal.hide();
      _focus.unfocus();
      setState(() {});
    }
  }

  void _pick(T v) {
    _close();
    widget.onSelected(v);
  }

  List<T> get _shown {
    final q = foldForSearch(_query.trim());
    if (q.isEmpty) return widget.values;
    return [
      for (final v in widget.values)
        if (foldForSearch(widget.label(v)).contains(q) ||
            foldForSearch(widget.detail?.call(v) ?? '').contains(q) ||
            foldForSearch(widget.keywords?.call(v) ?? '').contains(q))
          v,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.t;
    final sel = widget.selected;
    final open = _portal.isShowing;
    final shownText = sel == null ? (widget.hint ?? '') : widget.label(sel);
    final field = InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: open ? null : _open,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: p.fieldFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: open ? p.primary : p.fieldBorder, width: open ? 1.5 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (open) ...[
              Icon(Icons.search_rounded, size: 18, color: p.muted),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: open
                  // Open: the field is where the search is typed.
                  ? TextField(
                      controller: _search,
                      focusNode: _focus,
                      style: TextStyle(fontSize: 14.5, color: p.text),
                      // No frame of its own: the field around it is the frame (Gál Timea, 2026-12-05);
                      // the app's theme would otherwise outline it.
                      decoration: InputDecoration(
                        hintText: sel == null ? t.searchHint : '${widget.label(sel)} · ${t.searchHint}',
                        hintStyle: TextStyle(fontSize: 14.5, color: p.muted),
                        isDense: true,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                      onSubmitted: (_) {
                        final shown = _shown;
                        if (shown.length == 1) _pick(shown.first);
                      },
                    )
                  : Text(
                      shownText,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, color: sel == null ? p.muted : p.text),
                    ),
            ),
            const SizedBox(width: 8),
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: p.muted),
          ],
        ),
      ),
    );
    return Align(
      // Not stretched across the row: as wide as it needs, up to [width].
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: open ? widget.width : 0, maxWidth: widget.width),
        child: TapRegion(
          groupId: this,
          onTapOutside: (_) => _close(),
          child: CompositedTransformTarget(
            link: _link,
            child: OverlayPortal(
              controller: _portal,
              overlayChildBuilder: (context) {
                final shown = _shown;
                return CompositedTransformFollower(
                  link: _link,
                  targetAnchor: _above ? Alignment.topLeft : Alignment.bottomLeft,
                  followerAnchor: _above ? Alignment.bottomLeft : Alignment.topLeft,
                  offset: Offset(0, _above ? -6 : 6),
                  child: Align(
                    alignment: _above ? Alignment.bottomLeft : Alignment.topLeft,
                    child: TapRegion(
                      groupId: this,
                      child: Material(
                        elevation: 8,
                        color: p.surface,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: widget.width,
                            maxWidth: math.max(widget.width, 300),
                            maxHeight: _maxHeight,
                          ),
                          child: shown.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.all(18),
                                  child: Text(t.noResults, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                                )
                              : ListView(
                                  shrinkWrap: true,
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  children: [
                                    for (final v in shown)
                                      InkWell(
                                        onTap: () => _pick(v),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(widget.label(v),
                                                        style: TextStyle(
                                                          fontSize: 14,
                                                          color: p.text,
                                                          fontWeight: v == sel ? FontWeight.w600 : FontWeight.w400,
                                                        )),
                                                    if (widget.detail?.call(v) case final String d)
                                                      Text(d, style: TextStyle(fontSize: 12, color: p.muted)),
                                                  ],
                                                ),
                                              ),
                                              Icon(Icons.check_rounded, size: 16, color: v == sel ? p.primary : Colors.transparent),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: field,
            ),
          ),
        ),
      ),
    );
  }
}
