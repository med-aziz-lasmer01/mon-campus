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

/// A field of a read exam being typed in the review.
class FieldDraft {
  FieldDraft(this.index, this.field, {this.text = '', this.minutes});
  final int index;
  final String field; // S.fHeure | S.fSalle
  String text;
  int? minutes;
  String? error;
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
  ObState(this.draft, {this.editing = false, this.setup = false});
  final ProfileDraft draft;

  /// Cours → Examens → C'est noté, opened from Accueil by a student already
  /// registered.
  final bool setup;

  /// The exam sheet was opened from Cours: closing it goes back there.
  bool fromCours = false;

  /// "Mes données": the saved profile, opened on the review step.
  final bool editing;
  int day = 1;
  CourseDraft? course;
  ExamDraft? exam;
  bool erase = false, eraseCloud = false;

  AccountDraft? account;
  FieldDraft? field;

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
      field != null ||
      mismatch != null;
}

extension Onboarding on AppState {
  ProfileDraft get draft => ob!.draft;

  String? get prenomError => PV.prenomOpt(draft.prenom);

  /// Prénom and group are both optional; only a badly written prénom blocks.
  bool get step1Ok =>
      PV.prenomOpt(draft.prenom) == null &&
      PV.groupeOpt(draft.groupe) == null;

  String get draftGroup => canonGroup(draft.groupe ?? '', campus.groups);

  /// Verified entries of the chosen group (kept for the tests).
  @visibleForTesting
  List<ProfileEntry> get importables =>
      draftGroup.isEmpty ? const [] : importable(campus, draftGroup);

  /// Campus exams of the chosen group.
  List<Exam> get groupExams => [
    for (final e in campus.exams)
      if (draftGroup.isNotEmpty && PV.visible(e, draftGroup)) e,
  ];

