import 'package:flutter/material.dart';

import 'language_picker.dart' show foldForSearch;
import 'search_dropdown.dart';

/// A field for longer choices (what a house is built of, currencies). Since 2026-12-16 the same as every other
/// dropdown (Gál Timea): the [SearchDropdown] of the installers page. No box, a line under it, the field itself
/// is the search, the list opens under it as wide as the field; a search also finds an option by its [detail]
/// and [keywords].
class SearchSelect<T> extends StatelessWidget {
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

  /// The field is at least this wide; wider when a choice needs it.
  final double width;

  /// Kept for the callers; the list has its own height now.
  final double listHeight;

  @override
  Widget build(BuildContext context) {
    final sel = selected;
    return SearchDropdown<T>(
      selected: sel,
      text: sel == null ? null : label(sel),
      hint: hint,
      minWidth: width,
      items: [
        for (final v in values)
          DropdownChoice(
            v,
            label(v),
            detail: detail?.call(v),
            matches: (q) {
              final f = foldForSearch(q.trim());
              return foldForSearch(label(v)).contains(f) ||
                  foldForSearch(detail?.call(v) ?? '').contains(f) ||
                  foldForSearch(keywords?.call(v) ?? '').contains(f);
            },
          ),
      ],
      onPicked: (v) {
        if (v != null) onSelected(v);
      },
    );
  }
}
