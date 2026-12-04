// Deterministic grading — whole words, accent- and case-insensitive.
// Port of norm / normW / hasKey / quizOk / ekMissing / refSnippet / ekCorrections.
import '../data/models.dart';
import '../l10n/templates.dart';

const _fold = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ç': 'c',
  'ć': 'c',
  'č': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ė': 'e',
  'ę': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ñ': 'n',
  'ń': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ō': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ý': 'y',
  'ÿ': 'y',
};

/// NFD + strip combining marks + lower case (as `norm` in the HTML).
String norm(String t) {
  final lower = t.toLowerCase();
  final b = StringBuffer();
  for (final r in lower.runes) {
    if (r >= 0x0300 && r <= 0x036F) continue; // combining marks
    final c = String.fromCharCode(r);
    b.write(_fold[c] ?? c);
  }
  return b.toString();
}

final _nonAlnum = RegExp(r'[^a-z0-9]+');

/// ' ' + words + ' ' — "l'acheminement" → " l acheminement ".
String normW(String t) => ' ${norm(t).replaceAll(_nonAlnum, ' ').trim()} ';

bool hasKey(String txt, String k) => normW(txt).contains(normW(k));

/// Derja check: every key present as whole words ("transport" ≠ "port").
bool quizOk(String ans, List<String> cles) => cles.every((k) => hasKey(ans, k));

List<String> ekMissing(QuizItem item, String txt) => [
  for (final k in item.ekKeys)
    if (!hasKey(txt, k)) k,
];

/// Passage of the reference sentence around [key] (± 5 words). Never invents.
String refSnippet(String ref, String key) {
  final w = ref.split(RegExp(r'\s+'));
  final n = key.split(RegExp(r'\s+')).length;
  for (var i = 0; i + n <= w.length; i++) {
    if (normW(w.sublist(i, i + n).join(' ')) == normW(key)) {
      final a = i - 5 < 0 ? 0 : i - 5;
      final b = i + n + 5 > w.length ? w.length : i + n + 5;
      return (a > 0 ? '…' : '') +
          w.sublist(a, b).join(' ').replaceAll(RegExp(r'[,:;]$'), '') +
          (b < w.length ? '…' : '');
    }
  }
  return ref;
}

/// Corrections come ONLY from missing keys.
List<String> ekCorrections(QuizItem item, List<String> missing) => [
  for (final key in missing)
    item.corrections[key] ?? Tpl.terme(key, refSnippet(item.fr, key)),
];

class Verdict {
  const Verdict({
    required this.juste,
    this.missing = const [],
    this.corrections = const [],
  });
  final bool juste;
  final List<String> missing, corrections;
}
