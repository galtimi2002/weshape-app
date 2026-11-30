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
  const LanguageMenu({super.key, this.style = LanguageMenuStyle.full});

  final LanguageMenuStyle style;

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
        decoration: BoxDecoration(
          color: p.fieldFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.fieldBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(current.flag, style: const TextStyle(fontSize: 16)),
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
