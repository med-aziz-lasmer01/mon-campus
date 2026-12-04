# MON CAMPUS · Abda

**Une décision, pas un tableau de bord.** The Android app of team NEXORA for Tech Day FST Sidi Bouzid, *Smart Campus × App Mobile*.

When a student has a gap between classes, the app gives them one decision: **"Va en Salle 7"**. That room has been verified on site, rooms booked for the next slot are avoided, and there is a Plan B if the room turns out not to be free. **Campy** answers questions from the real campus data. It also quizzes the student on their own photographed notes: they first answer in Derja, then see the French version for 10 seconds ("Chouf"), then write the answer in French ("Ekteb"). Correction is deterministic, and any question missed comes back two days later (J+2).

Nothing is invented. Any value missing from the data appears as a dashed `[À CONFIRMER · …]` box.

---

## 1. Build and run

Requirements: Flutter ≥ 3.50 (Dart 3.14), Android SDK (compileSdk 37), JDK 17+.

```bash
flutter pub get
flutter run                                   # debug, on a phone or emulator
flutter test                                  # unit + widget + golden + flow tests
flutter build apk --release                   # → build/app/outputs/flutter-apk/app-release.apk
```

Optional sync of `campus.json` from a URL. The URL is never committed:

```bash
flutter build apk --release --dart-define=CAMPUS_JSON_URL=https://…/campus.json
```

- **Without a URL**, the app is fully offline and the *Hors ligne* screen never appears.
- **With a URL**, the app downloads, validates and caches the file. If the phone loses network, it shows *Hors ligne* and keeps rendering from the cached copy. Campy (questions and revision) works offline in every case.

**Release signing.** The signing key is read from `android/key.properties`, which is git-ignored (as is `*.jks`):

```properties
storeFile=upload-keystore.jks      # relative to android/app/
storePassword=…
keyAlias=upload
keyPassword=…
```

If `key.properties` is missing, the release build is signed with the debug key so that anyone can still build it. That APK is not for distribution.

> **Windows tip.** `flutter test` breaks when the project path contains an apostrophe (`l'Enseignement…`): the test runner's generated listener does not escape it. Work around it with a drive letter, for example `subst M: "C:\…\campyy"`, then run from `M:\`.

---

## 2. Architecture, interfaces, JSON schemas

```
lib/
  main.dart · app.dart · router.dart        App(campus:, user:, ai:, clock:) — everything is injected
  theme/      tokens.dart (12 locked colours) · text.dart (12/14/16/20/28/54)
  l10n/       strings_fr.dart (fixed copy) · templates.dart (computed copy, AC()/V() placeholders, a11y labels)
  data/       models.dart (+ validation) · campus_repository · file_campus_repository · user_repository
              local_user_repository · sync · photo_source
  ai/         ai_client · local_ai_client (ML Kit OCR on device) · route · grading · ocr_matcher
  logic/      clock · slots · status · decision · dayline · countdown · chat_engine      (pure, unit-tested)
  state/      app_state.dart — show(n) and every data-act of the HTML, same names
  screens/    accueil · home (Maintenant | Plan B | Hors ligne) · cours · salles · infos · campy · capture
  widgets/    Press/Btn/TextBtn/ChipBtn/Toggle/SwitchBtn/NoteCard/Tx/TbcBox/TrustBadge · Stamp · RoughBorder
              PenUnderline · DayLine · MiniCal · PageDrawing · Trail · Ring · ChoufTimer · Think · Nav · Toast · Sheet
  notifications/reminders.dart
test/  unit/ widget/ golden/ fixtures/presets.dart (port of preset()) · fixed_clock.dart · flows.dart
integration_test/app_test.dart
```

**Interfaces** (to swap an implementation, change only `main.dart`):

