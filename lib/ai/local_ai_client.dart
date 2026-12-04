import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../data/models.dart';
import '../l10n/strings_en.dart';
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import 'ai_client.dart';
import 'grading.dart';
import 'lang.dart';
import 'ocr_matcher.dart';
import 'route.dart' as r;

typedef OcrFn = Future<List<String>> Function(String imagePath);

/// On-device OCR with ML Kit (Latin script). No network, no API key.
Future<List<String>> mlkitOcr(String imagePath) async {
  final rec = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final res = await rec.processImage(InputImage.fromFilePath(imagePath));
    return [
      for (final b in res.blocks)
        for (final l in b.lines) l.text,
    ];
  } finally {
    await rec.close();
  }
}

/// "Algorithmes II · MAR. 8 DÉC · 08:30 · AMPHI · J-6"
String examFact(Exam e, Day today, {bool salleWord = false}) {
  final tag = e.fromStudent ? ' · ${S.saisiParToi}' : '';
  if (e.date == null) return '${e.mat} · ${Tpl.dateAC}$tag';
  final room = e.room ?? (salleWord ? 'salle ${AC('salle')}' : AC('salle'));
  final roomTxt = e.room != null && salleWord ? e.room! : room;
  return '${e.mat} · ${F.dayCaps(e.date!)} · ${V(e.time == null ? null : F.hm(e.time!), 'heure')} · $roomTxt · J-${e.date!.diff(today)}$tag';
}

class LocalAiClient implements AiClient {
  /// [student] is read lazily (the user repository loads after construction).
  LocalAiClient(this.student, {OcrFn? ocr}) : _ocr = ocr ?? mlkitOcr;
  final StudentData Function() student;
  final OcrFn _ocr;

  @override
  Answer route(String text, AskContext c) {
    final key = r.route(text);
    if (key == 'none') {
      final hi = greeting(text);
      if (hi != null) return Answer(key: 'greet', dj: hi);
    }
    return answer(key, c, lang: langOf(text));
  }

  @override
  Answer answer(String key, AskContext c, {Lang lang = Lang.dj}) {
    final en = lang == Lang.en;
    switch (key) {
      case 'examens':
        final n = c.exams.length;
        final dj = n > 0 && c.nearest?.djName != null
            ? (en ? En.examens : Tpl.examens)(n, c.nearest!.djName!)
            : AC('phrase examens');
        return Answer(
          key: key,
          dj: dj,
          tool: c.examTool,
          facts: [
            for (final e in c.exams)
              examFact(e, c.today, salleWord: e != c.nearest),
          ],
          act: (en ? En.voirCours : S.voirCours, 'go4'),
        );
      case 'cours':
        final last = c.classesToday.isEmpty ? null : c.classesToday.last;
        final done =
            c.todayComplete &&
            last != null &&
            c.nowMin >= c.slots[last.slot].start;
        final facts = <String>[
          for (final k in c.classesToday)
            Tpl.coursFact(
              k.type,
              k.mat,
              F.slot(c.slots[k.slot]),
              V(k.room, L.acSalle),
            ),
        ];
        if (c.classesToday.isEmpty && !c.todayComplete) {
          facts.add(AC(L.acEdt));
        }
        final nx = c.next;
        if (nx != null) {
          final lead = nx.day == c.today.add(1)
              ? S.demain
              : (nx.day == c.today ? S.aujourdhui : Tpl.prochainLead);
          facts.add(
            Tpl.nextFact(
              lead,
              F.jour(nx.day),
              F.hm(c.slots[nx.e.slot].start),
              nx.e.type,
              nx.e.mat,
              V(nx.e.room, L.acSalle),
            ),
          );
        } else {
          facts.add(Tpl.prochainAC);
        }
        return Answer(
          key: key,
          dj: done
              ? (en ? En.cours : Tpl.cours)(F.hm(c.slots[last.slot].end))
              : AC('phrase cours'),
          tool: c.edtTool,
          facts: facts,
        );
      case 'salles':
        final room = c.room;
        final String dj;
        if (room != null && c.roomEod && c.reported == null) {
          dj = (en ? En.salles : Tpl.salles)(room);
        } else if (room != null && c.roomEod && c.reported != null) {
          dj = (en ? En.sallesPlanB : Tpl.sallesPlanB)(c.reported!, room);
        } else {
          dj = AC(
            c.reported != null ? 'phrase salles · Plan B' : 'phrase salles',
          );
        }
        return Answer(
          key: key,
          dj: dj,
          tool: c.surveyMin != null
              ? Tpl.releveSalles(F.hm(c.surveyMin!))
              : S.toolEdt,
          facts: [
            room == null ? AC('salle') : '$room · ${c.roomTrust}',
            Tpl.counts(c.counts.libres, c.counts.occ, c.counts.nv),
            if (c.avoided != null)
              'Évitée : ${c.avoided!.room} · réservée à ${F.hm(c.avoided!.at)}',
          ],
          act: room == null
              ? null
              : (en ? En.jyVais : S.jyVaisCaps, 'go:$room'),
        );
      case 'annonces':
        return Answer(
          key: key,
          dj: c.latestUnread != null
              ? (en ? En.annonces : Tpl.annonces)(c.annCount, c.latestUnread!)
              : (en ? En.annoncesSansNouvelle : Tpl.annoncesSansNouvelle)(
                  c.annCount,
                ),
          tool: S.toolAnnonces,
          act: (en ? En.voirInfos : S.voirInfos, 'go6'),
        );
      default:
        return const Answer(key: 'none', dj: S.fallback);
    }
  }

  @override
  Future<PageReading> readPage(String imagePath, NotePage? expected) async {
    final lines = await _ocr(imagePath);
    if (expected == null) {
      return PageReading(recognised: false, ocrLines: lines);
    }
    final m = matchPage(expected, lines);
    return PageReading(
      recognised: m.recognised,
      ocrLines: lines,
      page: expected,
      match: m,
    );
  }

  @override
  List<QuizItem> quiz(String pageId) => student().quiz[pageId] ?? const [];

  @override
  Verdict checkDerja(QuizItem item, String text) =>
      Verdict(juste: quizOk(text, item.cles));

  @override
  Verdict gradeEkteb(QuizItem item, String text) {
    final missing = ekMissing(item, text);
    return Verdict(
      juste: missing.isEmpty,
      missing: missing,
      corrections: ekCorrections(item, missing),
    );
  }
}
