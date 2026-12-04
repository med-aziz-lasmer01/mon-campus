// Port of preset(v) / BOARD / LOOP from MON_CAMPUS_CHAT2.html — test fixtures ONLY.
import 'package:mon_campus/ai/ai_client.dart';
import 'package:mon_campus/ai/grading.dart';
import 'package:mon_campus/ai/ocr_matcher.dart';
import 'package:mon_campus/logic/chat_engine.dart';
import 'package:mon_campus/logic/slots.dart';
import 'package:mon_campus/logic/status.dart';
import 'package:mon_campus/state/app_state.dart';

/// [n, v, label] — the HTML board, Motion (10) excluded.
const board = <(int, String, String)>[
  (1, '', ''),
  (2, '', ''),
  (3, 'rep', 'Salle 7 signalée'),
  (4, '', ''),
  (5, '', ''),
  (5, 'rep', 'Plan B · Salle 7 signalée'),
  (5, 'here', "J'y suis · Salle 7"),
  (6, '', ''),
  (7, 'empty', 'premier écran'),
  (7, 'aex', 'ASK · examens'),
  (7, 'aco', 'ASK · cours'),
  (7, 'asa', 'ASK · salles'),
  (7, 'afb', 'ASK · hors sujet'),
  (7, 'q1', 'QUIZ · Q1 posée'),
  (7, 'q1g', 'Q1 · Derja juste'),
  (7, 'q1r', 'Q1 · Derja à revoir'),
  (7, 'q1c', 'Q1 · Chouf (6 s)'),
  (7, 'q1e', 'Q1 · Ekteb (masqué)'),
  (7, 'q1v', 'Q1 · pas tout à fait'),
  (7, 'q2', 'Q2 · Q1 repliée'),
  (7, 'q3v', 'Q3 · juste'),
  (7, 'end', 'fin de boucle'),
  (7, 'round2', '2e tour'),
  (7, 'paused', 'en pause'),
  (7, 'bark', '2 min bark'),
  (7, 'barkv', '2 min · verdict'),
  (7, 'src', 'source'),
  (8, '', 'photo'),
  (8, 'res', 'résultat'),
  (8, 'reading', 'lecture'),
  (8, 'lu', 'lue'),
  (2, 'fini', 'bouclé'),
  (9, '', ''),
];

const loop = <(int, String, String)>[
  (8, '', 'photo'),
  (8, 'res', 'résultat'),
  (8, 'reading', 'lecture'),
  (8, 'lu', 'lue'),
  (7, 'q1', 'Q1'),
  (7, 'q1c', 'Chouf'),
  (7, 'q1e', 'Ekteb'),
  (7, 'q1v', 'verdict'),
  (7, 'q2', 'Q2'),
  (7, 'q3v', 'Q3'),
  (7, 'end', 'fin de boucle'),
  (2, 'fini', 'BOUCLÉ'),
  (7, 'round2', '2e tour'),
];

const q1fr = "Le commutateur envoie la trame selon l'adresse de destination.";
const q3fr = 'Le commutateur fait sortir le message du port 1 par le port 4.';
const wrong = 'Yb3athha lel port.';

void reportSeven(AppState app) {
  final s = slotAt(app.campus.slots, app.now.min) ?? -1;
  if (!app.user.reports.any((m) => m.room == 'Salle 7')) {
    app.user.reports.add(Mark('Salle 7', app.today, s, app.now.min));
  }
}