| Interface | Methods | Implementation |
|---|---|---|
| `Clock` | `now()` (Tunis wall time) | `RealClock` (Africa/Tunis). `FixedClock` exists only in `test/` |
| `CampusRepository` | `rooms() slots() occupancyAt(t) timetable(group, date) exams() announcements() surveyFor(t) applyJson()` | `FileCampusRepository`: bundled JSON overlaid by the sync cache; invalid data keeps the last valid copy |
| `UserRepository` | profile, pages, `quiz(pageId)`, attempts, reports, check-ins, toggles, notif, read state, `storePhoto()` | `LocalUserRepository` (shared_preferences + app documents) |
| `AiClient` | `route(text, ctx)` · `readPage(image, page)` · `quiz(pageId)` · `checkDerja()` · `gradeEkteb()` | `LocalAiClient`: on device, no network, no API key |
| `Reminders` | `rescheduleExams()` · `announce()` · `revision()` | `LocalReminders` (flutter_local_notifications + timezone) |
| `PhotoSource` | `take()` | `CameraPhotoSource` (image_picker) |

**`assets/data/campus.json`**

| Key | Schema |
|---|---|
| `version` | int |
| `settings` | `{revisionMinutes:int, roomRank:[roomId], tz:"Africa/Tunis"}` |
| `slots` | `[["HH:MM","HH:MM"]…]`, in increasing order |
| `rooms` | `[{id, group}]`. The group (SALLES / INFO / LABOS / AMPHI) is used for display |
| `groups` | `[string]` |
| `timetable` | `[{group, weekday:1-7, slot:index, type, mat, court, room}]`. `room` must exist in `rooms` |
| `timetablesComplete` | `{"1".."6": bool}`: true when **all** groups are entered for that weekday (makes "libre" provable) |
| `groupDaysComplete` | `{group: [weekday…]}`: one group's day is entered in full ("plus de cours après…" becomes provable) |
| `surveys` | `[{at: ISO-8601 with offset, occupied:[], free:[], unverified:[], freeUntil:{room:"HH:MM"}}]`. A survey is valid **only during the slot in which it was taken** |
| `exams` | `[{id, mat, court?, djName?, date?: "YYYY-MM-DD", time?: "HH:MM", room?, tombe?, captureRef?}]` |
| `announcements` | `[{id, kind, at: ISO-8601, title, deadline?, body?}]`. If `deadline` is present and `null`, the app shows `[À CONFIRMER · date limite]` |

**`assets/data/student.json`**

| Key | Schema |
|---|---|
| `profile` | `{name, group}` |
| `revisionPage` | page id |
| `pages` | `[{id, matiere, chap?, p?, photo?: "YYYY-MM-DD", schemas, lignes:[{n, txt}]}]` |
| `quiz` | `{pageId: [{q, attendu, cles:[], expl, fr, ekKeys:[], corrections:{key: text}}]}` |
| `pageCounts` | `{matiere: int}` |

---

## 3. DATA TO FILL BEFORE FILMING (in priority order)

The app runs on the phone's real clock. Without the data below it honestly shows "Va en [À CONFIRMER · salle]". **Today, Friday 4 December, there is no Friday timetable, so the home screen has no decision.**

1. **Saturday 5 December**: the timetables of **all 12 groups**, or at least a Saturday-morning survey.
   - Add them to `timetable`, plus `timetablesComplete."6": true` once every group is entered, and `groupDaysComplete["SI2-Gr1"]: [3, 6]`.
   - **Or** add a `surveys` entry dated Saturday, taken during the slot you will film. A survey is valid only within its own slot.
2. Missing exam and announcement fields:
   - the Archi exam room: `exams[id=archi].room`
   - the Réseaux exam date and time: `exams[id=reseaux].date` and `.time`
   - Algo II "Tombe souvent": `exams[id=algo].tombe`
   - the Algo II capture reference: `exams[id=algo].captureRef`
   - the S1 registration deadline: `announcements[id=a1].deadline`
3. **Salle 8 re-checked until 18:20**: `surveys[…].freeUntil["Salle 8"] = "18:20"`. This unlocks the Plan B Derja line.
4. **A real photo of handwritten p.19** showing lines 6–8, so the OCR recognises the page (at least 2 of the 3 lines at ≥ 0.80 similarity).
5. **A Tunisian classmate reads every Derja line aloud** to check it, including:
   - "Rivezli", "Wa9f", "Rja3 lel quiz", "2 min fetet."
   - "Hedhi so2la ? Wa9f el quiz bech nja3wbek."
   - the three questions, the expected answers, and the "Behi !" lines.

