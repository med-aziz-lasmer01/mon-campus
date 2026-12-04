import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/ai/grading.dart';
import 'package:mon_campus/ai/ocr_matcher.dart';
import 'package:mon_campus/ai/route.dart';
import 'package:mon_campus/data/models.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';

final student = StudentData.fromJson(
  jsonDecode(File('assets/data/student.json').readAsStringSync())
      as Map<String, dynamic>,
);
final q = student.quiz['reseaux-ch1-p19']!;
final page = student.page('reseaux-ch1-p19');

void main() {
  group('route()', () {
    test('the 3 chips', () {
      expect(route(S.chips[0]), 'examens');
      expect(route(S.chips[1]), 'cours');
      expect(route(S.chips[2]), 'salles');
    });
    test('free text and fallback', () {
      expect(route('wa9tech examen algo'), 'examens');
      expect(route('Chkoun rbe7 el match ?'), 'none');
      expect(route('fama annonce jdida ?'), 'annonces');
      expect(route('Est-ce que la SALLE est libre ?'), 'salles');
    });
  });

  group('Derja (whole words, accents, case)', () {
    test('"transport" does NOT satisfy "port"', () {
      expect(hasKey('transport', 'port'), isFalse);
      expect(quizOk('transport destination', q[0].cles), isFalse);
    });
    test('Q1 right / wrong', () {
      expect(quizOk('port destination', q[0].cles), isTrue);
      expect(quizOk('PORT w DÉSTINATION', q[0].cles), isTrue);
      expect(quizOk('Yb3athha lel port.', q[0].cles), isFalse);
    });
    test('Q3 needs the two words "port 4"', () {
      expect(quizOk('Y5arjou men port 4.', q[2].cles), isTrue);
      expect(quizOk('Y5arjou men port 44', q[2].cles), isFalse);
    });
  });

  group('Ekteb', () {
    test('Q1 pas tout à fait — exact corrections', () {
      const txt =
          "Le commutateur envoie la trame selon l'adresse de destination.";
      final m = ekMissing(q[0], txt);
      expect(m, ["port d'entrée", 'table de commutation']);
      expect(ekCorrections(q[0], m), [
        "Ajoute le « port d'entrée » : la décision dépend du port d'entrée et de l'adresse de destination.",
        'Terme manquant : « table de commutation » — le commutateur consulte sa table qui associe chaque adresse à un port de sortie.',
      ]);
    });
    test('Q1 juste (accents and case ignored)', () {
      expect(
        ekMissing(q[0], "PORT D'ENTREE, Destination et TABLE DE COMMUTATION."),
        isEmpty,
      );
    });
    test('Q2 juste / pas tout à fait', () {
      expect(
        ekMissing(
          q[1],
          "Le commutateur utilise une table pour l'acheminement du trafic.",
        ),
        isEmpty,
      );
      expect(ekMissing(q[1], 'Le commutateur utilise une table.'), [
        'acheminement',
      ]);
      expect(ekCorrections(q[1], ['acheminement']), [
        // "l'acheminement" is one word of the sentence: as in the HTML, the whole sentence is quoted
        "Terme manquant : « acheminement » — « Un commutateur LAN gère une table qu'il utilise pour déterminer l'acheminement du trafic. »",
      ]);
    });
    test('Q3 without EA', () {
      const txt =
          'Le commutateur fait sortir le message du port 1 par le port 4.';
      expect(ekMissing(q[2], txt), ['EA']);
      expect(ekCorrections(q[2], ['EA']), [
        "Terme manquant : « EA » — « …et possède l'adresse de destination EA, le commutateur transfère le trafic… »",
      ]);
    });
  });

  test('J+2 slip date', () {
    expect(
      Tpl.revient(const Day(2026, 12, 2).add(2), 19),
      'Revient vendredi 4 déc · avec ta page 19',
    );
  });

  group('OCR matcher', () {
    final l = [for (final x in page.lignes) x.txt!];
    test('3 lines found (wrapped OCR lines, small OCR errors)', () {
      final ocr = [
        'Services des réseaux',
        'La décision du commutateur est basée sur le port',
        "d'entrée et sur l'adresse de destination du message",
        "Un commutateur LAN gère une table qu'il utilise pour",
        "déterminer l'acheminernent du trafic.",
        'Si un message entre par le port 1 du commutateur et possède',
        "l'adresse de destination EA, le commutateur transfère le trafic",
        'en sortie par le port 4',
      ];
      final m = matchPage(page, ocr);
      expect(m.foundCount, 3);
      expect(m.recognised, isTrue);
    });
    test('2 lines found → recognised', () {
      final m = matchPage(page, [
        l[0],
        l[2],
        'Une autre ligne sans rapport avec la page.',
      ]);
      expect(m.foundCount, 2);
      expect(m.recognised, isTrue);
    });
    test('1 line found → not recognised', () {
      final m = matchPage(page, [
        l[1],
        'Le routeur choisit une route.',
        'Adresse IP et masque.',
      ]);
      expect(m.foundCount, 1);
      expect(m.recognised, isFalse);
    });
  });
}
