import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/i18n/app_localizations.dart';
import '../../core/theme/weshape_palette.dart';
import '../../core/units/units.dart';
import '../../core/widgets/search_dropdown.dart';
import '../../core/widgets/shine.dart';

/// Small grey label over a group of choices.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: context.palette.muted)),
      );
}

/// On a phone, or on a screen taller than wide, longer answers go one under another;
/// on a laptop they sit side by side. Short ones (1, 2, 3+, Yes / No) always stay in a row.
bool _stacked(BuildContext context, Iterable<String> labels) {
  final size = MediaQuery.sizeOf(context);
  final roomBelow = size.width < 700 || size.height > size.width;
  return roomBelow && labels.any((l) => l.length > 12);
}

/// One choice out of a few, as a row of chips that wrap.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({super.key, required this.values, required this.label, required this.selected, required this.onSelect, this.sublabel});

  final List<T> values;
  final String Function(T) label;
  final String? Function(T)? sublabel;
  final T? selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final stacked = _stacked(context, values.map(label));
    // A round mark and the text, no box (Gál Timea, 2026-12-16, sketch 2).
    return Wrap(
      spacing: 18,
      runSpacing: 4,
      children: [
        for (final v in values)
          SizedBox(
            width: stacked ? double.infinity : null,
            child: Semantics(
              inMutuallyExclusiveGroup: true,
              checked: v == selected,
              button: true,
              child: _Tickable(
                on: v == selected,
                round: true,
                onTap: () => onSelect(v),
                label: label(v),
                sublabel: sublabel?.call(v),
              ),
            ),
          ),
      ],
    );
  }
}

/// One answer: a mark (round for one choice, square for several) and its text, no box around it (Gál Timea,
/// 2026-12-16, sketch 2). Chosen: the mark filled, the text in full colour. It shines only when chosen, not
/// when the mouse is merely over it.
class _Tickable extends StatefulWidget {
  const _Tickable({
    required this.on,
    required this.round,
    required this.onTap,
    required this.label,
    this.sublabel,
    this.icon,
    this.shine = true,
  });

  final bool on;
  final bool round;
  final VoidCallback onTap;
  final String label;
  final String? sublabel;
  final IconData? icon;
  final bool shine;

  @override
  State<_Tickable> createState() => _TickableState();
}

class _TickableState extends State<_Tickable> {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = widget.on;
    final mark = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 17,
      height: 17,
      decoration: BoxDecoration(
        shape: widget.round ? BoxShape.circle : BoxShape.rectangle,
        color: !widget.round && on ? p.primary : Colors.transparent,
        borderRadius: widget.round ? null : BorderRadius.circular(3),
        border: Border.all(color: on ? p.primary : p.muted, width: 1.5),
      ),
      alignment: Alignment.center,
      child: widget.round
          ? AnimatedScale(
              duration: const Duration(milliseconds: 180),
              scale: on ? 1 : 0,
              child: Container(width: 8, height: 8, decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle)),
            )
          : (on ? Icon(Icons.check_rounded, size: 13, color: p.onPrimary) : null),
    );
    // It shines only when ticked; the mouse over it alone does nothing (Gál Timea, 2026-12-16).
    return Shine(
      on: widget.shine && on,
      radius: 4,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: mark),
              const SizedBox(width: 8),
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 17, color: p.primary),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.label,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: on ? p.text : p.muted)),
                    if (widget.sublabel != null) Text(widget.sublabel!, style: TextStyle(fontSize: 11, color: p.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A big number with a slider under it.
class NumberSlider extends StatelessWidget {
  const NumberSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.unit,
    required this.onChanged,
    this.note,
    this.enabled = true,
  });

  /// Null until a value is picked: the number shows as a dash.
  final int? value;
  final int min;
  final int max;
  final int step;
  final String unit;
  final String? note;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled ? 1 : 0.4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: value == null ? '–' : '$value',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: value == null ? p.muted : p.text, letterSpacing: -0.5)),
              TextSpan(text: '  $unit', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.muted)),
              if (note != null) TextSpan(text: '  ·  $note', style: TextStyle(fontSize: 13, color: p.muted)),
            ]),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: p.primary,
              inactiveTrackColor: p.border,
              // No value yet: the thumb waits at the start, faint.
              thumbColor: value == null ? p.border : p.primary,
              overlayColor: p.primary.withValues(alpha: 0.12),
              trackHeight: 3,
            ),
            child: Slider(
              value: (value ?? min).clamp(min, max).toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: (max - min) ~/ step,
              onChanged: enabled ? (v) => onChanged(v.round()) : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// A row that can be ticked, with a short explanation.
class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.title, required this.checked, required this.onTap, this.detail});

  final String title;
  final String? detail;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      checked: checked,
      label: title,
      child: InkWell(
        onTap: onTap,
        child: Shine(
          on: checked,
          radius: 0,
          child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.border))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 18,
                height: 18,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: checked ? p.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: checked ? p.primary : p.muted, width: 1.5),
                ),
                child: checked ? Icon(Icons.check_rounded, size: 14, color: p.onPrimary) : null,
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

