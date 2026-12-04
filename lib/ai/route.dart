import 'grading.dart';

/// Keyword routes (normalised, no accents). A keyword of ≥ 4 chars also
/// matches as a prefix of a token. Strong keywords count 2 points, the
/// others (and context words) 1. Order = tie-break priority.
const routes = <(String, {List<String> strong, List<String> weak})>[
  (
    'examens',
    strong: [
      'examen', 'exam', 'ds', 'imti7an', 'emti7an', 'controle', 'partiel', //
      'rattrapage', 'devoir', 'wa9tech',
    ],
    weak: [],
  ),
  (
    'salles',
    strong: ['salle', 'fergha', 'libre', 'n3adi', 'nqra', 'nrevisi', 'blasa'],
    weak: [
      'salles', 'far8a', 'libres', 'vide', 'dispo', 'disponible', 'reviser', //
      'nrajja3', 'wein', 'wen', 'naqra', 'blassa', 'amphi', 'labo',
      // context
      'win', 'wyn', 'taw',
    ],
  ),
  (
    'cours',
    strong: [],
    weak: [
      'cours', 'emploi', 'aujourd', 'seance', 'planning', 'jadwel', //
      'prochain',
      // context
      '3andi', 'lyoum', 'ghodwa',
    ],
  ),
  (
    'annonces',
    strong: ['annonce', 'jdid', 'jdida'],
    weak: [
      'annonces', 'infos', 'nouveaute', //
      // context
      'info',
    ],
  ),
];

bool _hit(String t, String k) => t == k || (k.length >= 4 && t.startsWith(k));

/// Weighted scoring: each token scores 2 for a strong keyword of the route,
/// else 1 for any other keyword of it. The highest total wins; ties break in
/// [routes] order (examens > salles > cours > annonces); 0 → 'none'.
String route(String q) {
  final toks = norm(q)
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  var best = 'none', score = 0;
  for (final (key, :strong, :weak) in routes) {
    var n = 0;
    for (final t in toks) {
      if (strong.any((k) => _hit(t, k))) {
        n += 2;
      } else if (weak.any((k) => _hit(t, k))) {
        n += 1;
      }
    }
    if (n > score) {
      best = key;
      score = n;
    }
  }
  return best;
}
