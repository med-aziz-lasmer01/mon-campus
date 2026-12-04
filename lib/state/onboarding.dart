part of 'app_state.dart';

/// The course sheet while it is open (nothing is saved before "Enregistrer").
class CourseDraft {
  CourseDraft(this.weekday, this.slot, {this.orig}) {
    final o = orig;
    if (o != null) {
      mat = o.mat;
      court = o.court ?? '';
      type = o.type;
      room = o.room;
      roomUnknown = o.room == null;
    }
  }
  final int weekday, slot;
  final ProfileEntry? orig;
  String mat = '', court = '';
  String? type, room, error;
  bool roomUnknown = false;
  int key = 0; // bumps when a suggestion rewrites the text fields
}

/// The exam sheet: an exam of the student's, or ([fills] + [only]) one null
/// field of a campus exam.
class ExamDraft {
  ExamDraft({this.orig, this.fills, this.only, this.mat = ''}) {
    final o = orig;
    if (o != null) {
      mat = o.mat;
      date = o.date;
      time = o.time == null ? null : parseHm(o.time!);
      room = o.room;
      dateUnknown = o.date == null && o.fills == null;
      timeUnknown = o.time == null && o.fills == null;
      roomUnknown = o.room == null && o.fills == null;
    }
  }
  final ProfileExam? orig;
  final String? fills;

  /// 'date' | 'time' | 'room' when completing one field of a campus exam.
  final String? only;
  String mat;
  String? date, room, error;
  int? time;
  bool dateUnknown = false, timeUnknown = false, roomUnknown = false;
  bool shows(String f) => only == null || only == f;
}

class ObState {
  ObState(this.draft, {this.editing = false});
  final ProfileDraft draft;

  /// "Mes données": the saved profile, opened on the review step.
  final bool editing;
  int day = 1;
  CourseDraft? course;
  ExamDraft? exam;
  bool erase = false, eraseCloud = false;
  int get step => draft.step;
  bool get sheetOpen => course != null || exam != null || erase || eraseCloud;
}

extension Onboarding on AppState {
  ProfileDraft get draft => ob!.draft;

  String? get prenomError =>
      draft.prenom.trim().isEmpty ? null : PV.prenom(draft.prenom);
  bool get step1Ok =>
      PV.prenom(draft.prenom) == null &&
      PV.groupe(draft.groupe, campus.groups) == null;

  /// Verified entries of the chosen group ("Importer").
  List<ProfileEntry> get importables =>
      draft.groupe == null ? const [] : importable(campus, draft.groupe!);

  /// Campus exams of the chosen group.
  List<Exam> get groupExams => [
    for (final e in campus.exams)
      if (draft.groupe != null && PV.visible(e, draft.groupe!)) e,
  ];

  StudentProfile get draftProfile {
    final now = clock.now().toIso8601String();
    return StudentProfile(
      createdAt: draft.createdAt ?? now,
      updatedAt: now,
      prenom: draft.prenom.trim(),
      groupe: draft.groupe ?? '',
      timetable: [...draft.timetable],
      exams: [...draft.exams],
      skipped: draft.skipped,
    );
  }

  /// What the app will use once saved (conflicts, completed fields).
  Merged get draftMerged => merge(campus, draftProfile);

  ProfileEntry? entryAt(int wd, int slot) {
    for (final e in draft.timetable) {
      if (e.weekday == wd && e.slot == slot) return e;
    }
    return null;
  }

  ProfileExam? fillOf(String examId) {
    for (final e in draft.exams) {
      if (e.fills == examId) return e;
    }
    return null;
  }

  /// Subjects the student already typed in this form (never another source).
  List<ProfileEntry> get typedSubjects {
    final seen = <String>{};
    return [
      for (final e in draft.timetable)
        if (e.source == 'user' && seen.add(e.mat.toLowerCase())) e,
    ];
  }

  void _obChanged({bool anim = false}) {
    final o = ob!;
    if (!o.editing) unawaited(profiles.saveDraft(o.draft));
    anim ? show(10) : _render();
  }