/// Underlined link-like button ("I don't know: …").
class LinkButton extends StatelessWidget {
  const LinkButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            label,
            style: TextStyle(fontSize: 13.5, color: p.primary, decoration: TextDecoration.underline, decorationColor: p.primary.withValues(alpha: 0.5)),
          ),
        ),
      ),
    );
  }
}

/// Several choices out of a few (pick any), as chips with a tick.
class MultiChips<T> extends StatelessWidget {
  const MultiChips({
    super.key,
    required this.values,
    required this.label,
    required this.selected,
    required this.onToggle,
    this.icon,
    this.shine = true,
  });

  /// A light sweeps across an option when it is picked; off where the row around it shines instead.
  final bool shine;

  final List<T> values;
  final String Function(T) label;
  final IconData? Function(T)? icon;
  final Set<T> selected;
  final ValueChanged<T> onToggle;

  @override
  Widget build(BuildContext context) {
    final stacked = _stacked(context, values.map(label));
    // A square mark and the text, no box (Gál Timea, 2026-12-16, sketch 2).
    return Wrap(
      spacing: 18,
      runSpacing: 4,
      children: [
        for (final v in values)
          SizedBox(
            width: stacked ? double.infinity : null,
            child: Semantics(
              checked: selected.contains(v),
              button: true,
              child: _Tickable(
                on: selected.contains(v),
                round: false,
                shine: shine,
                icon: icon?.call(v),
                onTap: () => onToggle(v),
                label: label(v),
              ),
            ),
          ),
      ],
    );
  }
}

/// A number typed by the person; empty means "not given". Keeps its own text while typing.
/// A [NumberField] for a metric amount, shown and typed in the person's units (sq ft, cords …).
/// [value] and [onChanged] stay metric.
class MeasureField extends StatelessWidget {
  const MeasureField({
    super.key,
    required this.value,
    required this.measure,
    required this.onChanged,
    this.width = 140,
    this.hint,
    this.missing = false,
  });

  /// Outlined thinly in red: an answer is still needed here before going on.
  final bool missing;

  final double? value;
  final Measure measure;
  final ValueChanged<double?> onChanged;
  final double width;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final u = context.units;
    final v = value;
    // Two decimals, so a typed 1.5 cords comes back as 1.5 and not 1.4999999.
    final shown = v == null ? null : (u.toDisplay(v, measure) * 100).round() / 100;
    return NumberField(
      value: shown,
      suffix: u.symbol(measure),
      width: width,
      hint: hint,
      missing: missing,
      wholeExpected: measure == Measure.area,
      onChanged: (typed) => onChanged(typed == null ? null : u.fromDisplay(typed, measure)),
    );
  }
}

/// "1.200" or "1,200": the dot or comma is a decimal mark everywhere in the app, so this is 1.2;
/// but it looks like 1200 written with a thousands separator. Returns the whole number then, else null.
String? looksLikeThousands(String text) {
  final m = RegExp(r'^(\d{1,3})[.,](\d{3})$').firstMatch(text.trim());
  if (m == null || m.group(1) == '0') return null;
  return '${m.group(1)}${m.group(2)}';
}

/// An area typed in a unit the person picks: m² (or sq ft) and the units usual in their country
/// (négyszögöl, ar, сотка …; hectares for land). [value] and [onChanged] stay in m².
class AreaField extends StatefulWidget {
  const AreaField({super.key, required this.value, required this.units, required this.onChanged, this.width = 130});

  final double? value;

  /// The units offered, the first one picked at the start.
  final List<AreaUnit> units;
  final ValueChanged<double?> onChanged;
  final double width;

  @override
  State<AreaField> createState() => _AreaFieldState();
}

class _AreaFieldState extends State<AreaField> {
  late AreaUnit _unit = widget.units.first;

  @override
  void didUpdateWidget(AreaField old) {
    super.didUpdateWidget(old);
    if (!widget.units.contains(_unit)) _unit = widget.units.first;
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    // Two decimals, so a typed 1.5 comes back as 1.5.
    final shown = v == null ? null : (_unit.fromM2(v) * 100).round() / 100;
    final field = NumberField(
      value: shown,
      suffix: widget.units.length == 1 ? _unit.label : null,
      width: widget.width,
      wholeExpected: true,
      onChanged: (typed) => widget.onChanged(typed == null ? null : _unit.toM2(typed)),
    );
    if (widget.units.length == 1) return field;
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        field,
        ChoiceChips<AreaUnit>(
          values: widget.units,
          label: (u) => u.label,
          selected: _unit,
          onSelect: (u) => setState(() => _unit = u),
        ),
      ],
    );
  }
}

