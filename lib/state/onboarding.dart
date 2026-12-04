part of 'app_state.dart';

/// The course sheet while it is open (nothing is saved before "Enregistrer").
class CourseDraft {
  CourseDraft(this.weekday, this.slot, {this.orig, this.doc}) {
    final d = doc;
    if (d != null) {
      mat = d.mat ?? '';
      type = d.type;
      room = d.room;
      roomText = d.roomText;
      roomUnknown = d.room == null && d.roomText == null;
    }
    final o = orig;
    if (o != null) {
      mat = o.mat;
      court = o.court ?? '';
      type = o.type.isEmpty ? null : o.type;
      room = o.room;
      roomText = o.roomText;
      roomUnknown = o.room == null && o.roomText == null;
    }
  }
  final int weekday;

  /// Null only for a course read in a document without a usable time: the
  /// student picks the slot in the sheet.
  int? slot;
  final ProfileEntry? orig;

  /// The document row being checked in the review.
  final DocEntry? doc;
  String mat = '', court = '';
  String? type, room, roomText, error;
  bool roomUnknown = false;

  /// The student chose a slot chip: the real hours no longer apply.
  bool slotPicked = false;
  int key = 0; // bumps when a suggestion rewrites the text fields
}

/// What the documents held, shown as one week grid. In memory only: nothing
/// is saved before "C'est noté".
class DocReview {
  DocReview(
    this.entries,
    this.exams, {
    this.failed = 0,
    this.group,
    this.detected,
  });
  final List<DocEntry> entries;
  final List<DocExam> exams;
  final int failed; // files not read

  /// A group written in a document that is not the student's.
  final String? group;

  /// The group the documents name, when the student has none yet.
  final String? detected;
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
      roomText = o.roomText;
      dateUnknown = o.date == null && o.fills == null;
      timeUnknown = o.time == null && o.fills == null;
      roomUnknown = o.room == null && o.roomText == null && o.fills == null;
    }
  }
  final ProfileExam? orig;
  final String? fills;

  /// 'date' | 'time' | 'room' when completing one field of a campus exam.
  final String? only;
  String mat;
  String? date, room, roomText, error;
  int? time;
  bool dateUnknown = false, timeUnknown = false, roomUnknown = false;
  bool shows(String f) => only == null || only == f;
}

/// The sheet "Créer un compte" / "Se connecter".
class AccountDraft {
  AccountDraft(this.create);
  final bool create;
  String mail = '', password = '';
  String? error;
  bool busy = false;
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

  AccountDraft? account;

  /// Document import: the source sheet, busy, last message, the "other
  /// group" question and the review grid.
  bool docSheet = false;
  bool docBusy = false;
  String? docMsg;
  DocReview? mismatch;
  DocReview? review;
  int get step => draft.step;
  bool get sheetOpen =>
      course != null ||
      exam != null ||
      erase ||
      eraseCloud ||
      docSheet ||
      account != null ||
      mismatch != null;
}

extension Onboarding on AppState {
  ProfileDraft get draft => ob!.draft;

  String? get prenomError => PV.prenomOpt(draft.prenom);

