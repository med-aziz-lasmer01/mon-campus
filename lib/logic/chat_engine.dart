// Campy · ONE thread (ASK · QUIZ · EKTEB), by rounds. Pure state machine —
// timers (Chouf 10 s, bark 120 s, thinking 900 ms) live in AppState.
import '../ai/ai_client.dart';
import '../ai/grading.dart' show quizOk;
import '../ai/intent.dart' show isNewSubject;
import '../data/models.dart';
import '../l10n/strings_fr.dart';
import 'photo_quiz.dart';

enum Chat { ask, quiz, ekteb }

enum Phase { posted, graded, chouf, masked, done, gm }

const trailOrder = ['photo', 'classee', 'quiz', 'ekteb', 'fini'];

class QState {
  QState({this.bark = false});
  String? derja;
  bool? ok;
  Phase phase = Phase.posted;
  int left = 10;
  String? fr;
  bool? fok;
  List<String> missing = const [];
  List<String> corrections = const [];
  bool folded = false, open = false;
  final bool bark;
  Day? attempt; // date of the Ekteb attempt (J+2 base)
}

class Custom {
  const Custom(this.dj, {this.ok, this.note});
  final String dj;

  /// A graded answer: Juste (green) or Pas tout à fait (red).
  final bool? ok;

  /// Under the verdict: when the chapter comes back.
  final String? note;
}

class Msg {
  const Msg(
    this.t, {
    this.r,
    this.k,
    this.q,
    this.text,
    this.custom,
    this.key,
    this.answer,
    this.said,
  });
  final String t; // user | ans | q | reply | verdict | end
  final int? r, k, q;
  final String? text;
  final Custom? custom;

  /// ASK answered for this tool key instead of route(text) (a rejected AI
  /// reply falls back to the deterministic answer of its intent).
  final String? key;

  /// A frozen answer (an AI reply accepted by the guard).
  final Answer? answer;

  /// ASK answers: the sentence that was shown (the history sent to campy-chat).
  final String? said;
}

/// One rendered row of the thread.
sealed class Item {
  const Item();
}

class FoldItem extends Item {
  const FoldItem(this.r, this.k, this.open);
  final int r, k;
  final bool open;
}

class UserItem extends Item {
  const UserItem(this.text);
  final String text;
}

class AnsItem extends Item {
  const AnsItem(
    this.index, {
    this.text,
    this.custom,
    this.fresh = false,
    this.key,
    this.answer,
  });
  final int index;
  final String? text; // ASK question that produced it (answer recomputed live)
  final Custom? custom;
  final bool fresh;
  final String? key;
  final Answer? answer;
}

class QItem extends Item {
  const QItem(this.r, this.k);
  final int r, k;
}

class ReplyItem extends Item {
  const ReplyItem(this.r, this.k);
  final int r, k;
}

class VerdictItem extends Item {
  const VerdictItem(this.r, this.k);
  final int r, k;
}

class EndItem extends Item {
  const EndItem(this.r);
  final int r;
}

class ThinkItem extends Item {
  const ThinkItem();
}

class ChatEngine {
  ChatEngine({required this.items, required this.ai, required this.today});

  /// The 3 quiz items of the revision page.
  final List<QuizItem> items;
  final AiClient ai;

  /// Date provider for J+2 (the clock's day).
  final Day Function() today;

  Chat chat = Chat.ask;
  bool paused = false;
  Chat? resume;
  int round = 0;
  int qk = 1;
  final Map<int, Map<int, QState>> qs = {};
  final List<Msg> thread = [];
  bool bark = false;
  int barkLeft = 120;
  bool thinking = false;
  int fresh = -1;
  ({int r, int k})? sheet;
  bool modeHit = false;
  bool quizDone = false;
  List<int> missed = [];
  String trail = 'photo';
  int? trailHit;
  bool boucle = false;

  QState? qsOf(int r, int k) => qs[r]?[k];
  QState? get cur => qsOf(round, qk);
  String get prog => bark ? S.twoMin : 'Q$qk/3';
  int get ti => trailOrder.indexOf(trail);

  void setTrail(String t) {
    final i = trailOrder.indexOf(t);
    if (i > ti) {
      trail = t;
      trailHit = i < 4 ? i : null;
    }
  }

  void postQ(int k) {
    qs[round]![k] = QState(bark: bark);
    qk = k;
    thread.add(Msg('q', r: round, k: k));
    chat = Chat.quiz;
    modeHit = true;
    setTrail('quiz');
  }

  /// Rivezli, full, commencer, bark: ALWAYS a new round; the thread is kept.
  void startQuiz({bool bark = false}) {
    for (final st in qs[round]?.values ?? const <QState>[]) {
      st.folded = true;
      st.open = false;
    }
    round++;
    qs[round] = {};
    missed = [];
    paused = false;
    resume = null;
    quizDone = false;
    sheet = null;
    this.bark = bark;
    barkLeft = 120;
    postQ(1);
  }

