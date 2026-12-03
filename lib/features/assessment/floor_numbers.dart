/// How the floors of a building are numbered on its lift buttons where it stands (Gál Timea,
/// 2026-11-30): in some countries the ground floor is the 1st, in some numbers are left out (4,
/// 14, 24 … where 4 sounds like "death"; 13 in the West). We still ask the real level (ground
/// floor 0) and tell people how the numbers map to it there. It goes by the country the
/// building is in, not the person's.
class FloorNumbering {
  const FloorNumbering({this.groundIsOne = false, this.skipsEndingIn4 = false, this.skips13 = false});

  /// The ground floor is floor 1 (not 0).
  final bool groundIsOne;

  /// Numbers ending in 4 are left out (4, 14, 24 …).
  final bool skipsEndingIn4;

  /// 13 is left out.
  final bool skips13;

  static const plain = FloorNumbering();

  /// Where the ground floor is the 1st floor.
  static const _groundOne = {
    'US', 'CA', 'CN', 'TW', 'JP', 'KR', 'KP', 'MN', 'RU', 'UA', 'BY', 'KZ', 'UZ', 'KG', 'TJ', 'TM', 'AM', 'AZ',
    'GE', 'MD', 'LT', 'LV', 'EE', 'FI', 'NO', 'IS', 'PH', 'SG', 'TH', 'VN', 'ID',
  };

  /// Where 4, 14, 24 … are left out, and 13 with them.
  static const _skip4And13 = {'CN', 'HK', 'MO', 'TW', 'SG'};

  /// Where only 4, 14, 24 … are left out.
  static const _skip4 = {'MY'};

  /// Where 13 is left out.
  static const _skip13 = {'US', 'CA'};

  /// The numbering of buildings in [country] (ISO alpha-2); plain (ground floor 0, nothing left
  /// out) when it is not known.
  static FloorNumbering of(String? country) {
    final c = country?.toUpperCase();
    if (c == null) return plain;
    return FloorNumbering(
      groundIsOne: _groundOne.contains(c),
      skipsEndingIn4: _skip4And13.contains(c) || _skip4.contains(c),
      skips13: _skip4And13.contains(c) || _skip13.contains(c),
    );
  }

  /// Ground floor 0 and every number used: what people type is the real level.
  bool get isPlain => !groundIsOne && !skipsEndingIn4 && !skips13;

  int get groundLabel => groundIsOne ? 1 : 0;

  bool skipped(int label) => (skipsEndingIn4 && label % 10 == 4) || (skips13 && label == 13);

  /// Levels above the ground floor of the floor numbered [label] (0: the ground floor).
  int realOf(int label) {
    var real = 0;
    for (var l = groundLabel + 1; l <= label; l++) {
      if (!skipped(l)) real++;
    }
    return real;
  }

  /// The number on the lift button of the floor [real] levels above the ground floor.
  int labelOf(int real) {
    var l = groundLabel, r = 0;
    while (r < real) {
      l++;
      if (!skipped(l)) r++;
    }
    return l;
  }

  /// The numbers left out up to [label].
  List<int> skippedUpTo(int label) => [for (var l = groundLabel + 1; l <= label; l++) if (skipped(l)) l];
}
