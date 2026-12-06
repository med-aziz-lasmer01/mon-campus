// The admin's import of one document (a group's timetable, or an exam list):
// what was read becomes rows to check, complete and confirm. Nothing is
// invented: what the document does not say stays empty.
import '../data/models.dart' show CampusData;
import '../logic/doc_import.dart';

/// One row to verify before it is written.
class ImportRow {
  ImportRow({
    this.mat = '',
    this.type,
    this.jour,
    this.debut,
    this.fin,
    this.date,
    this.salle,
    this.salleLue,
    this.sallesTp = const {},
  });
  String mat;

  /// Exams: the room of each TP subgroup (« TP1 » → « Salle 1 »).
  Map<String, String> sallesTp;
  String? type;

  /// Sessions: 1 Monday … 6 Saturday.
  int? jour;

  /// "HH:MM".
  String? debut, fin;

  /// Exams: "YYYY-MM-DD".
  String? date;

  /// One of the admin's rooms.
  String? salle;

  /// The room as written, when it is none of them.
  String? salleLue;

  /// The server's refusal of this row, as it said it.
  String? refused;

  /// A session needs its subject, day and hours; an exam its subject.
  bool completeFor(bool exams) =>
      mat.trim().isNotEmpty &&
      (exams || (jour != null && debut != null && fin != null));
}

/// What one import holds.
class ImportDraft {
  ImportDraft({
    required this.exams,
    required this.rows,
    this.groupRead,
    Set<String>? groups,
  }) : groups = groups ?? {};
  final bool exams;
  final List<ImportRow> rows;

  /// The group written in the document's header, if any.
  final String? groupRead;

  /// The group(s) the admin confirms: one for a timetable.
  final Set<String> groups;

  /// The row being edited.
  int? open;

  bool get ready =>
      groups.isNotEmpty &&
      rows.isNotEmpty &&
      rows.every((r) => r.completeFor(exams));
}

String _hm(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// The group of [groups] the header means, however it is spaced.
String? headerGroup(String? read, List<String> groups) {
  if (read == null) return null;
  String key(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final exact = [
    for (final g in groups)
      if (key(read).contains(key(g))) g,
  ]..sort((a, b) => b.length.compareTo(a.length));
  if (exact.isNotEmpty) return exact.first;
  try {
    return detectedGroup(read, groups);
  } catch (_) {
    return null; // a group name of another shape
  }
}

/// The rows of the files read, for a timetable or an exam list. [campus]
/// holds the admin's rooms and the official hours.
ImportDraft importDraft(
  List<DocFile> files,
  CampusData campus,
  List<String> groups, {
  required bool exams,
}) {
  final read = files.map((f) => f.group).nonNulls.firstOrNull;
  final found = headerGroup(read, groups);
  final rows = <ImportRow>[
    if (exams)
      for (final f in files)
        for (final e in f.exams)
          ImportRow(
            mat: e.mat,
            date: e.date,
            debut: e.time,
            salle: e.room,
            salleLue: e.room == null ? e.roomText : null,
            sallesTp: e.sallesTp,
          )
    else
      for (final f in files)
        for (final e in f.entries)
          ImportRow(
            mat: e.mat ?? '',
            type: e.type,
            jour: e.weekday,
            debut: e.start == null ? null : _hm(e.start!),
            fin: e.end == null ? null : _hm(e.end!),
            salle: e.room,
            salleLue: e.room == null ? e.roomText : null,
          ),
  ];
  return ImportDraft(
    exams: exams,
    rows: rows,
    groupRead: read,
    groups: {?found},
  );
}

/// The rows as table rows, one per session (or per exam and group). Sessions
/// of the same time are the sub-groups of a split TP.
List<(ImportRow, Map<String, dynamic>)> importWrites(ImportDraft d) {
  if (d.exams) {
    return [
      for (final r in d.rows)
        for (final g in d.groups)
          (
            r,
            {
              'groupe_id': g,
              'matiere': r.mat.trim(),
              'date': r.date,
              'debut': r.debut,
              'salle_id': r.salle,
              if (r.sallesTp.isNotEmpty) 'salles': r.sallesTp,
            },
          ),
    ];
  }
  final at = <(int?, String?), int>{};
  for (final r in d.rows) {
    at[(r.jour, r.debut)] = (at[(r.jour, r.debut)] ?? 0) + 1;
  }
  final seen = <(int?, String?), int>{};
  return [
    for (final r in d.rows)
      (
        r,
        {
          'groupe_id': d.groups.first,
          'matiere': r.mat.trim(),
          'type': r.type,
          'jour': r.jour,
          'debut': r.debut,
          'fin': r.fin,
          'salle_id': r.salle,
          if (at[(r.jour, r.debut)]! > 1)
            'sous_groupe':
                '${seen[(r.jour, r.debut)] = (seen[(r.jour, r.debut)] ?? 0) + 1}',
        },
      ),
  ];
}