class NumberField extends StatefulWidget {
  const NumberField({
    super.key,
    required this.value,
    required this.onChanged,
    this.suffix,
    this.width = 140,
    this.hint,
    this.money = false,
    this.wholeExpected = false,
    this.missing = false,
  });

  /// Outlined thinly in red: an answer is still needed here, and "Next" waits for it (Gál
  /// Timea, 2026-12-04).
  final bool missing;

  /// Amounts that are normally large (kWh or m³ a month, m² of a home): a dot or comma followed by
  /// three digits ("1,200") then gets a note asking whether 1200 was meant.
  final bool wholeExpected;

  /// An amount of money: a dot or a comma both start the cents (bani, fillér),
  /// at most two digits after it.
  final bool money;

  /// The largest number that can be typed: kWh, m³ and m² of a home fit in five digits,
  /// so a key held down by mistake cannot become a huge number. Money only has a length
  /// limit, as currencies differ so much (300 lei is about 1,500,000 dong).
  double get max => money ? 999999999.99 : 99999.99;

  final double? value;
  final ValueChanged<double?> onChanged;
  final String? suffix;
  final String? hint;
  final double width;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late final TextEditingController _controller = TextEditingController(text: _format(widget.value));

  /// The decimal mark of the language on screen: a comma (4,5) or a dot (4.5). Whichever of the two
  /// is typed, the field shows this one; the app reads both as the decimal mark.
  String _mark = '.';

  String _format(double? v) =>
      v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : v.toString()).replaceAll('.', _mark);

  @override
  void didUpdateWidget(NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only a value changed from outside is written in: one the app did not take (the sizes of a
    // drawn building that would leave it in two pieces) leaves what is being typed alone.
    if (widget.value == oldWidget.value) return;
    final parsed = double.tryParse(_controller.text.replaceAll(',', '.').replaceAll(' ', ''));
    if (parsed != widget.value) _controller.text = _format(widget.value);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    _mark = usesDecimalComma(context.units.language) ? ',' : '.';
    final other = _mark == ',' ? '.' : ',';
    // A value shown before the language was known, or after it changed, takes this language's mark.
    if (_controller.text.contains(other)) {
      _controller.value = _controller.value.copyWith(text: _controller.text.replaceAll(other, _mark));
    }
    final whole = widget.wholeExpected && !widget.money ? looksLikeThousands(_controller.text) : null;
    final field = SizedBox(
      width: widget.width,
      child: TextField(
        controller: _controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        // Digits and one decimal mark (dot or comma) only; nothing else can be typed or pasted.
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          // A dot or a comma typed becomes the language's decimal mark (same length: the cursor stays).
          TextInputFormatter.withFunction((old, value) => value.copyWith(text: value.text.replaceAll(other, _mark))),
          TextInputFormatter.withFunction(
            (old, value) {
              final shape = RegExp(widget.money ? r'^\d*([.,]\d{0,2})?$' : r'^\d*[.,]?\d*$').hasMatch(value.text);
              final number = double.tryParse(value.text.replaceAll(',', '.')) ?? 0;
              return shape && number <= widget.max ? value : old;
            },
          ),
        ],
        style: TextStyle(fontSize: 15, color: p.text),
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hint,
          // A suffix icon, unlike suffixText, shows the unit before the field is touched.
          suffixIcon: widget.suffix == null
              ? null
              : Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12, start: 6),
                  child: Text(widget.suffix!, style: TextStyle(fontSize: 12.5, color: p.muted)),
                ),
          suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          enabledBorder: widget.missing
              ? OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: p.error, width: 1),
                )
              : null,
        ),
        onChanged: (text) {
          final t = text.replaceAll(',', '.').replaceAll(' ', '');
          widget.onChanged(t.isEmpty ? null : double.tryParse(t));
          setState(() {}); // the note below follows what is typed
        },
      ),
    );
    // Its own width also where the page stretches its children (Gál Timea, 2026-12-04: a field as
    // wide as the page looked wrong).
    if (whole == null) return Align(alignment: AlignmentDirectional.centerStart, widthFactor: 1, child: field);
    final t = context.t;
    final language = context.units.language;
    // What the app takes it for: "1.200" is 1.2 (trailing zeros dropped), written the language's way.
    final parts = _controller.text.trim().replaceAll(',', '.').split('.');
    final fraction = parts[1].replaceFirst(RegExp(r'0+$'), '');
    final decimal = fraction.isEmpty ? parts[0] : '${parts[0]}${usesDecimalComma(language) ? ',' : '.'}$fraction';
    // Wider than the field, so the note reads in one or two lines.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(alignment: AlignmentDirectional.centerStart, widthFactor: 1, child: field),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: math.max(widget.width, 300)),
          child: FieldWarning(
            t.numberMaybeGroupedFor(decimal, whole),
            action: whole,
            onAction: () {
              _controller.text = whole;
              widget.onChanged(double.tryParse(whole));
              setState(() {});
            },
          ),
        ),
      ],
    );
  }
}

