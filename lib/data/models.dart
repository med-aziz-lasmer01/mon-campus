// Data models for campus.json and student.json. `null` always means
// "À CONFIRMER": the UI renders the dashed placeholder, never a guess.

class SchemaError implements Exception {
  SchemaError(this.message);
  final String message;
  @override
  String toString() => 'SchemaError: $message';
}

T _req<T>(Map<String, dynamic> m, String k, String where) {
  final v = m[k];
  if (v is! T) {
    throw SchemaError(
      '$where.$k: attendu ${T.toString()}, reçu ${v.runtimeType}',
    );
  }
  return v;
}

T? _opt<T>(Map<String, dynamic> m, String k, String where) {
  final v = m[k];
  if (v == null) return null;
  if (v is! T) {
    throw SchemaError(
      '$where.$k: attendu ${T.toString()}?, reçu ${v.runtimeType}',
    );
  }
  return v;
}

List<String> _strs(dynamic v, String where) {
  if (v is! List) throw SchemaError('$where: liste attendue');
  return [
    for (final x in v)
      x is String ? x : throw SchemaError('$where: chaîne attendue'),
  ];
}

final _hhmm = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

int parseHm(String s, [String where = 'heure']) {
  if (!_hhmm.hasMatch(s)) throw SchemaError('$where: HH:MM attendu, reçu "$s"');
  return int.parse(s.substring(0, 2)) * 60 + int.parse(s.substring(3));
}

/// A calendar date with no time zone (YYYY-MM-DD).
class Day implements Comparable<Day> {
  const Day(this.y, this.m, this.d);
  final int y, m, d;
  static Day parse(String s, [String where = 'date']) {
    if (!_isoDate.hasMatch(s)) {
      throw SchemaError('$where: YYYY-MM-DD attendu, reçu "$s"');
    }
    final p = s.split('-').map(int.parse).toList();
    final dt = DateTime.utc(p[0], p[1], p[2]);
    if (dt.month != p[1] || dt.day != p[2]) {
      throw SchemaError('$where: date invalide "$s"');
    }
    return Day(p[0], p[1], p[2]);
  }

  static Day of(DateTime t) => Day(t.year, t.month, t.day);
  DateTime get utc => DateTime.utc(y, m, d);
  int get weekday => utc.weekday; // 1 = lundi
  Day add(int days) => Day.of(utc.add(Duration(days: days)));
  int diff(Day o) => utc.difference(o.utc).inDays;
  @override
  int compareTo(Day o) => utc.compareTo(o.utc);
  @override
  bool operator ==(Object other) =>
      other is Day && other.y == y && other.m == m && other.d == d;
  @override
  int get hashCode => Object.hash(y, m, d);
  String get iso =>
      '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
  @override
  String toString() => iso;
}

/// Wall-clock instant in Africa/Tunis (the zone has no DST; UTC+1).
class Wall {
  const Wall(this.day, this.min);
  final Day day;
  final int min; // minutes since 00:00
  static Wall of(DateTime t) => Wall(Day.of(t), t.hour * 60 + t.minute);

  /// Parses an ISO-8601 instant with offset and converts it to Tunis wall time.
  static Wall parseIso(String s, [String where = 'at']) {
    final dt = DateTime.tryParse(s);
    if (dt == null ||
        !(s.endsWith('Z') || RegExp(r'[+-]\d{2}:\d{2}$').hasMatch(s))) {
      throw SchemaError(
        '$where: instant ISO-8601 avec fuseau attendu, reçu "$s"',
      );
    }
    return Wall.of(dt.toUtc().add(const Duration(hours: 1)));
  }
}

class Settings {
  Settings({
    required this.revisionMinutes,
    required this.roomRank,
    required this.tz,
  });
  final int revisionMinutes;
  final List<String> roomRank;
  final String tz;
}

class Slot {
  const Slot(this.start, this.end);
  final int start, end; // minutes
}

class Room {
  const Room(this.id, this.group, {bool? revision})
    : revision = revision ?? (group != 'INFO' && group != 'LABOS');
  final String id, group;

  /// Offered for revision (the Salles screen): the admin's choice.
  final bool revision;
}

