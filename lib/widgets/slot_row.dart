import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';

/// `.course` — type badge, subject, "{slot} · {room}". The room may be an
/// À CONFIRMER marker (rendered by Tx).
class CourseCard extends StatelessWidget {
  const CourseCard({
    super.key,
    required this.type,
    required this.mat,
    required this.slot,
    required this.room,
    this.tag,
    this.alert,
  });
  final String type, mat, slot, room;

  /// "Cours déplacé" / "Annulé".
  final String? alert;

  /// Small mono tag after the room ("vérifié").
  final String? tag;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 68),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: K.paper,
      border: Border.all(color: K.ink, width: 2),
      borderRadius: BorderRadius.circular(K.r10),
    ),
    child: Row(
      spacing: 16,
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(color: K.ink, width: 2),
            borderRadius: BorderRadius.circular(K.r6),
          ),
          // '' = the type was not written in the student's document
          child: Text(
            type.isEmpty ? '—' : type,
            style: T.mono(14, w: FontWeight.w700),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (alert != null)
                Text(
                  alert!,
                  style: T.mono(12, w: FontWeight.w700, c: K.orangeText),
                ),
              Text(mat, style: T.body(16, w: FontWeight.w600, h: 1.3)),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(slot, style: T.mono(14, c: K.muted)),
                  Tx(room, style: T.mono(14, w: FontWeight.w600)),
                  if (tag != null)
                    Text(
                      tag!,
                      style: T.mono(12, w: FontWeight.w600, c: K.muted),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// A slot row of the registration form: the course card when filled, a
/// dashed `.free` row "+ Ajouter un cours" when empty. Tapping opens the
/// course sheet.
class SlotRow extends StatelessWidget {
  const SlotRow({
    super.key,
    required this.slot,
    required this.onTap,
    this.type,
    this.mat,
    this.room,
    this.imported = false,
    this.note,
  });

  /// Source note under the card ("lu dans ton document · à vérifier").
  final String? note;
  final String slot;
  final VoidCallback onTap;
  final String? type, mat, room;
  final bool imported;

  @override
  Widget build(BuildContext context) {
    if (mat == null) {
      return Press(
        onTap: onTap,
        label: '$slot, ${S.ajouterCours}',
        excludeSemantics: true,
        dashed: true,
        border: K.muted,
        bw: 1.5,
        shadow: 0,
        color: null,
        minHeight: 56,
        align: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          spacing: 16,
          children: [
            Text(
              slot,
              style: T.mono(14, w: FontWeight.w600, c: K.muted),
            ),
            Expanded(
              child: Text(
                S.ajouterCours,
                style: T.body(14, w: FontWeight.w600, c: K.muted),
              ),
            ),
          ],
        ),
      );
    }
    final r = room ?? AC(L.acSalle);
    return Press(
      onTap: onTap,
      label:
          '$slot, $type $mat, ${Tx.plain(r)}${imported ? ', ${S.verifieTag}' : ''}${note != null ? ', $note' : ''}',
      excludeSemantics: true,
      noBorder: true,
      shadow: 0,
      color: null,
      align: null,
      child: SizedBox(
        width: double.infinity,
        child: CourseCard(
          type: type!,
          mat: mat!,
          slot: slot,
          room: r,
          tag: note ?? (imported ? S.verifieTag : null),
        ),
      ),
    );
  }
}
