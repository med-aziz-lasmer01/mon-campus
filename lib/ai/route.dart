import 'grading.dart';

/// Keyword routes (normalised, no accents; Derja, French, English). A keyword
/// of ≥ 4 chars also matches as a prefix of a token. Strong keywords count 2,
/// weak keywords (incl. the context words 3andi / lyoum / ghodwa / info) 1,
/// the place/time words taw / win / wyn / where / où 0.5 (never decide alone
/// against another keyword). Order = tie-break priority.
const routes =
    <(String, {List<String> strong, List<String> weak, List<String> ctx})>[
      (
        'examens',
        strong: [
          'examen',
          'exam',
          'ds',
          'imti7an',
          'emti7an',
          'controle',
          'partiel', //
          'rattrapage', 'devoir',
        ],
        weak: [
          'wa9tech',
          // English
          'exams', 'test', 'midterm', 'final',
        ],
        ctx: [],
      ),
      (
        'salles',
        strong: [
          'salle',
          'fergha',
          'libre',
          'n3adi',
          'nqra',
          'nrevisi',
          'blasa',
        ],
        weak: [
          'salles',
          'far8a',
          'libres',
          'vide',
          'dispo',
          'disponible',
          'reviser', //
          'nrajja3', 'wein', 'wen', 'naqra', 'blassa', 'amphi', 'labo',
          // English
          'room', 'rooms', 'classroom', 'free', 'empty', 'available', 'study',
        ],
        ctx: ['win', 'wyn', 'taw', 'where', 'ou'],
      ),
      (
        'cours',
        strong: [
          'cours', 'seance', 'emploi', 'jadwel', //
          'class', 'lecture', 'schedule', 'timetable',
        ],
        weak: [
          'aujourd', 'demain', 'planning', 'prochain', //
          // context
          '3andi', 'lyoum', 'ghodwa',
          // English
          'today', 'tomorrow', 'lesson',
        ],
        ctx: [],
      ),
      (
        'annonces',
        strong: ['annonce', 'jdid', 'jdida'],
        weak: [
          'annonces', 'infos', 'nouveaute', 'nouvelle', //
          // context
          'info',
          // English
          'announcement', 'announcements', 'news', 'update',
        ],
        ctx: [],
      ),
    ];

bool _hit(String t, String k) =>
    t == k ||
    (k.length >= 4 &&
        t.startsWith(k) &&
        // a classroom is a place, not a class
        !(k == 'class' && t.startsWith('classroom')));

/// Weighted scoring: each token scores 2 for a strong keyword of the route,
/// else 1 for a weak one, else 0.5 for a context word. The highest total
/// wins; ties break in [routes] order (examens > salles > cours > annonces);
/// 0 → 'none'.
String route(String q) {
  final toks = norm(q)
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  var best = 'none';
  var score = 0.0;
  for (final (key, :strong, :weak, :ctx) in routes) {
    var n = 0.0;
    for (final t in toks) {
      if (strong.any((k) => _hit(t, k))) {
        n += 2;
      } else if (weak.any((k) => _hit(t, k))) {
        n += 1;
      } else if (ctx.any((k) => _hit(t, k))) {
        n += .5;
      }
    }
    if (n > score) {
      best = key;
      score = n;
    }
  }
  return best;
}