class TimetableEntry {
  const TimetableEntry({
    required this.group,
    required this.weekday,
    required this.slot,
    required this.type,
    required this.mat,
    required this.court,
    required this.room,
    this.source = 'verified',
    this.roomText,
    this.start,
    this.end,
    this.statut = 'prevu',
  });
  final String group;

  /// 'prevu' | 'deplace' | 'annule' (published by the admin).
  final String statut;

  /// [slot]: the official slot, or the column a real-hour course overlaps most.
  final int weekday, slot;
  final String type, mat;
  final String? court, room;

  /// 'verified' (campus.json), 'user' (typed by the student), 'imported' or
  /// 'document'.
  final String source;

  /// A room name of the student's own timetable that is not one of the 26.
  /// It never appears in Salles and is never recommended.
  final String? roomText;

  /// Real hours (minutes) when the course does not follow the official slot.
  final int? start, end;

  /// Day-line label: the abbreviation, else the subject (ellipsized by the UI).
  String get label => court ?? mat;

  /// The room as shown: one of the 26, else the student's own room name.
  String? get where => room ?? roomText;

  int startMin(List<Slot> s) => start ?? s[slot].start;

  /// A real-hour course without an end is counted as one slot long.
  int endMin(List<Slot> s) =>
      end ?? (start == null ? s[slot].end : start! + s[slot].end - s[slot].start);
}

class Survey {
  Survey({
    required this.at,
    required this.occupied,
    required this.free,
    required this.unverified,
    required this.freeUntil,
  });
  final Wall at;
  final List<String> occupied, free, unverified;
  final Map<String, int> freeUntil; // room -> minutes
}

class Exam {
  Exam({
    required this.id,
    required this.mat,
    this.court,
    this.djName,
    this.date,
    this.time,
    this.room,
    this.tombe,
    this.captureRef,
    this.groups,
    this.userFields = const {},
    this.source = 'verified',
    this.roomText,
  });
  final String id, mat;
  final String? court, djName, room, tombe, captureRef;

  /// A room of the student's document that is not one of the 26.
  final String? roomText;
  String? get where => room ?? roomText;
  final Day? date;
  final int? time; // minutes

  /// Groups the exam applies to; null = no scope in the data (every group).
  final List<String>? groups;

  /// Fields ('date', 'time', 'room') whose value was entered by the student.
  final Set<String> userFields;

  /// 'verified' (campus.json) or 'user' (entered by the student).
  final String source;
  bool get fromStudent => source == 'user' || userFields.isNotEmpty;
}

class Announcement {
  Announcement({
    required this.id,
    required this.kind,
    required this.at,
    required this.title,
    required this.hasDeadline,
    this.deadline,
    this.body,
    this.cible,
    this.url,
  });
  final String id, kind, title;

  /// The source of the announcement (the Facebook post).
  final String? url;

  /// The group it is for; null = everyone.
  final String? cible;
  final Wall at;

  /// The `deadline` key is present in the data. Present and null = À CONFIRMER.
  final bool hasDeadline;
  final String? deadline, body;
}

/// The official slot of a session given by its slot, or by its real hours
/// (then the slot it overlaps most).
int _slotIn(Map<String, dynamic> x, List<Slot> slots, String w) {
  if (x['start'] == null) return _req<int>(x, 'slot', w);
  final a = parseHm(x['start'] as String, w);
  final b = x['end'] == null ? a + 90 : parseHm(x['end'] as String, w);
  var best = 0, score = -100000;
  for (var i = 0; i < slots.length; i++) {
    final o =
        (b < slots[i].end ? b : slots[i].end) -
        (a > slots[i].start ? a : slots[i].start);
    if (o > score) {
      best = i;
      score = o;
    }
  }
  return best;
}

/// Real hours only when they differ from the official slot.
int? _realHour(Map<String, dynamic> x, String key, List<Slot> slots, String w) {
  if (x['start'] == null || x[key] == null) return null;
  final slot = slots[_slotIn(x, slots, w)];
  final a = parseHm(x['start'] as String, w);
  final b = x['end'] == null ? slot.end : parseHm(x['end'] as String, w);
  if (a == slot.start && b == slot.end) return null;
  return key == 'start' ? a : b;
}

