// "demain", "lundi", "à 11:50": the day and the time a question names, so the
// phone can answer from the published week and rooms without a model.
import 'grading.dart' show norm;

const _weekdays = [
  r'lundi|monday|ethnin|tnin|الاثنين|الإثنين',
  r'mardi|tuesday|thleth|thlatha|الثلاثاء',
  r'mercredi|wednesday|erb3a|larba3|الأربعاء|الاربعاء',
  r'jeudi|thursday|khmis|lekhmis|الخميس',
  r'vendredi|friday|jom3a|jem3a|الجمعة',
  r'samedi|saturday|sebt|essebt|السبت',
  r'dimanche|sunday|la7ad|الأحد|الاحد',
];

/// Days ahead of [today] (1 = Monday … 7) that [q] names; null = no day but
/// today. A named weekday is its next date (today's name = today).
int? daysAhead(String q, int today) {
  final t = norm(q);
  if (RegExp(r'apres[- ]?demain|ba3d ghodwa|after tomorrow|بعد غد').hasMatch(t)) {
    return 2;
  }
  if (RegExp(r'\b(demain|ghodwa|ghadwa|tomorrow)\b|غدوة|غدا').hasMatch(t)) {
    return 1;
  }
  for (var i = 0; i < _weekdays.length; i++) {
    if (RegExp(_weekdays[i]).hasMatch(t)) return (i + 1 - today) % 7;
  }
  return null;
}

/// "demain" / "ghodwa" / "tomorrow": the next day with classes is meant.
bool saysTomorrow(String q) =>
    RegExp(r'\b(demain|ghodwa|ghadwa|tomorrow)\b|غدوة|غدا').hasMatch(norm(q)) &&
    !RegExp(r'apres[- ]?demain|ba3d ghodwa|after tomorrow').hasMatch(norm(q));

/// The time of day [q] names ("11:50", "11h50", "14 h"), in minutes.
int? askedTime(String q) {
  final m = RegExp(
    r'(?<![0-9])([01]?[0-9]|2[0-3]) ?(?:h|:) ?([0-5][0-9])?(?![0-9a-z])',
  ).firstMatch(norm(q));
  if (m == null) return null;
  return int.parse(m[1]!) * 60 + int.parse(m[2] ?? '0');
}
