import 'dart:math' as math;

/// Surname particles accepted as an alternate surname initial in 3+ word names
/// (mirrors `functions/pvp_engine.js:SURNAME_PARTICLES`).
const Set<String> kLetterSurnameParticles = {
  'de',
  'van',
  'von',
  'di',
  'da',
  'del',
  'della',
  'el',
  'al',
  'ben',
  'bin',
  'ter',
  'ten',
  'la',
  'le',
  'lo',
  'st',
  'san',
};

const Map<String, String> _foldCharMap = {
  // Handle Turkish dotted/dotless I explicitly before lowercasing.
  'İ': 'i',
  'I': 'i',
  'ı': 'i',
  'Ç': 'c',
  'ç': 'c',
  'Ş': 's',
  'ş': 's',
  'Ö': 'o',
  'ö': 'o',
  'Ü': 'u',
  'ü': 'u',
  'Ğ': 'g',
  'ğ': 'g',
  'ß': 'ss',
  'ø': 'o',
  'Ø': 'o',
  'ł': 'l',
  'Ł': 'l',
  'đ': 'd',
  'Đ': 'd',
  'á': 'a',
  'à': 'a',
  'ä': 'a',
  'â': 'a',
  'ã': 'a',
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'é': 'e',
  'è': 'e',
  'ë': 'e',
  'ê': 'e',
  'ē': 'e',
  'ė': 'e',
  'ę': 'e',
  'í': 'i',
  'ì': 'i',
  'ï': 'i',
  'î': 'i',
  'ī': 'i',
  'į': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'õ': 'o',
  'ō': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ū': 'u',
  'ų': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ć': 'c',
  'č': 'c',
  'ñ': 'n',
  'ń': 'n',
  'ň': 'n',
  'š': 's',
  'ś': 's',
  'ž': 'z',
  'ź': 'z',
  'ż': 'z',
  'æ': 'ae',
  'œ': 'oe',
  'ð': 'd',
  'þ': 'th',
};

final RegExp _nonAsciiAlnum = RegExp(r'[^a-z0-9]');
final RegExp _asciiLetterStart = RegExp(r'^[a-z]');
final RegExp _whitespace = RegExp(r'\s+');

/// Folds Turkish letters and Latin diacritics into lowercase ASCII alphanumeric
/// characters (handling `'İ'` before `toLowerCase()` so no stray combining dot
/// remains).
String foldLetterToken(String raw) {
  final buf = StringBuffer();
  for (final rune in raw.trim().runes) {
    final ch = String.fromCharCode(rune);
    final mapped = _foldCharMap[ch];
    if (mapped != null) {
      buf.write(mapped);
    } else if (rune == 0x0307) {
      // Skip combining dot above.
      continue;
    } else {
      final lower = ch.toLowerCase();
      buf.write(_foldCharMap[lower] ?? lower);
    }
  }
  return buf.toString().replaceAll(_nonAsciiAlnum, '');
}

/// Returns the canonical unordered pair key for two uppercase initials.
String letterPairKey(String a, String b) {
  final ua = a.toUpperCase();
  final ub = b.toUpperCase();
  return ua.compareTo(ub) <= 0 ? '$ua$ub' : '$ub$ua';
}

