import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show TextField, InputDecoration, InputBorder, Material, MaterialType;

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/campy_bits.dart';
import '../widgets/chrome.dart';
import '../widgets/paper.dart';
import 'campy.dart' show MarkText;

/// Screen 8 · Capture (scap): shoot / res / reading / lu.
class CaptureScreen extends StatelessWidget {
  const CaptureScreen(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final m = app.capFor, isN = m == app.revPage?.matiere, c = app.cap;
    final head = <Widget>[
      if (isN) Trail(trail: app.chat.trail, hit: app.renderTrailHit),
      TopH(
        left: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const H1(S.capture),
            Tx(Tpl.capSub(m, app.pagesOf(m)), style: T.sub()),
          ],
        ),
        right: TextBtn(S.retour, onTap: app.back),
      ),
      if (app.capLost && c == 'shoot')
        Semantics(
          liveRegion: true,
          child: Text(S.photoPerdue, style: T.body(16, w: FontWeight.w600)),
        ),
    ];
    if (c == 'shoot') {
      return Scr(
        overlay: [ToastView(app, bottom: 24)],
        body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              ...head,
              Expanded(child: _viewfinder()),
              _strip(app.pagesOf(m)),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      F.pages(app.pagesOf(m)),
                      style: T.mono(14, c: K.muted),
                    ),
                  ),
                  _Shutter(onTap: app.capBusy ? null : app.shoot),
                  const Expanded(child: SizedBox()),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Scr(
      overlay: [ToastView(app, bottom: 24)],
      body: Body(children: [...head, _card(context, m, isN, c)]),
    );
  }

  Widget _viewfinder() => Semantics(
    label: S.viseur,
    image: true,
    child: Container(
      decoration: BoxDecoration(
        color: K.paper,
        border: Border.all(color: K.ink, width: 2),
        borderRadius: BorderRadius.circular(K.r10),
        boxShadow: K.shadow,
      ),
      child: Stack(
        children: [
          for (final (top, left) in const [
            (true, true),
            (true, false),
            (false, true),
            (false, false),
          ])
            Positioned(
              top: top ? 14 : null,
              bottom: top ? null : 14,
              left: left ? 14 : null,
              right: left ? null : 14,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  border: Border(
                    top: top
                        ? const BorderSide(color: K.ink, width: 2)
                        : BorderSide.none,
                    bottom: top
                        ? BorderSide.none
                        : const BorderSide(color: K.ink, width: 2),
                    left: left
                        ? const BorderSide(color: K.ink, width: 2)
                        : BorderSide.none,
                    right: left
                        ? BorderSide.none
                        : const BorderSide(color: K.ink, width: 2),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: LayoutBuilder(
                builder: (_, bc) {
                  // the page (3:4, 72 % wide) always fits the frame
                  final w = math.min(bc.maxWidth * .72, bc.maxHeight * .75);
                  return Center(
                    child: SizedBox(
                      width: w,
                      child: const PlainPage(
                        widths: [100, 85, 70, 100, 90, 60, 100, 75, 88],
                        widthFactor: 1,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _strip(int n) => Semantics(
    label: S.dernieresPages,
    child: ExcludeSemantics(
      child: SizedBox(
        height: 52,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 8,
          children: [
            for (var i = 0; i < math.min(n, 4); i++)
              Container(
                width: 40,
                height: 52,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: K.paper,
                  border: Border.all(color: K.ink, width: 1.5),
                  borderRadius: BorderRadius.circular(K.r6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    for (final w in const [1.0, 1.0, .7, 1.0])
                      FractionallySizedBox(
                        widthFactor: w,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: K.inkA(.18),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _card(BuildContext context, String m, bool isN, String c) {
    final p = app.revPage;
    final rec = app.pageRecognised;
    final h2 = T.title(20, h: 1.1);
    final ref = T.mono(12, w: FontWeight.w600, c: K.muted);
    final known = p == null
        ? const <bool>[]
        : [for (final l in app.lu) l != null];
    Widget card(String label, List<Widget> kids, {bool busy = false}) =>
        Semantics(
          container: true,
          label: label,
          child: NoteCard(
            shadow: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: kids,
            ),
          ),
        );

    if (c == 'reading' && isN) {
      return card(S.campyLit, [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tx(m, style: h2),
            Text(S.lecture, style: ref),
          ],
        ),
        Center(child: PageDrawing(lines: known, scan: true)),
      ]);
    }
    if (c == 'lu' && isN && rec) {
      final n = app.luCount;
      return card(S.campyALu, [
        Text(S.campyALu, style: T.title(20, h: 1.2)),
        Center(
          child: PageDrawing(
            lines: known,
            sweep: true,
            small: true,
            widthFactor: .4,
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            for (var k = 0; k < app.lu.length; k++)
              if (app.lu[k] == null)
                TbcBox(
                  L.acLigneManuscrite(k + 1),
                  padding: const EdgeInsets.all(8),
                )
              else if (app.edit == k)
                _LuEdit(app: app, k: k)
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 4,
                  children: [
                    Tx(Tpl.ln(p!.lignes[k].n), style: ref),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: MarkText(
                            app.lu[k]!,
                            style: T.body(14, w: FontWeight.w500, h: 1.45),
                            delay: k * 300,
                          ),
                        ),
                        TextBtn(
                          S.malLu,
                          fontSize: 12,
                          onTap: () => app.mallu(k),
                        ),
                      ],
                    ),
                  ],
                ),
          ],
        ),
        Text(Tpl.luRef(n, p!.schemas), style: ref),
        Btn(
          S.commencer,
          wide: true,
          minHeight: 56,
          fontSize: 16,
          onTap: app.commencer,
        ),
      ]);
    }
    if (c == 'lu' && isN) {
      // Page not recognised: show what OCR read, never generate questions.
      final lines = app.reading?.ocrLines ?? const <String>[];
      return card(S.campyALu, [
        Text(S.campyALu, style: T.title(20, h: 1.2)),
        Tx(AC('ch. · p.'), style: ref),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            if (lines.isEmpty)
              const TbcBox(L.acTexteLu)
            else
              for (final l in lines.take(12))
                Text(l, style: T.body(14, h: 1.45)),
          ],
        ),
        Label(Tpl.nQuestions(app.quizItems.length)),
        const TbcBox(L.acQuestions, padding: EdgeInsets.all(8)),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  border: Border.all(color: K.muted, width: 2),
                  borderRadius: BorderRadius.circular(K.r10),
                ),
                child: Text(S.taReponse, style: T.body(16, c: K.muted)),
              ),
            ),
            const Btn(S.verifier, enabled: false, minHeight: 56),
          ],
        ),
      ]);
    }
    // res
    final chp = isN && rec && app.reading != null
        ? '${Tpl.chap(p!.chap)} · ${Tpl.page(p.p)}'
        : AC('ch. · p.');
    return card(S.pageReconnue, [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tx(m, style: h2),
          Tx(chp, style: ref),
        ],
      ),
      Center(
        child: isN && rec
            ? PageDrawing(lines: known)
            : const PlainPage(
                widths: [100, 85, 70, 100, 60],
                widthFactor: .56,
                diagram: true,
              ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Btn(S.cestCa, wide: true, onTap: app.capok),
          Center(child: TextBtn(S.changer, onTap: app.capagain)),
        ],
      ),
    ]);
  }
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.onTap});
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: S.prendrePhoto,
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 64,
        height: 64,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: K.paper,
          border: Border.all(color: K.ink, width: 2),
        ),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: onTap == null ? K.muted : K.ink,
          ),
        ),
      ),
    ),
  );
}

class _LuEdit extends StatefulWidget {
  const _LuEdit({required this.app, required this.k});
  final AppState app;
  final int k;
  @override
  State<_LuEdit> createState() => _LuEditState();
}

class _LuEditState extends State<_LuEdit> {
  late final _c = TextEditingController(text: widget.app.lu[widget.k]);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      Expanded(
        child: Semantics(
          label: L.corrigeLigne(widget.k + 1),
          textField: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.centerLeft,

            decoration: BoxDecoration(
              color: K.paper,
              border: Border.all(color: K.ink, width: 2),
              borderRadius: BorderRadius.circular(K.r10),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: _c,
                autofocus: true,
                maxLines: null,
                cursorColor: K.ink,
                style: T.body(14),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                ),
                onSubmitted: (v) => widget.app.luok(widget.k, v),
              ),
            ),
          ),
        ),
      ),
      Btn(
        S.ok,
        kind: BtnKind.sec,
        onTap: () => widget.app.luok(widget.k, _c.text),
      ),
    ],
  );
}