/// No classes from [from] to [to], both included.
class Holiday {
  const Holiday(this.from, this.to);
  final Day from, to;
}

class CampusData {
  CampusData({
    required this.version,
    required this.settings,
    required this.slots,
    required this.rooms,
    required this.groups,
    required this.timetable,
    required this.timetablesComplete,
    required this.groupDaysComplete,
    required this.surveys,
    required this.exams,
    required this.announcements,
    this.holidays = const [],
    this.cancelled = const [],
  });

  /// Sessions the admin cancelled: shown as such, they take no room.
  final List<TimetableEntry> cancelled;
  final int version;
  final Settings settings;
  final List<Slot> slots;
  final List<Room> rooms;
  final List<String> groups;
  final List<TimetableEntry> timetable;
  final Map<int, bool> timetablesComplete;
  final Map<String, Set<int>> groupDaysComplete;
  final List<Survey> surveys;
  final List<Exam> exams;
  final List<Announcement> announcements;

  /// Room groups in data order (SALLES, INFO, LABOS, AMPHI).
  List<MapEntry<String, List<String>>> get roomGroups {
    final out = <String, List<String>>{};
    for (final r in rooms) {
      out.putIfAbsent(r.group, () => []).add(r.id);
    }
    return out.entries.toList();
  }

  List<String> get roomIds => [for (final r in rooms) r.id];

  /// Rooms a student may go and revise in: computer rooms and labs are locked
  /// outside their TP sessions.
  List<String> get studyRoomIds => [
    for (final r in rooms)
      if (r.revision) r.id,
  ];

  final List<Holiday> holidays;

  /// The holiday [d] falls in, if any.
  Holiday? holidayOn(Day d) => holidays
      .where((h) => d.compareTo(h.from) >= 0 && d.compareTo(h.to) <= 0)
      .firstOrNull;