## 4. [À CONFIRMER] list

| Shown | JSON path that fills it |
|---|---|
| `[À CONFIRMER · salle]` (Archi) | `campus.json` → `exams[id=archi].room` |
| `[À CONFIRMER · date]` (Réseaux) | `campus.json` → `exams[id=reseaux].date` (+ `time`; the J-7/J-1/H-2 reminders follow) |
| `Tombe souvent : [À CONFIRMER · anciens DS]` | `campus.json` → `exams[id=algo].tombe` |
| Algo II capture reference | `campus.json` → `exams[id=algo].captureRef` |
| `[À CONFIRMER · date limite]` | `campus.json` → `announcements[id=a1].deadline` |
| `[À CONFIRMER · phrase salles · Plan B]` | `campus.json` → `surveys[…].freeUntil["Salle 8"]` = end of day |
| `[À CONFIRMER · salle]` on the home screen, `[À CONFIRMER · emploi du temps]`, `[À CONFIRMER · phrase cours]` | `campus.json` → `timetable` + `timetablesComplete` / `groupDaysComplete`, or `surveys` for the current day |
| Rooms marked "non vérifiée" | a survey for the slot, or `timetablesComplete[weekday] = true` |
| Unrecognised page: `[À CONFIRMER · ch. · p.]` + questions `[À CONFIRMER]` | `student.json` → `pages[]` / `quiz{}` for that page (questions are never generated) |

## 5. Test results

```
flutter analyze            → No issues found!
flutter test               → +46: All tests passed!   (4 Dec 2026)
flutter build apk --release → app-release.apk (81.6 MB), signed CN=NEXORA, package tn.nexora.moncampus
```

- `test/unit/`: every §9 assertion, plus:
  - at 11:50, Salle 4 is occupied and the stale survey's rooms are non vérifiée;
  - a day with no timetable shows placeholders;
  - `route()`: the 3 chips, "wa9tech examen algo", and the fallback;
  - Derja whole-word grading ("transport" ≠ "port");
  - Ekteb Q1/Q2/Q3, Juste and Pas tout à fait, with the exact correction strings;
  - the J+2 date;
  - the OCR matcher with 3, 2 and 1 lines found;
  - rounds after "end"; data integrity; forbidden strings; the locked palette.
- `test/widget/guidelines_test.dart`: every BOARD and LOOP state (Motion excluded) at 390×844, 360×640 and 412×915, plus text ×1.3 at 390×844 and 360×640. It fails on any overflow, any font under 12, any tap target under 48×48, or any text painted in slate or amber.
- The same checks on a day with no data (Fri 4 Dec 10:00, the no-decision placeholder state), at 360×640, text ×1 and ×1.3.
- Release APK installed and launched on an Android emulator (API 37) with the real clock: Accueil, Maintenant, Cours and Campy render, with no crash in logcat. The `integration_test` on a device has not yet been run to completion.
- `test/golden/`: goldens of every BOARD and LOOP state at 390×844 (`test/golden/goldens/`).
- `test/widget/flow_test.dart` and `integration_test/app_test.dart`: the 10 steps of §11, by taps, with a FixedClock set to Wed 2 Dec 2026 11:30. On a device: `flutter test integration_test`.

## 6. Écarts

**§2, what is not reproduced**

- Real Android status bar, with a 32px minimum top inset. No drawn bar and no DÉMO tag.
- RealClock (Africa/Tunis) instead of `NOW='11:30'` and `nowSlot:1`.
- No Motion screen and no replay action.
- No board, contents list, notes, Contrôle panel, or "Réduire les animations" button. The app follows the system `disableAnimations` setting instead.
- `preset()` is ported only as `test/fixtures/presets.dart`.

**§6, computed bindings and new copy**

