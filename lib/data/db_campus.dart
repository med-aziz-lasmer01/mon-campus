// The shared campus database, read as the app's campus data: what the admin
// publishes (groups, rooms, sessions, exams, announcements) replaces the
// bundled copy; what the database does not hold (hours, surveys, holidays)
// stays from the bundled file. The result is cached like any campus.json, so
// the app keeps working offline.
import 'dart:convert';

/// The rows of one read of the database.
typedef DbRows = ({
  List<Map<String, dynamic>> groupes,
  List<Map<String, dynamic>> salles,
  List<Map<String, dynamic>> seances,
  List<Map<String, dynamic>> examens,
  List<Map<String, dynamic>> annonces,
});

String _hm(Object t) => '$t'.substring(0, 5);

final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?$');
final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _zone = RegExp(r'(?:Z|[+-]\d{2}:\d{2})$');

bool _text(Object? value) => value is String && value.trim().isNotEmpty;
bool _optionalText(Object? value) => value == null || value is String;
bool _optionalBool(Object? value) => value == null || value is bool;
bool _validTime(Object? value) => value is String && _time.hasMatch(value);
bool _validDate(Object? value) =>
    value is String &&
    _date.hasMatch(value) &&
    DateTime.tryParse(value)?.toIso8601String().startsWith(value) == true;
bool _validInstant(Object? value) =>
    value is String &&
    _zone.hasMatch(value) &&
    DateTime.tryParse(value) != null;

/// A server time as Tunis wall time.
String _tunis(Object iso) {
  final d = DateTime.parse('$iso').toUtc().add(const Duration(hours: 1));
  String two(int n) => '$n'.padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}T${two(d.hour)}:${two(d.minute)}:00+01:00';
}

/// « TP1 : Salle 1 · TP2 : Salle 2 … » from the exam's {TP: room} table.
String? _tpRooms(Object? v) {
  if (v is! Map || v.isEmpty) return null;
  int n(String k) => int.tryParse(k.replaceAll(RegExp(r'\D'), '')) ?? 99;
  final keys = [
    for (final k in v.keys)
      if (v[k] is String && (v[k] as String).trim().isNotEmpty) '$k',
  ]..sort((a, b) => n(a).compareTo(n(b)));
  return keys.isEmpty ? null : [for (final k in keys) '$k : ${v[k]}'].join(' · ');
}

/// Nothing published yet: no room, group, class, exam or announcement.
const DbRows noRows = (
  groupes: [],
  salles: [],
  seances: [],
  examens: [],
  annonces: [],
);

