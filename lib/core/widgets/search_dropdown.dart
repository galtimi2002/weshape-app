import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../theme/weshape_palette.dart';
import 'language_menu.dart' show VividFlag;
import 'language_picker.dart' show foldForSearch;
import 'shine.dart';

const _radius = 6.0;

/// One choice in a [SearchDropdown]: its value, the text shown, and how a search finds it (by default its text
/// and [detail], case and accents aside).
class DropdownChoice<T> {
  const DropdownChoice(this.value, this.label, {this.leading, this.detail, bool Function(String query)? matches})
      : _matches = matches;

  final T value;
  final String label;

  /// A flag before the text, for countries.
  final String? leading;

  /// A second, quieter line under the choice in the list (what a material looks like).
  final String? detail;
  final bool Function(String query)? _matches;

  bool matches(String query) {
    final m = _matches;
    if (m != null) return m(query);
    final q = foldForSearch(query.trim());
    return foldForSearch(label).contains(q) || (detail != null && foldForSearch(detail!).contains(q));
  }
}

/// A field as wide as its longest choice, whose list opens downward right under it, as wide as the field (Gál
/// Timea, 2026-12-01 and 2026-12-15). The field itself is the search: clicked, the list opens and what is typed
/// narrows it. The search ignores case and accents: "iasi" finds Iași. [all], when given, is the first row and
/// clears the choice (the region field's "every region").
class SearchDropdown<T> extends StatefulWidget {
  const SearchDropdown({
    super.key,
    required this.selected,
    required this.text,
    required this.items,
    required this.onPicked,
    this.name = 'dropdown',
    this.noResults,
    this.hint,
    this.all,
    this.leading,
    this.minWidth = 120,
  });

  /// The field is never narrower than this.
  final double minWidth;

  /// The flag before the country's name in the field.
  final String? leading;

  /// For the keys of the search box and the rows: "$name-search", "$name-item-$value".
  final String name;
  final T? selected;

  /// What the field shows for the choice; null: [hint].
  final String? text;
  final String? hint;
  final String? all;
  final List<DropdownChoice<T>> items;
  final ValueChanged<T?> onPicked;

  /// Shown when nothing matches what was typed; the app's own words when not given.
  final String? noResults;

  @override
  State<SearchDropdown<T>> createState() => SearchDropdownState<T>();
}

class SearchDropdownState<T> extends State<SearchDropdown<T>> {
  static const _menuHeight = 320.0;

  /// As wide as its longest choice needs (Gál Timea, 2026-12-15): the field and its list the same width,
  /// whatever the country's regions are called. Worked out again only when the choices change.
  double _width = 170;
  String? _widthFor;

  double _widthNeeded(BuildContext context) {
    final items = widget.items;
    final key = '${items.length}|${items.firstOrNull?.label}|${items.lastOrNull?.label}|${widget.hint}|${widget.all}';
    if (key == _widthFor) return _width;
    final style = DefaultTextStyle.of(context).style.merge(const TextStyle(fontSize: 14));
    final scaler = MediaQuery.textScalerOf(context);
    var widest = 0.0;
    final painter = TextPainter(textDirection: Directionality.of(context), textScaler: scaler, maxLines: 1);
    for (final text in [for (final i in items) i.label, if (widget.hint != null) widget.hint!, if (widget.all != null) widget.all!]) {
      painter
        ..text = TextSpan(text: text, style: style)
        ..layout();
      if (painter.width > widest) widest = painter.width;
    }
    painter.dispose();
    final flags = items.any((i) => i.leading != null) ? 30.0 : 0.0;
    // The text, a flag, the check mark in the list, the arrow, and room either side.
    _width = (widest + flags + 64).clamp(widget.minWidth, 380.0);
    _widthFor = key;
    return _width;
  }