- **Copy for rooms proven free by complete timetables rather than a survey.**
  - Trust text: "libre selon l'emploi du temps".
  - Plan B: "Plan B · libre selon l'emploi du temps".
  - Occupied rooms: "occupée selon l'emploi du temps".
  - Room sheet: "Libre selon l'emploi du temps", "Occupée · emploi du temps".
- **Slot boundaries:**
  - A slot's end minute belongs to that slot (11:40 is still in 10:10–11:40), so a survey taken at 11:30 proves a room "free from 11:40".
  - From 11:41 the next slot applies.
- **Campy "cours" facts.** The next-class line starts with "Demain" when the class is tomorrow. Otherwise it starts with "Prochain cours".
- **Campy "annonces".** When nothing is unread, it says only "{n} annonces." because a "Jdida" (new) claim would be false.
- **Next class.**
  - Shown only when provably next: no unknown day in between, and the class is the first of its day or that day is complete.
  - Otherwise: "Prochain cours · [À CONFIRMER · emploi du temps]".
- **Capture.** The thumbnail strip shows min(pages captured, 4) pages instead of always 4.
- **Salles.** The footer "{k} salles relevées sur place…" is hidden when no survey is in use.

**§8, data**

- `groupDaysComplete` is added to `campus.json`. It is needed to prove "Plus de cours aujourd'hui" and "Lyoum kmelt"; §9 states SI2-Gr1 has nothing after slot 1 on Wednesday.
- `revisionPage` and per-question `ekKeys` / `corrections` are added to `student.json`.
- `court` and `djName` are `null` for Archi and Réseaux (no verified value).
- Exact alarms: Android 14+ refuses `SCHEDULE_EXACT_ALARM` by default, so reminders fall back to inexact scheduling. The app never opens the system settings on its own.
- On first launch, unread announcements are notified once (title only), if the Infos switch is on.
- Unrecognised page (the HTML is silent): the card shows the OCR lines, `[À CONFIRMER · ch. · p.]`, "3 questions", `[À CONFIRMER · questions]`, and a disabled input with a disabled "Vérifier".

**Toolchain**

- `minSdk` is **24**, not 23. Flutter 3.50 no longer supports API 23, and the Flutter tool rewrites any lower value to `flutter.minSdkVersion` (24) at build time.

**Outside §2/§6/§8 (a problem in the HTML, fixed)**

- **Campy toast.** In the HTML the toast sits 88px from the bottom, over the composer, for 6 s, so "Vérifier" cannot be tapped. In Campy it now drops from the top (the HTML's `drop` keyframe). It stays at the bottom on every other screen.

## 7. Three-minute video script

Film in the app during Saturday classes, after the data in §3 is filled in.

| Time | Shot |
|---|---|
| 0:00 | Decision card → Abda |
| 0:30 | Campy empty screen → the 3 questions, each with its tool chip |
| 1:15 | "Pas libre ?" → Plan B → Annuler; "J'y suis ✓" |
| 1:45 | Photo of p.19 → "Campy a lu ta page" → Q1 in the chat → Chouf → Ekteb "Pas tout à fait" → corrections → J+2 |
| 2:30 | Cours (3 exams) + Infos notification switch |
| 2:50 | "Fini" card → home slip "Bouclé" |

**Pitch line (Data & IA):** « OCR sur l'appareil, Campy répond depuis les vraies données du campus avec l'outil affiché, correction Ekteb déterministe — zéro donnée inventée. »

## 8. Submission checklist (Sunday 6 December, evening, iz-academy.com)

- [ ] GitHub link. Check that `key.properties` and `*.jks` are **not** in the repo.
- [ ] APK: `build/app/outputs/flutter-apk/app-release.apk`
- [ ] Video (3 min, filmed in the app, after the data in §3 is filled in)

Store description: « MON CAMPUS — Tfakker bel Derja. Ekteb bel français. Une décision, pas un tableau de bord. »

Fonts: Bricolage Grotesque, Inter and IBM Plex Mono, bundled under the SIL Open Font License (`assets/fonts/OFL-*.txt`).
