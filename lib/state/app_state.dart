import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:shared_preferences/shared_preferences.dart';

import '../admin/admin_controller.dart';
import '../admin/admin_repo.dart';
import '../admin/admin_import.dart';
import '../ai/ai_client.dart';
import '../ai/asked_when.dart';
import '../ai/llm_client.dart';
import '../ai/local_ai_client.dart' show examFact;
import '../ai/llm_guard.dart';
import '../ai/lang.dart' show greeting, langOf;
import '../ai/intent.dart';
import '../ai/route.dart' show asksStudyMethod;
import '../ai/route.dart' as router show route;
import '../data/chat_history.dart';
import '../data/campus_repository.dart';
import '../data/cloud_outbox.dart';
import '../data/cloud_repository.dart';
import '../data/doc_source.dart';
import '../ai/doc_extractor.dart';
import '../logic/doc_import.dart';
import '../logic/photo_quiz.dart';
import '../ai/grading.dart' show normW;
import '../data/models.dart';
import '../data/models/profile.dart';
import '../data/photo_source.dart';
import '../data/supports.dart';
import '../data/profile_repository.dart';
import '../data/sync.dart';
import '../data/user_repository.dart';
import '../l10n/strings_en.dart';
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/chat_engine.dart';
import '../logic/clock.dart';
import '../logic/countdown.dart';
import '../logic/data_merge.dart';
import '../logic/day_view.dart';
import '../logic/dayline.dart';
import '../logic/decision.dart';
import '../logic/profile_validator.dart';
import '../logic/slots.dart';
import '../logic/status.dart';
import '../notifications/background.dart' show bgNotifiedKey;
import '../notifications/push.dart';
import '../notifications/reminders.dart';

part 'auth.dart';
part 'onboarding.dart';

class ToastMsg {
  const ToastMsg(this.msg, [this.action]);
  final String msg;
  final (String, String)? action; // (label, act)
}

/// The whole app state. Every data-act of the HTML is a method with the same name.
class AppState extends ChangeNotifier {
  AppState({
    required this.campusRepo,
    required this.user,
    required this.profiles,
    required this.ai,
    required this.clock,
    this.reminders = const NoReminders(),
    this.sync,
    this.photos,
    this.reduceMotion = false,
    this.cloud = const NoCloud(),
    this.syncPeriod = const Duration(seconds: 45),
    this.syncDebounce = const Duration(seconds: 30),
    this.llm = const NoLlm(),
    this.docs = const NoDocExtractor(),
    this.docSource,
    this.adminRepo = const NoAdmin(),
    this.push = const NoPush(),
  });

  /// The admin / club side of the campus database (its own session).
  final AdminRepo adminRepo;

  /// Server push (FCM) for the student's class.
  final Push push;
  late final AdminController admin = AdminController(adminRepo)
    ..onSignOut = account == null ? null : signOut
    ..reader = docSource == null ? null : _readImport;

  /// One document the admin picked, read by doc-extract.
  Future<ImportDraft?> _readImport(
    bool exams,
    bool camera,
    List<String> groups,
    List<String> rooms,
  ) async {
    final src = docSource;
    if (src == null) return null;
    final picked = camera ? [?await src.camera()] : await src.pickFiles();
    if (picked.isEmpty) return null;
    if (!docs.active) throw const AdminError('Pas de réseau : réessaie');
    final doc = picked.first;
    final json = await docs
        .extract(
          doc,
          kind: 'auto',
          group: '',
          rooms: rooms,
          slots: [
            for (final s in campus.slots) [F.hm(s.start), F.hm(s.end)],
          ],
        )
        .timeout(docTimeout);
    final read = readDocument(json, campus, today);
    if (read.unreadable) {
      throw AdminError(
        read.error == 'quota'
            ? 'Quota de lecture atteint : saisis à la main'
            : 'Document illisible : réessaie ou saisis à la main',
      );
    }
    return importDraft([read], campus, groups, exams: exams);
  }
  int _adminFrom = 1;

  void openAdmin() {
    _adminFrom = screen;
    show(13);
  }

  void leaveAdmin() {
    // a signed-in admin or club has nothing behind its dashboard
    if (account != null && staff) return;
    _adminFrom == 10 ? goTo('now') : show(_adminFrom);
  }

  /// Only a build without accounts lets the student enter a timetable or
  /// exams: with accounts, they are the admin's.
  bool get studentEntry => account == null;

  /// The sign-in screen's fields.
  AuthDraft? auth;

  /// 'admin' | 'club' when the signed-in account is one.
  String? staffRole;

  static String _accountErrorOf(String code) => Onboarding._accountError(code);

  /// Reads a timetable / exam list in the student's document (server-side).
  final DocExtractor docs;
  final DocSource? docSource;
  Duration docTimeout = const Duration(seconds: 80);

  /// Campy IA (server-side model) for typed questions. NoLlm = router only.
  final LlmClient llm;

  /// How long Campy waits for one reply (the function gives up at 22 s).
  Duration llmTimeout = const Duration(seconds: 26);

  /// Foreground campus sync (new announcements while the app is open).
  final Duration syncPeriod, syncDebounce;
  Timer? _syncTimer;
  DateTime? _syncAt;
  bool _syncBusy = false, foreground = true;

  void _startSyncTimer() {
    _syncTimer?.cancel();
    if (sync?.enabled != true || !foreground) return;
    _syncTimer = Timer.periodic(syncPeriod, (_) => unawaited(runSync()));
  }

  /// One campus sync: new data → reminders + announcement notifications.
  Future<bool> runSync({Duration? timeout}) async {
    final s = sync;
    if (s == null || !s.enabled || _syncBusy || !foreground) return false;
    _syncBusy = true;
    _syncAt = DateTime.now();
    try {
      final ok = timeout == null ? await s.run() : await s.run(timeout: timeout);
      if (ok) {
        await _dataChanged();
        notifyListeners();
      }
      return ok;
    } finally {
      _syncBusy = false;
    }
  }

