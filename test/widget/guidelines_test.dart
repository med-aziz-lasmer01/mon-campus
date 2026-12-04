import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/l10n/templates.dart';
import 'package:mon_campus/theme/tokens.dart';

import '../fixed_clock.dart';
import '../fixtures/onboarding_states.dart';
import '../fixtures/presets.dart';
import '../fixtures/profiles.dart';
import 'harness.dart';

/// Every text span on screen: font size ≥ 12, never painted in slate or amber.
void checkText(WidgetTester t, String where) {
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject as RenderParagraph;
    p.text.visitChildren((span) {
      final s = span.style;
      if (s != null) {
        if (s.fontSize != null) {
          expect(
            s.fontSize,
            greaterThanOrEqualTo(12),
            reason: '$where: "${span.toPlainText()}"',
          );
        }
        final c = s.color?.withValues(alpha: 1);
        expect(
          c == K.slate || c == K.amber,
          isFalse,
          reason: '$where: text in slate/amber "${span.toPlainText()}"',
        );
      }
      return true;
    });
  }
}

void main() {
  final configs = <(Size, double)>[
    (const Size(390, 844), 1),
    (const Size(360, 640), 1),
    (const Size(412, 915), 1),
    (const Size(390, 844), 1.3),
    (const Size(360, 640), 1.3),
  ];
  for (final (size, scale) in configs) {
    testWidgets(
      'all states at ${size.width.toInt()}×${size.height.toInt()} · text ×$scale',
      (t) async {
        final handle = t.ensureSemantics();
        final app = await pumpApp(t, size: size, textScale: scale);
        for (final e in [...board, ...loop]) {
          final where =
              '${e.$1} ${e.$2} @${size.width.toInt()}×${size.height.toInt()} ×$scale';
          showEntry(app, e);
          await t.pump();
          await settle(t);
          expect(t.takeException(), isNull, reason: where);
          checkText(t, where);
          await expectLater(
            t,
            meetsGuideline(androidTapTargetGuideline),
            reason: where,
          );
        }
        await finish(t, app);
        handle.dispose();
      },
    );
  }

  testWidgets(
    'a day without data (Fri 4 Dec 10:00): placeholders fit everywhere',
    (t) async {
      final handle = t.ensureSemantics();
      for (final scale in [1.0, 1.3]) {
        final app = await pumpApp(
          t,
          size: const Size(360, 640),
          textScale: scale,
          clock: FixedClock(DateTime(2026, 12, 4, 10, 0)),
        );
        for (final n in [1, 2, 4, 5, 6, 7]) {
          app.show(n, anim: false);
          await t.pump();
          await settle(t);
          expect(t.takeException(), isNull, reason: 'screen $n ×$scale');
          checkText(t, 'fri $n');
          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        }
        expect(app.decRoom, isNull);
        await finish(t, app);
      }
      handle.dispose();
    },
  );

  // Registration form: every step and every sheet.
  for (final size in const [Size(360, 640), Size(390, 844), Size(412, 915)]) {
    for (final scale in const [1.0, 1.3]) {
      testWidgets(
        'inscription at ${size.width.toInt()}×${size.height.toInt()} · text ×$scale',
        (t) async {
          final handle = t.ensureSemantics();
          final app = await pumpApp(
            t,
            size: size,
            textScale: scale,
            profiles: MemProfiles(),
          );
          for (final v in obStates) {
            final where =
                'inscription $v @${size.width.toInt()}×${size.height.toInt()} ×$scale';
            obEntry(app, v);
            await t.pump();
            await settle(t);
            expect(t.takeException(), isNull, reason: where);
            checkText(t, where);
            await expectLater(
              t,
              meetsGuideline(androidTapTargetGuideline),
              reason: where,
            );
          }
          await finish(t, app);
          handle.dispose();
        },
      );
    }
  }

  testWidgets('a student without seed notes (SI1-Gr2): every screen fits', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    for (final scale in [1.0, 1.3]) {
      final app = await pumpApp(
        t,
        size: const Size(360, 640),
        textScale: scale,
        profiles: MemProfiles(
          profileOf(
            'Aziz',
            'SI1-Gr2',
            skipped: const Skipped(timetable: true, exams: true),
          ),
        ),
      );
      expect(app.screen, 2);
      for (final n in [2, 4, 5, 6, 7, 8]) {
        n == 8 ? app.cam() : app.show(n, anim: false);
        await t.pump();
        await settle(t);
        expect(t.takeException(), isNull, reason: 'screen $n ×$scale');
        checkText(t, 'SI1-Gr2 $n');
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        if (n == 7) {
          expect(find.text('0 page'), findsOneWidget);
          expect(find.text(S.capturerPage.toUpperCase()), findsOneWidget);
        }
        if (n == 2) {
          expect(
            find.textContaining(acText(L.acPageRevision), findRichText: true),
            findsOneWidget,
          );
        }
      }
      await finish(t, app);
    }
    handle.dispose();
  });
}
