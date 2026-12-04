// What a Campy message asks for, decided on the phone: explain, quiz, yes, no,
// stop, or another subject. Deterministic (FR, EN, Derja, Arabic).
import 'grading.dart' show norm;
import 'route.dart' show asksStudyMethod, route;

final _explainVerb = RegExp(
  r'\b(f[ae]ss?[ae]r\w*|fass?ir\w*|explique\w*|expliqu[- ]?moi|explain\w*)\b|اشرح|فسر|فسّر',
);
final _whatIs = RegExp(
  r"\b(chnowa|chnoua|chnia|chniya|c.?est quoi|what is|what.?s|qu.?est.?ce|kifeh|kifech)\b|شنوة|شنوا|ما هو|ما هي",
);

/// "fassarli l'objet", "explique…", "chnowa hedha ?": a question about a
/// notion, not about the campus.
bool asksExplain(String q) {
  final t = norm(q);
  if (asksStudyMethod(q)) return false;
  return _explainVerb.hasMatch(t) ||
      (_whatIs.hasMatch(t) && route(q) == 'none');
}

/// An explicit request to be quizzed.
bool asksQuiz(String q) => RegExp(
  r'\b(quiz\w*|nquiz\w*|raja3ni|raj3ni|rajja3ni|interroge[- ]?moi|teste[- ]?moi|test me|rivezli)\b|اختبرني|راجعني',
).hasMatch(norm(q));

String _bare(String q) =>
    norm(q).replaceAll(RegExp(r'[.!?,؟ ]+$'), '').trim();

/// The answer to "T7eb nquizik 3lih ?".
bool isYes(String q) => RegExp(
  r'^(ey+|eyy|ay+|ah|aah|ayya|yalla|oui|ouais|yes|yeah|yep|ok|okay|behi|bahi|d.?accord|nheb|n7eb|sure|please|نعم|اي|إي|ايه)( (ey|oui|yes|nheb|n7eb|ok|please|yalla|merci|svp))?$',
).hasMatch(_bare(q));

bool isNo(String q) => RegExp(
  r'^(le+|la+|laa|non|no|nope|mouch tawa|pas maintenant|not now|لا)( (merci|thanks|taw))?$',
).hasMatch(_bare(q));

/// "Stop", "change de sujet": the quiz ends here.
bool wantsStop(String q) => RegExp(
  r'^(stop\w*|annule\w*|arrete\w*|cancel|wa9ef|wa9af|waqef|bara|yezzi|khalas|5alas|change\w* (de )?sujet|autre sujet|change (the )?subject|badel (el )?(sujet|mawdhou3|mawdou3)|توقف|بدل الموضوع)\b',
).hasMatch(_bare(q));

/// While a quiz runs: [q] is a new question or request, not an answer to it.
bool isNewSubject(String q) {
  final t = q.trim();
  if (t.endsWith('?') || t.endsWith('؟')) return true;
  return wantsStop(t) ||
      asksStudyMethod(t) ||
      asksQuiz(t) ||
      _explainVerb.hasMatch(norm(t)) ||
      RegExp(
        r'^(chnowa|chnoua|chniya|kifeh|kifech|3lech|alech|wa9tech|win|wyn|c.?est quoi|pourquoi|comment|what|how|why|where|when)\b',
      ).hasMatch(norm(t));
}

final _derja = RegExp(
  r'(^|[^a-z0-9])(kifeh|kifech|chnowa|chnoua|chniya|wa9tech|fass?[ae]rli|3andi|3andek|mta3|ghodwa|lyoum|chkoun|taw|nheb|t7eb|behi|barcha|a3tini|3tini|n7eb|nraj3|raja3ni|sobli)(?![a-z0-9])|[a-z][379][a-z]',
);

/// 'ar' | 'aeb' (Derja in Latin letters) | 'en' | 'fr'.
String tongue(String q) {
  if (RegExp(r'[؀-ۿ]').hasMatch(q)) return 'ar';
  final t = norm(q);
  // the short answers to the quiz offer are Derja too
  if (_derja.hasMatch(t) || RegExp(r'^(le+|la+|ey+|ay+|ah|yalla)\b').hasMatch(t)) {
    return 'aeb';
  }
  if (RegExp(r'\b(the|what|how|explain|me|my|please|can|study)\b').hasMatch(t)) {
    return 'en';
  }
  return 'fr';
}