  // ------------------------------------------------------------ navigation
  /// Accueil · "C'est parti →".
  void startOnboarding() {
    ob ??= ObState(ProfileDraft(createdAt: clock.now().toIso8601String()));
    final wd = today.weekday;
    ob!.day = formDays.contains(wd) ? wd : 1;
    _obChanged(anim: true);
  }

  /// Cours · "Modifier" → Mes données (review step, saved values).
  void mesDonnees() {
    final p = sp;
    if (p == null) return;
    ob = ObState(ProfileDraft.of(p), editing: true);
    final wd = today.weekday;
    ob!.day = formDays.contains(wd) ? wd : 1;
    show(10);
  }

  void obNext() {
    final d = draft;
    if (d.step == 1 && !step1Ok) return;
    if (d.step >= 4) return;
    d.step++;
    if (d.step == 4) Future.delayed(const Duration(milliseconds: 40), buzz);
    _obChanged(anim: true);
  }

  /// "Plus tard": the step is skipped (§5.1 fallback for the timetable).
  void obLater() {
    final d = draft;
    if (d.step == 2) {
      d.skipped = Skipped(timetable: true, exams: d.skipped.exams);
    } else if (d.step == 3) {
      d.skipped = Skipped(timetable: d.skipped.timetable, exams: true);
    } else {
      return;
    }
    obNext();
  }

  void obGoto(int step) {
    draft.step = step;
    _obChanged(anim: true);
  }

  /// Android back inside the form.
  void obBack() {
    final o = ob!;
    if (o.sheetOpen) return obCloseSheet();
    if (o.editing) {
      if (o.step == 4) {
        ob = null;
        return show(4);
      }
      return obGoto(o.step == 1 ? 4 : o.step - 1);
    }
    if (o.step == 1) return show(1);
    obGoto(o.step - 1);
  }

  void obCloseSheet() {
    final o = ob!;
    o.course = null;
    o.exam = null;
    o.erase = false;
    o.eraseCloud = false;
    _render();
  }

  // ------------------------------------------------------------ step 1
  void obPrenom(String v) {
    draft.prenom = v;
    _obChanged();
  }

  void obGroupe(String g) {
    final d = draft;
    if (d.groupe != g) {
      // completions of another group's exams no longer apply
      d.exams.removeWhere((e) => e.fills != null);
    }
    d.groupe = g;
    _obChanged();
  }

  // ------------------------------------------------------------ step 2
  void obDay(int wd) {
    ob!.day = wd;
    _render();
  }

  void obImport() {
    final d = draft;
    for (final e in importables) {
      d.timetable.removeWhere(
        (x) => x.weekday == e.weekday && x.slot == e.slot,
      );
      d.timetable.add(e);
    }
    d.timetable.sort(
      (a, b) => a.weekday != b.weekday
          ? a.weekday.compareTo(b.weekday)
          : a.slot.compareTo(b.slot),
    );
    _obChanged();
  }

  void obCourse(int wd, int slot) {
    ob!.course = CourseDraft(wd, slot, orig: entryAt(wd, slot));
    _render();
  }

  CourseDraft get _cd => ob!.course!;

  void obCourseMat(String v) {
    _cd
      ..mat = v
      ..error = null;
    _render();
  }

  void obCourseCourt(String v) {
    _cd
      ..court = v
      ..error = null;
    _render();
  }

  void obCourseSuggest(ProfileEntry e) {
    _cd
      ..mat = e.mat
      ..court = e.court ?? ''
      ..error = null
      ..key += 1;
    _render();
  }

  void obCourseType(String t) {
    _cd.type = t;
    _render();
  }

  /// A room of the grid, or null for "Je ne sais pas".
  void obCourseRoom(String? r) {
    _cd
      ..room = r
      ..roomUnknown = r == null;
    _render();
  }

  bool get courseReady {
    final c = ob?.course;
    return c != null && c.type != null && PV.mat(c.mat) == null;
  }

