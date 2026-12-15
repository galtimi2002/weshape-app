import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/installers.dart';
import '../../core/i18n/app_localizations.dart';
import '../../core/i18n/countries.dart';
import '../../core/theme/weshape_palette.dart';
import '../../core/web/open_link.dart';
import '../../core/widgets/language_menu.dart';
import '../../core/widgets/shine.dart';
import '../assessment/page_frame.dart';

/// The installing companies (Gál Timea, 2026-11-30): only the person's country is set at first, everything
/// else they narrow themselves (region, categories), and the list is always alphabetical. A company
/// shows its website and, on "Call", its phone number to copy; nothing about the person goes to it.
class InstallersPage extends StatefulWidget {
  const InstallersPage({super.key, required this.countryCode});

  /// The country the person signed up from: the list starts there.
  final String? countryCode;

  @override
  State<InstallersPage> createState() => _InstallersPageState();
}

/// The thin green frame of a company: the "Energy" green of the logo, lighter in the dark.
const installerFrameLight = Color(0xFF15A94B);
const installerFrameDark = Color(0xFF1F9A54);

/// Corners: rounded, but only a little (Gál Timea, 2026-11-30).
const _radius = 6.0;

class _InstallersPageState extends State<InstallersPage> {
  late String _country =
      Countries.isKnown(widget.countryCode) ? widget.countryCode!.toUpperCase() : 'RO';
  String? _region;
  final Set<InstallerSystem> _systems = {};
  late Future<InstallerList> _list;

  /// All of the country's regions (the backend always sends every one) and what they are called.
  List<Region> _regions = const [];
  RegionType? _regionType;

  /// The search: only the company's name, any case and accents ("energie" finds Énergie; Gál Timea,
  /// 2026-12-15). What they install is narrowed with the categories, not here.
  String _query = '';

  bool _matches(Installer c) {
    final q = Countries.fold(_query.trim());
    return q.isEmpty || Countries.fold(c.name).contains(q);
  }

