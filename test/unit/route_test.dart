import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/route.dart';

void main() {
  const table = {
    'wyn n3adi taw': 'salles',
    'win nqra taw': 'salles',
    'fama salle fergha?': 'salles',
    'win nrevisi lyoum': 'salles',
    'salle libre': 'salles',
    "wa9tech l'examen mta3 algo": 'examens',
    'imti7an archi': 'examens',
    'chnowa 3andi ghodwa': 'cours',
    'emploi du temps': 'cours',
    'fama annonce jdida': 'annonces',
    'bonjour': 'none',
    // weighted intents
    '3andi examen ghodwa?': 'examens',
    'wa9tech imti7an archi': 'examens',
    'win nqra lyoum': 'salles',
    'fama info jdida?': 'annonces',
    'info 3 fergha?': 'salles',
    // step 4 · weights (taw / win / wyn = 0.5, wa9tech = 1, cours strong)
    'chnowa 3andi taw?': 'cours',
    'wa9tech yebda el cours?': 'cours',
    'wyn n3adi': 'salles',
    'taw': 'salles',
    // English keywords
    'is there a free room now?': 'salles',
    'what do I have today?': 'cours',
    'when is the algo exam?': 'examens',
    'any news?': 'annonces',
    'where can I study?': 'salles',
    'my schedule tomorrow': 'cours',
    // French and English
    'where can I study now?': 'salles',
    'when is my next exam?': 'examens',
    'what do I have tomorrow?': 'cours',
    'salle libre maintenant ?': 'salles',
    'prochain examen ?': 'examens',
    "où est la salle libre ?": 'salles',
    'is there an empty classroom?': 'salles',
    'when is my next lecture?': 'cours',
    "qu'est-ce que j'ai demain ?": 'cours',
    'une nouvelle annonce ?': 'annonces',
    // not recognised → Campy IA
    'chkoun ynajem y3awenni fil revision?': 'none',
    'chnowa a9rab 7aja lazemni nhadharlha?': 'none',
    'kifeh net3allem java?': 'none',
  };
  for (final e in table.entries) {
    test('"${e.key}" → ${e.value}', () => expect(route(e.key), e.value));
  }
  test('the 3 former chip questions still route the same way', () {
    expect(
      [
        'Wa9tech el devoir ?',
        'Chnowa 3andi lyoum ?',
        'Fama salle fergha taw ?',
      ].map(route),
      ['examens', 'cours', 'salles'],
    );
  });
  test('ties break examens > salles > cours > annonces', () {
    expect(route('examen salle'), 'examens');
    expect(route('salle cours'), 'salles');
    expect(route('cours info'), 'cours');
  });
}