  /// Parses AND validates. Throws [SchemaError] on any invalid value.
  static CampusData fromJson(Map<String, dynamic> j) {
    const w = 'campus';
    final s = _req<Map<String, dynamic>>(j, 'settings', w);
    final settings = Settings(
      revisionMinutes: _req<int>(s, 'revisionMinutes', '$w.settings'),
      roomRank: _strs(s['roomRank'], '$w.settings.roomRank'),
      tz: _req<String>(s, 'tz', '$w.settings'),
    );
    if (settings.tz != 'Africa/Tunis') {
      throw SchemaError('$w.settings.tz: Africa/Tunis attendu');
    }
    final slots = <Slot>[];
    for (final x in _req<List>(j, 'slots', w)) {
      final p = _strs(x, '$w.slots');
      if (p.length != 2) throw SchemaError('$w.slots: paire attendue');
      final sl = Slot(parseHm(p[0], '$w.slots'), parseHm(p[1], '$w.slots'));
      if (sl.end <= sl.start ||
          (slots.isNotEmpty && sl.start <= slots.last.end)) {
        throw SchemaError('$w.slots: ordre invalide');
      }
      slots.add(sl);
    }
    if (slots.isEmpty) throw SchemaError('$w.slots: vide');
    final rooms = <Room>[];
    for (final x in _req<List>(j, 'rooms', w)) {
      if (x is! Map<String, dynamic>) {
        throw SchemaError('$w.rooms: objet attendu');
      }
      rooms.add(
        Room(
          _req<String>(x, 'id', '$w.rooms'),
          _req<String>(x, 'group', '$w.rooms'),
          revision: _opt<bool>(x, 'revision', '$w.rooms'),
        ),
      );
    }
    final ids = rooms.map((r) => r.id).toSet();
    if (ids.length != rooms.length) {
      throw SchemaError('$w.rooms: identifiant en double');
    }
    void known(String r, String where) {
      if (!ids.contains(r)) throw SchemaError('$where: salle inconnue "$r"');
    }

    final groups = _strs(j['groups'], '$w.groups');
    final tt = <TimetableEntry>[];
    for (final x in _req<List>(j, 'timetable', w)) {
      if (x is! Map<String, dynamic>) {
        throw SchemaError('$w.timetable: objet attendu');
      }
      final e = TimetableEntry(
        group: _req<String>(x, 'group', '$w.timetable'),
        weekday: _req<int>(x, 'weekday', '$w.timetable'),
        slot: _slotIn(x, slots, '$w.timetable'),
        type: _req<String>(x, 'type', '$w.timetable'),
        mat: _req<String>(x, 'mat', '$w.timetable'),
        court: _opt<String>(x, 'court', '$w.timetable'),
        room: _opt<String>(x, 'room', '$w.timetable'),
        start: _realHour(x, 'start', slots, '$w.timetable'),
        end: _realHour(x, 'end', slots, '$w.timetable'),
        statut: _opt<String>(x, 'statut', '$w.timetable') ?? 'prevu',
      );
      if (!groups.contains(e.group)) {
        throw SchemaError('$w.timetable: groupe inconnu "${e.group}"');
      }
      if (e.weekday < 1 ||
          e.weekday > 7 ||
          e.slot < 0 ||
          e.slot >= slots.length) {
        throw SchemaError('$w.timetable: jour/créneau invalide');
      }
      if (e.room != null) known(e.room!, '$w.timetable');
      tt.add(e);
    }
    final cancelled = <TimetableEntry>[
      for (final x in j['cancelled'] as List? ?? const [])
        if (x is Map<String, dynamic>)
          TimetableEntry(
            group: _req<String>(x, 'group', '$w.cancelled'),
            weekday: _req<int>(x, 'weekday', '$w.cancelled'),
            slot: _slotIn(x, slots, '$w.cancelled'),
            type: _opt<String>(x, 'type', '$w.cancelled') ?? '',
            mat: _req<String>(x, 'mat', '$w.cancelled'),
            court: _opt<String>(x, 'court', '$w.cancelled'),
            room: _opt<String>(x, 'room', '$w.cancelled'),
            start: _realHour(x, 'start', slots, '$w.cancelled'),
            end: _realHour(x, 'end', slots, '$w.cancelled'),
            statut: 'annule',
          ),
    ];
    final tc = <int, bool>{};
    _req<Map<String, dynamic>>(j, 'timetablesComplete', w).forEach((k, v) {
      final d = int.tryParse(k);
      if (d == null || d < 1 || d > 7 || v is! bool) {
        throw SchemaError('$w.timetablesComplete: invalide');
      }
      tc[d] = v;
    });
    final gdc = <String, Set<int>>{};
    (_opt<Map<String, dynamic>>(j, 'groupDaysComplete', w) ?? const {}).forEach(
      (g, v) {
        if (!groups.contains(g) || v is! List) {
          throw SchemaError('$w.groupDaysComplete: invalide');
        }
        gdc[g] = {
          for (final d in v)
            d is int && d >= 1 && d <= 7
                ? d
                : throw SchemaError('$w.groupDaysComplete: jour invalide'),
        };
      },
    );
    final surveys = <Survey>[];
    for (final x in _req<List>(j, 'surveys', w)) {
      if (x is! Map<String, dynamic>) {
        throw SchemaError('$w.surveys: objet attendu');
      }
      final fu = <String, int>{};
      (_opt<Map<String, dynamic>>(x, 'freeUntil', '$w.surveys') ?? const {})
          .forEach((k, v) {
            known(k, '$w.surveys.freeUntil');
            if (v is! String) {
              throw SchemaError('$w.surveys.freeUntil: HH:MM attendu');
            }
            fu[k] = parseHm(v, '$w.surveys.freeUntil');
          });
      final sv = Survey(
        at: Wall.parseIso(_req<String>(x, 'at', '$w.surveys'), '$w.surveys.at'),
        occupied: _strs(x['occupied'], '$w.surveys.occupied'),
        free: _strs(x['free'], '$w.surveys.free'),
        unverified: _strs(x['unverified'] ?? const [], '$w.surveys.unverified'),
        freeUntil: fu,
      );
      for (final r in [...sv.occupied, ...sv.free, ...sv.unverified]) {
        known(r, '$w.surveys');
      }
      final all = [...sv.occupied, ...sv.free, ...sv.unverified];
      if (all.toSet().length != all.length) {
        throw SchemaError('$w.surveys: salle dans deux listes');
      }
      for (final r in fu.keys) {
        if (!sv.free.contains(r)) {
          throw SchemaError('$w.surveys.freeUntil: "$r" n\'est pas libre');
        }
      }
      surveys.add(sv);
    }
    final exams = <Exam>[];
    for (final x in _req<List>(j, 'exams', w)) {
      if (x is! Map<String, dynamic>) {
        throw SchemaError('$w.exams: objet attendu');
      }
      final d = _opt<String>(x, 'date', '$w.exams');
      final t = _opt<String>(x, 'time', '$w.exams');
      exams.add(
        Exam(
          id: _req<String>(x, 'id', '$w.exams'),
          mat: _req<String>(x, 'mat', '$w.exams'),
          court: _opt<String>(x, 'court', '$w.exams'),
          djName: _opt<String>(x, 'djName', '$w.exams'),
          date: d == null ? null : Day.parse(d, '$w.exams.date'),
          time: t == null ? null : parseHm(t, '$w.exams.time'),
          room: _opt<String>(x, 'room', '$w.exams'),
          roomText: _opt<String>(x, 'roomText', '$w.exams'),
          tombe: _opt<String>(x, 'tombe', '$w.exams'),
          captureRef: _opt<String>(x, 'captureRef', '$w.exams'),
          groups: x['groups'] == null
              ? null
              : [
                  for (final g in _strs(x['groups'], '$w.exams.groups'))
                    groups.contains(g)
                        ? g
                        : throw SchemaError('$w.exams.groups: "$g"'),
                ],
        ),
      );
    }
    final anns = <Announcement>[];
    for (final x in _req<List>(j, 'announcements', w)) {
      if (x is! Map<String, dynamic>) {
        throw SchemaError('$w.announcements: objet attendu');
      }
      anns.add(
        Announcement(
          id: _req<String>(x, 'id', '$w.announcements'),
          kind: _req<String>(x, 'kind', '$w.announcements'),
          at: Wall.parseIso(
            _req<String>(x, 'at', '$w.announcements'),
            '$w.announcements.at',
          ),
          title: _req<String>(x, 'title', '$w.announcements'),
          hasDeadline: x.containsKey('deadline'),
          deadline: _opt<String>(x, 'deadline', '$w.announcements'),
          body: _opt<String>(x, 'body', '$w.announcements'),
          cible: _opt<String>(x, 'cible', '$w.announcements'),
          url: _opt<String>(x, 'url', '$w.announcements'),
        ),
      );
    }
    final rank = settings.roomRank;
    for (final r in rank) {
      known(r, '$w.settings.roomRank');
    }
    return CampusData(
      version: _req<int>(j, 'version', w),
      settings: settings,
      slots: slots,
      rooms: rooms,
      groups: groups,
      timetable: tt,
      timetablesComplete: tc,
      groupDaysComplete: gdc,
      surveys: surveys,
      exams: exams,
      announcements: anns,
      cancelled: cancelled,
      holidays: [
        for (final x in j['holidays'] as List? ?? const [])
          if (x is Map<String, dynamic>)
            Holiday(
              Day.parse(_req<String>(x, 'from', '$w.holidays'), '$w.holidays'),
              Day.parse(_req<String>(x, 'to', '$w.holidays'), '$w.holidays'),
            )
          else
            throw SchemaError('$w.holidays: objet attendu'),
      ],
    );
  }
}

