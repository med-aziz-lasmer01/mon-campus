// Language of a Campy message: Derja (Tunisian Arabic in Latin letters),
// French or English. Deterministic word lists; Derja wins when unsure.
import 'grading.dart';

enum Lang { dj, fr, en }

const _en = {
  'what', 'when', 'where', 'which', 'who', 'how', 'why', 'is', 'are', 'am', //
  'do', 'does', 'did', 'i', 'my', 'me', 'the', 'an', 'any', 'there', 'have',
  'has', 'today', 'tomorrow', 'now', 'room', 'rooms', 'free', 'available',
  'exam', 'exams', 'test', 'midterm', 'final', 'news', 'announcement',
  'announcements', 'update', 'schedule', 'timetable', 'class', 'classes',
  'lesson', 'next', 'hello', 'hi', 'hey', 'thanks', 'thank', 'you', 'please',
  'can', 'could', 'study', 'learn', 'help', 'good', 'morning', 'evening',
  'should', 'will', 'it', 'of', 'to', 'for', 'in', 'at', 'on', 'and', 'or',
};
const _fr = {
  'quand', 'quel', 'quelle', 'quels', 'quelles', 'est', 'es', 'le', 'les', //
  'un', 'une', 'des', 'du', 'de', 'j', 'ai', 'je', 'tu', 'il', 'mon', 'mes',
  'ton', 'ta', 'tes', 'aujourd', 'hui', 'demain', 'salle', 'salles', 'libre',
  'libres', 'cours', 'examen', 'examens', 'annonce', 'annonces', 'prochain',
  'prochaine', 'ou', 'bonjour', 'salut', 'bonsoir', 'coucou', 'merci',
  'comment', 'pourquoi', 'qui', 'quoi', 'pour', 'avec', 'et', 'dans', 'sur',
  'emploi', 'temps', 'devoir', 'que', 'qu', 'suis', 'sont', 'nouvelle',
  'nouvelles', 'reviser', 'apprendre', 'maintenant', 'vide', 'peux', 'veux',
};
const _dj = {
  'chnowa', 'chniya', 'chnia', 'chnoua', '3andi', '3andek', 'wa9tech', //
  'waqtech', 'fama', 'famma', 'taw', 'lyoum', 'ghodwa', 'wyn', 'win', 'wein',
  'aslema', 'ahla', 'selem', 'saha', 'marhaba', 'n3adi', 'nqra', 'fergha',
  'mta3', 'mte3', 'el', 'fil', 'fi', 'ya', 'kifeh', 'kifech', 'net3allem',
  'chkoun', 'najem', 'nekhdem', 'lazem', 'lazemni', 'a9rab', '7aja', 'barcha',
  'behi', 'yezzi', 'ama', 'w', 'ma', 'mouch', 'mech', 'ena', 'enti', 'inti',
  'howa', '3la', '3al', 'nhadharlha', 'nhadher', 'yebda', 'emchi', 'nemchi',
  'jdid', 'jdida', 'imti7an', 'emti7an', 'blasa', 'nrevisi', '9adech', 'kif',
};
final _arabizi = RegExp(r'[a-z][2-9]|[2-9][a-z]');

List<String> _tokens(String q) =>
    norm(q).split(RegExp(r'[^a-z0-9]+')).where((t) => t.isNotEmpty).toList();

Lang langOf(String q) {
  var en = 0, fr = 0, dj = 0;
  for (final t in _tokens(q)) {
    if (_dj.contains(t)) {
      dj += 2;
    } else if (_arabizi.hasMatch(t)) {
      dj += 2;
    }
    if (_en.contains(t)) en++;
    if (_fr.contains(t)) fr++;
  }
  if (dj >= en * 2 && dj >= fr * 2 && dj > 0) return Lang.dj;
  if (en == 0 && fr == 0) return Lang.dj;
  return en > fr ? Lang.en : Lang.fr;
}

const _greetDj = {
  'aslema',
  '3aslema',
  'ahla',
  'ahlan',
  'selem',
  'saha',
  'marhaba',
};
const _greetFr = {'bonjour', 'salut', 'bonsoir', 'coucou'};
const _greetEn = {'hello', 'hi', 'hey'};
const _filler = {'campy', 'ya', 'there', 'toi', 'tous', 'everyone', 'all'};

const greetDj =
    'Tnejem ts3elni 3la el emploi mta3ek, el examens, wela el 9a3at el fargha. Ektebli su2elek.';
const greetFr =
    'Tu peux me demander ton emploi du temps, tes examens ou les salles libres. Écris ta question.';
const greetEn =
    'You can ask me about your timetable, your exams or the free rooms. Type your question.';

/// The deterministic reply when [q] is ONLY a greeting, in its language;
/// null otherwise.
String? greeting(String q) {
  final ts = _tokens(q);
  String? reply;
  for (final t in ts) {
    final r = _greetDj.contains(t)
        ? greetDj
        : _greetFr.contains(t)
        ? greetFr
        : _greetEn.contains(t)
        ? greetEn
        : null;
    if (r != null) {
      reply ??= r;
    } else if (!_filler.contains(t)) {
      return null;
    }
  }
  return reply;
}
