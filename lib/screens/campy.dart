import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show TextField, InputDecoration, InputBorder, Material, MaterialType;

import '../ai/ai_client.dart';
import '../ai/lang.dart' show langOf;
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/chat_engine.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/campy_bits.dart';
import '../widgets/chrome.dart';
import '../widgets/motion.dart';
import '../widgets/paper.dart';
import '../widgets/rough.dart';
import '../widgets/stamp.dart';

/// Screen 7 · Campy — ONE thread (ASK · QUIZ · EKTEB), by rounds.
class CampyScreen extends StatefulWidget {
  const CampyScreen(this.app, {super.key});
  final AppState app;
  @override
  State<CampyScreen> createState() => _CampyScreenState();
}

class _CampyScreenState extends State<CampyScreen> {
  final _scroll = ScrollController();
  final _ctl = TextEditingController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  final _lastKey = GlobalKey();
  int _seenScroll = -1;
  double _seenKb = 0;

  AppState get app => widget.app;
  ChatEngine get chat => app.chat;

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    // Ekteb: Enter sends, Shift+Enter makes a new line.
    if (chat.composer == 'ekteb' &&
        e is KeyDownEvent &&
        e.logicalKey == LogicalKeyboardKey.enter &&
        !HardwareKeyboard.instance.isShiftPressed) {
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _send() {
    final v = _ctl.text;
    if (v.trim().isEmpty) return;
    _ctl.clear();
    app.submit(v);
  }

  /// Port of scrollThread(): newest card fully visible above the composer.
  void _scrollThread() {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(_scroll.position.maxScrollExtent);
    final ctx = _lastKey.currentContext;
    final box = ctx?.findRenderObject() as RenderBox?;
    if (ctx != null &&
        box != null &&
        box.size.height > _scroll.position.viewportDimension) {
      Scrollable.ensureVisible(ctx, alignment: 0);
      _scroll.jumpTo(
        (_scroll.offset - 8).clamp(0, _scroll.position.maxScrollExtent),
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_seenScroll != app.scrollReq) {
      _seenScroll = app.scrollReq;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollThread();
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollThread());
      });
    }
    // keyboard opening: keep the latest message in view above the composer
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    if (kb != _seenKb) {
      final opening = kb > _seenKb;
      _seenKb = kb;
      if (opening) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollThread());
      }
    }
    final items = chat.render();
    final sheet = chat.sheet;
    final lastAns = items.isNotEmpty ? items.last : null;
    return Scr(
      top: [_head()],
      nav: Nav(app, '7'),
      bottom: [
        if (chat.chipRow != 'none') _chipRow(),
        if (chat.composer != 'none') _composer(),
      ],
      overlay: [
        if (sheet != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 72 + MediaQuery.paddingOf(context).bottom,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .6,
              ),
              child: SingleChildScrollView(child: _srcSheet(sheet.r, sheet.k)),
            ),
          ),
        ToastView(app, top: true),
      ],
      body: Semantics(
        liveRegion: true,
        container: true,
        child: Body(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: items.isEmpty
              ? [_first()]
              : [
                  for (var i = 0; i < items.length; i++)
                    KeyedSubtree(
                      key: i == items.length - 1 ? _lastKey : null,
                      child: _item(items[i], last: items[i] == lastAns),
                    ),
                ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ header + strip
  Widget _head() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 12,
          children: [
            const CampyAvatar(size: 44),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const H1(S.campy),
                  Text(S.campySub, style: T.sub()),
                ],
              ),
            ),
          ],
        ),
        if (chat.strip != 'none')
          Enter(
            key: ValueKey('strip${app.stripKey}'),
            always: true,
            duration: const Duration(milliseconds: 240),
            curve: K.spring,
            fx: Kf.stripIn,
            child: _strip(),
          ),
      ],
    ),
  );

  Widget _strip() {
    switch (chat.strip) {
      case 'paused':
        return Semantics(
          liveRegion: true,
          child: CustomPaint(
            foregroundPainter: DashedPainter(
              color: K.muted,
              width: 1.5,
              radius: K.r6,
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                Tpl.quizPause(chat.prog).toUpperCase(),
                textAlign: TextAlign.center,
                style: T.mono(12, w: FontWeight.w600, ls: .48),
              ),
            ),
          ),
        );
      case 'bark':
        return Row(
          spacing: 8,
          children: [
            Ring(chat.barkLeft),
            Text(S.barkStrip, style: T.mono(12, w: FontWeight.w700, ls: .48)),
          ],
        );
      default:
        return Row(
          spacing: 8,
          children: [
            Expanded(
              child: Trail(
                trail: chat.trail,
                hit: app.renderTrailHit,
                gap: 4,
                tight: true,
              ),
            ),
            Text(
              Tpl.qk(chat.qk),
              style: T.mono(12, w: FontWeight.w700, ls: .48),
            ),
          ],
        );
    }
  }

  // ------------------------------------------------------------ first screen
  /// No revision page for this student yet: the card counts their pages
  /// and offers a capture instead of a quiz.
  Widget _firstSansPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Semantics(
        container: true,
        label: L.revision,
        child: NoteCard(
          shadow: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Tx(
                '${L.revision.toUpperCase()} · ${AC(L.acPageRevision)}',
                style: T.label(),
              ),
              Text(F.pages(app.capturedPages), style: T.title(20, h: 1.2)),
              Btn(
                S.capturerPage,
                
                wide: true,
                minHeight: 56,
                fontSize: 16,
                onTap: app.cam,
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _first() {
    final p = app.revPage;
    if (p == null) return _firstSansPage();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Semantics(
          container: true,
          label: L.revision,
          child: NoteCard(
            shadow: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Tx(
                  Tpl.revision(p.matiere, Tpl.chap(p.chap), p.p).toUpperCase(),
                  style: T.label(),
                ),
                Text(
                  Tpl.nQuestions(app.quizItems.length),
                  style: T.title(20, h: 1.2),
                ),
                Btn(
                  S.rivezli,
                  
                  wide: true,
                  minHeight: 56,
                  fontSize: 16,
                  onTap: app.raja3ni,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ thread items
  Widget _item(Item it, {bool last = false}) => switch (it) {
    FoldItem(:final r, :final k, :final open) => _fold(r, k, open),
    UserItem(:final text) => Align(
      alignment: Alignment.centerRight,
      child: FractionallySizedBox(
        widthFactor: .85,
        alignment: Alignment.centerRight,
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: K.paper,
              border: Border.all(color: K.ink, width: 2),
              borderRadius: BorderRadius.circular(K.r10),
            ),
            child: Text(text, style: T.body(16)),
          ),
        ),
      ),
    ),
    AnsItem(
      :final text,
      :final custom,
      :final fresh,
      :final key,
      :final answer,
    ) =>
      _ans(text, custom, fresh, key: key, frozen: answer, last: last),
    QItem(:final r, :final k) => _qCard(r, k),
    ReplyItem(:final r, :final k) => _reply(r, k),
    VerdictItem(:final r, :final k) => _VerdictCard(
      key: ValueKey('v$r-$k'),
      app: app,
      r: r,
      k: k,
    ),
    EndItem() => NoteCard(
      shadow: true,
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            const Stamp(
              text: S.fini,
              fontSize: 28,
              padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
              hit: true,
              always: true,
            ),
            Text(S.boucleTxt, style: T.body(16, w: FontWeight.w500, h: 1.4)),
            Btn(S.retourAccueil, wide: true, onTap: app.finloop),
          ],
        ),
      ),
    ),
    ThinkItem() => const Think(),
  };

  Widget _fold(int r, int k, bool open) {
    final st = chat.qsOf(r, k)!;
    final res = st.fok == null
        ? (st.derja == null ? S.pasCommencee : S.pasFinie)
        : (st.fok! ? S.juste : Tpl.foldPasJuste);
    return Semantics(
      expanded: open,
      child: Press(
        onTap: () => app.fold(r, k),
        bw: 1.5,
        shadow: 0,
        align: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Tx(
          Tpl.fold(
            st.bark ? S.twoMin : 'Q$k',
            app.revPage!.lignes[k - 1].n,
            res,
            open,
          ),
          style: T.mono(12, w: FontWeight.w600, ls: .24),
        ),
      ),
    );
  }

  /// Times and room names of a fact in mono, the rest in Inter.
  String _monoFact(String f) {
    final names = [...app.campus.roomIds, ...app.roomTexts]
      ..sort((a, b) => b.length - a.length);
    final re = RegExp(
      '⟦[^⟧]*⟧|(\\d{1,2}:\\d{2}|(?:${names.map(RegExp.escape).join('|')})(?![A-Za-z0-9]))',
    );
    return f.replaceAllMapped(re, (m) => m[1] == null ? m[0]! : '`${m[1]}`');
  }

  Widget _ans(
    String? q,
    Custom? custom,
    bool fresh, {
    String? key,
    Answer? frozen,
    bool last = false,
  }) {
    Widget body;
    if (custom != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(custom.dj, style: T.body(16, w: FontWeight.w500, h: 1.45)),
          if (custom.btn != null)
            Btn(
              custom.btn!.$1,
              kind: BtnKind.sec,
              onTap: () => app.runAct(custom.btn!.$2),
            ),
        ],
      );
    } else {
      final Answer a =
          frozen ??
          (key != null
              ? app.ai.answer(key, app.askContext, lang: langOf(q ?? ''))
              : app.ai.route(q!, app.askContext));
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          if (a.ai)
            _Reveal(
              a.dj,
              style: T.body(16, w: FontWeight.w500, h: 1.45),
              rtl: a.lang.toLowerCase().startsWith('ar'),
              animate: fresh && !app.reduceMotion,
              onDone: _scrollThread,
            )
          else
            Tx(a.dj, style: T.body(16, w: FontWeight.w500, h: 1.45)),
          if (a.ai && a.key != 'refuse')
            Text(
              a.general ? S.campyIaGeneral : S.campyIa,
              style: T.body(14, w: FontWeight.w600, c: K.muted),
            ),
          if (a.facts.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                for (final f in a.facts)
                  Tx(
                    _monoFact(f),
                    style: T.body(14, h: 1.4),
                    mono: T.mono(14, w: FontWeight.w600, h: 1.4),
                  ),
              ],
            ),
          for (final tool in [
            if (a.tools.isNotEmpty) ...a.tools else if (!a.ai) ?a.tool,
          ])
            Enter(
              always: fresh,
              delay: const Duration(milliseconds: 260),
              duration: const Duration(milliseconds: 260),
              curve: K.spring,
              fx: Kf.pop,
              child: CustomPaint(
                foregroundPainter: DashedPainter(
                  color: K.slate,
                  width: 2,
                  radius: K.r6,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    Tpl.outil(tool),
                    style: T.mono(14, w: FontWeight.w600),
                  ),
                ),
              ),
            ),
          if (a.act != null)
            Btn(
              a.act!.$1,
              kind: BtnKind.sec,
              onTap: () => app.runAct(a.act!.$2),
            ),
          if (a.suggest.isNotEmpty && last)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in a.suggest)
                  ChipBtn(text: s, fontSize: 14, onTap: () => app.ask(s)),
              ],
            ),
        ],
      );
    }
    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: K.paper,
        border: Border.all(color: K.ink, width: 1.5),
        borderRadius: BorderRadius.circular(K.r10),
      ),
      child: body,
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        const CampyAvatar(),
        Expanded(child: card),
      ],
    );
    return fresh
        ? Enter(always: true, curve: Curves.easeOut, fx: Kf.noteIn, child: row)
        : row;
  }

  Widget _qCard(int r, int k) {
    final q = app.quizItems[k - 1], st = chat.qsOf(r, k)!, p = app.revPage!;
    final hide =
        (st.phase == Phase.masked || st.phase == Phase.gm) &&
        r == chat.round &&
        k == chat.qk;
    return Semantics(
      container: true,
      label: L.question(k),
      child: NoteCard(
        // the live question is the screen's primary card
        shadow: r == chat.round && k == chat.qk && !chat.quizDone,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Tx(
              (st.bark
                      ? Tpl.qLabelBark(p.lignes[k - 1].n)
                      : Tpl.qLabel(p.p, p.lignes[k - 1].n, k))
                  .toUpperCase(),
              style: T.label(),
            ),
            Text(q.q, style: T.body(20, w: FontWeight.w500, h: 1.45)),
            Press(
              onTap: () => app.src(r, k),
              enabled: !hide,
              noBorder: true,
              shadow: 0,
              color: null,
              align: Alignment.centerLeft,
              child: CustomPaint(
                foregroundPainter: DashedPainter(
                  color: hide ? K.muted : K.ink,
                  width: 1.5,
                  radius: K.r6,
                  dash: 4,
                  gap: 3,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Tx(
                    Tpl.srcChip(p.matiere, p.p),
                    style: T.mono(
                      12,
                      w: FontWeight.w600,
                      c: hide ? K.muted : K.ink,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reply(int r, int k) {
    final q = app.quizItems[k - 1], st = chat.qsOf(r, k)!;
    final live = r == chat.round && k == chat.qk;
    final masked = SizedBox(
      width: double.infinity,
      child: CustomPaint(
        foregroundPainter: DashedPainter(
          color: K.slate,
          width: 1.5,
          radius: K.r6,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            S.masque,
            textAlign: TextAlign.center,
            style: T.mono(12, w: FontWeight.w600, c: K.muted),
          ),
        ),
      ),
    );
    Widget? chouf;
    if (st.phase == Phase.chouf) {
      chouf = Container(
        padding: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: K.inkA(.2), width: 1.5)),
        ),
        child: Semantics(
          label: L.chouf,
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Label(S.choufHead),
              Text(q.fr, style: T.body(16, w: FontWeight.w500, h: 1.45)),
              ChoufTimer(st.left),
            ],
          ),
        ),
      );
    } else if (st.phase == Phase.gm && live) {
      chouf = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          masked,
          Btn(S.choufBtn, kind: BtnKind.sec, onTap: app.chouf),
        ],
      );
    } else if (const {Phase.masked, Phase.done, Phase.gm}.contains(st.phase)) {
      chouf = masked;
    }
    return Semantics(
      liveRegion: true,
      container: true,
      label: L.derja(k),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: K.paper,
          border: Border.all(color: K.ink, width: 1.5),
          borderRadius: BorderRadius.circular(K.r10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            VerdictMark(st.ok == true),
            if (st.ok == true)
              Text(q.expl, style: T.body(16, w: FontWeight.w500, h: 1.45))
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Label(S.reponseAttendue),
                  Text(
                    q.attendu,
                    style: T.body(16, w: FontWeight.w500, h: 1.45),
                  ),
                ],
              ),
            ?chouf,
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ chip row + composer
  Widget _chipRow() {
    final kids = chat.chipRow == 'wa9f'
        ? [ChipBtn(text: S.wa9f, fontSize: 14, onTap: app.wa9f)]
        : [
            if (chat.chipRow == 'ask')
              ChipBtn(
                fontSize: 14,
                text: chat.paused ? Tpl.rja3(chat.prog) : S.rivezli,
                onTap: chat.paused ? app.kammel : app.raja3ni,
              ),
            for (final q in S.chips)
              ChipBtn(
                text: q,
                fontSize: 14,
                onTap: () => app.ask(q, chip: true),
              ),
            if (chat.hasAsk)
              TextBtn(S.nouvelleConversation, onTap: app.newConversation),
          ];
    return Semantics(
      container: true,
      label: S.raccourcis,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        decoration: BoxDecoration(
          color: K.paper,
          border: Border(top: BorderSide(color: K.inkA(.2), width: 1.5)),
        ),
        child: Wrap(spacing: 8, runSpacing: 8, children: kids),
      ),
    );
  }

  Widget _composer() {
    final mode = chat.composer;
    final wait = mode == 'wait' || mode == 'done';
    final multi =
        mode == 'ekteb' || (mode == 'done' && chat.chat == Chat.ekteb);
    final border = wait ? K.muted : (mode == 'quiz' ? K.orangeText : K.ink);
    final label = switch (mode) {
      'quiz' => Tpl.jawb(chat.prog),
      'ekteb' => Tpl.ekteb(chat.prog),
      'wait' => S.choufTimer,
      'done' => Tpl.corrigee(chat.prog),
      _ => null,
    };
    final field = AnimatedContainer(
      key: const ValueKey('composer-field'),
      duration: Duration(milliseconds: Motion.reduceOf(context) ? 0 : 160),
      curve: Curves.easeOut,
      constraints: BoxConstraints(minHeight: multi ? 96 : 48),
      decoration: BoxDecoration(
        color: K.paper,
        border: Border.all(color: border, width: 2),
        borderRadius: BorderRadius.circular(K.r10),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: _ctl,
          focusNode: _focus,
          enabled: !wait,
          minLines: multi ? 3 : 1,
          maxLines: multi ? 5 : 1,
          keyboardType: multi ? TextInputType.multiline : TextInputType.text,
          textInputAction: mode == 'ask'
              ? TextInputAction.send
              : (multi ? TextInputAction.newline : TextInputAction.done),
          onSubmitted: (_) => _send(),
          cursorColor: K.ink,
          style: T.body(16, h: 1.4, c: wait ? K.muted : K.ink),
          // the padding lives inside the field: the whole box is the tap target
          decoration: InputDecoration(
            isDense: true,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 13,
            ),
            hintText: mode == 'ask' ? S.askPlaceholder : S.taReponse,
            hintStyle: T.body(16, h: 1.4, c: K.muted),
          ),
        ),
      ),
    );
    final sem = Semantics(
      label: mode == 'ask' ? S.askLabel : label,
      textField: true,
      child: field,
    );
    Widget content;
    if (mode == 'ask') {
      content = Row(
        spacing: 8,
        children: [
          Expanded(child: sem),
          Btn(
            '',
            width: 56,
            label: S.envoyer,
            onTap: _send,
            child: Ico.arrow(),
          ),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(
            label!.toUpperCase(),
            style: T.mono(12, w: FontWeight.w600, ls: .48),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 8,
            children: [
              Expanded(child: sem),
              if (mode == 'quiz') Btn(S.verifier, onTap: _send),
              if (mode == 'ekteb') Btn(S.corriger, onTap: _send),
            ],
          ),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      decoration: const BoxDecoration(
        color: K.paper,
        border: Border(top: BorderSide(color: K.ink, width: 2)),
      ),
      child: content,
    );
  }

  // ------------------------------------------------------------ source sheet
  Widget _srcSheet(int r, int k) {
    final p = app.revPage!;
    final line = app.lu[k - 1];
    return SheetBox(
      label: L.source(p.matiere, p.p),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Tx(
                  Tpl.srcHead(p.matiere, Tpl.chap(p.chap), p.p).toUpperCase(),
                  style: T.label(),
                ),
              ),
              TextBtn(S.fermer, onTap: app.srcclose),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              spacing: 16,
              children: [
                SizedBox(
                  width: 112,
                  child: PageDrawing(
                    lines: [for (final l in app.lu) l != null],
                    small: true,
                    widthFactor: 1,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Tx(
                        Tpl.srcRef(p.photo, p.lignes[k - 1].n),
                        style: T.mono(12, w: FontWeight.w600, c: K.muted),
                      ),
                      line == null
                          ? const TbcBox(L.acLigneExacte)
                          : MarkText(
                              line,
                              style: T.body(16, w: FontWeight.w500, h: 1.7),
                              delay: 200,
                            ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A model reply appearing at ~20 ms per character (at once with
/// reduce-motion). Screen readers get the whole sentence.
class _Reveal extends StatefulWidget {
  const _Reveal(
    this.text, {
    required this.style,
    required this.rtl,
    required this.animate,
    required this.onDone,
  });
  final String text;
  final TextStyle style;
  final bool rtl, animate;
  final VoidCallback onDone;
  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 20 * widget.text.characters.length),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.animate || Motion.reduceOf(context)) {
      _c.value = 1;
    } else if (_c.status == AnimationStatus.dismissed) {
      _c.forward().then((_) {
        if (mounted) widget.onDone();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Semantics(
      label: widget.text,
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final chars = widget.text.characters;
          final n = (chars.length * _c.value).floor();
          // the hidden rest keeps the card from jumping line by line
          return Text.rich(
            TextSpan(
              children: [
                TextSpan(text: chars.take(n).toString()),
                if (n < chars.length)
                  TextSpan(
                    text: chars.skip(n).toString(),
                    style: const TextStyle(color: Color(0x00000000)),
                  ),
              ],
            ),
            style: widget.style,
            textDirection: widget.rtl ? TextDirection.rtl : TextDirection.ltr,
          );
        },
      ),
    ),
  );
}

/// `.verdict` — ✓ Juste / ✗ Pas tout à fait (Derja check).
class VerdictMark extends StatelessWidget {
  const VerdictMark(this.ok, {super.key});
  final bool ok;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: ok ? S.juste : S.pasToutAFait,
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ok ? K.green : K.paper,
              border: Border.all(color: K.ink, width: 2),
              borderRadius: BorderRadius.circular(K.r6),
            ),
            child: Text(
              ok ? '✓' : '✗',
              style: T.mono(
                14,
                w: FontWeight.w700,
                c: ok ? K.stampWhite : K.ink,
                h: 1,
              ),
            ),
          ),
          Text(
            (ok ? S.juste : S.pasToutAFait).toUpperCase(),
            style: T.body(14, w: FontWeight.w700),
          ),
        ],
      ),
    ),
  );
}

