import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/profile/profile_controller.dart';
import '../i18n/app_localizations.dart';
import '../settings/settings_controller.dart';
import '../theme/weshape_palette.dart';
import 'language_picker.dart';

enum LanguageMenuStyle {
  /// Flag, language name and a chevron: roomy headers.
  full,

  /// Flag and EN/HU code: phone headers.
  compact,

  /// Just the flag: the tightest spots.
  flagOnly,
}

/// The language picker: every language under its own name, with its flag.
/// Picking one switches the whole app at once and, when signed in, saves it
/// to the profile.
class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key, this.style = LanguageMenuStyle.full, this.framed = false});

  final LanguageMenuStyle style;

  /// A box round it; nowhere now: the header and the sign-in pages show it without one (Gál Timea, 2026-12-15).
  final bool framed;


  @override
  Widget build(BuildContext context) {
    final current = context.watch<SettingsController>().language;
    final p = context.palette;
    final t = context.t;

    // A search field over the list: there are too many languages to scroll through.
    return Tooltip(
      message: t.language,
      child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final code = await showLanguagePicker(context, current.code);
        if (code != null && context.mounted) await context.read<ProfileController>().changeLanguage(code);
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: style == LanguageMenuStyle.flagOnly ? 7 : 10, vertical: 6),
        decoration: framed
            ? BoxDecoration(
                color: p.fieldFill,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.fieldBorder),
              )
            : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            VividFlag(current.flag),
            if (style != LanguageMenuStyle.flagOnly) ...[
              const SizedBox(width: 6),
              Text(
                style == LanguageMenuStyle.full ? current.nativeName : current.shortCode,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.text),
              ),
            ],
            if (style == LanguageMenuStyle.full) ...[
              const SizedBox(width: 2),
              Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

/// A flag emoji a little larger and more vivid than the emoji draws it (Gál Timea, 2026-12-15): saturation 1.35.
/// The language menu and the installers' country field use it.
class VividFlag extends StatelessWidget {
  const VividFlag(this.flag, {super.key, this.size = 20});

  final String flag;
  final double size;

  static const _vivid = ColorFilter.matrix(<double>[
    1.2756, -0.2503, -0.0253, 0, 0, //
    -0.0744, 1.0997, -0.0253, 0, 0, //
    -0.0744, -0.2503, 1.3247, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) =>
      ColorFiltered(colorFilter: _vivid, child: Text(flag, style: TextStyle(fontSize: size, height: 1.1)));
}