  void obCourseSave() {
    final c = _cd;
    if (c.type == null) return;
    final court = c.court.trim().isEmpty ? null : c.court.trim();
    var e = ProfileEntry(
      weekday: c.weekday,
      slot: c.slot,
      type: c.type!,
      mat: c.mat.trim(),
      court: court,
      room: c.room,
    );
    final o = c.orig;
    if (o != null &&
        o.source == 'imported' &&
        e.copyWith(source: 'imported') == o) {
      e = o; // unchanged: stays "vérifié"
    }
    final why = PV.entry(e, campus);
    if (why != null) {
      c.error = why;
      return _render();
    }
    draft.timetable
      ..removeWhere((x) => x.weekday == c.weekday && x.slot == c.slot)
      ..add(e)
      ..sort(
        (a, b) => a.weekday != b.weekday
            ? a.weekday.compareTo(b.weekday)
            : a.slot.compareTo(b.slot),
      );
    ob!.course = null;
    _obChanged();
  }

  void obCourseDelete() {
    final c = _cd;
    draft.timetable.removeWhere(
      (x) => x.weekday == c.weekday && x.slot == c.slot,
    );
    ob!.course = null;
    _obChanged();
  }

  // ------------------------------------------------------------ step 3
  /// "À compléter": one null field of a campus exam.
  void obFill(String examId, String field) {
    final x = campus.exams.firstWhere((e) => e.id == examId);
    ob!.exam = ExamDraft(
      orig: fillOf(examId),
      fills: examId,
      only: field,
      mat: x.mat,
    );
    _render();
  }

  /// "+ Ajouter un examen" (null) or an exam of the student's.
  void obExam([String? id]) {
    ProfileExam? o;
    for (final e in draft.exams) {
      if (e.id == id && e.fills == null) o = e;
    }
    ob!.exam = ExamDraft(orig: o);
    _render();
  }

  ExamDraft get _ed => ob!.exam!;

  void obExamMat(String v) {
    _ed
      ..mat = v
      ..error = null;
    _render();
  }

  /// ISO date, or null for "Je ne sais pas".
  void obExamDate(String? iso) {
    _ed
      ..date = iso
      ..dateUnknown = iso == null
      ..error = null;
    _render();
  }

  /// Minutes, or null for "Je ne sais pas".
  void obExamTime(int? m) {
    _ed
      ..time = m
      ..timeUnknown = m == null
      ..error = null;
    _render();
  }

  void obExamRoom(String? r) {
    _ed
      ..room = r
      ..roomUnknown = r == null
      ..error = null;
    _render();
  }

  bool get examReady {
    final e = ob?.exam;
    if (e == null) return false;
    if (e.only != null) return true;
    return PV.mat(e.mat) == null;
  }

  void obExamSave() {
    final x = _ed;
    final d = draft;
    final o = x.orig;
    final String id;
    if (o != null) {
      id = o.id;
    } else if (x.fills != null) {
      id = 'f-${x.fills}';
    } else {
      var n = d.exams.length + 1;
      while (d.exams.any((e) => e.id == 'e$n')) {
        n++;
      }
      id = 'e$n';
    }
    final t = x.time == null ? null : F.hm(x.time!);
    var e = ProfileExam(
      id: id,
      fills: x.fills,
      mat: x.mat.trim(),
      date: x.shows('date') ? x.date : o?.date,
      time: x.shows('time') ? t : o?.time,
      room: x.shows('room') ? x.room : o?.room,
    );
    if (e.fills != null) e = e.copyWith(mat: x.mat);
    final why = PV.exam(e, campus, d.groupe ?? '', today: today);
    if (why != null) {
      x.error = why;
      return _render();
    }
    d.exams.removeWhere((y) => y.id == id);
    if (e.fills == null || e.date != null || e.time != null || e.room != null) {
      d.exams.add(e);
    }
    ob!.exam = null;
    _obChanged();
  }

  void obExamDelete() {
    final o = _ed.orig;
    if (o != null) draft.exams.removeWhere((y) => y.id == o.id);
    ob!.exam = null;
    _obChanged();
  }

