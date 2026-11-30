import 'package:flutter/material.dart';

import '../i18n/languages.dart';
import '../theme/weshape_palette.dart';
import 'language_picker.dart';

/// Language choice inside a form (registration), flags and native names.
class LanguageField extends StatelessWidget {
  const LanguageField({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lang = AppLanguages.all.firstWhere((l) => l.code == value, orElse: () => AppLanguages.all.first);
    // Opens the list with a search field on top (there are many languages).
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final code = await showLanguagePicker(context, value);
        if (code != null) onChanged(code);
      },
      child: InputDecorator(
        decoration: const InputDecoration(),
        child: Row(
          children: [
            Text(lang.flag, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 10),
            Expanded(child: Text(lang.nativeName, style: TextStyle(fontSize: 14, color: p.text))),
            Text(lang.shortCode, style: TextStyle(fontSize: 11, color: p.muted)),
            const SizedBox(width: 6),
            Icon(Icons.search_rounded, size: 18, color: p.muted),
          ],
        ),
      ),
    );
  }
}
