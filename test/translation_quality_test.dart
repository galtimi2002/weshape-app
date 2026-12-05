// Checks every language's interface text for the kinds of mistakes that slipped in before:
// the wrong form of address (Sie instead of du in German), a word left in English, a missing
// or misspelt placeholder, a Latin letter hidden inside a Cyrillic word, broken month lists.
//
// The texts are read from the generated lib/core/i18n/strings/strings_<code>.dart files, so
// the test sees exactly what ships. Fix a finding in tool/translations.py, then run
// python3 tool/gen_strings.py.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weshape_app/core/i18n/languages.dart';

/// key -> text for one language, read from its generated Dart file.
Map<String, String> _load(String code) {
  final file = File('lib/core/i18n/strings/strings_$code.dart');
  if (!file.existsSync()) throw StateError('missing ${file.path}');
  final line = RegExp(r"^  (\w+): '((?:[^'\\]|\\.)*)',$");
  final out = <String, String>{};
  for (final l in file.readAsLinesSync()) {
    final m = line.firstMatch(l);
    if (m == null) continue;
    // Unescaped as Dart would: \n is a line break, any other \x is x.
    out[m.group(1)!] = m.group(2)!.replaceAllMapped(RegExp(r'\\(.)'), (e) => e.group(1) == 'n' ? '\n' : e.group(1)!);
  }
  return out;
}

/// A regex whose word boundaries work for any script (Dart's \b only knows ASCII letters).
RegExp _words(String alternatives, {bool caseSensitive = true}) => RegExp(
      '(?<![\\p{L}\\p{M}])($alternatives)(?![\\p{L}\\p{M}])',
      unicode: true,
      caseSensitive: caseSensitive,
    );

/// How the app addresses the user in each language, and the words that would give the
/// other form away. The app speaks informally (tu, du, ты…) wherever that is the friendly,
/// usual tone for an app, and stays polite where the informal form would sound rude:
/// Turkish (siz), Indonesian and Malay (Anda). Only languages where the two forms use
/// clearly different words are listed.
final Map<String, (String, RegExp)> _otherForm = {
  'de': ('du', _words('Sie|Ihr|Ihre|Ihren|Ihrem|Ihrer|Ihres|Ihnen')),
  'nl': ('je', _words('u|uw|U|Uw')),
  'fr': ('tu', _words('vous|votre|vos', caseSensitive: false)),
  'es': ('tú', _words('usted|ustedes')),
  'it': ('tu', _words('Lei|Suo|Sua|Suoi|Sue')),
  'pt': ('tu', _words('você|vocês|o senhor|a senhora', caseSensitive: false)),
  'ro': ('tu', _words('dumneavoastră|dvs|Faceți|Modificați|Ștergeți|Introduceți|Alegeți|Apăsați|Încercați|Selectați|Verificați|Adăugați|Marcați')),
  'pl': ('ty', _words('Pan|Pani|Państwo|Pana')),
  'cs': ('ty', _words('vy|vás|vám|vámi|váš|vaše|vašeho|vašemu|vašem|vaši|vašich|vašim|jste|byste', caseSensitive: false)),
  'sk': ('ty', _words('vy|vás|vám|vami|váš|vaše|vášho|vášmu|vašom|vašu|vaši|vašich|vašim|ste', caseSensitive: false)),
  'sl': ('ti', _words('vi|vam|vami|vaš|vaša|vaše|vašo|vašega|vašemu|vašem|vaši|vaših|vašim|ste|boste', caseSensitive: false)),
  'hr': ('ti', _words('vi|vas|vam|vama|vaš|vaša|vaše|vašu|vašeg|vašem|vašoj|vašim|vaših|ste|biste', caseSensitive: false)),
  'bs': ('ti', _words('vi|vas|vam|vama|vaš|vaša|vaše|vašu|vašeg|vašem|vašoj|vašim|vaših|ste|biste', caseSensitive: false)),
  'sr': ('ти', _words('ви|вас|вам|вама|ваш|ваша|ваше|вашу|вашег|вашем|вашој|вашим|ваших|сте|бисте', caseSensitive: false)),
  'mk': ('ти', _words('вие|вас|ваш|ваша|ваше|вашата|вашиот|вашите|вашето|сте', caseSensitive: false)),
  'bg': ('ти', _words('вие|вас|ви|ваш|ваша|ваше|ваши|вашата|вашия|вашият|вашите|сте|бихте', caseSensitive: false)),
  'ru': ('ты', _words('вы|вас|вам|вами|ваш|ваша|ваше|ваши|вашего|вашей|вашу|вашем|вашему|вашим|ваших', caseSensitive: false)),
  'uk': ('ти', _words('ви|вас|вам|вами|ваш|ваша|ваше|ваші|вашого|вашої|вашу|вашому|вашій|вашою|вашим|ваших|вашими', caseSensitive: false)),
  'be': ('ты', _words('вы|вас|вам|вамі|ваш|ваша|вашы|вашага|вашай|вашу|вашым|вашых|вашымі', caseSensitive: false)),
  'lt': ('tu', _words('jūs|jus|jums|jūsų|jumis', caseSensitive: false)),
  'lv': ('tu', _words('jūs|jums|jūsu|jūsus|jūsējā|jūsējās|jūsējām', caseSensitive: false)),
  'el': ('εσύ', _words('σας|εσείς|είστε', caseSensitive: false)),
  'cy': ('ti', _words('chi|eich|chwi|arnoch|gennych|atoch|ichi|ydych|rydych|oeddech', caseSensitive: false)),
  'et': ('sina', _words('Teie|Teid|Teil')),
  'nb': ('du', _words('Dem|Deres')),
  'ca': ('tu', _words('vostè|vostès')),
  'gl': ('ti', _words('vostede|vostedes')),
  'lb': ('du', _words('Dir|Iech|Ären')),
  'sq': ('ti', _words('Ju|juaj')),
  'tr': ('siz', _words('sen|senin|sana|seni|hesabın|şifreni|ülkeni|bağlantını')),
  'id': ('Anda', _words('kamu|kau|engkau', caseSensitive: false)),
  'ms': ('anda', _words('kamu|kau|engkau', caseSensitive: false)),
};

