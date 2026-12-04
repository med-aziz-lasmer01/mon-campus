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
    // not recognised → Campy IA
    'chkoun ynajem y3awenni fil revision?': 'none',
  };
  for (final e in table.entries) {
    test('"${e.key}" → ${e.value}', () => expect(route(e.key), e.value));
  }
  test('the 3 tool chips still route the same way', () {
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
