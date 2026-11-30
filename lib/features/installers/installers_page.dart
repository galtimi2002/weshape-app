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
import '../assessment/page_frame.dart';

/// The installing companies (Timi, 2026-11-30): only the person's country is set at first, everything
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

/// Corners: rounded, but only a little (Timi, 2026-11-30).
const _radius = 6.0;

class _InstallersPageState extends State<InstallersPage> {
  late String _country =
      Countries.isKnown(widget.countryCode) ? widget.countryCode!.toUpperCase() : 'RO';
  String? _region;
  final Set<InstallerSystem> _systems = {};
  late Future<InstallerList> _list;

  /// The regions offered stay those of the whole country, also while one is picked.
  List<String> _regions = const [];
  bool _categoriesOpen = false;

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
      if (mounted && _region == null) setState(() => _regions = l.regions);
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
      children: [
        PageTitle(t.navInstallers),
        const SizedBox(height: 18),
        if (phone) _categoryList(context) else _categoryChips(context),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [_countryField(context), _regionField(context)],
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
            final filtered = _region != null || _systems.isNotEmpty;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t.installersResultsFor(list.companies.length), style: TextStyle(fontSize: 13, color: p.muted)),
                const SizedBox(height: 10),
                if (list.companies.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(filtered ? t.installersNone : t.installersEmpty,
                        style: TextStyle(fontSize: 14, color: p.muted)),
                  ),
                for (final c in list.companies) ...[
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

  /// Wide screens: every category as a chip to tick.
  Widget _categoryChips(BuildContext context) {
    final t = context.t;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final s in InstallerSystem.values)
          _Chip(
            key: ValueKey('system-${s.code}'),
            label: s.label(t),
            on: _systems.contains(s),
            onTap: () => _change(() => _systems.contains(s) ? _systems.remove(s) : _systems.add(s)),
          ),
      ],
    );
  }

  /// Phones: one "Category" field that opens a list of ticks.
  Widget _categoryList(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final label = switch (_systems.length) {
      0 => t.installersCategory,
      1 => _systems.first.label(t),
      final n => t.installersCategoryCountFor(n),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const ValueKey('categories'),
          borderRadius: BorderRadius.circular(_radius),
          onTap: () => setState(() => _categoriesOpen = !_categoriesOpen),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border.all(color: p.border),
              borderRadius: BorderRadius.circular(_radius),
            ),
            child: Row(
              children: [
                Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: p.text), overflow: TextOverflow.ellipsis)),
                Icon(_categoriesOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: p.muted),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: !_categoriesOpen
              ? const SizedBox(width: double.infinity)
              : Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: p.surface,
                    border: Border.all(color: p.border),
                    borderRadius: BorderRadius.circular(_radius),
                  ),
                  child: Column(
                    children: [
                      for (final s in InstallerSystem.values)
                        InkWell(
                          key: ValueKey('tick-${s.code}'),
                          onTap: () => _change(() => _systems.contains(s) ? _systems.remove(s) : _systems.add(s)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            child: Row(
                              children: [
                                _Tick(on: _systems.contains(s)),
                                const SizedBox(width: 10),
                                Expanded(child: Text(s.label(t), style: TextStyle(fontSize: 13, color: p.text))),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _countryField(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final countries = Countries.sorted(language);
    return _SmallDropdown<String>(
      key: const ValueKey('country'),
      value: _country,
      items: [for (final c in countries) (c.code, '${c.flag}  ${c.name}')],
      onChanged: (code) {
        if (code == null || code == _country) return;
        _change(() {
          _country = code;
          _region = null;
          _regions = const [];
        });
      },
    );
  }

  Widget _regionField(BuildContext context) {
    final t = context.t;
    return _SmallDropdown<String?>(
      key: const ValueKey('region'),
      value: _region,
      hint: t.installersRegion,
      items: [(null, t.installersRegion), for (final r in _regions) (r, r)],
      onChanged: (r) => _change(() => _region = r),
    );
  }
}

/// A small dropdown, 170 px wide (Timi: the country and region fields smaller).
class _SmallDropdown<T> extends StatelessWidget {
  const _SmallDropdown({super.key, required this.value, required this.items, required this.onChanged, this.hint});

  final T value;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 170,
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.border),
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          menuMaxHeight: 380,
          borderRadius: BorderRadius.circular(_radius),
          icon: Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
          hint: hint == null ? null : Text(hint!, style: TextStyle(fontSize: 13, color: p.muted)),
          style: TextStyle(fontSize: 13, color: p.text),
          items: [
            for (final (v, label) in items)
              DropdownMenuItem<T>(value: v, child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(_radius),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: on ? p.selected : p.surface,
            border: Border.all(color: on ? p.primary : p.border),
            borderRadius: BorderRadius.circular(_radius),
          ),
          child: Text(label, style: TextStyle(fontSize: 12.5, color: on ? p.primary : p.muted)),
        ),
      ),
    );
  }
}

class _Tick extends StatelessWidget {
  const _Tick({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final green = Theme.of(context).brightness == Brightness.dark ? installerFrameDark : const Color(0xFF025F42);
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: on ? green : Colors.transparent,
        border: Border.all(color: on ? green : p.muted, width: 1.5),
        borderRadius: BorderRadius.circular(3),
      ),
      child: on ? const Icon(Icons.check_rounded, size: 12, color: Colors.white) : null,
    );
  }
}

/// One company: logo, name, where it works, a few words, what it puts in, its website and phone.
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
                      c.regions.isEmpty ? t.installersWholeCountry : c.regions.join(', '),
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
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in c.systems)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: p.selected, borderRadius: BorderRadius.circular(4)),
                  child: Text(s.label(t), style: TextStyle(fontSize: 11.5, color: p.primary)),
                ),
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