/// campus.json built from [db] over the bundled [base]. Only the official
/// hours and holidays come from the file: the rooms and groups are those the
/// faculty's admin entered, even none.
String campusFromDb(String base, DbRows db) {
  final j = jsonDecode(base) as Map<String, dynamic>;

  // rooms keep the bundled order; new ones follow
  final order = [for (final r in j['rooms'] as List) (r as Map)['id']];
  int at(Object? id) {
    final i = order.indexOf(id);
    return i < 0 ? order.length : i;
  }

  final salles = <Map<String, dynamic>>[];
  final roomIds = <String>{};
  for (final r in db.salles) {
    final id = r['id'];
    if (_text(id) &&
        _optionalText(r['type']) &&
        _optionalBool(r['revision']) &&
        roomIds.add(id as String)) {
      salles.add(r);
    }
  }
  salles.sort((a, b) {
    final c = at(a['id']).compareTo(at(b['id']));
    return c != 0 ? c : '${a['id']}'.compareTo('${b['id']}');
  });
  final rooms = roomIds;
  j['rooms'] = [
    for (final r in salles)
      {
        'id': r['id'],
        'group': r['type'] ?? 'SALLES',
        'revision': r['revision'] != false,
      },
  ];
  final settings = j['settings'] as Map<String, dynamic>;
  settings['roomRank'] = [
    for (final r in settings['roomRank'] as List)
      if (rooms.contains(r)) r,
  ];

  final groups = [
    for (final g in db.groupes)
      if (_text(g['id'])) g['id'] as String,
  ]..sort();
  j['groups'] = groups;
  (j['groupDaysComplete'] as Map?)?.removeWhere((g, _) => !groups.contains(g));

  for (final s in j['surveys'] as List) {
    final sv = s as Map<String, dynamic>;
    for (final k in ['occupied', 'free', 'unverified']) {
      sv[k] = [
        for (final r in sv[k] as List? ?? const [])
          if (rooms.contains(r)) r,
      ];
    }
    (sv['freeUntil'] as Map?)?.removeWhere(
      (r, _) => !(sv['free'] as List).contains(r),
    );
  }

  Map<String, dynamic> session(Map<String, dynamic> s) => {
    'group': s['groupe_id'],
    'weekday': s['jour'],
    'start': _hm(s['debut']),
    'end': _hm(s['fin']),
    'type': s['type'] ?? '',
    'mat': s['matiere'],
    'court': s['matiere_court'],
    'room': rooms.contains(s['salle_id']) ? s['salle_id'] : null,
    'statut': s['statut'],
  };
  final sessions = [
    for (final s in db.seances)
      if (groups.contains(s['groupe_id']) &&
          s['jour'] is int &&
          (s['jour'] as int) >= 1 &&
          (s['jour'] as int) <= 6 &&
          _validTime(s['debut']) &&
          _validTime(s['fin']) &&
          _text(s['matiere']) &&
          _optionalText(s['matiere_court']) &&
          _optionalText(s['salle_id']) &&
          _optionalText(s['type']) &&
          _optionalText(s['statut']))
        s,
  ];
  j['timetable'] = [
    for (final s in sessions)
      if (s['statut'] != 'annule') session(s),
  ];
  // cancelled: shown as such, takes no room
  j['cancelled'] = [
    for (final s in sessions)
      if (s['statut'] == 'annule') session(s),
  ];

  j['exams'] = [
    for (final e in db.examens)
      if (e['statut'] != 'annule' &&
          groups.contains(e['groupe_id']) &&
          (e['ref'] == null ? _text(e['id']) : _text(e['ref'])) &&
          _text(e['matiere']) &&
          _optionalText(e['matiere_court']) &&
          (e['date'] == null || _validDate(e['date'])) &&
          (e['debut'] == null || _validTime(e['debut'])) &&
          _optionalText(e['salle_id']) &&
          _optionalText(e['statut']))
        {
          'id': e['ref'] ?? e['id'],
          'mat': e['matiere'],
          'court': e['matiere_court'],
          'date': e['date'],
          'time': e['debut'] == null ? null : _hm(e['debut']),
          'room': e['salle_id'],
          // no single room: every subgroup's room, labelled
          if (e['salle_id'] == null && _tpRooms(e['salles']) != null)
            'roomText': _tpRooms(e['salles']),
          'groups': [e['groupe_id']],
          'statut': e['statut'],
        },
  ];

  final anns = [
    for (final a in db.annonces)
      if ((a['ref'] == null ? _text(a['id']) : _text(a['ref'])) &&
          _text(a['titre']) &&
          _text(a['categorie']) &&
          _validInstant(a['date']) &&
          _optionalText(a['cible']) &&
          (a['cible'] == null || groups.contains(a['cible'])) &&
          _optionalText(a['source_url']) &&
          _optionalText(a['date_limite']) &&
          _optionalText(a['texte']))
        a,
  ]..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
  j['announcements'] = [
    for (final a in anns)
      {
        'id': a['ref'] ?? a['id'],
        'kind': a['categorie'],
        'at': _tunis(a['date'] as String),
        'title': a['titre'],
        'body': a['texte'],
        'cible': a['cible'],
        if (a['source_url'] != null) 'url': a['source_url'],
        if (a['date_limite'] != null) 'deadline': a['date_limite'],
      },
  ];
  return jsonEncode(j);
}