/// Amber highlighter (40 %) sweeping left → right in 300 ms.
class MarkText extends StatelessWidget {
  const MarkText(
    this.text, {
    super.key,
    required this.style,
    this.delay = 0,
    this.sweep = true,
  });
  final String text;
  final TextStyle style;
  final int delay;
  final bool sweep;
  @override
  Widget build(BuildContext context) {
    final hl = Text(
      text,
      style: style.copyWith(background: Paint()..color = K.amberHl),
    );
    if (!sweep) return hl;
    return Stack(
      children: [
        Text(text, style: style),
        Enter(
          always: true,
          delay: Duration(milliseconds: delay),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          fx: (t, c) => ClipRect(clipper: _W(t), child: c),
          child: hl,
        ),
      ],
    );
  }
}

class _W extends CustomClipper<Rect> {
  _W(this.t);
  final double t;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * t, size.height);
  @override
  bool shouldReclip(_W o) => o.t != t;
}

/// Ekteb verdict card (≤ 360 px tall at 390 px wide).
class _VerdictCard extends StatefulWidget {
  const _VerdictCard({
    super.key,
    required this.app,
    required this.r,
    required this.k,
  });
  final AppState app;
  final int r, k;
  @override
  State<_VerdictCard> createState() => _VerdictCardState();
}