/// Resets the state, then builds demonstration state [v] (port of preset()).
void preset(AppState app, String v) {
  app.user.reports.clear();
  app.user.checkins.clear();
  app.cap = 'shoot';
  app.capFor = app.revPage!.matiere;
  app.offline = false;
  app.reading = null;
  app.edit = null;
  app.user.lu[app.revPage!.id] = [for (final l in app.revPage!.lignes) l.txt];
  final c = app.chat = ChatEngine(
    items: app.quizItems,
    ai: app.ai,
    today: () => app.today,
  );
  final q = app.quizItems;
  final s = slotAt(app.campus.slots, app.now.min) ?? -1;

  void newRound({bool bark = false}) {
    for (final st in c.qs[c.round]?.values ?? const <QState>[]) {
      st.folded = true;
    }
    c.round++;
    c.qs[c.round] = {};
    c.bark = bark;
    c.missed = [];
    c.quizDone = false;
    c.postQ(1);
  }

  void derja(int k, String txt) {
    final st = c.cur!;
    c.thread.add(Msg('user', text: txt, r: c.round, q: k));
    st.derja = txt;
    st.ok = quizOk(txt, q[k - 1].cles);
    st.phase = Phase.graded;
    c.thread.add(Msg('reply', r: c.round, k: k));
  }

  void masked() {
    c.cur!.phase = Phase.masked;
    c.chat = Chat.ekteb;
    c.trail = 'ekteb';
  }

  void ekteb(int k, String txt) {
    final st = c.cur!;
    masked();
    st.phase = Phase.done;
    c.thread.add(Msg('user', text: txt, r: c.round, q: k));
    final vd = app.ai.gradeEkteb(q[k - 1], txt);
    st.fr = txt;
    st.missing = vd.missing;
    st.corrections = vd.corrections;
    st.fok = vd.juste;
    st.attempt = app.today;
    if (!vd.juste) c.missed = {...c.missed, k}.toList();
    c.thread.add(Msg('verdict', r: c.round, k: k));
  }

  void next() {
    c.cur!.folded = true;
    c.postQ(c.qk + 1);
  }

  void loopIt(bool endIt) {
    derja(1, q[0].attendu);
    ekteb(1, q1fr);
    next();
    derja(2, q[1].attendu);
    ekteb(2, q[1].fr);
    next();
    derja(3, q[2].attendu);
    ekteb(3, q3fr);
    if (endIt) {
      c.cur!.folded = true;
      c.thread.add(Msg('end', r: c.round));
      c.chat = Chat.ask;
      c.quizDone = true;
    }
  }

  if (v == 'here') {
    app.user.checkins.add(Mark('Salle 7', app.today, s, app.now.min));
  }
  if (v == 'rep') reportSeven(app);
  const asks = {'aex': 0, 'aco': 1, 'asa': 2};
  if (asks.containsKey(v) || v == 'afb') {
    final text = v == 'afb'
        ? 'Chkoun rbe7 el match ?'
        : const [
            'Wa9tech el devoir ?',
            'Chnowa 3andi lyoum ?',
            'Fama salle fergha taw ?',
          ][asks[v]!];
    c.thread.addAll([Msg('user', text: text), Msg('ans', text: text)]);
  }
  if (const {
    'q1',
    'q1g',
    'q1r',
    'q1c',
    'q1e',
    'q1v',
    'q2',
    'q3v',
    'end',
    'round2',
    'src',
    'paused',
  }.contains(v)) {
    c.trail = 'classee';
    newRound();
  }
  if (v == 'bark' || v == 'barkv') {
    newRound(bark: true);
    c.barkLeft = v == 'bark' ? 74 : 41;
  }
  if (const {'q1g', 'q1c', 'q1e', 'q1v', 'q2', 'src'}.contains(v)) {
    derja(1, q[0].attendu);
  }
  if (v == 'q1r') derja(1, wrong);
  if (v == 'q1c') {
    c.cur!.phase = Phase.chouf;
    c.cur!.left = 6;
  }
  if (v == 'q1e') masked();
  if (v == 'q1v') ekteb(1, q1fr);
  if (v == 'q2') {
    ekteb(1, q1fr);
    next();
    c.chat = Chat.quiz;
    c.trail = 'quiz';
  }
  if (v == 'q3v') {
    derja(1, q[0].attendu);
    ekteb(1, q1fr);
    next();
    derja(2, q[1].attendu);
    ekteb(2, q[1].fr);
    next();
    derja(3, q[2].attendu);
    ekteb(3, q[2].fr);
  }
  if (v == 'end') loopIt(true);
  if (v == 'round2') {
    loopIt(true);
    newRound();
    c.trail = 'quiz';
  }
  if (v == 'barkv') {
    derja(1, q[0].attendu);
    ekteb(1, q1fr);
  }
  if (v == 'src') c.sheet = (r: c.round, k: 1);
  if (v == 'paused') {
    c.paused = true;
    c.resume = Chat.quiz;
    c.chat = Chat.ask;
  }
  if (v == 'fini') {
    c.trail = 'fini';
    c.missed = [1, 3];
    c.boucle = true;
  }
  if (const {'res', 'reading', 'lu'}.contains(v)) {
    app.reading = PageReading(
      recognised: true,
      ocrLines: const [],
      page: app.revPage,
      match: matchPage(app.revPage!, [
        for (final l in app.revPage!.lignes) l.txt!,
      ]),
    );
  }
  if (v == 'reading') {
    app.cap = 'reading';
    c.trail = 'classee';
  }
  if (v == 'lu') {
    app.cap = 'lu';
    c.trail = 'classee';
  }
  if (v == 'res') app.cap = 'res';
  c.modeHit = false;
}

/// Applies a board entry and shows it without animation.
void showEntry(AppState app, (int, String, String) e) {
  preset(app, e.$2);
  if (e.$1 == 3) reportSeven(app);
  if (e.$1 == 9) app.offline = true;
  app.show(e.$1, anim: false);
}