  // ---------------- revision of a photo (Campy's "+")
  List<PhotoQuestion> photo = const [];
  int photoAt = 0;
  bool get photoQuiz => photoAt < photo.length;

  /// The course page sent in this conversation: its text and its questions.
  String page = '';
  List<PhotoQuestion> pageQuiz = const [];

  /// "T7eb nquizik 3lih ?" is waiting for its answer.
  bool offer = false;

  /// The page revision stops where it is.
  void stopPhotoQuiz() {
    photo = const [];
    photoAt = 0;
  }

  /// A Campy message in plain text.
  void say(String text, {bool? ok, String? note}) {
    thinking = false;
    thread.add(Msg('ans', custom: Custom(text, ok: ok, note: note)));
    fresh = thread.length - 1;
  }

  void photoStart(List<PhotoQuestion> questions) {
    photo = questions;
    photoAt = 0;
    say(questions.first.q);
  }

  /// The answer to the current question, graded like the Derja check: every
  /// keyword present, "Juste" or "Pas tout à fait", never a number.
  bool photoAnswer(String v, {String? revient}) {
    final q = photo[photoAt];
    final ok = quizOk(v, q.cles);
    thread.add(Msg('user', text: v));
    say(
      ok ? S.juste : '${S.pasToutAFait}\n${S.reponseAttendue} ${q.attendu}',
      ok: ok,
      note: ok ? null : revient,
    );
    photoAt++;
    say(photoQuiz ? photo[photoAt].q : S.photoFini);
    return ok;
  }

  // ---------------- ASK
  void askBegin(String q) {
    thread.add(Msg('user', text: q));
    thinking = true;
  }

  void askEnd(String q, {String? key, Answer? answer, String? said}) {
    thinking = false;
    thread.add(Msg('ans', text: q, key: key, answer: answer, said: said));
    fresh = thread.length - 1;
  }

  static bool _isAsk(Msg m) => m.r == null && (m.t == 'user' || m.t == 'ans');

  bool get hasAsk => thread.any(_isAsk);

  /// The ASK messages (the saved conversation).
  Iterable<Msg> get askMsgs => thread.where(_isAsk);

  /// A saved conversation takes the place of the one on screen.
  void restoreAsk(
    List<Msg> msgs,
    List<PhotoQuestion> questions,
    int at, {
    String page = '',
    List<PhotoQuestion> pageQuiz = const [],
    bool offer = false,
  }) {
    clearAsk();
    thread.addAll(msgs);
    photo = questions;
    photoAt = at;
    this.page = page;
    this.pageQuiz = pageQuiz;
    this.offer = offer;
  }

  /// The ASK turns of the thread, oldest first.
  List<({String role, String text})> get askTurns => [
    for (final m in thread)
      if (_isAsk(m) && m.t == 'user')
        (role: 'student', text: m.text!)
      else if (_isAsk(m) && m.said != null && m.said!.isNotEmpty)
        (role: 'campy', text: m.said!),
  ];

  /// "Nouvelle conversation": the ASK messages go, quiz rounds stay.
  void clearAsk() {
    photo = const [];
    photoAt = 0;
    page = '';
    pageQuiz = const [];
    offer = false;
    thread.removeWhere(_isAsk);
    thinking = false;
    fresh = -1;
  }

  /// Said under a wrong answer of a photo revision.
  String? revient;

  /// Returns what the app must do next: 'ask' (run the thinking delay),
  /// 'chouf' (start Chouf in 700 ms), 'verdict' (buzz), or null.
  String? submit(String v) {
    v = v.trim();
    if (v.isEmpty) return null;
    final st = cur;
    if (chat == Chat.ask) {
      // while a page is being revised a message is an answer, unless it is
      // another question or subject: the revision then stops at once
      if (photoQuiz) {
        if (!isNewSubject(v)) {
          return photoAnswer(v, revient: revient) ? 'photo' : 'photo:ko';
        }
        stopPhotoQuiz();
      }
      askBegin(v);
      return 'ask';
    }
    // another subject during a round: the quiz pauses, Campy answers it
    if (isNewSubject(v)) {
      wa9f();
      askBegin(v);
      return 'ask';
    }
    final k = qk, rd = round;
    if (chat == Chat.quiz) {
      if (st == null || st.phase != Phase.posted) return null;
      thread.add(Msg('user', text: v, r: rd, q: k));
      st.derja = v;
      st.ok = ai.checkDerja(items[k - 1], v).juste;
      st.phase = Phase.graded;
      thread.add(Msg('reply', r: rd, k: k));
      return 'chouf';
    }
    // EKTEB
    if (st == null || st.phase != Phase.masked) return null;
    thread.add(Msg('user', text: v, r: rd, q: k));
    final vd = ai.gradeEkteb(items[k - 1], v);
    st.fr = v;
    st.missing = vd.missing;
    st.corrections = vd.corrections;
    st.fok = vd.juste;
    st.phase = Phase.done;
    st.attempt = today();
    missed = st.fok!
        ? missed.where((x) => x != k).toList()
        : {...missed, k}.toList();
    thread.add(Msg('verdict', r: rd, k: k));
    return 'verdict';
  }