// ---------------------------------------------------------------- student

/// Prénom + groupe (of the registered student, or of the seed notes' owner).
class Profile {
  const Profile(this.name, this.group);
  final String name, group;

  /// Same person: case-insensitive prénom, exact groupe.
  bool matches(Profile o) =>
      name.trim().toLowerCase() == o.name.trim().toLowerCase() &&
      group == o.group;
}

class PageLine {
  const PageLine(this.n, this.txt);
  final int? n;
  final String? txt;
}

class NotePage {
  NotePage({
    required this.id,
    required this.matiere,
    this.chap,
    this.p,
    this.photo,
    required this.schemas,
    required this.lignes,
  });
  final String id, matiere;
  final int? chap, p;
  final Day? photo;
  final int schemas;
  final List<PageLine> lignes;
}

class QuizItem {
  QuizItem({
    required this.q,
    required this.attendu,
    required this.cles,
    required this.expl,
    required this.fr,
    required this.ekKeys,
    required this.corrections,
  });
  final String q, attendu, expl, fr;
  final List<String> cles, ekKeys;
  final Map<String, String> corrections;
}

class StudentData {
  StudentData({
    required this.owner,
    required this.pages,
    required this.quiz,
    required this.pageCounts,
    required this.revisionPage,
  });

  /// Whose notes these are: they load only for the matching profile.
  final Profile owner;
  final List<NotePage> pages;
  final Map<String, List<QuizItem>> quiz;
  final Map<String, int> pageCounts;
  final String revisionPage;