/// A short drop-down (months, units).
class SmallDropdown<T> extends StatelessWidget {
  const SmallDropdown({super.key, required this.value, required this.values, required this.label, required this.onChanged, this.width = 150});

  final T value;
  final List<T> values;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  /// The field is at least this wide; wider when a choice needs it.
  final double width;

  /// As on the installers page (Gál Timea, 2026-12-16): no box, a line under it, the field itself is the search,
  /// the list as wide as the field; it shines when clicked and when a value is picked.
  @override
  Widget build(BuildContext context) => SearchDropdown<T>(
        selected: value,
        text: label(value),
        minWidth: width,
        items: [for (final v in values) DropdownChoice(v, label(v))],
        onPicked: (v) {
          if (v != null) onChanged(v);
        },
      );
}

/// Question with an optional helper line, used inside a step for second questions.
class SubQuestion extends StatelessWidget {
  const SubQuestion(this.text, {super.key, this.helper});

  final String text;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
          if (helper != null) Text(helper!, style: TextStyle(fontSize: 13, color: p.muted)),
        ],
      ),
    );
  }
}

/// How many people live there (KAN-341, Gál Timea, 2026-12-15; look: sketch 9, 2026-12-20): a white row,
/// the label on the left, minus, a number that can be typed, and plus on the right. From 1 to [max]; a larger number typed
/// becomes [max] (the backend's limit too). Above [warnAbove] a yellow note asks whether it is right, but
/// the person can go on.
class PeopleCount extends StatefulWidget {
  const PeopleCount({super.key, required this.value, required this.onChanged});

  static const int max = 30;
  static const int warnAbove = 20;

  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  State<PeopleCount> createState() => _PeopleCountState();
}

class _PeopleCountState extends State<PeopleCount> {
  late final TextEditingController _controller = TextEditingController(text: widget.value?.toString() ?? '');

  @override
  void didUpdateWidget(PeopleCount oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shown = int.tryParse(_controller.text);
    if (widget.value != shown) _controller.text = widget.value?.toString() ?? '';
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _set(int? v) {
    _controller.text = v?.toString() ?? '';
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.t;
    final v = widget.value;
    // Sketch 9 (Gál Timea, 2026-12-20): a white row, the label on the left, minus, number and plus on the right.
    Widget button(IconData icon, String tip, VoidCallback? onPressed) => IconButton.outlined(
          icon: Icon(icon, size: 18),
          tooltip: tip,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            minimumSize: const Size(40, 40),
            fixedSize: const Size(40, 40),
            foregroundColor: p.primary,
            side: BorderSide(color: p.border),
          ),
        );
    final number = SizedBox(
      width: 44,
      child: TextField(
        controller: _controller,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
          // More than the maximum becomes the maximum (Gál Timea, 2026-12-15).
          TextInputFormatter.withFunction((old, value) {
            final n = int.tryParse(value.text);
            if (n == null || n <= PeopleCount.max) return value;
            const text = '${PeopleCount.max}';
            return const TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
          }),
        ],
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text),
        decoration: const InputDecoration(
          isDense: true,
          hintText: '–',
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 6),
        ),
        onChanged: (text) {
          final n = int.tryParse(text);
          widget.onChanged(n == null || n < 1 ? null : n);
        },
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 10, 8),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                Icon(Icons.people_outline_rounded, size: 20, color: p.green),
                const SizedBox(width: 10),
                Expanded(child: Text(t.peopleRow, style: TextStyle(fontSize: 15, color: p.text))),
                button(Icons.remove_rounded, t.peopleFewer, v != null && v > 1 ? () => _set(v - 1) : null),
                const SizedBox(width: 6),
                number,
                const SizedBox(width: 6),
                button(Icons.add_rounded, t.peopleMore,
                    v == null || v < PeopleCount.max ? () => _set(v == null ? 1 : v + 1) : null),
              ],
            ),
          ),
          if (v != null && v > PeopleCount.warnAbove) FieldWarning(t.peopleManyWarn),
        ],
      ),
    );
  }
}

/// A warning under a field ("This is very high for a home").
class FieldWarning extends StatelessWidget {
  const FieldWarning(this.text, {super.key, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: p.sunDeep),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: TextStyle(fontSize: 12.5, color: p.text))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}