/// Returns all accepted unordered initial-pair keys for a full name:
/// - First + last word (always for 2+ word names).
/// - Hyphenated surnames (e.g. En-Nesyri): also accepts letter after hyphen.
/// - Surname particles (`de`, `van`, `di`, `el`, etc. in 3+ word names):
///   also accepts the particle's first letter.
Set<String> letterInitialPairs(String fullName) {
  final tokens = fullName
      .trim()
      .split(_whitespace)
      .where((t) => _asciiLetterStart.hasMatch(foldLetterToken(t)))
      .toList(growable: false);
  final out = <String>{};
  if (tokens.length < 2) return out;

  final firstFolded = foldLetterToken(tokens.first);
  final rawLast = tokens.last;
  final lastFolded = foldLetterToken(rawLast);
  if (firstFolded.isEmpty || lastFolded.isEmpty) return out;

  final first = firstFolded[0].toUpperCase();
  final last = lastFolded[0].toUpperCase();
  out.add(letterPairKey(first, last));

  if (rawLast.contains('-')) {
    final parts = rawLast
        .split('-')
        .map(foldLetterToken)
        .where((w) => w.isNotEmpty && _asciiLetterStart.hasMatch(w))
        .toList(growable: false);
    if (parts.length >= 2) {
      out.add(letterPairKey(first, parts.last[0].toUpperCase()));
    }
  }

  if (tokens.length >= 3) {
    var particleStart = -1;
    for (var k = tokens.length - 2; k >= 1; k--) {
      if (kLetterSurnameParticles.contains(foldLetterToken(tokens[k]))) {
        particleStart = k;
      } else {
        break;
      }
    }
    if (particleStart >= 1) {
      final pFolded = foldLetterToken(tokens[particleStart]);
      if (pFolded.isNotEmpty) {
        out.add(letterPairKey(first, pFolded[0].toUpperCase()));
      }
    }
  }

  return out;
}

/// Returns accepted initial-pair keys for a player.
/// Single-word canonical names (e.g. Alisson, Rodri, Neymar) fall back to
/// their verified 2+ word aliases.
Set<String> letterPlayerPairs(String name, Iterable<String> aliases) {
  final primary = letterInitialPairs(name);
  if (primary.isNotEmpty) return primary;
  final out = <String>{};
  for (final alias in aliases) {
    out.addAll(letterInitialPairs(alias));
  }
  return out;
}

/// Picks two boards of [boardSize] letters such that every `(a, b)` intersection
/// has at least [minPopular] unused popular candidates, falling back cleanly
/// (`4 -> 2 -> 1`) for small synthetic test pools.
({List<String> user, List<String> bot})? buildLetterBoards({
  required Map<String, List<int>> popularByPair,
  required List<String> alphabet,
  required Set<int> usedIds,
  required math.Random random,
  int boardSize = 6,
  int minPopular = 4,
}) {
  if (alphabet.length < boardSize) return null;

  int popCount(String a, String b, int threshold) {
    final arr = popularByPair[letterPairKey(a, b)];
    if (arr == null || arr.length < threshold) return 0;
    if (usedIds.isEmpty) return arr.length;
    var n = 0;
    for (var i = 0; i < arr.length; i++) {
      if (!usedIds.contains(arr[i]) && ++n >= threshold) return n;
    }
    return n;
  }

  List<String> shuffled(List<String> src) {
    final copy = List<String>.from(src);
    for (var i = copy.length - 1; i > 0; i--) {
      final j = random.nextInt(i + 1);
      final tmp = copy[i];
      copy[i] = copy[j];
      copy[j] = tmp;
    }
    return copy;
  }

  final thresholds = <int>[
    minPopular,
    if (minPopular > 2) 2,
    if (minPopular > 1) 1,
  ];

  for (final threshold in thresholds) {
    final orderA = shuffled(alphabet);
    final orderB = shuffled(alphabet);
    var steps = 0;
    final candB0 = orderB
        .where(
          (b) =>
              orderA.where((a) => popCount(a, b, threshold) >= threshold).length >=
              boardSize,
        )
        .toList(growable: false);
    if (candB0.length < boardSize) continue;

    ({List<String> user, List<String> bot})? dfs(
      int from,
      List<String> chosenA,
      List<String> validB,
    ) {
      if (chosenA.length == boardSize) {
        return (
          user: shuffled(chosenA),
          bot: shuffled(validB.take(boardSize).toList(growable: false)),
        );
      }
      if (orderA.length - from < boardSize - chosenA.length) return null;
      for (var i = from; i < orderA.length && steps < 15000; i++) {
        steps++;
        final a = orderA[i];
        final nextB = validB
            .where((b) => popCount(a, b, threshold) >= threshold)
            .toList(growable: false);
        if (nextB.length >= boardSize) {
          final res = dfs(i + 1, [...chosenA, a], nextB);
          if (res != null) return res;
        }
      }
      return null;
    }

    final found = dfs(0, const [], candB0);
    if (found != null) return found;
  }
  return null;
}
