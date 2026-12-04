import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';

/// Screen 11 · the first-launch guide: what the app is and how to use it, in
/// three pictures. Shown once, to a new student only.
class GuideScreen extends StatefulWidget {
  const GuideScreen(this.app, {super.key});
  final AppState app;
  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  late final _pages = PageController(initialPage: widget.app.guideStep);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    final app = widget.app;
    if (app.guideStep >= S.guide.length - 1) return app.finishGuide();
    _pages.nextPage(
      duration: Duration(milliseconds: app.reduceMotion ? 1 : 240),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final at = app.guideStep;
    final last = at == S.guide.length - 1;
    return Scr(
      body: PageView(
        controller: _pages,
        onPageChanged: app.guidePage,
        children: [for (final g in S.guide) _page(g.$1, g.$2, g.$3)],
      ),
      bottom: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Semantics(
                label: '${at + 1} / ${S.guide.length}',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 8,
                  children: [
                    for (var i = 0; i < S.guide.length; i++)
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: i == at ? K.ink : K.paper,
                          border: Border.all(color: K.ink, width: 1.5),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
              Btn(
                last ? S.commencerGuide : S.suivantGuide,
                wide: true,
                minHeight: 56,
                fontSize: 16,
                onTap: _next,
              ),
              Row(children: [TextBtn(S.passer, onTap: app.finishGuide)]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _page(String picture, String title, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Expanded(
          child: Center(
            child: NoteCard(
              padding: const EdgeInsets.all(6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(K.r6),
                child: Image.asset(
                  'assets/onboarding/$picture.png',
                  fit: BoxFit.contain,
                  semanticLabel: title,
                  // never a broken picture
                  errorBuilder: (_, _, _) => SizedBox(
                    width: 220,
                    height: 320,
                    child: Center(
                      child: Text(title, style: T.title(20, h: 1.2)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Semantics(header: true, child: Text(title, style: T.title(20, h: 1.2))),
        Text(text, style: T.body(16, w: FontWeight.w500, h: 1.4)),
      ],
    ),
  );
}