  /// The interface language: the about texts come in it, and the list is alphabetical as it sorts.
  String? _language;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (language != _language) {
      _language = language;
      _load();
    }
  }

  void _load() {
    _list = context.read<ApiClient>().installers(
          country: _country,
          region: _region,
          systems: _systems,
          language: _language,
        );
    _list.then((l) {
      if (mounted && l.country == _country) {
        setState(() {
          _regions = l.regions;
          _regionType = l.regionType;
        });
      }
    }, onError: (_) {});
  }

  void _change(VoidCallback change) {
    setState(() {
      change();
      _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final phone = MediaQuery.sizeOf(context).width < 700;

    return PageFrame(
      maxWidth: 880,
      // On a laptop everything starts on the left; on a large monitor it stays in the middle (Gál Timea, 2026-12-15).
      startOnLaptop: true,
      children: [
        PageTitle(t.navInstallers),
        const SizedBox(height: 18),
        // As on the saved assessments: no box, the page's own background, a faint line under it.
        TextField(
          key: const ValueKey('installers-search'),
          onChanged: (v) => setState(() => _query = v),
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w300, color: p.text),
          decoration: InputDecoration(
            hintText: t.installersSearch,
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
        const SizedBox(height: 16),
        _categories(context, phone: phone),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [_countryField(context), if (_regions.isNotEmpty) _regionField(context)],
        ),
        const SizedBox(height: 16),
        FutureBuilder<InstallerList>(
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
            final list = snap.data!;
            final shown = list.companies.where(_matches).toList();
            final searching = _query.trim().isNotEmpty;
            final filtered = _region != null || _systems.isNotEmpty;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t.installersResultsFor(shown.length), style: TextStyle(fontSize: 13, color: p.muted)),
                const SizedBox(height: 10),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                        searching && list.companies.isNotEmpty
                            ? t.savedNoMatch
                            : (filtered ? t.installersNone : t.installersEmpty),
                        style: TextStyle(fontSize: 14, color: p.muted)),
                  ),
                for (final c in shown) ...[
                  InstallerCard(company: c),
                  const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  /// The categories to narrow the list with (Gál Timea, 2026-12-15): no boxes, an icon and the name. On a
  /// computer in a row with a dot between them; on a phone in two even columns. A ticked one turns blue and
  /// bold, with a line under it, and shines as a ticked option does.
  Widget _categories(BuildContext context, {required bool phone}) {
    final t = context.t;
    final p = context.palette;
    Widget item(InstallerSystem s) => _Category(
          key: ValueKey('system-${s.code}'),
          icon: systemIcon(s),
          label: s.label(t),
          on: _systems.contains(s),
          onTap: () => _change(() => _systems.contains(s) ? _systems.remove(s) : _systems.add(s)),
        );
    // Even columns: four on a computer, two on a phone (Gál Timea, 2026-12-15). On a computer a dot between
    // the ones of a row, none after the last of a row.
    final columns = phone ? 2 : 4;
    const all = InstallerSystem.values;
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        runSpacing: 2,
        children: [
          for (final (i, s) in all.indexed)
            SizedBox(
              width: box.maxWidth / columns,
              child: Row(
                children: [
                  Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: item(s))),
                  if (!phone && i % columns != columns - 1 && i != all.length - 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text('·', style: TextStyle(fontSize: 14, color: p.muted)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _countryField(BuildContext context) {
    final t = context.t;
    final language = Localizations.localeOf(context).languageCode;
    final countries = Countries.sorted(language);
    final current = _first(countries, (c) => c.code == _country);
    return _SearchDropdown<String>(
      key: const ValueKey('country'),
      name: 'country',
      selected: _country,
      text: current == null ? _country : current.name,
      leading: current?.flag,
      searchHint: t.country,
      noResults: t.noResults,
      items: [
        for (final c in countries)
          _Item(c.code, c.name, leading: c.flag, matches: (q) => Countries.matches(c, q)),
      ],
      onPicked: (code) {
        if (code == null || code == _country) return;
        _change(() {
          _country = code;
          _region = null;
          _regions = const [];
          _regionType = null;
        });
      },
    );
  }

  Widget _regionField(BuildContext context) {
    final t = context.t;
    final label = (_regionType ?? RegionType.region).label(t);
    final current = _first(_regions, (r) => r.code == _region);
    return _SearchDropdown<String>(
      key: const ValueKey('region'),
      name: 'region',
      selected: _region,
      text: current?.name,
      hint: label,
      searchHint: label,
      noResults: t.noResults,
      all: label,
      items: [
        for (final r in _regions)
          _Item(r.code, r.name,
              matches: (q) => Countries.fold(r.name).contains(Countries.fold(q.trim())) ||
                  r.code.toLowerCase().contains(q.trim().toLowerCase())),
      ],
      onPicked: (code) {
        if (code == _region) return;
        _change(() => _region = code);
      },
    );
  }
}

E? _first<E>(Iterable<E> list, bool Function(E) test) {
  for (final e in list) {
    if (test(e)) return e;
  }
  return null;
}

/// One choice in a [_SearchDropdown]: its value, the text shown, and how a search finds it.
class _Item<T> {
  const _Item(this.value, this.label, {this.leading, required this.matches});

  final T value;
  final String label;

  /// A flag before the text, for countries.
  final String? leading;
  final bool Function(String query) matches;
}

/// A field as wide as its longest choice, whose list opens downward right under it, as wide as the field (Gál
/// Timea, 2026-12-01 and 2026-12-15). The field itself is the search: clicked, the list opens and what is typed
/// narrows it. The search ignores case and accents: "iasi" finds Iași. [all], when given, is the first row and
/// clears the choice (the region field's "every region").
class _SearchDropdown<T> extends StatefulWidget {
  const _SearchDropdown({
    super.key,
    required this.name,
    required this.selected,
    required this.text,
    required this.items,
    required this.onPicked,
    required this.searchHint,
    required this.noResults,
    this.hint,
    this.all,
    this.leading,
  });

  /// The flag before the country's name in the field.
  final String? leading;

  /// For the keys of the search box and the rows: "$name-search", "$name-item-$value".
  final String name;
  final T? selected;

  /// What the field shows for the choice; null: [hint].
  final String? text;
  final String? hint;
  final String? all;
  final List<_Item<T>> items;
  final ValueChanged<T?> onPicked;
  final String searchHint;
  final String noResults;

  @override
  State<_SearchDropdown<T>> createState() => _SearchDropdownState<T>();
}

class _SearchDropdownState<T> extends State<_SearchDropdown<T>> {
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
    _width = (widest + flags + 64).clamp(170.0, 380.0);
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

  List<_Item<T>> get _shown =>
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
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_radius),
              side: BorderSide(color: p.border),
            ),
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
                            child: Text(widget.noResults, style: TextStyle(fontSize: 13, color: p.muted)),
                          )
                        : ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            children: [
                              if (widget.all != null && !searching)
                                _row(context, null, widget.all!, null, muted: true),
                              for (final i in shown) _row(context, i.value, i.label, i.leading),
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

  Widget _row(BuildContext context, T? value, String label, String? leading, {bool muted = false}) {
    final p = context.palette;
    final on = value == widget.selected;
    // The mouse over a row shines it, as over a category (Gál Timea, 2026-12-15).
    return _HoverShine(
      child: InkWell(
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
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: muted ? p.muted : p.text)),
              ),
              if (on) Icon(Icons.check_rounded, size: 16, color: p.primary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shines its child once each time the mouse comes over it.
class _HoverShine extends StatefulWidget {
  const _HoverShine({required this.child});

  final Widget child;

  @override
  State<_HoverShine> createState() => _HoverShineState();
}

class _HoverShineState extends State<_HoverShine> {
  int _hovers = 0;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hovers++),
        child: Shine(on: false, pulse: _hovers, radius: 0, child: widget.child),
      );
}

/// One category to tick: its icon and name, no box. The mouse over it shines it once, so it reads as something
/// to click (Gál Timea, 2026-12-15); ticked: blue, bold, a line under it, and a shine.
class _Category extends StatefulWidget {
  const _Category({super.key, required this.icon, required this.label, required this.on, required this.onTap});

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_Category> createState() => _CategoryState();
}

class _CategoryState extends State<_Category> {
  /// Each time the mouse comes over it: one more shine.
  int _hovers = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = widget.on;
    final color = on ? p.primary : p.muted;
    return Semantics(
      button: true,
      selected: on,
      child: Shine(
        on: on,
        pulse: _hovers,
        radius: _radius,
        child: InkWell(
          borderRadius: BorderRadius.circular(_radius),
          onTap: widget.onTap,
          onHover: (inside) {
            if (inside) setState(() => _hovers++);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 16, color: on ? p.primary : p.primary.withValues(alpha: 0.75)),
                const SizedBox(width: 5),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.only(bottom: 2),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: on ? p.primary : Colors.transparent, width: 1.5)),
                    ),
                    child: Text(
                      widget.label,
                      style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w700 : FontWeight.w400, color: color),
                    ),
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

class InstallerCard extends StatefulWidget {
  const InstallerCard({super.key, required this.company});

  final Installer company;

  @override
  State<InstallerCard> createState() => _InstallerCardState();
}

class _InstallerCardState extends State<InstallerCard> {
  bool _showPhone = false;
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final phone = MediaQuery.sizeOf(context).width < 700;
    final c = widget.company;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      key: ValueKey('installer-${c.id}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: dark ? installerFrameDark : installerFrameLight),
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Logo(company: c),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
                    const SizedBox(height: 2),
                    Text(
                      c.regions.isEmpty ? t.installersWholeCountry : c.regions.map((r) => r.name).join(', '),
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (c.about != null) ...[
            const SizedBox(height: 10),
            Text(c.about!, style: TextStyle(fontSize: 13.5, height: 1.45, color: p.text)),
          ],
          const SizedBox(height: 10),
          // What they install: an icon and its name, no box (Gál Timea, 2026-12-15, sketch 5). On a computer a dot
          // between them; on a phone, where the lines break often, only a wider space.
          Wrap(
            spacing: phone ? 14 : 0,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (i, s) in c.systems.indexed) ...[
                if (i > 0 && !phone)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    child: Text('·', style: TextStyle(fontSize: 13, color: p.muted)),
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(systemIcon(s), size: 15, color: p.primary),
                    const SizedBox(width: 4),
                    Text(s.label(t), style: TextStyle(fontSize: 12.5, color: p.muted)),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (c.website != null)
                _Action(
                  key: const ValueKey('website'),
                  icon: Icons.language_rounded,
                  label: _host(c.website!),
                  onTap: () => openLink(c.website!),
                ),
              if (c.phone != null)
                if (!_showPhone)
                  _Action(
                    key: const ValueKey('call'),
                    icon: Icons.phone_outlined,
                    label: t.installersCall,
                    onTap: () => setState(() => _showPhone = true),
                  )
                else
                  _PhoneShown(
                    phone: c.phone!,
                    copied: _copied,
                    onCopy: () async {
                      await Clipboard.setData(ClipboardData(text: c.phone!));
                      if (mounted) setState(() => _copied = true);
                    },
                  ),
            ],
          ),
        ],
      ),
    );
  }

  /// "solarnord.ro" from "https://www.solarnord.ro/".
  static String _host(String url) {
    final host = Uri.tryParse(url)?.host ?? url;
    return host.startsWith('www.') ? host.substring(4) : host;
  }
}

/// The icon of what a company installs.
IconData systemIcon(InstallerSystem s) => switch (s) {
      InstallerSystem.rooftopPv => Icons.solar_power_outlined,
      InstallerSystem.plugInPv => Icons.balcony_outlined,
      InstallerSystem.battery => Icons.battery_charging_full_rounded,
      InstallerSystem.solarWaterHeater => Icons.wb_sunny_outlined,
      InstallerSystem.airHeatPump => Icons.air_rounded,
      InstallerSystem.groundHeatPump => Icons.thermostat_rounded,
      InstallerSystem.smallWind => Icons.wind_power_outlined,
      InstallerSystem.microHydro => Icons.water_drop_outlined,
      InstallerSystem.logBoiler => Icons.local_fire_department_outlined,
      InstallerSystem.pelletBoiler => Icons.grain_rounded,
      InstallerSystem.biogas => Icons.recycling_rounded,
    };

class _Logo extends StatelessWidget {
  const _Logo({required this.company});

  final Installer company;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initials = company.name.trim().split(RegExp(r'\s+')).take(2).map((w) => w.characters.first.toUpperCase()).join();
    final fallback = Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.selected, borderRadius: BorderRadius.circular(_radius)),
      child: Text(initials, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.primary)),
    );
    if (company.logo == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(_radius),
      child: Image.network(
        context.read<ApiClient>().urlOf(company.logo!),
        width: 42,
        height: 42,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}

/// Website and Call: framed in the main colour so they show on white too.
class _Action extends StatelessWidget {
  const _Action({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(_radius),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            border: Border.all(color: p.primary),
            borderRadius: BorderRadius.circular(_radius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: p.primary),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.primary)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The number, selectable, with a button that copies it.
class _PhoneShown extends StatelessWidget {
  const _PhoneShown({required this.phone, required this.copied, required this.onCopy});

  final String phone;
  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    return Container(
      key: const ValueKey('phone'),
      padding: const EdgeInsets.fromLTRB(12, 3, 4, 3),
      decoration: BoxDecoration(
        color: p.selected,
        border: Border.all(color: p.primary),
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectableText(phone, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.text)),
          const SizedBox(width: 6),
          TextButton.icon(
            key: const ValueKey('copy'),
            style: TextButton.styleFrom(
              foregroundColor: p.primary,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 30),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_radius)),
            ),
            onPressed: onCopy,
            icon: Icon(copied ? Icons.check_rounded : Icons.copy_rounded, size: 15),
            label: Text(copied ? t.installersCopied : t.installersCopy, style: const TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
