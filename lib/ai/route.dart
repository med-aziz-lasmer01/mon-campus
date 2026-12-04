import 'grading.dart';

/// Port of ROUTES / route(): normalised tokens; prefix match for keywords of length ≥ 4.
const routes = <(String, List<String>)>[
  ('examens', ['devoir', 'examen', 'exam', 'ds', 'wa9tech']),
  ('cours', ['lyoum', 'cours', 'emploi', 'aujourd', 'ghodwa', '3andi']),
  ('salles', ['salle', 'fergha', 'libre', 'reviser', 'nrajja3']),
  ('annonces', ['annonce', 'jdid', 'info']),
];

String route(String q) {
  final toks = norm(q)
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  for (final (key, kws) in routes) {
    if (kws.any(
      (k) => toks.any((t) => t == k || (k.length >= 4 && t.startsWith(k))),
    )) {
      return key;
    }
  }
  return 'none';
}