/// The words of the informal form, per language that uses it. Each such language must use
/// them across the app, so a text that simply avoids addressing the user does not hide a
/// language that was never switched over.
final Map<String, RegExp> _informalWords = {
  'de': _words('du|dich|dir|dein|deine|deinen|deinem|deiner|deines'),
  'nl': _words('je|jij|jou|jouw'),
  'fr': _words('tu|toi|ton|ta|tes|te'),
  'es': _words('tú|tu|tus|te|ti'),
  'it': _words('tu|tuo|tua|tuoi|tue|ti'),
  'pt': _words('tu|teu|tua|teus|tuas|te'),
  'ro': _words('tu|tău|ta|tale|tăi|te|îți|ți'),
  'pl': _words('ty|twój|twoja|twoje|twojego|twoim|ci|cię|ciebie'),
  'cs': _words('ty|tvůj|tvoje|tvého|tvému|tvém|tvou|tvoji|tvá|tvé|tvých|tvým|ti|tě|tebe|tobě|jsi'),
  'sk': _words('ty|tvoj|tvoja|tvoje|tvojho|tvojmu|tvojom|tvoju|tvojej|tvojich|ti|ťa|teba|tebe|si'),
  'sl': _words('ti|te|tvoj|tvoja|tvoje|tvojo|tvojega|tvojemu|tvojem|tvoji|tvojih|tebe|tebi|zate|si'),
  'hr': _words('ti|te|tvoj|tvoja|tvoje|tvoju|tvog|tvom|tvoga|tvojoj|tvojih|tvojim|tebe|tebi|si'),
  'bs': _words('ti|te|tvoj|tvoja|tvoje|tvoju|tvog|tvom|tvoga|tvojoj|tvojih|tvojim|tebe|tebi|si'),
  'sr': _words('ти|те|твој|твоја|твоје|твоју|твог|твом|твојој|твојих|твојим|тебе|теби|си'),
  'mk': _words('ти|те|твој|твоја|твое|твојот|твојата|твоето|твоите|тебе'),
  'bg': _words('ти|те|твой|твоя|твоят|твоето|твоите|теб'),
  'ru': _words('ты|тебя|тебе|тобой|твой|твоя|твоё|твои|твоего|твоей|твоему|твоих|твоим|твою|твоём'),
  'uk': _words('ти|тебе|тобі|твій|твоя|твоє|твої|твого|твоєї|твоїй|твоєю|твоїм|твоїх|твоїми|твою|твоєму'),
  'be': _words('ты|цябе|табе|твой|твая|тваё|твае|твайго|тваёй|тваім|тваіх|тваю'),
  'lt': _words('tu|tau|tave|tavo'),
  'lv': _words('tu|tev|tevi|tavs|tava|tavu|tavā|tavam|tavas|tavai|taviem|tavējā|tavējām'),
  'el': _words('σου|σε|εσύ'),
  'cy': _words('ti|di|dy'),
  'et': _words('sa|sina|sul|sind|sinu|oma'),
  'nb': _words('du|deg|din|ditt|dine'),
  'ca': _words('tu|teu|teva|teus|teves|et|t'),
  'gl': _words('ti|teu|túa|teus|túas|che|te'),
  'lb': _words('du|dech|der|däin|däi|deng|s du'),
  'sq': _words('ti|tënd|tënde|të|tu'),
};