  StudentProfile get draftProfile {
    final now = clock.now().toIso8601String();
    return StudentProfile(
      createdAt: draft.createdAt ?? now,
      updatedAt: now,
      prenom: draft.prenom.trim(),
      groupe: draft.groupe?.trim() ?? '',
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
    // with the cloud, the first setup is the account itself
    if (needsSignIn) return openAuth();
    // a signed-in admin or club goes to its space, never to a student setup
    if (account != null && staff) return show(13);
    // a signed-in student with no profile: the name and the class only
    if (account != null) {
      if (sp != null) {
        // closed in the middle of the first guide: it is still due
        return _guidePending && !guideSeen ? show(11) : goTo('now');
      }
      auth = AuthDraft(create: false, profileOnly: true);
      return show(14);
    }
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

  /// First launch: Toi → Cours → Examens → C'est noté → the guide → Accueil.
  bool get firstRun => ob != null && !ob!.editing && !ob!.setup && sp == null;

  void obNext() {
    final d = draft;
    if (d.step == 1 && !step1Ok) return _render();
    if (d.step >= 4) return;
    // with accounts only the profile is the student's to edit
    d.step = studentEntry ? d.step + 1 : 4;
    if (d.step == 4) Future.delayed(const Duration(milliseconds: 40), buzz);
    _obChanged(anim: true);
    if (ob!.editing && d.step == 4) unawaited(obSave());
  }

  /// Accueil · "Importer ton emploi": Cours → Examens → C'est noté.
  void setupEdt() {
    final p = sp;
    if (p == null) return;
    ob = ObState(ProfileDraft.of(p)..step = 2, setup: true);
    final wd = today.weekday;
    ob!.day = formDays.contains(wd) ? wd : 1;
    show(10);
    // "Importer ton emploi du temps (photo)": the source sheet opens at once
    obDocSheet();
  }

  /// Cours: "Ajouter un examen" (no [e]), or the [field] of an exam.
  void coursExam([Exam? e, String field = 'room']) {
    if (sp == null) return;
    mesDonnees();
    ob!.draft.step = 3;
    if (e == null) return _render();
    ob!.fromCours = true;
    e.source == 'user' ? obExam(e.id.substring(2)) : obFill(e.id, field);
  }

  /// Mes données saves as the student goes: there is no "finish" button.
  Future<void> obSave() async {
    if (ob == null) return;
    final p = draftProfile;
    if (PV.prenomOpt(p.prenom) != null || PV.groupeOpt(p.groupe) != null) {
      return;
    }
    final clean = PV.load(p.toJson(), campus).profile;
    final old = sp;
    String bare(StudentProfile x) => jsonEncode(x.toJson()..remove('updatedAt'));
    if (old != null && bare(old) == bare(clean)) return;
    await profiles.save(clean);
    _pushProfile(clean);
    _reseed();
    unawaited(_dataChanged());
    _render();
  }

  void _reseed() {
    if (ownsSeed != _chatSeed) {
      _chatSeed = ownsSeed;
      chat = ChatEngine(items: quizItems, ai: ai, today: () => today);
      _restoreChat();
    }
    capFor = _capSubject;
  }

  /// "Plus tard": the step is skipped (§5.1 fallback for the timetable).
  void obLater() {
    final d = draft;
    if (d.step == 1) {
      // detected later from the timetable, or typed in Mes données
      if (firstRun) d.groupe = null;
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
    if (ob!.editing && step == 4) unawaited(obSave());
  }

  /// Android back inside the form.
  void obBack() {
    final o = ob!;
    if (o.sheetOpen) return obCloseSheet();
    if (o.review != null) return obReviewCancel();
    if (o.setup && o.step == 2) {
      ob = null;
      return show(_homeScreen);
    }
    if (o.editing) {
      if (o.step == 4) {
        unawaited(obSave().then((_) {
          ob = null;
          show(4);
        }));
        return;
      }
      return obGoto(o.step == 1 || !studentEntry ? 4 : o.step - 1);
    }
    if (o.step == 1) return show(1);
    obGoto(o.step - 1);
  }

  void obCloseSheet() {
    final o = ob!;
    if (o.fromCours && o.exam != null) {
      ob = null;
      return show(4);
    }
    o.course = null;
    o.exam = null;
    o.erase = false;
    o.eraseCloud = false;
    o.docSheet = false;
    o.mismatch = null;
    o.account = null;
    o.field = null;
    _render();
  }

  // ------------------------------------------------------------ review exams
  DocExam _withField(DocExam x, {String? date, String? time, String? room}) {
    final id = room == null
        ? null
        : campus.roomIds
              .where((r) => r.toLowerCase() == room.toLowerCase())
              .firstOrNull;
    return DocExam(
      mat: x.mat,
      date: date ?? x.date,
      time: time ?? x.time,
      room: room == null ? x.room : id,
      roomText: room == null ? x.roomText : (id == null ? room : null),
    );
  }

  void obReviewDate(int i, String iso) {
    final r = ob!.review!;
    r.exams[i] = _withField(r.exams[i], date: iso);
    _render();
  }

  void obReviewField(int i, String field) {
    final x = ob!.review!.exams[i];
    ob!.field = FieldDraft(
      i,
      field,
      text: x.room ?? x.roomText ?? '',
      minutes: x.time == null ? null : parseHm(x.time!),
    );
    _render();
  }

  void obReviewText(String v) {
    ob!.field!
      ..text = v
      ..error = null;
    _render();
  }

  void obReviewTime(int m) {
    ob!.field!.minutes = m;
    _render();
  }

  /// An empty answer leaves the field empty.
  void obReviewFieldSave() {
    final o = ob!;
    final f = o.field!;
    final r = o.review!;
    if (f.field == S.fHeure) {
      final m = f.minutes;
      if (m != null) {
        r.exams[f.index] = _withField(r.exams[f.index], time: F.hm(m));
      }
    } else {
      final t = f.text.trim();
      if (t.isNotEmpty) {
        final why = PV.roomText(t);
        if (why != null &&
            !campus.roomIds.any((x) => x.toLowerCase() == t.toLowerCase())) {
          f.error = why;
          return _render();
        }
        r.exams[f.index] = _withField(r.exams[f.index], room: t);
      }
    }
    o.field = null;
    _render();
  }

  // ------------------------------------------------------------ step 1
  void obPrenom(String v) {
    draft.prenom = v;
    _obChanged();
  }

  void obGroupe(String g) {
    final d = draft;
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
    if (ob!.editing) unawaited(obSave());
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
    if (ob!.editing) unawaited(obSave());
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
              group: campus.groups.contains(draftGroup) ? draftGroup : '',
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
    if (ob!.editing) {
      draft.step = 4;
      _obChanged(anim: true);
      await obSave();
      return showToast(S.cestNote);
    }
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
    // a subject of the campus calendar: its verified values apply
    var fills = x.fills;
    var mat = x.mat;
    if (o == null && fills == null) {
      final k = normW(mat);
      for (final c in groupExams) {
        if (fillOf(c.id) == null &&
            [c.mat, ?c.court, ?c.djName].any((n) => normW(n) == k)) {
          fills = c.id;
          mat = c.mat;
        }
      }
    }
    final String id;
    if (o != null) {
      id = o.id;
    } else if (fills != null) {
      id = 'f-$fills';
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
      fills: fills,
      mat: mat.trim(),
      date: x.shows('date') ? x.date : o?.date,
      time: x.shows('time') ? t : o?.time,
      room: x.shows('room') ? x.room : o?.room,
      roomText: x.shows('room')
          ? (x.room == null ? x.roomText : null)
          : o?.roomText,
    );
    if (e.fills != null) e = e.copyWith(mat: mat);
    final why = PV.exam(e, campus, draftGroup, today: today);
    if (why != null) {
      x.error = why;
      return _render();
    }
    d.exams
      ..removeWhere((y) => y.id == id)
      ..add(e);
    _examDone();
  }

  void _examDone() {
    final o = ob!;
    o.exam = null;
    if (o.fromCours) {
      unawaited(obSave().then((_) {
        ob = null;
        show(4);
      }));
      return;
    }
    _obChanged();
    if (o.editing) unawaited(obSave());
  }

  void obExamDelete() {
    final o = _ed.orig;
    if (o != null) draft.exams.removeWhere((y) => y.id == o.id);
    _examDone();
  }

  /// A campus exam the student does not sit: it leaves their list.
  void obUnadopt(String examId) {
    draft.exams.removeWhere((e) => e.fills == examId);
    _obChanged();
    if (ob!.editing) unawaited(obSave());
  }

  // ------------------------------------------------------------ step 4
  /// "Voir ma décision →": writes profile.json, deletes the draft,
  /// reschedules the reminders and opens the decision card.
  Future<void> obFinish() async {
    final first = sp == null;
    final p = draftProfile;
    if (PV.prenomOpt(p.prenom) != null || PV.groupeOpt(p.groupe) != null) {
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
    _reseed();
    if (first && !guideSeen) {
      // a new student: the guide, once
      await _setGuide(pending: true);
      show(11);
    } else {
      show(_homeScreen);
    }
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
      await _restoreProfile();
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

  /// The student's profile of another phone, when newer (one query).
  Future<void> _restoreProfile() async {
    if (!outbox.enabled || cloud.uid == null) return;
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
        _render();
      }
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

  /// The account's data takes the phone's place.
  Future<void> _restoreAccountData() async {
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
  }

  /// After "Se connecter" from Mes données.
  Future<void> _recoverAccount() async {
    final first = firstRun;
    try {
      await _restoreAccountData();
      final p = sp;
      if (p != null && first) {
        // an account with data: straight to Accueil, never the guide
        ob = null;
        await profiles.clearDraft();
        await _setGuide(seen: true);
        show(_homeScreen);
      } else if (p != null) {
        ob = ObState(ProfileDraft.of(p), editing: true);
      }
      await _dataChanged();
      showToast(S.compteConnecte);
    } catch (e) {
      debugPrint('compte: $e');
      showToast(S.cloudInjoignable);
    }
  }

  Future<void> obLogOut() async {
    if (account == null) return;
    await outbox.flush();
    if (outbox.pending > 0) return showToast(S.attendreSauvegarde);
    await signOut();
    showToast(S.compteDeconnecte);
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
    _pushKey = null;
    unawaited(push.unregister());
    ob = null;
    show(1);
    unawaited(reminders.rescheduleExams(const [], user.toggles, clock.now()));
  }
}