  /// One more each time the field is clicked or a choice is made: the field shines, as a ticked option does.
  int _shines = 0;

  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _search = TextEditingController();
  final _group = Object();
  final _focus = FocusNode();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// A click on the field: the list opens under it and the field itself takes the typing (Gál Timea,
  /// 2026-12-15: no separate search box).
  void _open() {
    if (_portal.isShowing) return;
    _search.clear();
    setState(() {
      _query = '';
      _shines++;
    });
    _portal.show();
    _focus.requestFocus();
  }

  void _close() {
    if (!_portal.isShowing) return;
    _portal.hide();
    _search.clear();
    _focus.unfocus();
    setState(() => _query = '');
  }

  void _pick(T? value) {
    _close();
    setState(() => _shines++);
    widget.onPicked(value);
  }

  List<DropdownChoice<T>> get _shown =>
      _query.trim().isEmpty ? widget.items : [for (final i in widget.items) if (i.matches(_query)) i];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final open = _portal.isShowing;
    final hasText = widget.text != null;
    return TapRegion(
      groupId: _group,
      onTapOutside: (_) => _close(),
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: _menu,
          // No box: a faint line under it, as under the search; blue while open (Gál Timea, 2026-12-15, sketch 1).
          // The field is the search: what is chosen shows in it until a letter is typed.
          child: Shine(
            on: false,
            pulse: _shines,
            radius: _radius,
            child: Container(
              width: _widthNeeded(context),
              height: 38,
              padding: const EdgeInsets.only(left: 2, right: 2),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: open ? p.primary : p.text.withValues(alpha: 0.22), width: 1.5),
                ),
              ),
              child: Row(
                children: [
                  if (widget.leading != null && _query.isEmpty) ...[
                    VividFlag(widget.leading!, size: 20),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: TextField(
                      key: ValueKey('${widget.name}-search'),
                      controller: _search,
                      focusNode: _focus,
                      onTap: _open,
                      onChanged: (v) {
                        if (!_portal.isShowing) _open();
                        setState(() => _query = v);
                      },
                      onSubmitted: (_) {
                        final shown = _shown;
                        if (shown.isNotEmpty) _pick(shown.first.value);
                      },
                      style: TextStyle(fontSize: 14, color: p.text),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 9),
                        hintText: widget.text ?? widget.hint ?? '',
                        hintStyle: TextStyle(fontSize: 14, color: hasText && !open ? p.text : p.muted),
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(_radius),
                    onTap: open ? _close : _open,
                    child: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: p.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context) {
    final p = context.palette;
    final shown = _shown;
    final searching = _query.trim().isNotEmpty;
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomLeft,
      offset: const Offset(0, 4),
      child: Align(
        alignment: Alignment.topLeft,
        child: TapRegion(
          groupId: _group,
          child: Material(
            color: p.surface,
            elevation: 6,
            shadowColor: Colors.black26,
            shape: RoundedRectangleBorder(side: BorderSide(color: p.border)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              // The list as wide as the field above it.
              constraints: BoxConstraints(maxWidth: _width, minWidth: _width, maxHeight: _menuHeight),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: shown.isEmpty && (searching || widget.all == null)
                        ? Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(widget.noResults ?? context.t.noResults, style: TextStyle(fontSize: 13, color: p.muted)),
                          )
                        : ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            children: [
                              if (widget.all != null && !searching)
                                _row(context, null, widget.all!, null, null, muted: true),
                              for (final i in shown) _row(context, i.value, i.label, i.leading, i.detail),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, T? value, String label, String? leading, String? detail, {bool muted = false}) {
    final p = context.palette;
    final on = value == widget.selected;
    // No shine when the mouse is only over a row (Gál Timea, 2026-12-16: too much); the field shines on a pick.
    return InkWell(
      key: ValueKey('${widget.name}-item-${value ?? 'all'}'),
      onTap: () => _pick(value),
      child: Container(
        color: on ? p.selected : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            if (leading != null) ...[
              VividFlag(leading, size: 18),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, color: muted ? p.muted : p.text)),
                  if (detail != null)
                    Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.muted)),
                ],
              ),
            ),
            if (on) Icon(Icons.check_rounded, size: 16, color: p.primary),
          ],
        ),
      ),
    );
  }
}