  // ------------------------------------------------------------ step 4
  /// "Voir ma décision →": writes profile.json, deletes the draft,
  /// reschedules the reminders and opens the decision card.
  Future<void> obFinish() async {
    final p = draftProfile;
    if (PV.prenom(p.prenom) != null ||
        PV.groupe(p.groupe, campus.groups) != null) {
      return obGoto(1);
    }
    final clean = PV.load(p.toJson(), campus).profile;
    await profiles.save(clean);
    outbox.add(CloudTables.profiles, {
      'prenom': clean.prenom,
      'groupe': clean.groupe,
      'data': clean.toJson(),
      'updated_at': clean.updatedAt,
    });
    await profiles.clearDraft();
    ob = null;
    if (ownsSeed != _chatSeed) {
      _chatSeed = ownsSeed;
      chat = ChatEngine(items: quizItems, ai: ai, today: () => today);
    }
    capFor = _capSubject;
    show(_homeScreen);
    unawaited(_dataChanged());
  }

  // ------------------------------------------------------------ cloud
  /// "Sauvegardé dans le cloud · HH:MM" / "En attente de réseau · N
  /// éléments" / "Cloud désactivé".
  String get cloudLine {
    if (!outbox.enabled) return S.cloudOff;
    final t = outbox.lastSync;
    if (outbox.pending > 0 || t == null) {
      return Tpl.cloudAttente(outbox.pending);
    }
    return Tpl.cloudOk(F.hm(Wall.of(t).min));
  }

  /// "Restaurer depuis le cloud": adds what is missing locally (by
  /// local_id); a newer local item is never overwritten.
  Future<void> cloudRestore() async {
    if (!outbox.enabled) return;
    try {
      if (cloud.uid == null && !await cloud.signIn()) throw StateError('auth');
      for (final row in await cloud.rows(CloudTables.profiles)) {
        final data = row['data'];
        if (data is! Map<String, dynamic>) continue;
        final p = PV.load(data, campus).profile;
        final local = sp;
        if (local == null || p.updatedAt.compareTo(local.updatedAt) > 0) {
          await profiles.save(p);
          if (ob?.editing ?? false) {
            ob = ObState(ProfileDraft.of(p), editing: true);
          }
        }
      }
      final known = {for (final r in user.releves) r.id};
      for (final row in await outbox.missing(CloudTables.releves)) {
        final id = row['local_id'] as String;
        if (known.contains(id)) continue;
        final room = row['room'] as String;
        if (!campus.roomIds.contains(room)) continue;
        user.releves.add(
          Releve(
            room,
            Day.parse(row['day'] as String),
            row['slot'] as int,
            row['state'] == 'free',
            Wall.parseIso(row['at'] as String).min,
            id: id,
          ),
        );
      }
      for (final t in [
        CloudTables.files,
        CloudTables.messages,
        CloudTables.ekteb,
      ]) {
        await outbox.missing(t);
      }
      await user.save();
      showToast(S.restaure);
    } catch (e) {
      debugPrint('restore: $e');
      showToast(S.cloudInjoignable);
    }
  }

  void obEraseCloud() {
    ob!.eraseCloud = true;
    _render();
  }

  /// "Effacer mes données du cloud": the server copy only.
  Future<void> obEraseCloudConfirm() async {
    ob!.eraseCloud = false;
    try {
      await outbox.eraseCloud();
      showToast(S.cloudEfface);
    } catch (e) {
      debugPrint('erase cloud: $e');
      showToast(S.cloudInjoignable);
    }
  }

  void obErase() {
    ob!.erase = true;
    _render();
  }

  /// Deletes the profile and its reminders. Captured pages and quiz rounds
  /// are kept.
  Future<void> obEraseConfirm() async {
    await profiles.clear();
    await profiles.clearDraft();
    ob = null;
    show(1);
    unawaited(reminders.rescheduleExams(const [], user.toggles, clock.now()));
  }
}