  // ---------------- Chouf
  void startChouf() {
    final st = cur;
    if (st == null) return;
    st.phase = Phase.chouf;
    st.left = 10;
    chat = Chat.quiz;
  }

  /// One second. Returns true when Chouf ends (reference masked → EKTEB).
  bool tickChouf() {
    final st = cur;
    if (st == null || st.phase != Phase.chouf) return true;
    st.left--;
    if (st.left <= 0) {
      st.phase = Phase.masked;
      chat = Chat.ekteb;
      modeHit = true;
      setTrail('ekteb');
      return true;
    }
    return false;
  }

  /// Leaving Campy during graded/chouf hides the reference (gm).
  void leave() {
    final st = cur;
    if (st != null && (st.phase == Phase.chouf || st.phase == Phase.graded)) {
      st.phase = Phase.gm;
    }
  }

  // ---------------- bark
  /// One second of the 2-min ring. Returns true when it reaches 0:00.
  bool tickBark() {
    if (!bark || paused || barkLeft == 0) return false;
    barkLeft--;
    if (barkLeft == 0) {
      thread.add(
        const Msg('ans', custom: Custom(S.barkFetet)),
      );
      fresh = thread.length - 1;
      return true;
    }
    return false;
  }

  // ---------------- actions (same names as data-act)
  void wa9f() {
    if (chat != Chat.ask) {
      resume = chat;
      chat = Chat.ask;
    }
    paused = true;
  }

  void kammel() {
    paused = false;
    chat = resume ?? Chat.quiz;
    resume = null;
    modeHit = true;
  }

  void src(int r, int k) => sheet = (r: r, k: k);
  void srcclose() => sheet = null;

  void fold(int r, int k) {
    final st = qsOf(r, k);
    if (st != null) st.open = !st.open;
  }

  void retry() {
    final k = qk, rd = round, st = cur;
    if (st == null) return;
    thread.removeWhere(
      (x) =>
          (x.r == rd && x.t == 'verdict' && x.k == k) ||
          (x.r == rd && x.t == 'user' && x.q == k && x.text == st.fr),
    );
    st.fr = null;
    st.fok = null;
    st.missing = const [];
    st.corrections = const [];
    startChouf();
  }

  void qnext() {
    cur?.folded = true;
    postQ(qk + 1);
  }

  void terminer() {
    cur?.folded = true;
    thread.add(Msg('end', r: round));
    chat = Chat.ask;
    quizDone = true;
    fresh = thread.length - 1;
  }

  void finloop() {
    boucle = true;
    trail = 'fini';
    trailHit = null;
  }

  void boucleok() => boucle = false;

  /// A new photo starts a new loop.
  void cam() {
    trail = 'photo';
    trailHit = 0;
  }

  // ---------------- rendering model (port of threadHTML)
  List<Item> render() {
    final out = <Item>[];
    final seen = <String>{};
    for (var i = 0; i < thread.length; i++) {
      final m = thread[i];
      final k = m.q ?? m.k;
      final st = (k != null && m.r != null) ? qsOf(m.r!, k) : null;
      if (st != null && st.folded) {
        final key = '${m.r}-$k';
        if (seen.add(key)) out.add(FoldItem(m.r!, k!, st.open));
        if (!st.open) continue;
      }
      switch (m.t) {
        case 'user':
          out.add(UserItem(m.text!));
        case 'ans':
          out.add(
            AnsItem(
              i,
              text: m.text,
              custom: m.custom,
              fresh: i == fresh,
              key: m.key,
              answer: m.answer,
            ),
          );
        case 'q':
          out.add(QItem(m.r!, k!));
        case 'reply':
          out.add(ReplyItem(m.r!, k!));
        case 'verdict':
          out.add(VerdictItem(m.r!, k!));
        case 'end':
          if (m.r == round) out.add(EndItem(m.r!));
      }
    }
    if (thinking) out.add(const ThinkItem());
    return out;
  }

  /// Composer: none | ask | quiz | wait | done | ekteb.
  String get composer {
    if (sheet != null) return 'none';
    if (chat == Chat.ask) return 'ask';
    final st = cur;
    if (st != null &&
        const {Phase.graded, Phase.chouf, Phase.gm}.contains(st.phase)) {
      return 'wait';
    }
    if (st != null && st.phase == Phase.done) return 'done';
    if (chat == Chat.quiz) return 'quiz';
    return 'ekteb';
  }

  /// Sticky strip: none | paused | bark | trail.
  String get strip {
    if (paused) return 'paused';
    if (bark && chat != Chat.ask) return 'bark';
    if (chat == Chat.ask) return 'none';
    return 'trail';
  }

  /// "Pas tout à fait" verdicts in the last round.
  int get lastRoundMissed => (qs[round]?.values ?? const <QState>[])
      .where((s) => s.fok == false)
      .length;
}
