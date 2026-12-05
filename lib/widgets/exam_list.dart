import 'package:flutter/widgets.dart';

import '../data/models.dart';
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../notifications/reminders.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'paper.dart';
import 'rough.dart';
import 'stamp.dart';

/// Cours · the exams: the next one as one big card, every other one as a
/// short row below it. A tap opens the detail in place.
class ExamList extends StatelessWidget {
  const ExamList(this.app, {super.key});
  final AppState app;

  /// The field to ask for first, or null when nothing is missing.
  static String? missing(Exam e) => e.date == null
      ? 'date'
      : e.where == null
      ? 'room'
      : e.time == null
      ? 'time'
      : null;

  static String _ask(String field) => switch (field) {
    'date' => S.ajouterDate,
    'time' => S.ajouterHeure,
    _ => S.confirmerSalle,
  };

  static String _tag(Exam e, Set<String> fields) =>
      e.userFields.any(fields.contains) ? ' · ${S.saisiParToi}' : '';

  static String _when(Exam e) => [
    e.date == null ? '${S.date} : —' : F.dayCaps(e.date!),
    e.time == null ? '${S.heure} : —' : F.hm(e.time!),
  ].join(' · ');

  Widget? _action(Exam e) {
    final f = missing(e);
    return f == null || !app.studentEntry
        ? null
        : TextBtn(
            _ask(f),
            label: '${e.mat}, ${_ask(f)}',
            onTap: () => app.coursExam(e, f),
          );
  }

  /// Reminder switches, what often comes up, "Modifier".
  List<Widget> _detail(Exam e) => [
    if (e.date != null && e.time != null)
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in reminderTags)
            Toggle(t, on: app.togOn(e.id, t), onTap: () => app.tog(e.id, t)),
        ],
      )
    else
      Text(S.rappelsDes, style: T.mono(12, h: 1.4)),
    if (e.tombe != null)
      Text(Tpl.tombe(e.tombe), style: T.mono(12, h: 1.4)),
    if (e.source == 'user' || e.userFields.isNotEmpty)
      Align(
        alignment: Alignment.centerLeft,
        child: TextBtn(
          S.modifier,
          label: '${S.modifier} ${e.mat}',
          onTap: () => app.coursExam(
            e,
            e.userFields.isEmpty ? 'room' : e.userFields.first,
          ),
        ),
      ),
  ];

  Widget _hero(Exam e) {
    final m = T.mono(12, w: FontWeight.w600, h: 1.4);
    final open = app.openExam == e.id;
    final on = [
      for (final t in reminderTags)
        if (app.togOn(e.id, t)) t,
    ];
    final action = _action(e);
    return Semantics(
      label: S.prochainExamen,
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        decoration: BoxDecoration(
          color: K.orange,
          border: Border.all(color: K.ink, width: 2),
          borderRadius: BorderRadius.circular(K.r10),
          boxShadow: K.shadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Press(
              onTap: () => app.toggleExam(e.id),
              color: null,
              noBorder: true,
              shadow: 0,
              align: Alignment.centerLeft,
              child: Row(
                spacing: 16,
                children: [
                  MiniCal(e.date!.diff(app.today)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.mat, style: T.title(20, h: 1.15)),
                        Text('${_when(e)}${_tag(e, const {'date', 'time'})}', style: m),
                        Text(
                          '${e.where ?? '${S.salle} : —'}${_tag(e, const {'room'})}',
                          style: T.mono(16, w: FontWeight.w700, h: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Row(
              spacing: 8,
              children: [
                Ico.icon(Ico.bell, size: 18),
                Expanded(
                  child: Text(
                    e.time == null
                        ? S.rappelsHeure
                        : on.isEmpty
                        ? S.rappelsOff
                        : Tpl.rappelsListe(on),
                    style: m,
                  ),
                ),
              ],
            ),
            if (action != null)
              Align(alignment: Alignment.centerLeft, child: action),
            if (open) ..._detail(e),
          ],
        ),
      ),
    );
  }

  /// One small row: subject, date · J-x, the stamp when something is
  /// missing, and what to add. A tap opens the detail.
  Widget _row(Exam e) {
    final f = missing(e);
    final full = f == null;
    final open = app.openExam == e.id;
    final m = T.mono(12, w: FontWeight.w600, h: 1.4);
    return Semantics(
      container: true,
      child: NoteCard(
        dashed: !full,
        border: full ? K.ink : K.slate,
        bw: full ? 2 : 1.5,
        shadow: false,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 4,
              children: [
                Expanded(
                  child: Press(
                    key: ValueKey('exam-row-${e.id}'),
                    onTap: () => app.toggleExam(e.id),
                    color: null,
                    noBorder: true,
                    shadow: 0,
                    align: Alignment.centerLeft,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          e.mat,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: T.title(14, h: 1.3),
                        ),
                        Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              e.date == null
                                  ? '${S.date} : —'
                                  : '${F.dayCaps(e.date!)} · J-${e.date!.diff(app.today)}',
                              style: m,
                            ),
                            if (!full)
                              const Stamp(
                                kind: StampKind.ink,
                                text: S.aConfirmer,
                                fontSize: 12,
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (f != null && app.studentEntry)
                  SizedBox(
                    width: 92,
                    child: TextBtn(
                      _ask(f),
                      fontSize: 12,
                      label: '${e.mat}, ${_ask(f)}',
                      onTap: () => app.coursExam(e, f),
                    ),
                  ),
              ],
            ),
            if (open) ...[
              Text('${_when(e)}${_tag(e, const {'date', 'time'})}', style: m),
              Text(
                '${e.where ?? '${S.salle} : —'}${_tag(e, const {'room'})}',
                style: m,
              ),
              const SizedBox(height: 8),
              ..._detail(e),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = app.upcomingExams;
    final next = app.nearestExam;
    // by date; the undated ones last
    final others =
        [
          for (final e in all)
            if (e != next) e,
        ]..sort(
          (a, b) => a.date == null || b.date == null
              ? (a.date == null ? 1 : 0) - (b.date == null ? 1 : 0)
              : a.date!.diff(b.date!),
        );
    return Semantics(
      label: S.examens,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (all.isEmpty) ...[
            Text(S.aucunExamen, style: T.body(16, w: FontWeight.w600)),
            if (app.studentEntry)
              Btn(
                S.ajouterUnExamen,
                wide: true,
                onTap: () => app.coursExam(),
              ),
          ],
          if (next != null) _hero(next),
          if (others.isNotEmpty) ...[
            const Label(S.examensAVenir),
            for (final e in others) _row(e),
          ],
        ],
      ),
    );
  }
}