const _cyrillic = {'ru', 'uk', 'bg', 'sr', 'mk', 'be'};

/// Languages written in their own script: Latin letters may appear only as units and names.
const _ownScript = {
  'el', 'ar', 'fa', 'ur', 'hi', 'ne', 'bn', 'pa', 'th', 'my', 'am', 'zh', 'ja', 'ko', ..._cyrillic,
};

/// Latin words allowed in other scripts: units, the brand, abbreviations.
const _latinOk = {
  'Google', 'kWh', 'kWp', 'kW', 'km', 'm', 'W', 'GWh', 'mW', 'K', 'L', 'kg', 'cm', 's', 'ha', 't',
  'C', 'PV', 'k', 'LPG', 'email', 'Email',
  // US units in the unit picker and the note on cords of firewood.
  'ft', 'mi', 'F', 'cord',
  // The letters written on the 3D picture of a flat (its sizes A, B, C), the same everywhere.
  'A', 'B',
  // "3D" (the drawing step) is written the same way everywhere.
  'D',
  // The litre, written small (Gál Timea, 2026-12-04).
  'l',
  // The R-value on US insulation packs and PUR / PIR foam, the same everywhere (Gál Timea, 2026-12-05).
  'R', 'PUR', 'PIR',
  // Brand names of building blocks, the same everywhere (Gál Timea, 2026-12-05).
  'Ytong', 'Siporex', 'Porotherm', 'AAC', 'ALC', 'Q', 'Con',
  // "Plot", the way land is sold in Nigeria and Kenya (Gál Timea, 2026-12-05).
  'Plot', 'plot',
  // PVC (plastic doors and windows), the same everywhere.
  'PVC',
};

final _nonLatinScripts = RegExp(
    '[Ͱ-ϿЀ-ӿ֐-ۿऀ-෿฀-๿က-႟'
    'ሀ-᎟぀-ヿ一-鿿가-힯]');

final _placeholder = RegExp(r'\{\w+\}');

List<String> _sortedPlaceholders(String s) =>
    _placeholder.allMatches(s).map((m) => m.group(0)!).toList()..sort();