class _VerdictCardState extends State<_VerdictCard> {
  bool _all = false, _ver = false;
  @override
  Widget build(BuildContext context) {
    final app = widget.app, chat = app.chat, r = widget.r, k = widget.k;
    final q = app.quizItems[k - 1], st = chat.qsOf(r, k)!, ok = st.fok == true;
    final live = r == chat.round && k == chat.qk && !chat.quizDone;
    final corr = st.corrections;
    final p = app.revPage!;
    Widget sum(String t, bool open, VoidCallback f) => Semantics(
      expanded: open,
      child: Press(
        onTap: f,
        noBorder: true,
        shadow: 0,
        color: null,
        align: Alignment.centerLeft,
        child: Tx(t, style: T.body(14, w: FontWeight.w600)),
      ),
    );
    return Semantics(
      liveRegion: true,
      container: true,
      label: L.ekteb(k, ok ? S.juste : S.pasToutAFait),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: K.paper,
          border: Border.all(color: K.ink, width: 1.5),
          borderRadius: BorderRadius.circular(K.r10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.all(2),
                  child: Stamp(
                    kind: ok ? StampKind.green : StampKind.red,
                    text: ok ? S.juste : S.pasToutAFait,
                    fontSize: 20,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    hit: true,
                    always: true,
                  ),
                ),
                if (!ok) ...[
                  Text(
                    S.manque,
                    style: T.body(14, w: FontWeight.w600),
                  ),
                  for (final m in st.missing)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: K.red, width: 1.5),
                        borderRadius: BorderRadius.circular(K.r6),
                      ),
                      child: Text(m, style: T.body(14, w: FontWeight.w600)),
                    ),
                ],
              ],
            ),
            if (!ok) ...[
              if (corr.isNotEmpty) Text(corr.first, style: T.body(14, h: 1.4)),
              Transform.rotate(
                angle: K.paperAngle,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: K.paper,
                    border: Border.all(color: K.ink, width: 2),
                    borderRadius: BorderRadius.circular(K.r10),
                  ),
                  child: Row(
                    spacing: 8,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: K.orange,
                          border: Border.all(color: K.ink, width: 1.5),
                          borderRadius: BorderRadius.circular(K.r6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 4,
                          children: [
                            Ico.clock(),
                            Text(
                              'J+2',
                              style: T.mono(12, w: FontWeight.w700, h: 1),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Tx(
                          Tpl.revient((st.attempt ?? app.today).add(2), p.p),
                          style: T.body(14, h: 1.35),
                        ),
                      ),
                      PageDrawing(
                        lines: [for (final l in app.lu) l != null],
                        thumb: true,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            Wrap(
              spacing: 8,
              children: [
                if (corr.length > 1)
                  sum(S.toutesCorr, _all, () => setState(() => _all = !_all)),
                sum(S.versionCorr, _ver, () => setState(() => _ver = !_ver)),
              ],
            ),
            if (_all)
              for (final c in corr.skip(1)) Text(c, style: T.body(14, h: 1.4)),
            if (_ver) Text(q.fr, style: T.body(14, h: 1.4)),
            if (live)
              st.bark
                  ? Btn(S.full, onTap: app.full)
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!ok)
                          Btn(S.reessayer, kind: BtnKind.sec, onTap: app.retry),
                        k < 3
                            ? Btn(Tpl.question(k + 1), onTap: app.qnext)
                            : Btn(S.terminer, onTap: app.terminer),
                      ],
                    ),
          ],
        ),
      ),
    );
  }
}