  /// Prénom and group are both optional; only a badly written prénom blocks.
  bool get step1Ok =>
      PV.prenomOpt(draft.prenom) == null &&
      PV.groupeOpt(draft.groupe, campus.groups) == null;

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
      if (e.weekday == wd && slotOf(e, campus.slots) == slot) return e;
    }
    return null;
  }

  /// Every course of a day, in time order (the form shows all of them).
  List<ProfileEntry> entriesOf(int wd) => [
    for (final e in draft.timetable)
      if (e.weekday == wd) e,
  ];

  void _sortDraft() => draft.timetable.sort(
    (a, b) => a.weekday != b.weekday
        ? a.weekday.compareTo(b.weekday)
        : startOf(a, campus.slots).compareTo(startOf(b, campus.slots)),
  );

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
    if (d.step == 1) {
      d.groupe = null; // detected later from the timetable, or in Mes données
    } else if (d.step == 2) {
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
    if (o.review != null) return obReviewCancel();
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
    o.docSheet = false;
    o.mismatch = null;
    o.account = null;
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
        (x) => x.weekday == e.weekday && slotOf(x, campus.slots) == e.slot,
      );
      d.timetable.add(e);
    }
    _sortDraft();
    _obChanged();
  }

  /// Tap on a row of the form: [entry] when a course is shown there.
  void obCourse(int wd, int slot, [ProfileEntry? entry]) {
    ob!.course = CourseDraft(wd, slot, orig: entry ?? entryAt(wd, slot));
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
      ..roomText = null
      ..roomUnknown = r == null;
    _render();
  }

  bool get courseReady {
    final c = ob?.course;
    return c != null &&
        c.type != null &&
        c.slot != null &&
        PV.mat(c.mat) == null;
  }

  void obCourseSlot(int s) {
    _cd
      ..slot = s
      ..slotPicked = true;
    _render();
  }

  void obCourseSave() {
    final c = _cd;
    if (c.type == null || c.slot == null) return;
    if (ob!.review != null) return _reviewSave(c);
    final court = c.court.trim().isEmpty ? null : c.court.trim();
    final o = c.orig;
    final real = o != null && o.slot == null && !c.slotPicked;
    var e = ProfileEntry(
      weekday: c.weekday,
      slot: real ? null : c.slot,
      start: real ? o.start : null,
      end: real ? o.end : null,
      type: c.type!,
      mat: c.mat.trim(),
      court: court,
      room: c.room,
      roomText: c.room == null ? c.roomText : null,
    );
    if (o != null &&
        (o.source == 'imported' || o.source == 'document') &&
        e.copyWith(source: o.source) == o) {
      e = o; // unchanged: keeps its source ("vérifié" / document)
    }
    final why = PV.entry(e, campus);
    if (why != null) {
      c.error = why;
      return _render();
    }
    final at = startOf(e, campus.slots);
    draft.timetable
      ..removeWhere(
        (x) =>
            identical(x, o) ||
            (x.weekday == c.weekday && startOf(x, campus.slots) == at),
      )
      ..add(e);
    _sortDraft();
    ob!.course = null;
    _obChanged();
  }

  void obCourseDelete() {
    final c = _cd;
    final r = ob!.review;
    if (r != null) {
      r.entries.remove(c.doc);
      markConflicts(r.entries, campus.slots);
      ob!.course = null;
      return _render();
    }
    draft.timetable.removeWhere((x) => identical(x, c.orig));
    ob!.course = null;
    _obChanged();
  }

  // ------------------------------------------------------------ document
  /// "Importer (photos ou PDF)": needs the network and the cloud config.
  bool get canImportDoc => docs.active && docSource != null;

  /// Opens the sheet: files (photos or PDF) or the camera.
  void obDocSheet() {
    if (!canImportDoc || ob!.docBusy) return;
    ob!.docSheet = true;
    _render();
  }

  /// A choice of the sheet: up to [maxDocs] files, or one camera shot.
  Future<void> obDocPick({bool camera = false}) async {
    final o = ob;
    final src = docSource;
    if (o == null || src == null) return;
    o.docSheet = false;
    o.docMsg = null;
    _render();
    var picked = <PickedDoc>[];
    await _pendingPick({'for': 'import', 'editing': o.editing, 'step': o.step});
    try {
      picked = camera ? [?await src.camera()] : await src.pickFiles();
    } catch (e) {
      debugPrint('document: $e');
    }
    await _pendingPick(null);
    if (ob != o) return;
    final cut = picked.length > maxDocs;
    if (picked.isEmpty) return _render();
    await obImportDocs(picked.take(maxDocs).toList());
    if (cut && ob == o && o.docMsg == null) {
      o.docMsg = S.quatreMax;
      _render();
    }
  }

  /// One doc-extract call per file; timetable courses and exams are merged
  /// into one review. Nothing reaches the profile before "C'est noté".
  Future<void> obImportDocs(List<PickedDoc> picked) async {
    final o = ob;
    if (o == null || o.docBusy) return;
    if (!docs.active) {
      o.docMsg = S.docReseau;
      return _render();
    }
    o.docMsg = null;
    o.docBusy = true;
    _render();
    final read = <DocFile>[];
    for (final doc in picked) {
      final kept = await user.storeImport(doc.path, doc.ext);
      final local = (path: kept ?? doc.path, ext: doc.ext, mime: doc.mime);
      Map<String, dynamic> json;
      try {
        json = await docs
            .extract(
              local,
              kind: 'auto',
              group: draft.groupe ?? '',
              rooms: campus.roomIds,
              slots: [
                for (final s in campus.slots) [F.hm(s.start), F.hm(s.end)],
              ],
            )
            .timeout(docTimeout);
      } catch (_) {
        json = {'unreadable': true, 'error': 'timeout'};
      }
      if (ob != o) return;
      read.add(readDocument(json, campus, today));
    }
    o.docBusy = false;
    final good = [
      for (final f in read)
        if (f.usable) f,
    ];
    if (good.isEmpty) {
      // a service problem is never reported as an unreadable document
      const service = {'llm', 'busy', 'timeout', 'network', 'auth', 'off'};
      o.docMsg = read.any((f) => f.error == 'quota')
          ? S.docQuota
          : read.any((f) => service.contains(f.error))
          ? S.docOccupe
          : S.docIllisible;
      return _render();
    }
    final seen = <(int, int?, int?, String?, String?, String?, String?)>{};
    final entries = [
      for (final f in good)
        for (final e in f.entries)
          if (seen.add(e.key)) e,
    ];
    markConflicts(entries, campus.slots);
    final exams = <(String, String?, String?), DocExam>{
      for (final f in good)
        for (final x in f.exams) (normW(x.mat), x.date, x.time): x,
    };
    final mine = draft.groupe ?? '';
    final other = good
        .map((f) => f.group)
        .nonNulls
        .where((g) => !sameGroup(g, mine))
        .firstOrNull;
    final review = DocReview(
      entries,
      exams.values.toList(),
      failed: read.length - good.length,
      group: other,
      detected: mine.isNotEmpty
          ? null
          : good
                .map((f) => f.group)
                .nonNulls
                .map((g) => detectedGroup(g, campus.groups))
                .nonNulls
                .firstOrNull,
    );
    if (other != null) {
      o.mismatch = review; // asked once
    } else {
      o.review = review;
    }
    _render();
  }

  /// "Oui" / "Non" to the other group question.
  void obMismatch(bool go) {
    final o = ob!;
    o.review = go ? o.mismatch : null;
    o.mismatch = null;
    _render();
  }

  void obReviewCancel() {
    ob!.review = null;
    ob!.course = null;
    _render();
  }

  /// A cell of the review grid: [e], or an empty cell (add a course).
  void obReviewEdit(int wd, int? column, [DocEntry? e]) {
    ob!.course = CourseDraft(wd, column, doc: e);
    _render();
  }

  void _reviewSave(CourseDraft c) {
    final r = ob!.review!;
    final slots = campus.slots;
    final d = c.doc;
    final keep = d != null && !c.slotPicked && d.start != null;
    final fixed = DocEntry(
      weekday: c.weekday,
      start: keep ? d.start : slots[c.slot!].start,
      end: keep ? d.end : slots[c.slot!].end,
      mat: c.mat.trim(),
      type: c.type,
      room: c.room,
      roomText: c.room == null ? c.roomText : null,
    );
    if (fixed.slotIn(slots) == null) fixed.flags.add('horaire');
    final why = PV.entry(fixed.toProfile(slots), campus);
    if (why != null) {
      c.error = why;
      return _render();
    }
    final i = d == null ? -1 : r.entries.indexOf(d);
    if (i < 0) {
      r.entries.add(fixed);
    } else {
      r.entries[i] = fixed;
    }
    markConflicts(r.entries, slots);
    ob!.course = null;
    _render();
  }

  /// "C'est noté": the reviewed courses and exams enter the profile (source
  /// "document"), which is saved; reminders are scheduled.
  Future<void> obReviewConfirm() async {
    final r = ob?.review;
    if (r == null) return;
    final slots = campus.slots;
    if (r.detected != null && (draft.groupe ?? '').isEmpty) {
      draft.groupe = r.detected;
    }
    final good = [
      for (final e in r.entries)
        if (e.complete) e,
    ];
    // the document replaces what the form held at the same times
    draft.timetable.removeWhere((x) {
      final from = startOf(x, slots);
      final to =
          hmOrNull(x.end) ?? (x.slot != null ? slots[x.slot!].end : from);
      return good.any(
        (g) =>
            g.weekday == x.weekday &&
            g.start! < (to > from ? to : from + 90) &&
            from < g.endOr(slots),
      );
    });
    for (final g in good) {
      draft.timetable.add(g.toProfile(slots));
    }
    _sortDraft();
    if (good.isNotEmpty) {
      draft.skipped = Skipped(exams: draft.skipped.exams);
    }
    for (final x in r.exams) {
      _addDocExam(x);
    }
    ob!.review = null;
    await obFinish();
  }

  /// A document exam: completes the matching verified exam of the group
  /// (verified values still win, conflicts shown), else a student exam.
  void _addDocExam(DocExam x) {
    final d = draft;
    String? ok(String? v, String? Function(String?) check) =>
        v != null && check(v) == null ? v : null;
    final date = ok(x.date, (v) => PV.date(v, today: today));
    final time = ok(x.time, PV.time);
    final room = ok(x.room, (v) => PV.room(v, campus));
    final roomText = room == null ? ok(x.roomText, PV.roomText) : null;
    final k = normW(x.mat);
    Exam? camp;
    for (final e in groupExams) {
      if ([e.mat, ?e.court, ?e.djName].any((n) => normW(n) == k)) camp = e;
    }
    if (camp != null) {
      final old = fillOf(camp.id);
      d.exams
        ..removeWhere((e) => e.fills == camp!.id)
        ..add(
          ProfileExam(
            id: 'f-${camp.id}',
            fills: camp.id,
            mat: camp.mat,
            date: date ?? old?.date,
            time: time ?? old?.time,
            room: room ?? (roomText == null ? old?.room : null),
            roomText: roomText ?? (room == null ? old?.roomText : null),
            source: 'document',
          ),
        );
      return;
    }
    var n = d.exams.length + 1;
    while (d.exams.any((e) => e.id == 'e$n')) {
      n++;
    }
    d.exams.add(
      ProfileExam(
        id: 'e$n',
        mat: x.mat,
        date: date,
        time: time,
        room: room,
        roomText: roomText,
        source: 'document',
      ),
    );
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
      ..roomText = null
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
      roomText: x.shows('room')
          ? (x.room == null ? x.roomText : null)
          : o?.roomText,
    );
    if (e.fills != null) e = e.copyWith(mat: x.mat);
    final why = PV.exam(e, campus, d.groupe ?? '', today: today);
    if (why != null) {
      x.error = why;
      return _render();
    }
    d.exams.removeWhere((y) => y.id == id);
    if (e.fills == null ||
        e.date != null ||
        e.time != null ||
        e.room != null ||
        e.roomText != null) {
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
    if (PV.prenomOpt(p.prenom) != null ||
        PV.groupeOpt(p.groupe, campus.groups) != null) {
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
      _restoreChat();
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

  /// The link to the backend: never fails silently.
  String? get linkLine => switch (cloud.link) {
    CloudLink.off => null,
    CloudLink.connected when accountEmail != null => Tpl.linkCompte(
      accountEmail!,
    ),
    CloudLink.connected => S.linkOk,
    CloudLink.refused => S.linkRefused,
    CloudLink.offline => S.linkOffline,
  };

  /// "Restaurer depuis le cloud": adds what is missing locally (by
  /// local_id); a newer local item is never overwritten.
  Future<void> cloudRestore({bool quiet = false}) async {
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
      if (!quiet) showToast(S.restaure);
    } catch (e) {
      debugPrint('restore: $e');
      showToast(S.cloudInjoignable);
    }
  }

  // ------------------------------------------------------------ account
  CloudAccount? get account =>
      cloud is CloudAccount ? cloud as CloudAccount : null;
  String? get accountEmail => account?.email;

  void obAccount({required bool create}) {
    ob!.account = AccountDraft(create);
    _render();
  }

  void obAccountMail(String v) {
    ob!.account!
      ..mail = v
      ..error = null;
    _render();
  }

  void obAccountPassword(String v) {
    ob!.account!
      ..password = v
      ..error = null;
    _render();
  }

  Future<void> obAccountSubmit() async {
    final o = ob;
    final a = o?.account;
    final acc = account;
    if (o == null || a == null || acc == null || a.busy) return;
    final mail = a.mail.trim().toLowerCase();
    final why = !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mail)
        ? 'email'
        : a.password.length < 6
        ? 'password'
        : null;
    if (why != null) {
      a.error = _accountError(why);
      return _render();
    }
    a.busy = true;
    a.error = null;
    _render();
    // what this phone holds reaches the account it belongs to first
    await outbox.flush();
    final failed = a.create
        ? await acc.signUp(mail, a.password)
        : await acc.logIn(mail, a.password);
    a.busy = false;
    if (failed != null) {
      a.error = _accountError(failed);
      return _render();
    }
    o.account = null;
    if (a.create) {
      final p = sp;
      if (p != null) _pushProfile(p);
      showToast(S.compteCree);
    } else {
      await _recoverAccount();
    }
    _render();
  }

  static String _accountError(String code) => switch (code) {
    'email' => S.errEmail,
    'password' => S.errMotDePasse,
    'taken' => S.errCompteExiste,
    'bad' => S.errIdentifiants,
    'confirm' => S.errConfirmation,
    'network' => S.errReseau,
    _ => S.errCompte,
  };

  void _pushProfile(StudentProfile p) => outbox.add(CloudTables.profiles, {
    'prenom': p.prenom,
    'groupe': p.groupe,
    'data': p.toJson(),
    'updated_at': p.updatedAt,
  });

  /// After "Se connecter": the account's data takes the phone's place.
  Future<void> _recoverAccount() async {
    try {
      await outbox.reset();
      for (final row in await cloud.rows(CloudTables.profiles)) {
        final data = row['data'];
        if (data is Map) {
          await profiles.save(
            PV.load(Map<String, dynamic>.from(data), campus).profile,
          );
        }
      }
      await history.clear();
      history.restore(await cloud.rows(CloudTables.messages));
      await history.save();
      for (final row in await cloud.rows(CloudTables.ekteb)) {
        final k = int.tryParse('${row['item']}'.replaceFirst('Q', ''));
        final at = DateTime.tryParse('${row['created_at']}');
        if (k == null || at == null) continue;
        final attempt = Attempt(
          day: Day(at.year, at.month, at.day),
          pageId: '${row['page_id']}',
          k: k,
          juste: (row['score'] as num? ?? 0) >= 1,
        );
        if (!user.attempts.any(
          (x) =>
              x.day == attempt.day &&
              x.pageId == attempt.pageId &&
              x.k == attempt.k,
        )) {
          user.attempts.add(attempt);
        }
      }
      final pages = <String, int>{};
      for (final row in await cloud.rows(CloudTables.files)) {
        final m = row['matiere'];
        if (row['kind'] == 'photo_note' && m is String) {
          pages[m] = (pages[m] ?? 0) + 1;
        }
      }
      pages.forEach((m, n) {
        if (n > (user.pageCounts[m] ?? 0)) user.pageCounts[m] = n;
      });
      await cloudRestore(quiet: true);
      await user.save();
      chat = ChatEngine(items: quizItems, ai: ai, today: () => today);
      _chatSeed = ownsSeed;
      _restoreChat();
      capFor = _capSubject;
      final p = sp;
      if (p != null) ob = ObState(ProfileDraft.of(p), editing: true);
      await _dataChanged();
      showToast(S.compteConnecte);
    } catch (e) {
      debugPrint('compte: $e');
      showToast(S.cloudInjoignable);
    }
  }

  Future<void> obLogOut() async {
    final acc = account;
    if (acc == null) return;
    await outbox.flush();
    if (outbox.pending > 0) return showToast(S.attendreSauvegarde);
    await acc.logOut();
    await outbox.reset();
    showToast(S.compteDeconnecte);
    _render();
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
    await history.clear();
    chat.clearAsk();
    await profiles.clear();
    await profiles.clearDraft();
    ob = null;
    show(1);
    unawaited(reminders.rescheduleExams(const [], user.toggles, clock.now()));
  }
}
