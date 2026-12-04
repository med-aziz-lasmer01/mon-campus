import 'dart:math' as math;

import '../data/models.dart';
import 'grading.dart';

/// Normalised similarity in [0, 1]: 1 − Levenshtein / max length, on normW text.
double similarity(String a, String b) {
  final x = normW(a).trim(), y = normW(b).trim();
  if (x.isEmpty && y.isEmpty) return 1;
  if (x.isEmpty || y.isEmpty) return 0;
  var prev = List<int>.generate(y.length + 1, (i) => i);
  var cur = List<int>.filled(y.length + 1, 0);
  for (var i = 1; i <= x.length; i++) {
    cur[0] = i;
    for (var j = 1; j <= y.length; j++) {
      final c = x.codeUnitAt(i - 1) == y.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + c);
    }
    final t = prev;
    prev = cur;
    cur = t;
  }
  return 1 - prev[y.length] / math.max(x.length, y.length);
}

class LineMatch {
  const LineMatch(this.index, this.score, this.found);
  final int index;
  final double score;
  final bool found;
}

class PageMatch {
  const PageMatch(this.lines, this.recognised);
  final List<LineMatch> lines;
  final bool recognised;
  int get foundCount => lines.where((l) => l.found).length;
}

/// A stored line is FOUND when some run of 1–4 consecutive OCR lines reaches
/// ≥ 0.80 similarity (handwriting wraps). The page is RECOGNISED when ≥ 2 of
/// its 3 lines are found.
PageMatch matchPage(
  NotePage page,
  List<String> ocrLines, {
  double threshold = .80,
  int minFound = 2,
}) {
  final ocr = ocrLines.map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final res = <LineMatch>[];
  for (var k = 0; k < page.lignes.length; k++) {
    final txt = page.lignes[k].txt;
    var best = 0.0;
    if (txt != null) {
      for (var i = 0; i < ocr.length; i++) {
        for (var n = 1; n <= 4 && i + n <= ocr.length; n++) {
          best = math.max(
            best,
            similarity(txt, ocr.sublist(i, i + n).join(' ')),
          );
        }
      }
    }
    res.add(LineMatch(k, best, best >= threshold));
  }
  return PageMatch(res, res.where((l) => l.found).length >= minFound);
}