  NotePage page(String id) => pages.firstWhere((p) => p.id == id);

  static StudentData fromJson(Map<String, dynamic> j) {
    const w = 'student';
    final pr = _req<Map<String, dynamic>>(j, 'owner', w);
    final pages = <NotePage>[];
    for (final x in _req<List>(j, 'pages', w)) {
      if (x is! Map<String, dynamic>) {
        throw SchemaError('$w.pages: objet attendu');
      }
      final ph = _opt<String>(x, 'photo', '$w.pages');
      pages.add(
        NotePage(
          id: _req<String>(x, 'id', '$w.pages'),
          matiere: _req<String>(x, 'matiere', '$w.pages'),
          chap: _opt<int>(x, 'chap', '$w.pages'),
          p: _opt<int>(x, 'p', '$w.pages'),
          photo: ph == null ? null : Day.parse(ph, '$w.pages.photo'),
          schemas: _req<int>(x, 'schemas', '$w.pages'),
          lignes: [
            for (final l in _req<List>(x, 'lignes', '$w.pages'))
              if (l is Map<String, dynamic>)
                PageLine(
                  _opt<int>(l, 'n', '$w.lignes'),
                  _opt<String>(l, 'txt', '$w.lignes'),
                )
              else
                throw SchemaError('$w.lignes'),
          ],
        ),
      );
    }
    final quiz = <String, List<QuizItem>>{};
    _req<Map<String, dynamic>>(j, 'quiz', w).forEach((pid, list) {
      if (!pages.any((p) => p.id == pid) || list is! List) {
        throw SchemaError('$w.quiz: page inconnue "$pid"');
      }
      quiz[pid] = [
        for (final x in list)
          if (x is Map<String, dynamic>)
            QuizItem(
              q: _req<String>(x, 'q', '$w.quiz'),
              attendu: _req<String>(x, 'attendu', '$w.quiz'),
              cles: _strs(x['cles'], '$w.quiz.cles'),
              expl: _req<String>(x, 'expl', '$w.quiz'),
              fr: _req<String>(x, 'fr', '$w.quiz'),
              ekKeys: _strs(x['ekKeys'], '$w.quiz.ekKeys'),
              corrections: {
                for (final e in _req<Map<String, dynamic>>(
                  x,
                  'corrections',
                  '$w.quiz',
                ).entries)
                  e.key: e.value as String,
              },
            )
          else
            throw SchemaError('$w.quiz'),
      ];
    });
    final rp = _req<String>(j, 'revisionPage', w);
    if (!pages.any((p) => p.id == rp)) {
      throw SchemaError('$w.revisionPage: page inconnue');
    }
    return StudentData(
      owner: Profile(
        _req<String>(pr, 'prenom', '$w.owner'),
        _req<String>(pr, 'groupe', '$w.owner'),
      ),
      pages: pages,
      quiz: quiz,
      pageCounts: {
        for (final e in _req<Map<String, dynamic>>(j, 'pageCounts', w).entries)
          e.key: e.value as int,
      },
      revisionPage: rp,
    );
  }
}
