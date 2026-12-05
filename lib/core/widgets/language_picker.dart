import 'package:flutter/material.dart';

import '../i18n/app_localizations.dart';
import '../i18n/languages.dart';
import '../theme/weshape_palette.dart';

/// Every language in a list with a search field on top (Gál Timea, 2026-11-30: there are too many
/// to scroll through): typing a few letters of its own name, its English name or its code
/// finds it. Returns the code picked, or null.
Future<String?> showLanguagePicker(BuildContext context, String current) => showDialog<String>(
      context: context,
      builder: (_) => _LanguagePicker(current: current),
    );

/// English names, so "German" or "hung" finds a language too.
const _english = {
  'en': 'English', 'hu': 'Hungarian', 'ro': 'Romanian', 'de': 'German', 'fr': 'French', 'es': 'Spanish',
  'it': 'Italian', 'pt': 'Portuguese', 'nl': 'Dutch', 'pl': 'Polish', 'hr': 'Croatian', 'fi': 'Finnish',
  'ru': 'Russian', 'tr': 'Turkish', 'zh': 'Chinese', 'sv': 'Swedish', 'da': 'Danish', 'el': 'Greek',
  'ja': 'Japanese', 'ko': 'Korean', 'hi': 'Hindi', 'ar': 'Arabic', 'bn': 'Bengali', 'id': 'Indonesian',
  'vi': 'Vietnamese', 'cs': 'Czech', 'sk': 'Slovak', 'bg': 'Bulgarian', 'sl': 'Slovenian', 'lt': 'Lithuanian',
  'lv': 'Latvian', 'et': 'Estonian', 'ga': 'Irish', 'mt': 'Maltese', 'uk': 'Ukrainian', 'sr': 'Serbian',
  'nb': 'Norwegian', 'sq': 'Albanian', 'mk': 'Macedonian', 'bs': 'Bosnian', 'ca': 'Catalan', 'be': 'Belarusian',
  'is': 'Icelandic', 'lb': 'Luxembourgish', 'eu': 'Basque', 'gl': 'Galician', 'cy': 'Welsh', 'ur': 'Urdu',
  'sw': 'Swahili', 'fa': 'Persian Farsi', 'pa': 'Punjabi', 'ha': 'Hausa', 'tl': 'Tagalog Filipino', 'th': 'Thai',
  'ms': 'Malay', 'am': 'Amharic', 'yo': 'Yoruba', 'my': 'Burmese Myanmar', 'ne': 'Nepali',
};

/// Lower case, without accents, so "cestina" finds Čeština.
/// Lower case, accents taken off: what a search matches on (also used by SearchSelect).
String foldForSearch(String s) {
  const from = 'áàâäãåāăąçćčďéèêëēėęěíìîïīįłñńňóòôöõőøōŕřśšşșťţțúùûüűūůýÿźžżß';
  const to = 'aaaaaaaaacccdeeeeeeeeiiiiiilnnnooooooooorrssssttttuuuuuuuyyzzzs';
  final lower = s.toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    out.write(i >= 0 ? to[i] : ch);
  }
  return out.toString();
}

class _LanguagePicker extends StatefulWidget {
  const _LanguagePicker({required this.current});

  final String current;

  @override
  State<_LanguagePicker> createState() => _LanguagePickerState();
}

class _LanguagePickerState extends State<_LanguagePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = context.palette;
    final q = foldForSearch(_query.trim());
    final shown = [
      for (final lang in AppLanguages.all)
        if (q.isEmpty ||
            foldForSearch(lang.nativeName).contains(q) ||
            foldForSearch(_english[lang.code] ?? '').contains(q) ||
            lang.code.startsWith(q))
          lang,
    ];
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                autofocus: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: t.searchLanguage,
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
                onSubmitted: (_) {
                  if (shown.length == 1) Navigator.of(context).pop(shown.first.code);
                },
              ),
            ),
            Flexible(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(t.noResults, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 8),
                      children: [
                        for (final lang in shown)
                          InkWell(
                            onTap: () => Navigator.of(context).pop(lang.code),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                              child: Row(
                                children: [
                                  Text(lang.flag, style: const TextStyle(fontSize: 18)),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      lang.nativeName,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: p.text,
                                        fontWeight: lang.code == widget.current ? FontWeight.w600 : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  Text(lang.shortCode, style: TextStyle(fontSize: 11, color: p.muted, letterSpacing: 0.5)),
                                  const SizedBox(width: 8),
                                  Icon(Icons.check_rounded,
                                      size: 16, color: lang.code == widget.current ? p.primary : Colors.transparent),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