  /// From the App's WidgetsBindingObserver.
  void lifecycle(AppLifecycleState st) {
    switch (st) {
      case AppLifecycleState.resumed:
        foreground = true;
        unawaited(_checkExact());
        unawaited(refreshCrowd(force: true));
        final last = _syncAt;
        if (last == null || DateTime.now().difference(last) >= syncDebounce) {
          unawaited(runSync());
        }
        _startSyncTimer();
      case AppLifecycleState.paused ||
          AppLifecycleState.hidden ||
          AppLifecycleState.detached:
        foreground = false;
        _syncTimer?.cancel();
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// Exact alarms allowed by the system (Infos says so when not).
  bool exactOk = true;

  Future<void> _checkExact() async {
    try {
      final v = await reminders.exactAllowed();
      if (v != exactOk) {
        exactOk = v;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('alarmes exactes: $e');
    }
  }

  /// "Autoriser l'heure exacte": the system setting, on tap only.
  Future<void> openExactSettings() => reminders.openExactSettings();

  /// Private cloud copy (NoCloud = off). Every save stays local first.
  final CloudRepository cloud;
  late final CloudOutbox outbox = CloudOutbox(cloud, now: clock.now)
    ..addListener(notifyListeners);

  final CampusRepository campusRepo;
  final UserRepository user;
  final ProfileRepository profiles;
  final AiClient ai;
  final Clock clock;
  final Reminders reminders;
  final CampusSync? sync;
  final PhotoSource? photos;

  /// Set by the UI from MediaQuery.disableAnimations.
  bool reduceMotion;

  late ChatEngine chat;
  bool ready = false;

  /// Start-up failed (campus data missing or unreadable): shown on screen
  /// instead of an endless blank page.
  String? initError;

  /// Registration form (screen 10) while it is open.
  ObState? ob;

  /// Whether [chat] was built with the seeded quiz (owner profile).
  bool _chatSeed = false;

  // ----------------------------------------------------------- derived data
  CampusData get campus => campusRepo.data;
  Wall get now => Wall.of(clock.now());
  Day get today => now.day;

  /// The registered student (null before registration).
  StudentProfile? get sp => profiles.profile;

  /// Prénom + groupe. Only read on screens shown after registration. No
  /// prénom stays empty ("Bonjour."); no group yet is [À CONFIRMER].
  Profile get profile => sp == null
      ? Profile(acText(S.prenom), acText(S.groupe))
      : Profile(sp!.prenom, sp!.groupe.isEmpty ? acText(S.groupe) : sp!.groupe);

  /// The class as the campus data names it ("" = none yet).
  String get campusGroup => canonGroup(sp?.groupe ?? '', campus.groups);

  /// The group as the server functions take it ("" = not a campus group).
  String get groupId =>
      campus.groups.contains(campusGroup) ? campusGroup : '';

  CampusData? _mergedFor;
  StudentProfile? _mergedProfile;
  Merged _merged = Merged.empty;

  /// §5.1: what the app uses for this student (recomputed when the campus
  /// data or the profile changes).
  Merged get merged {
    if (!identical(_mergedFor, campus) || !identical(_mergedProfile, sp)) {
      _mergedFor = campus;
      _mergedProfile = sp;
      final p = sp;
      _merged = merge(
        campus,
        p == null || studentEntry
            ? p
            : StudentProfile(
                createdAt: p.createdAt,
                updatedAt: p.updatedAt,
                prenom: p.prenom,
                groupe: p.groupe,
                timetable: const [],
                exams: const [],
              ),
      );
    }
    return _merged;
  }

  StatusEngine get st => StatusEngine(
    campus,
    reports: user.reports,
    checkins: user.checkins,
    userOcc: merged.userOcc,
    releves: user.releves,
    crowd: crowd,
  );

  /// Other students' relevés of the current slot (cloud, refreshed every
  /// 2 min while Maintenant or Salles is on screen).
  List<Releve> crowd = const [];
  DateTime? _crowdAt;
  Timer? _crowdTimer;

  Future<void> refreshCrowd({bool force = false}) async {
    final uid = cloud.uid;
    if (!cloud.enabled || uid == null) return;
    if (!const {2, 3, 5, 9}.contains(screen)) return;
    final at = clock.now();
    if (!force &&
        _crowdAt != null &&
        at.difference(_crowdAt!) < const Duration(minutes: 2)) {
      return;
    }
    final s = slotAt(campus.slots, now.min);
    if (s == null) return;
    _crowdAt = at;
    try {
      final rows = await cloud.relevesOf(today.iso, s);
      crowd = [
        for (final r in rows)
          if (r['owner'] != uid && campus.roomIds.contains(r['room']))
            Releve(
              r['room'] as String,
              Day.parse(r['day'] as String),
              r['slot'] as int,
              r['state'] == 'free',
              Wall.parseIso(r['at'] as String).min,
              id: r['local_id'] as String?,
            ),
      ];
      notifyListeners();
    } catch (e) {
      debugPrint('relevés partagés: $e');
    }
  }

  StudentDay get sday => StudentDay(
    campus,
    sp == null || campusGroup.isEmpty ? profile.group : campusGroup,
    own: merged.own,
    ownDays: merged.ownDays,
  );
  Decision? get decision => DecisionEngine(campus, sday, st).decide(now);
  bool get planB => decision?.isPlanB ?? false;
  String? get decRoom => decision?.room;
  Counts get counts => st.counts(now);

  /// The seeded notes (p.19, quiz, page counts) belong to their owner: they
  /// load only for the matching profile.
  bool get ownsSeed =>
      sp != null &&
      Profile(sp!.prenom, campusGroup).matches(user.student.owner);
  NotePage? get revPage =>
      ownsSeed ? user.student.page(user.student.revisionPage) : null;
  List<QuizItem> get quizItems {
    final p = revPage;
    return p == null ? const [] : ai.quiz(p.id);
  }

  int get revisionMinutes => campus.settings.revisionMinutes;
  List<String?> get lu => user.lu[revPage!.id]!;
  int get luCount => lu.where((t) => t != null && t.trim().isNotEmpty).length;
  Survey? get survey => st.surveyFor(now);
  List<Exam> get exams => merged.exams;
  List<Exam> get upcomingExams => upcoming(exams, today);
  Exam? get nearestExam => nearest(exams, today);

  /// Seeded pages (owner only) + pages captured on this device.
  int pagesOf(String m) =>
      (ownsSeed ? user.student.pageCounts[m] ?? 0 : 0) +
      (user.pageCounts[m] ?? 0);

  /// Pages captured on this device, all subjects.
  int get capturedPages => user.pageCounts.values.fold(0, (a, b) => a + b);
  /// The announcements for everyone and for the student's group.
  List<Announcement> get myAnnouncements => [
    for (final a in campus.announcements)
      if (a.cible == null || a.cible == campusGroup) a,
  ];

  /// The announcements of this student's list, newest first.
  List<Announcement> get annsSorted => [
    for (final a in myAnnouncements)
      if (!user.dismissedIds.contains(a.id)) a,
  ]
    ..sort(
      (a, b) => (b.at.day.compareTo(a.at.day) != 0
          ? b.at.day.compareTo(a.at.day)
          : b.at.min.compareTo(a.at.min)),
    );
  bool get hasUnread => annsSorted.any((a) => !user.readIds.contains(a.id));

  /// Opens an announcement's source (a test records the link instead).
  Future<bool> Function(Uri) openUrl = (u) =>
      launchUrl(u, mode: LaunchMode.externalApplication);

  /// The announcement whose whole text is shown (one without a source).
  String? openAnnouncement;

  /// A tap on an announcement: its source post, else its whole text.
  Future<void> openAnn(Announcement a) async {
    final u = a.url == null ? null : Uri.tryParse(a.url!);
    if (u != null && const {'http', 'https'}.contains(u.scheme)) {
      try {
        if (await openUrl(u)) return;
      } catch (e) {
        debugPrint('lien: $e');
      }
      showToast(S.lienImpossible);
      return;
    }
    openAnnouncement = openAnnouncement == a.id ? null : a.id;
    _render();
  }

  /// Removed from this phone's list only; others still see it.
  void dismiss(String id) {
    user.dismissedIds.add(id);
    unawaited(user.save());
    _render();
  }
  DayLineModel dayLine(String? room) => dayline(sday, now, room);

  // ------------------------------------------------------------ the card
  /// What the decision card is about now (trou, class, preview, holiday).
  DayView get view => dayView(campus, sday, now);

  /// The next teaching day, when the card is a preview of it.
  Day? get previewDay => view.kind == DayKind.preview ? view.day : null;

  /// The revision decision on the card: now during a trou, or the first trou
  /// of the next teaching day. Null otherwise: no room is proposed.
  Decision? get cardDecision {
    final v = view;
    final engine = DecisionEngine(campus, sday, st);
    return switch (v.kind) {
      DayKind.trou => engine.decide(now),
      DayKind.preview when v.day != null && v.trou != null => engine.decide(
        Wall(v.day!, v.trou!.start),
      ),
      _ => null,
    };
  }

  /// The line of the previewed day.
  DayLineModel? get nextDayLine {
    final day = previewDay;
    return day == null
        ? null
        : dayline(
            sday,
            // around that day's trou, the one the card proposes a room for
            Wall(day, view.trou?.start ?? campus.slots.first.start),
            cardDecision?.room,
            preview: true,
          );
  }

  /// Trust text of a room (Campy facts).
  String trustTxt(String n) {
    final t = now, s = st, sv = s.surveyFor(t);
    final svt = sv == null ? '' : F.hm(sv.at.min);
    if (s.releveConflict(n, t)) return AC(L.acReleveConflit);
    switch (s.status(n, t)) {
      case RoomStatus.ok:
        if (s.okSource(n, t) == OkSource.timetable) return Tpl.libreEdt;
        if (s.okSource(n, t) == OkSource.known) return Tpl.libreConnus;
        if (s.okSource(n, t) == OkSource.releve) {
          return Tpl.releveParToi(F.hm(s.releveFor(n, t)!.min));
        }
        if (s.okSource(n, t) == OkSource.crowd) {
          return Tpl.releveEtudiant(F.hm(s.crowdUsed(n, t)!.min));
        }
        if (s.freeUntil(n, t) == campus.slots.last.end) {
          return Tpl.libreTout(F.jourFull(t.day), svt);
        }
        if (planB && n == decRoom) return Tpl.planBTrust(svt);
        return Tpl.libreReleve(svt);
      case RoomStatus.occ when s.occByReleve(n, t):
        return Tpl.releveOcc(F.hm(s.releveFor(n, t)!.min));
      case RoomStatus.occ when s.occByCrowd(n, t):
        return Tpl.releveEtudiantOcc(F.hm(s.crowdUsed(n, t)!.min));
      case RoomStatus.occ when s.occByUser(n, t):
        return Tpl.occUser;
      case RoomStatus.me:
        return Tpl.meTrust(F.hm(s.checkinFor(n, t)!.min));
      case RoomStatus.rep:
        return Tpl.repTrust;
      case RoomStatus.soon:
        return Tpl.soonTrust(
          F.hm(campus.slots[s.bookingNext(n, t)!.slot].start),
        );
      case RoomStatus.occ:
        return sv != null && sv.occupied.contains(n)
            ? Tpl.occTrust(svt)
            : Tpl.occEdt;
      case RoomStatus.nv:
        return Tpl.nvTrust;
    }
  }

  AskContext get askContext {
    final d = decision, t = now;
    final room = d?.room;
    return AskContext(
      today: today,
      nowMin: t.min,
      exams: upcomingExams,
      nearest: nearestExam,
      group: profile.group,
      edtTool: merged.edtSource == EdtSource.profile
          ? Tpl.toolTonEdt
          : Tpl.edtGroupe(profile.group),
      examTool: examTool(upcomingExams),
      slots: campus.slots,
      classesToday: sday.classes(today),
      todayComplete: sday.complete(today),
      next: sday.nextClass(t),
      room: room,
      reported: d?.reportedFirst,
      roomTrust: room == null ? '' : trustTxt(room),
      roomEod:
          room != null &&
          d != null &&
          st.freeUntil(room, d.freeFrom) == campus.slots.last.end,
      counts: counts,
      avoided: d?.avoided == null
          ? null
          : (room: d!.avoided!.room, at: d.avoided!.at),
      surveyMin: survey?.at.min,
      annCount: annsSorted.length,
      latestUnread: annsSorted
          .where((a) => !user.readIds.contains(a.id))
          .firstOrNull
          ?.title,
    );
  }

  // ----------------------------------------------------------- UI state
  int screen = 1;
  int backTo = 2;
  int renderKey = 0;
  bool animate = true;
  bool offline = false;
  String? _selRoom;
  String? get selRoom =>
      _selRoom ?? decRoom ?? campus.studyRoomIds.firstOrNull;
  int? renderTrailHit;
  bool slipVisible = false; // "Bouclé" slip, for this home visit only
  Set<String> unreadAtEntry = {};
  ToastMsg? toast;
  int toastKey = 0;
  bool flipOut = false, flipIn = false;
  int scrollReq = 0;
  int stripKey = 0;

  void _consumeModeHit() {
    if (chat.modeHit) {
      stripKey++;
      chat.modeHit = false;
    }
  }

  // Capture
  String cap = 'shoot'; // shoot | res | reading | lu
  late String capFor;

  /// The subject a capture is for when there is no revision page: the
  /// nearest exam, else the class in progress / next, else À CONFIRMER.
  String get _capSubject =>
      revPage?.matiere ??
      nearestExam?.mat ??
      sday.inProgress(now)?.mat ??
      sday.nextClass(now)?.e.mat ??
      AC(L.acMatiere);
  PageReading? reading;
  String? photoPath;
  bool capBusy = false;
  int? edit;

  Timer? _choufTimer, _barkTimer, _toastTimer, _tick;
  int _lastMin = -1;

  /// "C'est parti" tapped while loading: done as soon as the app is ready.
  bool startWanted = false;
  StreamSubscription<void>? _recovery;
  bool _guidePending = false;

  void requestStart() => startWanted = true;

  Future<void> init() async {
    try {
      await campusRepo.load();
    } catch (e) {
      debugPrint('campus.json illisible: $e');
      initError = S.erreurDonnees;
      notifyListeners();
      return;
    }
    await user.load();
    await profiles.load(campus);
    if (outbox.enabled) await outbox.load();
    _chatSeed = ownsSeed;
    chat = ChatEngine(items: quizItems, ai: ai, today: () => today);
    await history.load();
    await supports.load();
    _restoreChat();
    capFor = _capSubject;
    final prefs = await SharedPreferences.getInstance();
    guideSeen = prefs.getBool(guideSeenKey) ?? false;
    if (profiles.onboarded) {
      // closed in the middle of the first guide: it is still due
      screen = !guideSeen && (prefs.getBool(guidePendingKey) ?? false)
          ? 11
          : _homeScreen;
      unawaited(profiles.clearDraft());
    } else {
      final d = await profiles.loadDraft();
      if (d != null) {
        ob = ObState(d);
        screen = 10;
      }
    }
    // with the cloud: every launch opens on the splash; "C'est parti" then
    // goes on with the session kept on the phone
    if (account != null) {
      staffRole = prefs.getString(roleKey);
      _guidePending = prefs.getBool(guidePendingKey) ?? false;
      screen = 1;
      ob = null;
      animate = false; // the splash is already on screen
      if (accountEmail != null && staff) admin.resume(staffRole!);
    }
    final lost = await _resumeCapture();
    ready = true;
    _startSyncTimer();
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      final m = now.min;
      if (m != _lastMin) {
        _lastMin = m;
        notifyListeners();
      }
    });
    notifyListeners();
    if (startWanted && screen == 1) startOnboarding();
    // the reset link of the e-mail opens the new password (also from closed)
    _recovery = account?.passwordRecovery.listen((_) => openNewPassword());
    if (lost != null) unawaited(_readPhoto(lost));
    unawaited(_afterLoad());
    unawaited(_resumePick());
  }

  // ----------------------------------------------------------- lost capture
  static const pendingKey = 'pendingCapture';

  /// Set when the app restarted after a capture whose photo is lost.
  bool capLost = false;

  Future<void> _savePending() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      pendingKey,
      jsonEncode({
        'matiere': capFor,
        'pageId': revPage?.id,
        'startedAt': clock.now().toIso8601String(),
      }),
    );
  }

  Future<void> _clearPending() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(pendingKey);
  }

  /// A capture was pending when the app was killed: reopen Capture with the
  /// recovered photo, or with "Photo perdue". Returns the recovered path.
  Future<String?> _resumeCapture() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(pendingKey);
      if (raw == null) return null;
      await prefs.remove(pendingKey);
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final at = DateTime.parse(j['startedAt'] as String);
      final age = clock.now().difference(at);
      if (age.isNegative || age > const Duration(minutes: 30)) return null;
      final p = photos;
      if (p == null) return null;
      String? path;
      try {
        path = await p.retrieveLost();
      } catch (e) {
        debugPrint('photo perdue: $e');
      }
      capFor = j['matiere'] as String? ?? _capSubject;
      backTo = screen == 1 || screen == 10 ? screen : _homeScreen;
      cap = 'shoot';
      reading = null;
      screen = 8;
      capLost = path == null;
      return path;
    } catch (e) {
      debugPrint('pendingCapture: $e');
      await _clearPending();
      return null;
    }
  }

  Future<void> _afterLoad() async {
    unawaited(outbox.start());
    unawaited(_startLive());
    if (cloud.enabled) {
      _crowdTimer = Timer.periodic(
        const Duration(minutes: 2),
        (_) => unawaited(refreshCrowd(force: true)),
      );
    }
    try {
      await reminders.init();
      await reminders.requestPermission();
      await _checkExact();
      await _dataChanged();
      final s = sync;
      if (s != null && s.enabled) {
        await s.watch((online) {
          final was = offline;
          offline = !online;
          if (was != offline && const {2, 3, 9}.contains(screen)) {
            show(_homeScreen, anim: false);
          }
          if (online) {
            s.run().then((ok) {
              if (ok) {
                _dataChanged();
                notifyListeners();
              }
            });
          }
          notifyListeners();
        });
      }
    } catch (e) {
      debugPrint('init: $e');
    }
  }

  /// Reschedule reminders and announce unseen announcements. On the very
  /// first launch the current announcements are only marked as seen.
  String? _pushKey;

  /// Gives the phone's class to the server push, when it changed.
  Future<void> _registerPush() async {
    if (sp == null) return;
    final key = '$groupId|${user.notif}|${cloud.uid}';
    if (key == _pushKey) return;
    _pushKey = key;
    final ok = await push.register(
      groupId.isEmpty ? null : groupId,
      annonces: user.notif,
    );
    if (!ok) _pushKey = null; // the next change tries again
  }

  Future<void> _dataChanged() async {
    unawaited(_registerPush());
    await reminders.rescheduleExams(exams, user.toggles, clock.now());
    // already notified while the app was closed
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    user.notifiedIds.addAll(prefs.getStringList(bgNotifiedKey) ?? const []);
    if (user.firstLaunch) {
      user.notifiedIds.addAll([for (final a in myAnnouncements) a.id]);
      user.firstLaunch = false;
    } else {
      for (final a in annsSorted.reversed) {
        if (!user.notifiedIds.contains(a.id)) {
          // with server push the announcement has already been notified
          if (user.notif &&
              !user.readIds.contains(a.id) &&
              !(prefs.getBool(pushOnKey) ?? false)) {
            await reminders.announce(a);
          }
          user.notifiedIds.add(a.id);
        }
      }
    }
    await user.save();
  }

  /// After a load or a sync of the campus data (tests call it directly).
  @visibleForTesting
  Future<void> dataChanged() => _dataChanged();

  @override
  void dispose() {
    outbox.dispose();
    _syncTimer?.cancel();
    _live?.cancel();
    _campusLive?.cancel();
    _campusSoon?.cancel();
    _recovery?.cancel();
    _crowdTimer?.cancel();
    _choufTimer?.cancel();
    _barkTimer?.cancel();
    _quickTimer?.cancel();
    _toastTimer?.cancel();
    _tick?.cancel();
    sync?.dispose();
    super.dispose();
  }

  bool get _rm => reduceMotion;
  int get _homeScreen => offline ? 9 : (planB ? 3 : 2);

  void buzz() {
    if (!_rm) HapticFeedback.lightImpact();
  }

  // ----------------------------------------------------------- router
  /// Port of show(n, opts).
  void show(int n, {bool anim = true, bool bottom = false}) {
    if (n != 7 && screen == 7) {
      final c = chat.cur;
      if (c != null && (c.phase == Phase.chouf || c.phase == Phase.graded)) {
        _choufTimer?.cancel();
        c.phase = Phase.gm;
      }
    }
    if (n == 2 || n == 3 || n == 9) n = _homeScreen;
    if (n == 5) roomSheetHidden = false;
    // the pickers start again on today / now
    if (n != 4) coursDay = null;
    if (n != 5) salleAt = null;
    if (n != 6) annCat = null;
    screen = n;
    if (n == 6) {
      unreadAtEntry = {
        for (final a in myAnnouncements)
          if (!user.readIds.contains(a.id)) a.id,
      };
      user.readIds.addAll(unreadAtEntry);
      user.save();
    }
    toast = null;
    _toastTimer?.cancel();
    renderTrailHit = chat.trailHit;
    chat.trailHit = null;
    if (n == 2 || n == 3 || n == 9) {
      slipVisible = chat.boucle && n != 9;
      chat.boucle = false; // single slip: gone at the next visit
    }
    animate = anim;
    if (anim) renderKey++;
    if (n == 7) scrollReq++;
    if (anim && const {1, 2, 3, 9}.contains(n)) {
      Future.delayed(const Duration(milliseconds: 40), buzz);
    }
    _consumeModeHit();
    notifyListeners();
    if (const {2, 3, 5, 9}.contains(n)) unawaited(refreshCrowd());
    if (const {2, 3, 4, 5, 6, 9}.contains(n)) _autoSync();
  }

  // ------------------------------------------------------------ refresh
  /// A pull-down refresh is running (the spinner shows).
  bool refreshing = false;
  DateTime? refreshedAt;

  /// The spinner never outlasts this: after it the cached data stays and the
  /// work goes on in the background.
  static const refreshCap = Duration(seconds: 5);

  /// Pulling the current screen down: only the data that screen shows.
  /// Campus data (rooms, announcements, exams) = one conditional request;
  /// relevés = one small query; the student's own profile = one query.
  Future<void> refresh() async {
    if (refreshing) return;
    refreshing = true;
    notifyListeners();
    final sw = Stopwatch()..start();
    final scr = screen;
    Future<void> work() async {
      switch (scr) {
        case 1 || 2 || 3 || 5 || 9:
          await Future.wait([runSync(timeout: refreshCap), refreshCrowd(force: true)]);
        case 4:
          await Future.wait([runSync(timeout: refreshCap), _restoreProfile()]);
        case 6:
          await runSync(timeout: refreshCap);
        default:
          break; // Campy, Matières: all on the phone
      }
    }

    final job = work();
    try {
      await job.timeout(refreshCap);
    } on TimeoutException {
      // slow network: the cached data stays, the work retries quietly
      unawaited(job.then((_) {}, onError: (_) {}));
      Timer(const Duration(seconds: 10), () => unawaited(runSync()));
    } catch (e) {
      debugPrint('refresh: $e');
    } finally {
      refreshing = false;
      refreshedAt = clock.now();
      notifyListeners();
    }
    debugPrint('refresh screen $scr: ${sw.elapsedMilliseconds} ms');
  }

  /// Opening a screen: a quiet campus sync when the last one is old.
  void _autoSync() {
    final last = _syncAt;
    if (last == null || DateTime.now().difference(last) >= syncDebounce) {
      unawaited(runSync());
    }
  }

  StreamSubscription<void>? _live;

  /// Supabase Realtime: another student's relevé reaches this phone at once.
  Future<void> _startLive() async {
    if (!cloud.enabled || _live != null) return;
    if (cloud.uid == null && !await cloud.signIn()) return;
    _live = cloud.releveChanges.listen(
      (_) => unawaited(refreshCrowd(force: true)),
    );
    // the admin changed something: read it again at once
    _campusLive = cloud.campusChanges.listen((_) {
      _campusSoon?.cancel();
      _campusSoon = Timer(
        const Duration(milliseconds: 400),
        () => unawaited(runSync()),
      );
    });
  }

  StreamSubscription<void>? _campusLive;
  Timer? _campusSoon;

  /// Bottom nav / data-go.
  void goTo(String v) {
    void go() => show(v == 'now' ? _homeScreen : int.parse(v));
    if (screen == 10 && ob != null && ob!.editing) {
      unawaited(obSave().then((_) {
        ob = null;
        go();
      }));
      return;
    }
    go();
  }

  // ----------------------------------------------------------- first guide
  static const guideSeenKey = 'guide_seen', guidePendingKey = 'guide_pending';
  bool guideSeen = false;
  int guideStep = 0;

  Future<void> _setGuide({bool pending = false, bool seen = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (pending) await prefs.setBool(guidePendingKey, true);
    if (seen) {
      guideSeen = true;
      await prefs.setBool(guideSeenKey, true);
      await prefs.remove(guidePendingKey);
    }
  }

  void guidePage(int i) {
    guideStep = i;
    _render();
  }

  /// "Passer" or "Commencer": the guide never comes back for this account.
  void finishGuide() {
    unawaited(_setGuide(seen: true));
    unawaited(account?.setGuideSeen());
    guideSeen = true;
    show(_homeScreen);
  }

  void _render() {
    animate = false;
    if (screen == 7) scrollReq++;
    _consumeModeHit();
    _saveChat();
    notifyListeners();
  }

  // ----------------------------------------------------------- conversations
  /// Every Campy conversation, saved on the phone.
  final ChatHistory history = ChatHistory();

  /// The sheet open over Campy: 'history' | 'attach'.
  String? campySheet;

  /// What a message showed, kept as shown (a router answer is recomputed
  /// while it is on screen).
  final Expando<ChatLine> _lines = Expando();
  final Expando<Msg> _msgs = Expando();

  ChatLine _lineOf(Msg m) => _lines[m] ??= () {
    if (m.t == 'user') return ChatLine(true, m.text!);
    final c = m.custom;
    if (c != null) return ChatLine(false, c.dj, ok: c.ok, note: c.note);
    final a =
        m.answer ??
        (m.key != null
            ? ai.answer(m.key!, askContext, lang: langOf(m.text ?? ''))
            : ai.route(m.text!, askContext));
    return ChatLine(false, _plain([a.dj, if (!a.ai) ...a.facts].join('\n')));
  }();

  Msg _msgOf(ChatLine l) => _msgs[l] ??= () {
    final m = l.student
        ? Msg('user', text: l.text)
        : Msg(
            'ans',
            custom: Custom(l.text, ok: l.ok, note: l.note),
            said: l.text,
          );
    _lines[m] = l;
    return m;
  }();

  void _saveChat() {
    final msgs = chat.askMsgs.toList();
    if (msgs.isEmpty) return;
    var c = history.current;
    if (c == null) {
      c = Conversation(newLocalId(), clock.now().toIso8601String());
      history.all.add(c);
      history.currentId = c.id;
    }
    c
      ..lines = [for (final m in msgs) _lineOf(m)]
      ..photo = chat.photo
      ..photoAt = chat.photoAt
      ..page = chat.page
      ..pageQuiz = chat.pageQuiz
      ..offer = chat.offer;
    unawaited(history.save());
  }

  void _restoreChat() {
    final c = history.current;
    if (c == null) return;
    chat.restoreAsk(
      [for (final l in c.lines) _msgOf(l)],
      c.photo,
      c.photoAt,
      page: c.page,
      pageQuiz: c.pageQuiz,
      offer: c.offer,
    );
  }

  /// History: the conversation held down (menu) or about to be deleted.
  String? historyMenu, historyConfirm;

  void openHistory() {
    campySheet = 'history';
    historyMenu = historyConfirm = null;
    _render();
  }

  void askHistoryMenu(String id) {
    historyMenu = id;
    buzz();
    _render();
  }

  void askDelete(String id) {
    historyMenu = null;
    historyConfirm = id;
    _render();
  }

  void closeHistoryAsk() {
    historyMenu = historyConfirm = null;
    _render();
  }

  /// "Oui": that conversation only.
  Future<void> deleteConversation() async {
    final id = historyConfirm;
    if (id == null) return;
    historyConfirm = null;
    if (id == history.currentId) {
      _askEpoch++;
      chat.clearAsk();
    } else {
      _saveChat();
    }
    await history.remove(id);
    _render();
    if (outbox.enabled) {
      try {
        await outbox.flush();
        await cloud.deleteConversation(id);
      } catch (e) {
        debugPrint('conversation: $e');
      }
    }
  }

  void openAttach() {
    if (docSource == null || chat.chat != Chat.ask || chat.thinking) return;
    if (attached.length >= maxDocs) return showToast(S.quatreMax);
    campySheet = 'attach';
    _render();
  }

  void closeCampySheet() {
    campySheet = null;
    historyMenu = historyConfirm = null;
    _render();
  }

  /// A conversation of the list, to read and continue.
  void openConversation(String id) {
    _saveChat();
    _askEpoch++;
    campySheet = null;
    history.currentId = id;
    _restoreChat();
    unawaited(history.save());
    _render();
  }

  void showToast(String msg, [(String, String)? action]) {
    _toastTimer?.cancel();
    toast = ToastMsg(msg, action);
    toastKey++;
    _toastTimer = Timer(
      Duration(milliseconds: action != null ? 6000 : 2600),
      () {
        toast = null;
        notifyListeners();
      },
    );
    notifyListeners();
  }

  void runAct(String act) {
    if (act.startsWith('here:')) return here(act.substring(5));
    if (act.startsWith('go:')) return go(act.substring(3));
    switch (act) {
      case 'wa9f':
        return wa9f();
      case 'full':
        return full();
      case 'go4':
        return show(4);
      case 'go5':
        return show(5);
      case 'go6':
        return show(6);
    }
  }

  // ----------------------------------------------------------- actions
  Mark _mark(String room) =>
      Mark(room, today, slotAt(campus.slots, now.min) ?? -1, now.min);

  void go(String room) => showToast(Tpl.directionBonne(room, profile.name), (
    S.jySuis,
    'here:$room',
  ));

  void here(String room) {
    user.checkins.add(_mark(room));
    user.save();
    toast = null;
    showToast(Tpl.verifieeParToi(room, F.hm(now.min)));
  }

  /// Seconds left of the « 2 min quiz » (null: none running).
  int? quickLeft;
  Timer? _quickTimer;

  /// « 2 min quiz »: one question of the student's own materials, two
  /// minutes to answer, "Juste" or "Pas tout à fait".
  void bark() {
    final own = <PhotoQuestion>[
      for (final s in supports.all) ...s.questions,
      ...chat.pageQuiz,
    ];
    if (own.isEmpty && quizItems.isNotEmpty) return _startQuiz(bark: true);
    if (chat.chat != Chat.ask) chat.wa9f();
    newConversation();
    if (own.isEmpty) {
      chat.say(S.quizSansSupport);
      show(7);
      return;
    }
    chat.askBegin(S.bark);
    chat.thinking = false;
    chat.revient = Tpl.revientLe(today.add(2));
    // another one each time: the least recently asked comes first
    chat.photoStart([own[_quickAsked++ % own.length]]);
    quickLeft = 120;
    _quickTimer?.cancel();
    _quickTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = quickLeft;
      if (left == null || !chat.photoQuiz) {
        quickLeft = null;
        t.cancel();
      } else if (screen == 7) {
        quickLeft = left - 1;
        if (quickLeft == 0) {
          quickLeft = null;
          t.cancel();
          chat.stopPhotoQuiz();
          chat.say(S.barkFetet);
        }
        _render();
      }
    });
    show(7);
  }

  int _quickAsked = 0;
  void raja3ni() => _startQuiz();
  void full() => _startQuiz();
  void commencer() => _startQuiz();

  void _startQuiz({bool bark = false}) {
    if (quizItems.isEmpty) return cam();
    _choufTimer?.cancel();
    _barkTimer?.cancel();
    chat.startQuiz(bark: bark);
    show(7);
    if (bark) _startBark();
  }

  void wa9f() {
    chat.wa9f();
    _render();
  }

  void kammel() {
    chat.kammel();
    _render();
  }

  void cam() {
    backTo = screen;
    cap = 'shoot';
    capFor = _capSubject;
    chat.cam();
    final p = revPage;
    if (p != null) user.lu[p.id] = [for (final l in p.lignes) l.txt];
    edit = null;
    reading = null;
    show(8);
  }

  void capalgo() {
    final e = nearestExam;
    if (e == null) return;
    backTo = screen;
    cap = 'shoot';
    capFor = e.mat;
    reading = null;
    show(8);
  }

  void notfree() {
    final r = decRoom;
    if (r == null) return;
    void apply() {
      user.reports.add(_mark(r));
      user.save();
    }

    if (_rm) {
      apply();
      return show(3);
    }
    flipOut = true;
    notifyListeners();
    Timer(const Duration(milliseconds: 150), () {
      flipOut = false;
      apply();
      flipIn = true;
      show(3);
      Timer(const Duration(milliseconds: 160), () => flipIn = false);
    });
  }

  void undo() {
    final rep = decision?.reportedFirst;
    if (rep == null) return;
    final s = slotAt(campus.slots, now.min);
    user.reports.removeWhere(
      (m) => m.room == rep && m.day == today && m.slot == s,
    );
    user.save();
    show(2);
    showToast(Tpl.annule(rep));
  }

  void notfree2() {
    _selRoom = decRoom;
    show(5, anim: false);
    showToast(S.voiciSalles);
  }

  /// "Libre maintenant" / "Occupée": a relevé of [room] for the current
  /// slot only (replaces this slot's previous relevé of the room).
  void releve(String room, bool free) {
    final s = slotAt(campus.slots, now.min);
    if (s == null) return;
    // one relevé per room / day / slot: a change updates the same row
    final prev = user.releves
        .where((r) => r.room == room && r.day == today && r.slot == s)
        .firstOrNull;
    user.releves
      ..removeWhere((r) => r.room == room && r.day == today && r.slot == s)
      ..add(
        Releve(room, today, s, free, now.min, id: prev?.id ?? newLocalId()),
      );
    final r = user.releves.last;
    outbox.add(CloudTables.releves, {
      'local_id': r.id,
      'room': room,
      'day': today.iso,
      'slot': s,
      'state': free ? 'free' : 'occupied',
      'at': '${today.iso}T${F.hm(now.min)}:00+01:00',
    });
    user.save();
    _selRoom = room;
    buzz();
    showToast(
      Tpl.releveToast(
        room,
        free ? S.libreMaintenant : S.occupee,
        F.hm(now.min),
      ),
    );
  }

  void pick(String room) {
    _selRoom = room;
    roomSheetHidden = false;
    _render();
  }

  /// The room sheet of Salles, pulled down by the student.
  bool roomSheetHidden = false;
  void hideRoomSheet() {
    roomSheetHidden = true;
    _render();
  }

  /// Annonces: the category shown (null = all).
  String? annCat;
  void setAnnCat(String? c) {
    annCat = c;
    _render();
  }

  /// Cours: the weekday tab (today's by default; Monday on a Sunday).
  int? coursDay;
  int get coursWeekday => coursDay ?? (today.weekday <= 6 ? today.weekday : 1);
  void pickCoursDay(int wd) {
    coursDay = wd;
    _render();
  }

  /// The coming date of a weekday (today included).
  Day dateOfWeekday(int wd) => today.add((wd - today.weekday) % 7);

  /// Salles: the chosen day and slot; null = now.
  ({Day day, int slot})? salleAt;
  void pickSalleDay(int? wd) {
    salleAt = wd == null
        ? null
        : (
            day: dateOfWeekday(wd),
            slot: salleAt?.slot ?? slotAt(campus.slots, now.min) ?? 0,
          );
    _render();
  }

  void pickSalleSlot(int slot) {
    final at = salleAt;
    if (at == null) return;
    salleAt = (day: at.day, slot: slot);
    _render();
  }

  /// The next class of the published week and the student's courses, holidays
  /// skipped (two weeks ahead at most).
  ({Day day, TimetableEntry e})? get nextListedClass {
    for (var i = 0; i <= 14; i++) {
      final d = today.add(i);
      if (campus.holidays.any(
        (h) => d.compareTo(h.from) >= 0 && d.compareTo(h.to) <= 0,
      )) {
        continue;
      }
      for (final e in sday.classes(d)) {
        if (i > 0 || e.startMin(campus.slots) > now.min) return (day: d, e: e);
      }
    }
    return null;
  }

  /// Cours: the exam whose detail is open.
  String? openExam;
  void toggleExam(String id) {
    openExam = openExam == id ? null : id;
    _render();
  }

  void tog(String examId, String tag) {
    final m = user.toggles.putIfAbsent(examId, () => Map.of(defaultToggles));
    m[tag] = !(m[tag] ?? defaultToggles[tag]!);
    user.save();
    reminders.rescheduleExams(exams, user.toggles, clock.now());
    notifyListeners();
  }

  bool togOn(String examId, String tag) =>
      user.toggles[examId]?[tag] ?? defaultToggles[tag]!;

  bool get notifOn => user.notif;
  void notif() {
    user.notif = !user.notif;
    user.save();
    unawaited(_registerPush());
    notifyListeners();
  }

  /// A typed question: campy-chat when it is reachable.
  void ask(String q) {
    if (chat.chat != Chat.ask) return;
    chat.askBegin(q);
    _render();
    _answerAsk(q);
  }

  /// Bumped by "Nouvelle conversation": a reply still on its way is dropped.
  int _askEpoch = 0;

  // ------------------------------------------------------------ attachments
  /// Picked with "+", shown with a text field: nothing leaves before
  /// "Envoyer".
  List<PickedDoc> attached = [];

  // ------------------------------------------------------------ matières
  /// The course materials of the student, per subject.
  final SupportStore supports = SupportStore();

  /// The subject whose gallery is open (null = the list of subjects).
  String? matiere;
  bool matSheet = false, matBusy = false;
  String? matMsg;

  /// The subjects of the student's timetable, then any other holding materials.
  List<String> get subjects {
    final out = <String>[];
    for (final e in merged.own) {
      if (!out.contains(e.mat)) out.add(e.mat);
    }
    // a subject that left the timetable keeps its gallery (archived)
    for (final s in supports.all) {
      if (!out.contains(s.subject)) out.add(s.subject);
    }
    return [
      for (final s in out)
        if (!supports.hidden.contains(s)) s,
    ];
  }

  /// In the timetable now (else its gallery is archived).
  bool inTimetable(String subject) => merged.own.any((e) => e.mat == subject);

  /// The deletion waiting for "Oui": 'one' (a material, [matIndex] 1-based),
  /// 'gallery' or 'subject'.
  String? matAsk;
  int matIndex = 0;

  void askMatDelete(String kind, [int index = 0]) {
    matAsk = kind;
    matIndex = index;
    matSheet = false;
    _render();
  }

  void cancelMatDelete() {
    matAsk = null;
    _render();
  }

  Future<void> confirmMatDelete() async {
    final s = matiere, kind = matAsk;
    matAsk = null;
    if (s == null || kind == null) return _render();
    final mine = supports.of(s);
    final gone = switch (kind) {
      'one' => [if (matIndex >= 1 && matIndex <= mine.length) mine[matIndex - 1]],
      _ => mine,
    };
    for (final x in gone) {
      try {
        await File(x.path).delete();
      } catch (_) {}
    }
    switch (kind) {
      case 'one':
        for (final x in gone) {
          await supports.remove(x.id);
        }
      case 'gallery':
        await supports.clearGallery(s);
      case 'subject':
        await supports.removeSubject(s);
        matiere = null;
    }
    _render();
  }

  void openMatieres() {
    viewAt = null;
    matiere = null;
    matSheet = false;
    matMsg = null;
    show(12);
  }

  void openMatiere(String s) {
    matiere = s;
    matMsg = null;
    _render();
  }

  /// The material open full screen (index in the subject's gallery).
  int? viewAt;
  void openViewer(int i) {
    viewAt = i;
    _render();
  }

  void closeViewer() {
    viewAt = null;
    _render();
  }

  void openSupportSheet() {
    matSheet = true;
    _render();
  }

  void closeSupportSheet() {
    matSheet = false;
    _render();
  }

  /// "+" of a gallery: [source] 'camera' | 'gallery' | 'pdf'.
  Future<void> addSupport(String source) async {
    final s = matiere, src = docSource;
    matSheet = false;
    _render();
    if (s == null || src == null) return;
    PickedDoc? doc;
    await _pendingPick({'for': 'support', 'matiere': s});
    try {
      doc = switch (source) {
        'camera' => await src.camera(),
        'pdf' => await src.pdf(),
        _ => await src.gallery(),
      };
    } catch (e) {
      debugPrint('support: $e');
    }
    await _pendingPick(null);
    if (doc != null) await _addSupportDoc(s, doc);
  }

  /// A file goes into the gallery of [subject] (numbered by its place), and
  /// is read so that Campy can answer from it.
  Future<void> _addSupportDoc(
    String subject,
    PickedDoc doc, {
    String from = 'gallery',
  }) async {
    matBusy = true;
    matMsg = null;
    _render();
    final kept = await user.storeImport(doc.path, doc.ext) ?? doc.path;
    var text = '';
    var questions = <PhotoQuestion>[];
    if (!docs.active) {
      matMsg = S.docReseau;
    } else {
      final json = await _readNotesOf(doc, kept: kept);
      final t = json['text'];
      if (json['unreadable'] != true && t is String) text = t.trim();
      questions = readNotes(json);
      if (text.isEmpty) matMsg = _serviceNotice(json) ?? S.supportIllisible;
    }
    await supports.add(
      Support(
        id: newLocalId(),
        subject: subject,
        path: kept,
        ext: doc.ext,
        at: clock.now().toIso8601String(),
        text: text,
        from: from,
        questions: questions,
      ),
    );
    matBusy = false;
    _render();
  }

  /// The subject a sentence names (its name or abbreviation), if any.
  String? subjectIn(String q) {
    final t = normW(q);
    for (final e in merged.own) {
      for (final n in [e.mat, ?e.court]) {
        final k = normW(n);
        if (k.trim().length >= 3 && t.contains(k)) return e.mat;
      }
    }
    return null;
  }

  /// What Campy answers from: the materials of the subject the question is
  /// about, numbered as in the gallery.
  String supportPage(String q) {
    final s = subjectIn(q);
    if (s == null) return '';
    final b = StringBuffer();
    for (final (i, x) in supports.of(s).indexed) {
      if (x.text.isNotEmpty) b.write('[Support ${i + 1}] ${x.text}\n\n');
    }
    final all = b.toString().trim();
    return all.length > maxPage ? all.substring(0, maxPage) : all;
  }

  /// Campy's "+": photos and PDFs (several at once), or one camera shot.
  Future<void> attach({bool camera = false}) async {
    campySheet = null;
    final src = docSource;
    if (src == null || chat.chat != Chat.ask || chat.thinking) return;
    _render();
    var picked = <PickedDoc>[];
    await _pendingPick({'for': 'campy'});
    try {
      picked = camera ? [?await src.camera()] : await src.pickFiles();
    } catch (e) {
      debugPrint('photo: $e');
    }
    await _pendingPick(null);
    _addAttached(picked);
  }

  void _addAttached(List<PickedDoc> picked) {
    if (picked.isEmpty) return;
    final all = [...attached, ...picked];
    attached = all.take(maxDocs).toList();
    if (all.length > maxDocs) showToast(S.quatreMax);
    _render();
  }

  void detach(int i) {
    attached = [...attached]..removeAt(i);
    _render();
  }

  void cancelAttached() {
    attached = [];
    _render();
  }

  /// "Envoyer": every file and the message, together.
  Future<void> sendAttached(String message) async {
    final docs0 = attached;
    if (docs0.isEmpty || chat.chat != Chat.ask || chat.thinking) return;
    attached = [];
    final msg = message.trim();
    final epoch = _askEpoch;
    final shown = [
      if (msg.isNotEmpty) msg,
      Tpl.fichiers(docs0.length, docs0.where((d) => d.ext == 'pdf').length),
    ].join('\n');
    chat.offer = false;
    chat.stopPhotoQuiz();
    chat.askBegin(shown);
    _render();
    if (!docs.active) {
      chat.say(S.campyHorsLigne);
      return _render();
    }
    final read = <Map<String, dynamic>>[], keptAs = <String>[];
    for (final d in docs0) {
      final kept = await user.storeImport(d.path, d.ext) ?? d.path;
      keptAs.add(kept);
      read.add(await _readNotesOf(d, kept: kept));
      if (epoch != _askEpoch) return;
    }
    final texts = [
      for (final j in read)
        if (j['unreadable'] != true && j['text'] is String)
          (j['text'] as String).trim(),
    ].where((t) => t.isNotEmpty).toList();
    if (texts.isEmpty) {
      final service = read.map(_serviceNotice).nonNulls.firstOrNull;
      final pdf = docs0.every((d) => d.ext == 'pdf');
      chat.say(service ?? (pdf ? S.docCoursIllisible : S.imageIllisible));
      return _render();
    }
    // the files join the gallery of the subject the message names
    final subject = subjectIn(msg) ?? S.autres;
    for (final (i, j) in read.indexed) {
      final t = j['text'];
      if (j['unreadable'] == true || t is! String || t.trim().isEmpty) continue;
      unawaited(
        supports.add(
          Support(
            id: newLocalId(),
            subject: subject,
            path: keptAs[i],
            ext: docs0[i].ext,
            at: clock.now().toIso8601String(),
            text: t.trim(),
            from: 'campy',
            questions: readNotes(j),
          ),
        ),
      );
    }
    final page = texts.join('\n\n');
    chat.page = page.length > maxPage ? page.substring(0, maxPage) : page;
    // at most 3 questions, taken from each file in turn
    final sets = read.map(readNotes).toList();
    chat.pageQuiz = [
      for (var i = 0; i < 3; i++)
        for (final set in sets)
          if (i < set.length) set[i],
    ].take(3).toList();
    _logLines([shown]);
    if (asksQuiz(msg)) return _pageQuiz(msg);
    if (asksStudyMethod(msg)) return _coach(msg);
    // explain first; the quiz only if the student says yes
    await _answerAsk(
      msg.isEmpty ? S.expliquePage : msg,
      explain: true,
    );
  }

  static const maxPage = 6000;

  String _in(Map<String, String> m, String q) => m[tongue(q)] ?? m['fr']!;

  void _sayTo(String q, String text) {
    chat.askEnd(q, answer: _said(text), said: text);
    _render();
  }

  /// "T7eb nquizik 3lih ?", once, after an explanation.
  void _offer(String q) {
    chat.offer = true;
    chat.say(_in(S.offreQuiz, q));
    _render();
  }

  /// The quiz: the student asked for it or said yes. Only on their own page.
  void _pageQuiz(String q) {
    chat.thinking = false;
    chat.revient = Tpl.revientLe(today.add(2));
    if (chat.pageQuiz.isNotEmpty) {
      chat.photoStart(chat.pageQuiz);
      _render();
      return;
    }
    if (quizItems.isNotEmpty) return _startQuiz();
    _sayTo(q, _in(S.coachSansPage, q));
  }

  /// A method or a plan is asked: one concrete next step on their own notes.
  void _coach(String q) {
    final has = chat.pageQuiz.isNotEmpty || quizItems.isNotEmpty;
    _sayTo(q, _in(has ? S.coachAvecPage : S.coachSansPage, q));
  }

  /// "Changer de sujet": the quiz stops here.
  void stopQuiz() {
    chat.offer = false;
    if (chat.chat != Chat.ask) {
      chat.wa9f();
    } else if (chat.photoQuiz) {
      chat.stopPhotoQuiz();
      chat.say(S.quizArrete['aeb']!);
    }
    _render();
  }

  // ------------------------------------------------ a pick that lost the app
  static const pickKey = 'pendingPick';

  /// What the picker is open for, in case Android kills the app meanwhile.
  Future<void> _pendingPick(Map<String, Object?>? what) async {
    final prefs = await SharedPreferences.getInstance();
    if (what == null) {
      await prefs.remove(pickKey);
    } else {
      await prefs.setString(
        pickKey,
        jsonEncode({...what, 'at': clock.now().toIso8601String()}),
      );
    }
  }

  /// The app restarted while a picker was open: back where the student was,
  /// with what was picked.
  Future<void> _resumePick() async {
    final src = docSource;
    if (src == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(pickKey);
      if (raw == null) return;
      await prefs.remove(pickKey);
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final age = clock.now().difference(DateTime.parse(j['at'] as String));
      if (age.isNegative || age > const Duration(minutes: 30)) return;
      if (j['for'] == 'support') {
        final s = j['matiere'] as String;
        matiere = s;
        show(12);
        var found = await src.lost();
        if (found.isEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          found = await src.lost();
        }
        if (found.isNotEmpty) await _addSupportDoc(s, found.first);
        return;
      }
      final campy = j['for'] == 'campy';
      if (campy) {
        show(7);
      } else {
        if (j['editing'] == true) {
          mesDonnees();
        } else if (ob == null) {
          startOnboarding();
        }
        if (ob == null) return;
        obGoto(j['step'] as int);
      }
      var docs0 = await src.lost();
      if (docs0.isEmpty) {
        // the activity may deliver its result a moment after the start
        await Future<void>.delayed(const Duration(milliseconds: 600));
        docs0 = await src.lost();
      }
      if (docs0.isEmpty) return;
      // the network state is not known yet just after a start
      for (var i = 0; !campy && i < 20 && !docs.active; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      if (campy) {
        _addAttached(docs0);
      } else {
        await obImportDocs(docs0.take(maxDocs).toList());
      }
    } catch (e) {
      debugPrint('choix perdu: $e');
    }
  }

  /// doc-extract, kind "notes": the student's own course page or PDF.
  Future<Map<String, dynamic>> _readNotesOf(PickedDoc doc, {String? kept}) async {
    kept ??= await user.storeImport(doc.path, doc.ext);
    try {
      return await docs
          .extract(
            (path: kept ?? doc.path, ext: doc.ext, mime: doc.mime),
            kind: 'notes',
            group: groupId,
            rooms: campus.roomIds,
            slots: [
              for (final s in campus.slots) [F.hm(s.start), F.hm(s.end)],
            ],
          )
          .timeout(docTimeout);
    } catch (_) {
      return {'unreadable': true, 'error': 'timeout'};
    }
  }

  /// A failed service is said as such, never as "unreadable". Null when the
  /// document itself could not be read.
  static String? _serviceNotice(Map<String, dynamic> json) =>
      switch (json['error']) {
        'quota' => S.campyLimite,
        'busy' || 'llm' || 'timeout' || 'auth' => S.campyOccupe,
        'network' || 'off' => S.campyHorsLigne,
        _ => null,
      };

  /// Student then Campy lines of a revision → campy_messages.
  void _logLines(List<String> lines) {
    if (!outbox.enabled) return;
    for (var i = 0; i < lines.length; i++) {
      _logMsg('quiz', i == 0 ? 'student' : 'campy', lines[i], {
        'conv': ?history.currentId,
      });
    }
  }

  /// A wrong answer: the chapter comes back in two days.
  void _scheduleRevision(String mat, String question) => unawaited(
    reminders.revision(
      id: clock.now().millisecondsSinceEpoch ~/ 1000,
      at: clock.now().add(const Duration(hours: 48)),
      title: Tpl.revisionPageTitre(mat),
      body: Tpl.revisionPageCorps(question),
    ),
  );

  /// The subject of the page being revised in the chat.
  String _revising = '';

  static Answer _said(String text) =>
      Answer(key: 'general', dj: text, ai: true, general: true, lang: 'fr');

  void newConversation() {
    _saveChat();
    _askEpoch++;
    campySheet = null;
    history.currentId = null;
    chat.clearAsk();
    unawaited(history.save());
    _render();
  }

  /// Every material read, numbered, up to what one question may carry.
  String allSupports() {
    final b = StringBuffer();
    for (final (i, x) in supports.all.indexed) {
      if (x.text.isNotEmpty) b.write('[Support ${i + 1}] ${x.text}\n\n');
    }
    final all = b.toString().trim();
    return all.length > maxPage ? all.substring(0, maxPage) : all;
  }

  /// "J'ai cours demain ?", "quelle salle est libre à 11:50 ?": answered on
  /// the phone from the published week, exams and rooms — exact, and it works
  /// offline. Null for any other question.
  @visibleForTesting
  Answer? publishedAnswer(String q) {
    if (asksExplain(q)) return null;
    final key = router.route(q);
    final ahead = daysAhead(q, today.weekday);
    final time = askedTime(q);
    final lang = tongue(q);
    String say(String fr, String aeb, String en) =>
        lang == 'aeb' ? aeb : (lang == 'en' ? en : fr);
    final slots = campus.slots;
    // a greeting is answered by the model; offline only, a short hello back
    if (!llm.active) {
      if (greeting(q) case final hello?) {
        return Answer(key: 'greet', dj: hello);
      }
    }
    // "tomorrow" is the next day with classes (a Saturday asks about Monday)
    final next = saysTomorrow(q)
        ? nextTeachingDay(campus, sday, today)
        : null;
    final day = next ?? today.add(ahead ?? 0);
    final holiday = campus.holidays.any(
      (h) => day.compareTo(h.from) >= 0 && day.compareTo(h.to) <= 0,
    );

    if (key == 'salles' && time != null) {
      final i = slots.indexWhere((x) => time < x.end);
      final String text;
      if (i < 0 || day.weekday == 7) {
        text = say(
          'Pas de créneau de cours à ce moment-là.',
          'Ma fama 7atta créneau fil wa9t hedha.',
          'There is no class slot at that time.',
        );
      } else {
        final free = [
          for (final r in campus.studyRoomIds)
            if (st.taking(r, day, i).isEmpty) r,
        ];
        final head = say(
          'Salles libres ${F.dayCaps(day)} · ${F.slot(slots[i])} (ni cours ni examen, ${free.length} sur ${campus.studyRoomIds.length}) :',
          'Salles el ferghin ${F.dayCaps(day)} · ${F.slot(slots[i])} (la cours la examen, ${free.length} men ${campus.studyRoomIds.length}) :',
          'Free rooms ${F.dayCaps(day)} · ${F.slot(slots[i])} (no class, no exam, ${free.length} of ${campus.studyRoomIds.length}):',
        );
        text = '$head\n${free.isEmpty ? '—' : free.join(', ')}';
      }
      return Answer(
        key: 'salles',
        dj: text,
        tool: S.toolEdt,
        act: (S.voirSalles, 'go5'),
      );
    }

    if ((key != 'cours' && key != 'examens') ||
        ahead == null ||
        ahead == 0) {
      return null;
    }
    // "quand est mon examen ?" stays the exams answer
    if (key == 'examens' && !saysTomorrow(q)) return null;
    final list = sday.classes(day);
    final off = [
      for (final e in merged.cancelled)
        if (e.weekday == day.weekday) e,
    ];
    final name = F.dayCaps(day);
    final lines = <String>[];
    if (holiday) {
      lines.add(
        say(
          '$name : vacances, pas de cours.',
          '$name : vacances, ma 3andekch cours.',
          '$name: holidays, no class.',
        ),
      );
    } else if (merged.own.isEmpty && off.isEmpty) {
      lines.add(
        say(
          'Aucun emploi du temps publié pour ta classe.',
          'Ma famech emploi publié lel classe mte3ek.',
          'No timetable is published for your class.',
        ),
      );
    } else {
      lines.add(
        list.isEmpty
            ? say(
                '$name : aucun cours publié.',
                '$name : ma 3andek 7atta cours publié.',
                '$name: no class published.',
              )
            : say(
                '$name : tu as ${list.length} cours.',
                '$name : 3andek ${list.length} cours.',
                '$name: you have ${list.length} classes.',
              ),
      );
      for (final e in list) {
        lines.add(
          [
            Tpl.when(e, slots),
            '${e.type} ${e.mat}'.trim(),
            ?e.where,
            if (e.statut == 'deplace') S.coursDeplace,
          ].join(' · '),
        );
      }
      for (final e in off) {
        lines.add('${S.coursAnnule} : ${e.mat} · ${Tpl.when(e, slots)}');
      }
      for (final x in exams) {
        // that day, and any exam on the days skipped before it
        final d = x.date;
        if (d != null &&
            (d == day || (d.compareTo(today) > 0 && d.compareTo(day) < 0))) {
          lines.add(
            [
              '${S.examsTitre} : ${x.mat}',
              if (d != day) F.dayCaps(d),
              if (x.time != null) F.hm(x.time!),
              ?x.where,
            ].join(' · '),
          );
        }
      }
    }
    return Answer(
      key: 'cours',
      dj: lines.join('\n'),
      tool: askContext.edtTool,
      act: (S.voirCours, 'go4'),
    );
  }

  /// The deterministic reply (router → templates → "Ma na3rafch").
  void _routerReply(String q, {required bool llm}) {
    final a = ai.route(q, askContext);
    chat.askEnd(q, said: _plain(a.dj));
    _render();
    _logAsk(q, a, llm: llm);
  }

  /// The model could not answer: said clearly. A question the router knows
  /// still gets its deterministic answer under the notice.
  void _unavailable(String q, String why) {
    // the model is out of reach: a hello is still answered with a hello
    if (greeting(q) case final hello?) {
      final shown = Answer(key: 'greet', dj: hello);
      chat.askEnd(q, answer: shown, said: hello);
      _render();
      _logAsk(q, shown, llm: false);
      return;
    }
    final notice = switch (why) {
      'quota' => S.campyLimite,
      'offline' || 'network' => S.campyHorsLigne,
      _ => S.campyOccupe,
    };
    final r = ai.route(q, askContext);
    final known = r.key != 'none';
    // offline, a known question needs no notice
    if (known && why == 'offline') return _routerReply(q, llm: false);
    final shown = Answer(
      key: known ? r.key : 'indisponible',
      dj: known ? '$notice\n\n${r.dj}' : notice,
      tool: r.tool,
      facts: r.facts,
      act: r.act,
    );
    chat.askEnd(q, answer: shown, said: known ? _plain(r.dj) : null);
    _render();
    _logAsk(q, shown, llm: why != 'offline');
  }

  /// campy-chat when reachable; every reply is checked by the guard; a refused
  /// reply is asked again once, then the router.
  Future<void> _answerAsk(String q, {bool explain = false}) async {
    final epoch = _askEpoch;
    if (!explain) {
      final offered = chat.offer;
      chat.offer = false;
      void soon(void Function() f) =>
          Timer(Duration(milliseconds: _rm ? 0 : 300), () {
            if (epoch == _askEpoch) f();
          });
      if (offered && isYes(q)) return soon(() => _pageQuiz(q));
      if (offered && isNo(q)) {
        return soon(() => _sayTo(q, _in(S.dacc, q)));
      }
      if (wantsStop(q)) return soon(() => _sayTo(q, _in(S.quizArrete, q)));
      if (asksQuiz(q)) return soon(() => _pageQuiz(q));
      if (asksStudyMethod(q)) return soon(() => _coach(q));
      final direct = publishedAnswer(q);
      if (direct != null) {
        return soon(() {
          chat.askEnd(q, answer: direct, said: direct.dj);
          _render();
          _logAsk(q, direct, llm: false);
        });
      }
      explain = asksExplain(q);
    }
    // a lost session is opened again, silently
    if (llm.configured && !llm.active && cloud.uid == null) {
      await cloud.signIn();
      if (epoch != _askEpoch) return;
    }
    if (!llm.active) {
      Timer(Duration(milliseconds: _rm ? 0 : 900), () {
        if (epoch != _askEpoch) return;
        !llm.configured
            ? _routerReply(q, llm: false)
            : _unavailable(q, 'offline');
      });
      return;
    }
    final pack = factPack;
    final turns = chat.askTurns;
    String cut(String t) =>
        t.length > maxTurnLen ? t.substring(0, maxTurnLen) : t;
    final history = [
      for (final t in turns.skip(
        turns.length > maxTurns ? turns.length - maxTurns : 0,
      ))
        (role: t.role, text: cut(t.text)),
    ];
    // the last turn is the question itself (not the list of files sent)
    if (history.isNotEmpty && history.last.role == 'student') {
      history[history.length - 1] = (role: 'student', text: cut(q));
    }
    var page = chat.page.isNotEmpty ? chat.page : supportPage(q);
    // a study question naming no subject: the student's materials first
    // (a named subject without materials borrows no other subject's)
    if (page.isEmpty && subjectIn(q) == null && (explain || asksQuiz(q))) {
      page = allSupports();
    }
    final at = '${today.iso}T${F.hm(now.min)}:00+01:00';

    Future<(LlmReply, GuardResult)> attempt({bool retry = false}) async {
      LlmReply reply;
      try {
        reply = await llm
            .chat(history, groupId, at, pack, retry: retry, page: page)
            .timeout(llmTimeout);
      } catch (_) {
        reply = LlmReply.fail('timeout');
      }
      return (reply, _guard(reply, pack));
    }

    var (reply, g) = await attempt();
    if (!g.accepted && reply.error == null) {
      (reply, g) = await attempt(retry: true);
    }
    if (epoch != _askEpoch) return;
    if (!g.accepted) {
      final why = reply.error;
      why == null ? _routerReply(q, llm: true) : _unavailable(q, why);
      return;
    }
    // the model must never hand out a memorisation method
    if (g.kind == 'general' && asksStudyMethod(reply.text)) {
      return _coach(q);
    }
    final shown = _shown(q, reply, g);
    chat.askEnd(q, answer: shown, said: shown.dj);
    _render();
    _logAsk(
      q,
      shown,
      llm: true,
      accepted: true,
      kind: g.kind,
      lang: reply.lang,
      factIds: reply.factIds,
    );
    if (explain && g.kind == 'general') _offer(q);
  }

  GuardResult _guard(LlmReply reply, List<Fact> pack) => guardReply(
    reply,
    pack,
    subjects: _subjects,
    rooms: campus.roomIds,
    roomTexts: roomTexts,
    decisionRoom: decRoom,
  );

  /// Room names of the student's confirmed entries that are not one of the 26.
  List<String> get roomTexts => {
    for (final e in merged.own) ?e.roomText,
    for (final e in exams) ?e.roomText,
  }.toList();

  /// An accepted model reply as a card: its text, plus the app's own facts,
  /// tool chips and buttons.
  Answer _shown(String q, LlmReply r, GuardResult g) {
    final lang = r.lang;
    if (g.kind != 'campus') {
      return Answer(
        key: g.kind,
        dj: r.text.trim(),
        ai: true,
        general: g.kind == 'general',
        lang: lang,
      );
    }
    final ctx = askContext;
    final l = lang.startsWith('en') ? Lang.en : Lang.dj;
    final tools = <String>{
      for (final f in g.cited) ?ai.answer(f.tool, ctx, lang: l).tool,
    };
    final act = g.goRoom != null
        ? (l == Lang.en ? En.jyVais : S.jyVaisCaps, 'go:${g.goRoom}')
        : switch (g.openScreen) {
            'cours' => (l == Lang.en ? En.voirCours : S.voirCours, 'go4'),
            'salles' => (l == Lang.en ? En.voirSalles : S.voirSalles, 'go5'),
            'annonces' => (l == Lang.en ? En.voirInfos : S.voirInfos, 'go6'),
            _ => null,
          };
    return Answer(
      key: toolOf(g.cited)!,
      dj: r.text.trim(),
      facts: [for (final f in g.cited) f.text], // the app's own text
      tools: tools.toList(),
      act: act,
      ai: true,
      lang: lang,
    );
  }

  /// Every subject name the app knows (the guard rejects an unknown one).
  Iterable<String> get _subjects => {
    for (final e in campus.timetable) ...[e.mat, ?e.court],
    for (final e in merged.own) ...[e.mat, ?e.court],
    for (final e in exams) ...[e.mat, ?e.court, ?e.djName],
  };

  static String _nul(String s) =>
      s.replaceAll(RegExp(r'⟦[^⟧]*⟧'), '[À CONFIRMER]');

  /// What Campy IA may cite: the same engines the screens use. Only campus
  /// data and the student's confirmed courses / exams ("moi:") — never the
  /// name, photos, notes, profile fields or history. At most [maxFacts].
  List<Fact> get factPack {
    final t = now, out = <Fact>[];
    final d = view.kind == DayKind.trou ? decision : null;
    out.add(
      Fact(
        'cal:now',
        'cours',
        "Aujourd'hui : ${F.dayLong(t.day)} · ${F.hm(t.min)}",
      ),
    );
    out.add(
      Fact(
        'dec:now',
        'salles',
        d?.room == null
            ? 'Ta décision · pas de trou maintenant : aucune salle à proposer'
            : _nul(
                'Ta décision · Va en ${d!.room} · dès ${F.hm(d.freeFrom.min)} · ${trustTxt(d.room!)}',
              ),
      ),
    );
    final c = counts;
    out.add(Fact('salles:counts', 'salles', Tpl.counts(c.libres, c.occ, c.nv)));
    // one fact per slot (a split slot names both rooms / subjects)
    final week = [
      for (var wd = 1; wd <= 6; wd++)
        ...sday.classes(today.add((wd - today.weekday) % 7)),
    ];
    final mine = merged.own.toSet();
    for (final e in week) {
      final own = mine.contains(e);
      out.add(
        Fact(
          '${own ? 'moi:' : ''}cours:wd${e.weekday}s${e.slot}${e.start == null ? '' : 'h${e.start}'}',
          'cours',
          '${S.jours[e.weekday - 1]} · ${e.type} ${e.mat} · ${Tpl.when(e, campus.slots)} · ${e.where ?? '[À CONFIRMER]'}${e.statut == 'deplace' ? ' · ${S.coursDeplace}' : ''}',
        ),
      );
    }
    for (final e in merged.cancelled) {
      out.add(
        Fact(
          'cours:annule:wd${e.weekday}s${e.slot}',
          'cours',
          '${S.jours[e.weekday - 1]} · ${e.mat} · ${Tpl.when(e, campus.slots)} · ${S.coursAnnule}',
        ),
      );
    }
    // today and tomorrow, named as such: a weekday abbreviation in the week
    // list is not enough for the model to find "ghodwa"
    for (final (id, label, day) in [
      ('aujourdhui', "Aujourd'hui", t.day),
      ('demain', 'Demain', t.day.add(1)),
    ]) {
      final list = sday.classes(day);
      if (list.isEmpty && !sday.complete(day)) continue;
      var text =
          '$label (${F.dayLong(day)}) : ${list.isEmpty ? 'aucun cours' : [for (final e in list) '${Tpl.when(e, campus.slots)} ${e.type} ${e.mat} ${e.where ?? '[À CONFIRMER]'}'].join(' ; ')}';
      if (text.length > 380) {
        text = text.substring(0, text.lastIndexOf(' ; ', 380));
      }
      final own = list.any(merged.own.contains);
      out.add(Fact('${own ? 'moi:' : ''}cours:$id', 'cours', text));
    }
    for (final e in upcomingExams) {
      out.add(
        Fact(
          '${e.fromStudent ? 'moi:' : ''}ex:${e.id}',
          'examens',
          _nul(examFact(e, today)),
        ),
      );
    }
    for (final a in annsSorted) {
      out.add(
        Fact(
          'ann:${a.id}',
          'annonces',
          '${a.kind} · ${a.title}${a.hasDeadline ? ' · date limite ${a.deadline ?? '[À CONFIRMER]'}' : ''}',
        ),
      );
    }
    final s = st;
    final known = <String>[], unknown = <String>[];
    for (final r in campus.studyRoomIds) {
      (s.status(r, t) == RoomStatus.nv ? unknown : known).add(r);
    }
    for (final r in [...known, ...unknown]) {
      if (out.length >= maxFacts) break;
      out.add(
        Fact(
          'salle:$r',
          'salles',
          _nul('$r · ${trustTxt(r)}'),
          status: s.status(r, t).name,
        ),
      );
    }
    return out.length > maxFacts ? out.sublist(0, maxFacts) : out;
  }

  /// À CONFIRMER markers as the text the student saw.
  static String _plain(String s) =>
      s.replaceAllMapped(RegExp(r'⟦([^⟧]*)⟧'), (m) => acText(m[1]!));

  void _logMsg(String tool, String role, String body, [Map? meta]) =>
      outbox.add(CloudTables.messages, {
        'tool': tool,
        'role': role,
        'body': body,
        'meta': meta ?? const {},
      });

  /// Campy question + answer → campy_messages (tool = answered key).
  void _logAsk(
    String q,
    Answer a, {
    required bool llm,
    bool accepted = false,
    String? kind,
    String? lang,
    List<String> factIds = const [],
  }) {
    if (!outbox.enabled) return;
    final meta = {
      'conv': ?history.currentId,
      'llm': llm,
      'accepted': accepted,
      'kind': ?kind,
      'lang': ?lang,
      'fact_ids': factIds,
      'intent': a.key,
    };
    // campy_messages.tool only takes the tool names: anything else → none
    final tool =
        const {
          'examens', 'cours', 'salles', 'annonces', //
        }.contains(a.key)
        ? a.key
        : 'none';
    _logMsg(tool, 'student', q, meta);
    _logMsg(tool, 'campy', _plain(a.dj), {
      ...meta,
      'tool': ?a.tool,
      if (a.tools.isNotEmpty) 'tools': a.tools,
      'facts': [for (final f in a.facts) _plain(f)],
    });
  }

  void submit(String v) {
    final k = chat.qk;
    final stq = chat.cur;
    final asked = chat.photoQuiz ? chat.photo[chat.photoAt].q : null;
    chat.revient = Tpl.revientLe(today.add(2));
    final r = chat.submit(v);
    if (quickLeft != null && !chat.photoQuiz) {
      quickLeft = null; // answered, or another subject
      _quickTimer?.cancel();
    }
    switch (r) {
      case 'photo' || 'photo:ko':
        _render();
        buzz();
        if (r == 'photo:ko') {
          _scheduleRevision(
            _revising.isEmpty ? _capSubject : _revising,
            asked!,
          );
        }
        final n = chat.askMsgs.toList();
        _logLines([
          v.trim(),
          for (final m in n.skip(n.length - 2)) m.custom!.dj,
        ]);
        return;
      case 'ask':
        _render();
        _answerAsk(v.trim());
        return;
      case 'chouf':
        _render();
        if (outbox.enabled) {
          _logMsg('quiz', 'student', v.trim(), {'k': k, 'juste': stq?.ok});
        }
        Timer(Duration(milliseconds: _rm ? 0 : 700), () {
          if (chat.cur == stq && stq?.phase == Phase.graded) {
            if (screen == 7) {
              chouf();
            } else {
              stq!.phase = Phase.gm;
            }
          }
        });
        return;
      case 'verdict':
        _render();
        buzz();
        final s = chat.qsOf(chat.round, k)!;
        final page = revPage!;
        user.attempts.add(
          Attempt(day: today, pageId: page.id, k: k, juste: s.fok!),
        );
        user.save();
        if (outbox.enabled) {
          _logMsg('ekteb', 'student', v.trim(), {'k': k, 'juste': s.fok});
          outbox.add(CloudTables.ekteb, {
            'page_id': page.id,
            'item': 'Q$k',
            'answer': v.trim(),
            'score': s.fok! ? 1 : 0,
          });
        }
        if (s.fok == false) {
          final at = clock.now().add(const Duration(hours: 48));
          reminders.revision(
            id: user.attempts.length,
            at: at,
            title: Tpl.revisionTitre(page.matiere, page.p),
            body: Tpl.revisionCorps(k, page.lignes[k - 1].n),
          );
        }
        return;
      default:
        _render();
    }
  }

  void src(int r, int k) {
    chat.src(r, k);
    _render();
  }

  void srcclose() {
    chat.srcclose();
    _render();
  }

  void fold(int r, int k) {
    chat.fold(r, k);
    _render();
  }

  /// Chouf: the French version for 10 s, then "Masqué · à toi" and EKTEB.
  void chouf() {
    _choufTimer?.cancel();
    final stq = chat.cur;
    chat.startChouf();
    _render();
    _choufTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (screen != 7 || chat.cur != stq || stq?.phase != Phase.chouf) {
        t.cancel();
        return;
      }
      if (chat.tickChouf()) {
        t.cancel();
        renderTrailHit = chat.trailHit;
        chat.trailHit = null;
      }
      _render();
    });
  }

  void _startBark() {
    _barkTimer?.cancel();
    _barkTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!chat.bark) {
        t.cancel();
        return;
      }
      if (screen != 7 || chat.paused) return;
      if (chat.tickBark()) t.cancel();
      _render();
    });
  }

  void retry() {
    chat.retry();
    chouf();
  }

  void qnext() {
    chat.qnext();
    renderTrailHit = chat.trailHit;
    chat.trailHit = null;
    _render();
  }

  void terminer() {
    chat.terminer();
    _render();
  }

  void finloop() {
    chat.finloop();
    show(_homeScreen);
  }

  void boucleok() {
    chat.boucleok();
    slipVisible = false;
    _render();
  }

  void mallu(int k) {
    edit = k;
    _render();
  }

  void luok(int k, String v) {
    v = v.trim();
    if (v.isNotEmpty) lu[k] = v;
    edit = null;
    user.save();
    _render();
  }

  void back() => show(backTo);

  NotePage? get _expected => capFor == revPage?.matiere ? revPage : null;

  Future<void> shoot() async {
    if (capBusy) return;
    final p = photos;
    if (p == null) return;
    capBusy = true;
    capLost = false;
    _render();
    try {
      await _savePending();
      final String? path;
      try {
        path = await p.take();
      } finally {
        await _clearPending();
      }
      if (path == null) return;
      await _readPhoto(path, busy: false);
    } catch (e) {
      debugPrint('photo: $e');
    } finally {
      capBusy = false;
      _render();
    }
  }

  /// Reads a photo (OCR against the expected page) and shows the result.
  Future<void> _readPhoto(String path, {bool busy = true}) async {
    if (busy) {
      capBusy = true;
      _render();
    }
    try {
      photoPath = path;
      if (_expected != null) {
        try {
          reading = await ai.readPage(path, _expected);
        } catch (e) {
          // OCR unavailable: the page is shown as not recognised, never guessed
          debugPrint('ocr: $e');
          reading = PageReading(
            recognised: false,
            ocrLines: const [],
            page: _expected,
          );
        }
      } else {
        reading = null;
      }
      cap = 'res';
    } catch (e) {
      debugPrint('photo: $e');
    } finally {
      capBusy = false;
      _render();
    }
  }

  void capagain() {
    cap = 'shoot';
    reading = null;
    _render();
  }

  /// "C'est ça": the stored, recognised page keeps its own loop; any other
  /// page is read (doc-extract) and revised in Campy.
  void capok() {
    final m = capFor;
    final stored = revPage != null && m == revPage!.matiere && pageRecognised;
    final path = photoPath;
    if (!stored && path != null && docs.active) {
      unawaited(_quizFromPage(m, path));
      return;
    }
    _keepPage(m);
  }

  Future<void> _quizFromPage(String m, String path) async {
    if (capBusy) return;
    capBusy = true;
    cap = 'reading';
    _render();
    final json = await _readNotesOf(docOf(path));
    capBusy = false;
    if (screen != 8) return;
    final questions = readNotes(json);
    if (questions.isEmpty) {
      final service = _serviceNotice(json);
      // an unreadable page is not counted; a read that failed keeps it
      if (service == null) {
        cap = 'shoot';
        reading = null;
        _render();
        return showToast(S.imageIllisible);
      }
      _keepPage(m, quiz: false);
      return showToast(service);
    }
    final read = json['text'];
    _countPage(
      m,
      text: read is String ? read.trim() : '',
      questions: questions,
    );
    cap = 'shoot';
    _revising = m;
    if (chat.chat != Chat.ask) wa9f();
    newConversation();
    chat.askBegin(Tpl.pageEnvoyee(m));
    chat.revient = Tpl.revientLe(today.add(2));
    chat.photoStart(questions);
    show(7);
    _saveChat();
    _logLines([Tpl.pageEnvoyee(m), questions.first.q]);
  }

  /// The captured page: counted, kept on the phone and in the cloud.
  void _countPage(
    String m, {
    String text = '',
    List<PhotoQuestion> questions = const [],
  }) {
    user.pageCounts[m] = (user.pageCounts[m] ?? 0) + 1;
    final path = photoPath;
    if (path != null) {
      final page = revPage;
      final recognised = reading?.recognised;
      user.storePhoto(path, m).then((stored) {
        // the page joins the gallery of its subject
        unawaited(
          supports.add(
            Support(
              id: newLocalId(),
              subject: m,
              path: stored ?? path,
              ext: 'jpg',
              at: clock.now().toIso8601String(),
              text: text,
              from: 'capture',
              questions: questions,
            ),
          ),
        );
        outbox.add(
          CloudTables.files,
          {
            'kind': 'photo_note',
            'mime': 'image/jpeg',
            'matiere': m,
            'page_id': page != null && m == page.matiere ? page.id : null,
            'recognised': recognised,
          },
          file: (stored ?? path, 'photo_note', 'jpg', 'image/jpeg'),
        );
      });
    }
    user.save();
  }

  void _keepPage(String m, {bool quiz = true}) {
    _countPage(m);
    final page = revPage;
    if (quiz && page != null && m == page.matiere) {
      chat.setTrail('classee');
      renderTrailHit = chat.trailHit;
      chat.trailHit = null;
      cap = 'reading';
      user.lu[page.id] = [for (final l in page.lignes) l.txt];
      edit = null;
      _render();
      Timer(Duration(milliseconds: _rm ? 0 : 1200), () {
        if (screen == 8 && cap == 'reading') {
          cap = 'lu';
          _render();
        }
      });
    } else {
      cap = 'shoot';
      show(backTo);
      showToast(Tpl.pageAjoutee(m, pagesOf(m)));
    }
  }

  /// The stored page was recognised in the photo (or no photo was read).
  bool get pageRecognised => reading == null || reading!.recognised;
}