void main() {
  final codes = AppLanguages.all.map((l) => l.code).toList();
  final en = _load('en');
  final all = {for (final c in codes) c: _load(c)};

  test('the English file was read', () {
    expect(en.length, greaterThan(400));
    expect(en['signIn'], 'Sign in');
  });

  test('every language has exactly the English keys', () {
    for (final c in codes) {
      expect(all[c]!.keys.toSet(), en.keys.toSet(), reason: c);
    }
  });

  test('no empty texts and no stray spaces', () {
    final problems = <String>[];
    all.forEach((c, t) => t.forEach((k, v) {
          if (v.trim().isEmpty) problems.add('$c.$k is empty');
          if (v != v.trim()) problems.add('$c.$k has a leading or trailing space');
          if (v.contains('  ')) problems.add('$c.$k has a double space');
        }));
    expect(problems, isEmpty);
  });

  test('placeholders match English, and braces are balanced', () {
    final problems = <String>[];
    all.forEach((c, t) => t.forEach((k, v) {
          final want = _sortedPlaceholders(en[k]!);
          final got = _sortedPlaceholders(v);
          if (want.join() != got.join()) problems.add('$c.$k: $got, English has $want');
          final rest = v.replaceAll(_placeholder, '');
          if (rest.contains('{') || rest.contains('}')) problems.add('$c.$k: stray brace in "$v"');
        }));
    expect(problems, isEmpty);
  });

  test('no sentence is left in English', () {
    final problems = <String>[];
    all.forEach((c, t) {
      if (c == 'en') return;
      t.forEach((k, v) {
        final e = en[k]!;
        if (v == e && e.length > 14 && e.contains(' ')) problems.add('$c.$k: "$v"');
      });
    });
    expect(problems, isEmpty);
  });

  test('twelve distinct month names in every language', () {
    for (final c in codes) {
      final months = all[c]!['monthNames']!.split(',');
      expect(months, hasLength(12), reason: c);
      expect(months.every((m) => m.trim().isNotEmpty && m == m.trim()), isTrue, reason: c);
      expect(months.toSet(), hasLength(12), reason: '$c has a month twice');
    }
  });

  test('each language addresses the user one way only (du in German, never Sie)', () {
    final problems = <String>[];
    _otherForm.forEach((c, rule) {
      final (form, other) = rule;
      all[c]!.forEach((k, v) {
        final m = other.firstMatch(v);
        if (m != null) problems.add('$c.$k uses "${m.group(0)}" ($form expected): "$v"');
      });
    });
    expect(problems, isEmpty);
  });

  test('the informal languages really use the informal form, all through the app', () {
    // At least this many texts must address the user with the informal words: far fewer
    // would mean the language was left behind when the app switched to the friendly tone.
    const enough = 20;
    final problems = <String>[];
    _informalWords.forEach((c, words) {
      final n = all[c]!.values.where(words.hasMatch).length;
      if (n < enough) problems.add('$c: only $n texts use the informal form');
    });
    expect(problems, isEmpty);
  });

  test('the polite languages stay polite: Turkish, Indonesian, Malay', () {
    // These keep the polite form on purpose; a single informal word would sound rude.
    for (final c in ['tr', 'id', 'ms']) {
      expect(_informalWords.containsKey(c), isFalse, reason: '$c must stay polite');
      expect(_otherForm[c]!.$1, isNot(equals('tu')));
    }
  });

  test('every informal language is checked for the polite words too', () {
    final missing = _informalWords.keys.where((c) => !_otherForm.containsKey(c)).toList();
    expect(missing, isEmpty);
  });

  test('German writes du and dein in lower case inside a sentence', () {
    // "Prüfe Deine Verbindung" is the old letter-writing style; the app writes "deine".
    final capital = RegExp(r'(?<=[\p{L}\p{N},;–] )(Du|Dich|Dir|Dein|Deine|Deinen|Deinem|Deiner|Deines)(?![\p{L}])', unicode: true);
    final problems = <String>[];
    all['de']!.forEach((k, v) {
      final m = capital.firstMatch(v);
      if (m != null) problems.add('de.$k: "${m.group(0)}" in "$v"');
    });
    expect(problems, isEmpty);
  });

  test('the informal Slavic texts avoid guessing the user is a man or a woman', () {
    // "Ты уверен", "Zakreslil jsi": a past tense or an adjective about the user carries a
    // gender in these languages. The texts are written around it ("Всё нарисовано
    // правильно?"); only the user's own answer "Не уверен" may keep the usual form.
    final gendered = <String, RegExp>{
      'ru': _words('ты (?:\\p{L}+л|уверен|уверена|готов|готова)'),
      'uk': _words('ти (?:\\p{L}+в|\\p{L}+ла|впевнений|впевнена)'),
      'cs': _words('\\p{L}+l(?:a)? jsi|jsi \\p{L}+l(?:a)?'),
      'sk': _words('\\p{L}+l(?:a)? si'),
      'pl': _words('\\p{L}+łeś|\\p{L}+łaś'),
    };
    final problems = <String>[];
    gendered.forEach((c, r) {
      all[c]!.forEach((k, v) {
        final m = r.firstMatch(v);
        if (m != null) problems.add('$c.$k: "${m.group(0)}"');
      });
    });
    expect(problems, isEmpty);
  });

  test('no word mixes Latin and Cyrillic letters (they look alike but are different)', () {
    final mixed = RegExp(r'[\p{L}]*(?:[a-zA-Z][Ѐ-ӿ]|[Ѐ-ӿ][a-zA-Z])[\p{L}]*', unicode: true);
    final problems = <String>[];
    all.forEach((c, t) => t.forEach((k, v) {
          final m = mixed.firstMatch(v);
          if (m != null) problems.add('$c.$k: "${m.group(0)}"');
        }));
    expect(problems, isEmpty);
  });

  test('each language stays in its own script', () {
    final latinWord = RegExp('[A-Za-z]+');
    final problems = <String>[];
    all.forEach((c, t) => t.forEach((k, v) {
          final text = v.replaceAll(_placeholder, '');
          if (_ownScript.contains(c)) {
            final stray = latinWord.allMatches(text).map((m) => m.group(0)!).where((w) => !_latinOk.contains(w));
            if (stray.isNotEmpty) problems.add('$c.$k: Latin "${stray.join(' ')}"');
          } else if (_nonLatinScripts.hasMatch(text)) {
            problems.add('$c.$k: letters from another script in "$v"');
          }
        }));
    expect(problems, isEmpty);
  });

  test('units from English survive the translation', () {
    const units = {'m²': 'м²', 'm³': 'м³', '°C': '°C', 'm/s': 'м/с', 'kWh': 'кВт·'};
    // Firewood measures go by their local names, which say "cubic metre" in their own words
    // (Raummeter, metru ster, stère, складометр).
    const localNames = {'woodUnitStacked', 'woodUnitLoose', 'woodUnitSolid'};
    final problems = <String>[];
    // Languages in their own script may write units their way (м³, 立方米, م³); Cyrillic
    // ones are still checked, with the Cyrillic spelling allowed.
    all.forEach((c, t) {
      if (_ownScript.contains(c) && !_cyrillic.contains(c)) return;
      t.forEach((k, v) {
        if (localNames.contains(k)) return;
        final e = en[k]!;
        units.forEach((latin, cyr) {
          if (e.contains(latin) && !v.contains(latin) && !v.contains(cyr)) {
            problems.add('$c.$k lost "$latin": "$v"');
          }
        });
      });
    });
    expect(problems, isEmpty);
  });

  test('French puts a (narrow) non-breaking space before ? ! : ;', () {
    final bad = RegExp(r'\S[?!:;](\s|$)');
    final problems = <String>[];
    all['fr']!.forEach((k, v) {
      if (bad.hasMatch(v) && !v.contains('://')) problems.add('fr.$k: "$v"');
    });
    expect(problems, isEmpty);
  });

  // Texts a person has reviewed. If one changes by accident, this says so; if it changes on
  // purpose, update it here too.
  group('reviewed texts stay as reviewed', () {
    const reviewed = {
      'de': {
        'signIn': 'Anmelden',
        'signOut': 'Abmelden',
        'createAccount': 'Konto erstellen',
        'forgotPassword': 'Passwort vergessen?',
        'rememberMe': 'Angemeldet bleiben',
        'backToMap': 'Zurück zur Karte',
        'switchToDark': 'Zum dunklen Modus wechseln',
        'signInSubtitle': 'Melde dich bei deinem Konto an',
        'placeHint': 'Gib die Adresse ein oder wähle einen Punkt auf der Karte.',
        'cutsTitle': 'Wie oft fällt bei dir der Strom aus?',
        'srcHint': 'Wähle nur, was du ersetzen möchtest. Was bleiben kann, wie es ist, lässt du weg.',
        'stepNumber': 'Schritt {n}',
      },
      'hu': {
        'signIn': 'Bejelentkezés',
        'signOut': 'Kijelentkezés',
        'createAccount': 'Regisztráció',
        'backToMap': 'Vissza a térképhez',
        'switchToDark': 'Váltás sötét módra',
        'cutsTitle': 'Milyen gyakran megy el az áram?',
        'srcHint': 'Csak azt válaszd ki, amit le szeretnél váltani. Ami maradhat úgy, ahogy van, azt hagyd ki.',
        'stepNumber': '{n}. lépés',
      },
    };
    reviewed.forEach((c, texts) {
      test(c, () {
        texts.forEach((k, v) => expect(all[c]![k], v, reason: '$c.$k'));
      });
    });

    test('hu: replacing something is "lecserél / leváltani", never "kiváltani"', () {
      final wrong = _words('ki szeretnél váltani|kiváltani|kiváltod', caseSensitive: false);
      all['hu']!.forEach((k, v) => expect(wrong.hasMatch(v), isFalse, reason: 'hu.$k: "$v"'));
    });
  });
}
