import 'grading.dart';

/// Keyword routes (normalised, no accents). A keyword of ≥ 4 chars also
/// matches as a prefix of a token. Order = tie-break priority.
const routes = <(String, List<String>)>[
  (
    'examens',
    [
      'devoir', 'examen', 'exam', 'ds', 'wa9tech', 'imti7an', 'emti7an', //
      'controle', 'partiel', 'rattrapage',
    ],
  ),
  (
    'salles',
    [
      'salle', 'salles', 'fergha', 'far8a', 'libre', 'libres', 'vide', //
      'dispo', 'disponible', 'reviser', 'nrevisi', 'nrajja3', 'win', 'wyn',
      'wein', 'wen', 'n3adi', 'nqra', 'naqra', 'blasa', 'blassa', 'amphi',
      'labo',
    ],
  ),
  (
    'cours',
    [
      'lyoum', 'cours', 'emploi', 'aujourd', 'ghodwa', '3andi', 'seance', //
      'planning', 'jadwel', 'prochain',
    ],
  ),
  (
    'annonces',
    ['annonce', 'annonces', 'jdid', 'jdida', 'info', 'infos', 'nouveaute'],
  ),
];

bool _hit(String t, String k) => t == k || (k.length >= 4 && t.startsWith(k));

/// Scored matching: the route whose keywords hit the most tokens wins; ties
/// break in [routes] order (examens > salles > cours > annonces); 0 → 'none'.
String route(String q) {
  final toks = norm(q)
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  var best = 'none', score = 0;
  for (final (key, kws) in routes) {
    final n = toks.where((t) => kws.any((k) => _hit(t, k))).length;
    if (n > score) {
      best = key;
      score = n;
    }
  }
  return best;
}
