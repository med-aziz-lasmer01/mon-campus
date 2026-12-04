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

/// How to memorise or revise (FR, EN, Derja, Arabic). Campy gives no method:
/// it answers with the revision of the student's own page.
bool asksStudyMethod(String q) {
  if (RegExp(
    r'(كيف|كيفاش|طريقة|نصيحة).{0,20}(حفظ|أحفظ|احفظ|نحفظ|مراجعة|أراجع|اراجع|نراجع|أذاكر|اذاكر|مذاكرة)',
  ).hasMatch(q)) {
    return true;
  }
  final t = norm(q);
  // "nadhhm wa9ty el revision", "organise mon temps de révision"
  if (RegExp(
    r'\b(n?nadh+[ae]?m\w*|tandh?im|organis\w*)\b.{0,40}(wa9t|revis|7ifdh|7fidh|temps de|mon temps|my study)',
  ).hasMatch(t)) {
    return true;
  }
  // a revision plan or planning ("a3tini plan de revision", "study plan")
  if (RegExp(
    r'\b(plan|planning|programme)\b.{0,24}(revis|raja?3|nraj|7ifdh|7fidh|hifdh|study|apprend)|\b(revision|study) (plan|planning|schedule)\b|\b(mthod|methode)\b.{0,12}(mta3 )?(revision|7ifdh|7fidh)',
  ).hasMatch(t)) {
    return true;
  }
  if (RegExp(
    r'pomodoro|feynman|flash ?cards?|repetition espacee|spaced repetition|par c(oe|œ)ur|rote learning',
  ).hasMatch(t)) {
    return true;
  }
  const study =
      r'(memoris|memoriz|retenir|apprend|apprentissage|revis|revoir mes|study|studying|n7fed|nahfed|7afd|7fadh|hfadh|7fidh|ta7fidh|nraj[a3]|nrej|raj3ni|rivez|riviz|nrivi)';
  const how =
      r'(comment|how|kifeh|kifech|kifach|methode|method|technique|astuces?|conseils?|tips|tariqa|tarika)';
  return RegExp('\\b$how\\b.{0,40}$study').hasMatch(t) ||
      RegExp('$study.{0,40}\\b(methode|method|technique|tips)\\b').hasMatch(t) ||
      RegExp(r'\b(nheb|aide[- ]?moi a|je veux|help me|fais[- ]?moi)\b.{0,15}(nraj|nrivi|reviser|memoriser|revise|memorize|n7fed)').hasMatch(t);
}
