# MON CAMPUS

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

Install on the phone (keeps the student's data; the new versionCode must be ≥ the installed one):

```bash
flutter clean   # if the previous build looks wrong (see « Blank screen » below)
flutter build apk --release --split-per-abi --dart-define-from-file=supabase.env.json
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Before installing, check that the APK holds its assets (20 files under `assets/flutter_assets/`, including `assets/data/campus.json`). Never uninstall to work around a version error: that deletes the profile.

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
  main.dart · app.dart · router.dart        App(campus:, user:, profiles:, ai:, clock:) — everything is injected
  theme/      tokens.dart (12 locked colours) · text.dart (12/14/16/20/28/54)
  l10n/       strings_fr.dart (fixed copy) · templates.dart (computed copy, AC()/V() placeholders, a11y labels)
  data/       models.dart (+ validation) · models/profile.dart · campus_repository · file_campus_repository
              user_repository · local_user_repository · profile_repository · local_profile_repository
              sync · photo_source
  ai/         ai_client · local_ai_client (ML Kit OCR on device) · route · grading · ocr_matcher
  logic/      clock · slots · status · decision · dayline · countdown · chat_engine
              profile_validator · data_merge                                       (pure, unit-tested)
  state/      app_state.dart — show(n) and every data-act of the HTML, same names
              onboarding.dart — the registration form's state and actions (part of AppState)
  screens/    accueil · home (Maintenant | Plan B | Hors ligne) · cours · salles · infos · campy · capture
              onboarding/ (screen 10: step_toi · step_cours · step_examens · step_note)
  widgets/    Press/Btn/TextBtn/ChipBtn/Toggle/SwitchBtn/NoteCard/Tx/TbcBox/TrustBadge · Stamp · RoughBorder
              PenUnderline · DayLine · MiniCal · PageDrawing · Trail · Ring · ChoufTimer · Think · Nav · Toast · Sheet
              room_picker (RoomTile, shared with Salles) · slot_row (CourseCard, shared with Cours)
              course_sheet · exam_sheet (date picker, 5-min wheels) · group_grid · form_bits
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

## 3. Inscription (registration)

On first launch the student registers **once**: prénom + groupe, then (optional) their timetable and their exams. Everything stays on the phone: no account, no password, no network. From then on every later launch opens straight on the decision card.

### Flow

| Launch | Screen |
|---|---|
| `onboarded == false` | Accueil → « C'est parti → » → 1 · Toi → 2 · Cours → 3 · Examens → 4 · C'est noté → « Voir ma décision → » |
| `onboarded == true` | Maintenant (or Plan B / Hors ligne by the usual rules). Accueil and the form never come back. |
| draft on disk, not registered | the form, at the step where it was left (`profile.draft.json`, saved on every change) |

- **First launch:** Toi → a 3-picture guide (shown once, to a new student only; « J’ai déjà un compte » skips it) → Accueil. Steps 2–4 open later from « Importer ton emploi ».
- **1 · Toi (optional).** Prénom and class, both typed (« SUIVANT » is never disabled). A typed class is kept as written and matched to the campus group when possible.
- **2 · Cours (optional).** Day tabs LUN–SAM × the 6 official slots. A tap opens the course sheet (matière, abréviation, Cr/TD/TP, the 26 rooms or « Je ne sais pas »). If `campus.json` holds verified entries for the group, an explicit **« Importer »** card copies them (tag « vérifié »; editing one makes it the student's). « Plus tard » skips the step.
- **3 · Examens (optional).** « À compléter »: the null fields of the group's verified exams (Archi · salle, Réseaux · date / heure / salle), each one tappable; verified fields are read-only. « Tes examens »: the student's own exams (French date picker limited to today → 31 July 2027, 07:00–19:00 wheels in 5-minute steps, room grid, « Je ne sais pas » everywhere). « Plus tard » skips the step.
- **4 · C'est noté.** Green stamp + haptic, `{prénom} · {groupe}`, `{n} cours · {m} examens`, `{k} champs complétés`, and any conflict with verified data as a dashed line.
- **Mes données** (Cours → « Modifier »): the review step with the saved values, the sections Toi / Cours / Examens, the entries dropped on load, and « Effacer mes données » (confirmation sheet). Erasing deletes `profile.json`, cancels the exam reminders and returns to Accueil; captured pages and quiz rounds are kept.
- **Fast path:** type the prénom, then 5 taps (groupe · Suivant · Plus tard · Plus tard · Voir ma décision). The decision card is then on screen: a free room in 0 taps.

### Storage — `profile.json` (app documents directory)

Written atomically (temp file, then rename). `shared_preferences` keeps `profile_v1_path` and `onboarded`.

```json
{
  "version": 1, "createdAt": "ISO-8601", "updatedAt": "ISO-8601",
  "prenom": "…", "groupe": "one of the 12 groups of campus.json",
  "timetable": [{"weekday": 1, "slot": 0, "type": "Cr|TD|TP", "mat": "…", "court": "…|null", "room": "room id|null", "source": "user|imported"}],
  "exams": [{"id": "…", "fills": "campus exam id|null", "mat": "…", "date": "YYYY-MM-DD|null", "time": "HH:MM|null", "room": "room id|null", "source": "user"}],
  "skipped": {"timetable": false, "exams": false}
}
```

An unreadable `profile.json` is renamed `profile.bad.json` and the app falls back to Accueil; it never crashes.

### Validation (`lib/logic/profile_validator.dart`, also run on load)

| Field | Rule |
|---|---|
| prénom | trimmed, 1–30, letters / space / hyphen / apostrophe |
| groupe | exactly one of the 12 |
| weekday · slot | 1–6 (LUN–SAM) · 0–5 (the official slots only) |
| type · matière · abréviation | Cr/TD/TP · 1–60 · optional, ≤ 12 |
| room | one of the 26 room ids, or null (« Je ne sais pas ») |
| (weekday, slot) | at most one course |
| exam date · time | null, or today → 2027-07-31 · null, or 07:00–19:00 in 5-minute steps |
| fills | null, or a campus exam visible to the student's group |
| any text | the build prompt's forbidden values (Salle 6, Amphi A, B12, C04, A04, Labo 2, 12:40, 14:10) are refused |

Invalid entries found on load are dropped and listed in Mes données (« 1 entrée ignorée : salle inconnue »).

### Precedence (`lib/logic/data_merge.dart`, §5.1)

- **The student's classes:** `profile.timetable` (user or imported) → else, if the step was skipped, the verified entries of the group → else nothing (the existing "no timetable" placeholders).
- **Occupancy:** the student's rooms count as occupied at their (weekday, slot), labelled « Occupée · selon ton emploi du temps ». The student's data never makes a room free and never sets `timetablesComplete`.
- **Exams:** the campus exams of the group (`exams[].groups`), their null fields filled by the student's answers (`fills`), then the student's own exams. **A non-null verified value always wins**; a different student value is shown as « Ta saisie : X · donnée vérifiée : Y ».
- **Labels:** a value entered by the student is followed by « saisi par toi »; it is never « vérifiée sur place ». Campy's tool chip says « Outil · ton emploi du temps », « Outil · tes examens », or « Outil · tes examens + calendrier vérifié ».
- **Seed notes:** p.19, its quiz and the page counts of `student.json` belong to `owner` (Aziz · SI2-Gr1). They load only for a matching profile (case-insensitive prénom, exact groupe). Anyone else starts with 0 pages: « 2 min bark » opens Capture.

### What turns from [À CONFIRMER] into real data

| Field | Becomes real when |
|---|---|
| Architecture des systèmes · salle | a profile exam fills it (« saisi par toi ») |
| Services des réseaux · date (and heure, salle) | a profile exam fills it |
| Any course room | the student picks a room (not « Je ne sais pas ») |
| Any profile exam date / heure / salle | the student enters it |

Everything else stays [À CONFIRMER] exactly as before: Algo II « Tombe souvent », the Algo II capture reference, the S1 registration deadline, the Plan B Derja line (Salle 8), and the line numbers of uncaptured pages.

---

## Backend (optional, private cloud copy)

- **Supabase**, local-first. The phone stays the source of truth: every save is written locally first, then a persistent **outbox** (`lib/data/cloud_outbox.dart`, SharedPreferences) uploads it in the background, in order, with backoff and a retry on every connectivity change. No spinner on a core screen.
- **Anonymous auth.** `signInAnonymously()` runs silently on the first launch with network; supabase_flutter keeps the session. No login screen, no email, no Google.
- **Row Level Security per student** on every table (`profiles`, `files`, `campy_messages`, `ekteb_results`, `releves`). Rows carry a phone-made `local_id` and are upserted on `(owner, local_id)`, so retries never duplicate.
- **Buckets.** `user-files` (private, paths `<auth.uid>/<kind>/<local_id>.<ext>`) holds the Capture photos. `campus-data` (public) holds `campus.json`, read by `CampusSync` through `CAMPUS_JSON_URL`; the verified-data rules are unchanged.
- **What is uploaded:** only what the student created: the profile ("saisi par toi"), Capture photos and their metadata, Campy messages (tool = routed key), Ekteb results, relevés. Never campus.json content. The cloud never makes student data "verified".
- **Mes données:** the sync line (« Sauvegardé dans le cloud · HH:MM » / « En attente de réseau · N éléments » / « Cloud désactivé »), « Restaurer depuis le cloud » (merges by `local_id`, never overwrites a newer local item) and « Effacer mes données du cloud » (rows + stored files, with a confirmation).
- **Shared relevés.** Any signed-in student may read today's relevés (policy `releves_read_today`, Africa/Tunis date); writing stays owner-only, one row per (owner, room, day, slot). The app reads the current slot every 2 min while Maintenant or Salles is on screen. They are a third source: verified survey / official timetable > your own relevé > « relevé par un étudiant · HH:MM ». When students disagree, the room shows « [À CONFIRMER · relevés contradictoires] » and is never recommended.
- **Link state.** The app signs in at start and on every reconnection. Mes données shows « Cloud · Connecté (anonyme) », « Cloud · Connexion refusée par le serveur » (e.g. anonymous sign-ins disabled in Authentication › Providers) or « Cloud · Hors ligne ».
- **Migrations.** `20261204000000_moncampus_init.sql` was applied through the dashboard and is the source of truth for the schema. The two placeholder files `20261204071950_remote.sql` and `20261204071959_remote.sql` (one comment line each, no SQL) are kept. The remote history was repaired with `npx supabase migration repair --status applied 20261204000000 --remote` (and the same for the two placeholders), so `npx supabase migration list --remote` shows the same 6 versions locally and remotely. Do not add or delete migration files.
- **Build with the cloud:** put `SUPABASE_URL`, `SUPABASE_KEY` and `CAMPUS_JSON_URL` in `supabase.env.json` (git-ignored, never committed), then

  ```bash
  flutter run --dart-define-from-file=supabase.env.json
  flutter build apk --release --dart-define-from-file=supabase.env.json
  ```

  Without that file (or with an empty URL / key) the cloud is OFF (`NoCloud`) and the app behaves exactly as before.

## Import (photos ou PDF)

One button, « Importer (photos ou PDF) », in the Cours and Examens steps and in Mes données. The sheet offers files (up to 4: pdf, jpg, png, webp) or the camera. The verified « Importer » of the group and the manual form are unchanged.

- **Read:** one `doc-extract` call per file (`kind: auto`): document type, group written on it, courses with start and end, exams, room names copied as written. Timetables and exams are merged into one review. `other` / unreadable → « Je n'ai pas pu lire ce document ». Another group → « Had el document mta3 X, mouch Y. Nkammel ? », asked once.
- **Validation** (`lib/logic/doc_import.dart`): a room is one of the 26, else the name as written (`roomText`, ≤ 30 characters), else null. A slot start → that slot; another valid time (07:00–20:00) → real hours, flag `horaire`; else `creneau`. Overlaps → `conflit`. Exam dates within the academic year and ≥ yesterday.
- **Review:** one week grid (Lun → Sam × 6 slots, scrolls sideways), exams under it; anything to check is slate dashed with an orange dot; tap a cell to fix it. « C'est noté » saves everything (`source: document`) and schedules the exam reminders. Nothing is saved before. A course with no subject or no time is not saved, and the screen says so.
- **After saving:** Cours, the day line, reminders and Campy use the real hours and names. Salles, the decision and relevés use only the 26 rooms.
- **Profile** is version 2 (`roomText`, `start`, `end`); version 1 files load unchanged.

## Campy IA

- **From the published data** (5 Dec 2026): « J’ai cours demain ? » (or a weekday) and « Quelle salle est libre à 11:50 ? » are answered on the phone — the class’s published week with moved / cancelled courses and exams, and the revision rooms with no class and no exam — so they are exact and work offline. The model also receives the moved and cancelled courses.

A conversation in the student's language. Campus facts come only from the app's data; every model reply is checked before it is shown.

- **A plain chatbot:** header, text messages, composer, « Nouvelle conversation » and « + ». No chip, no tool card, no top card; the model's `suggest` and `action` are never shown.
- **Typed messages**, when online and signed in, go to `campy-chat` with the last 12 turns, the group, the time and at most 60 facts (the student's own courses and exams are `moi:` facts). Never the name, photos, notes or profile fields.
- **Reply:** `campus`, `general` or `refuse`, shown as its sentence only. A router answer is its sentence and the app's own lines, as text. Arabic renders right to left.
- **Guard** (`lib/ai/llm_guard.dart`): digits in any script; rooms, times, dates and months in Derja, French, English and Arabic; a room offered as free must be free in the cited facts; a student's `roomText` is never offered as free; `general` may name no room, time or date.
- **Rejected** by the guard → one retry → the router. **Service failure** (quota, overload, offline) → a clear message, with the router's answer under it when it knows the question; never a silent « Ma na3rafch ».
- **« + »:** one gallery photo → `doc-extract` (`kind: notes`) → up to 3 questions on the text read → graded by keywords (« Juste » / « Pas tout à fait », no model call). A keyword absent from the text read is dropped. Unreadable → « Je n'ai pas pu lire cette image ».
- QUIZ and EKTEB never call a model.
- **Plain text:** `campy-chat` removes fact ids and Markdown markers the model may write into the sentence.
- **Quota and overload:** Gemini's free tier counts per model (20 requests a day for `gemini-3.5-flash`). Both functions try `GEMINI_MODEL`, then other models (`GEMINI_FALLBACKS` secret, comma-separated, overrides the built-in list); a 503 is retried with a backoff, an exhausted model rests 10 minutes. `campy-chat` also orders a Derja reply when the last message holds Derja words.
- **Server:** `campy-chat` and `doc-extract` read `GEMINI_API_KEY` and `GEMINI_MODEL` (Supabase secrets only). `campy-ask` stays deployed, unused. If a function logs `gemini 404`, the model named in `GEMINI_MODEL` is no longer served: set a current one.

  ```bash
  npx supabase functions deploy campy-chat --project-ref <ref>
  npx supabase functions deploy doc-extract --project-ref <ref>
  npx supabase secrets set GEMINI_MODEL=<model> --project-ref <ref>
  ```

## Demo

Before the demo, on the phone: Settings › Developer options › Window/Transition/Animator scale = 1x, battery saver OFF. With animations disabled by the system, the app intentionally shows no motion.

**Demo checklist**

- [ ] Animations at 1x, battery saver OFF.
- [ ] Salles → tap Salle 7 → « Libre maintenant » at the current slot: the decision card shows « Va en Salle 7 » with « relevé par toi · HH:MM ».
- [ ] Campy: type one question; « + » with a photo of a course page.
- [ ] Build with `--dart-define-from-file=supabase.env.json` if the cloud copy is shown; Mes données then says « Sauvegardé dans le cloud · HH:MM ».

**Last round (4 Dec 2026, fix round 2)**

- Built:
  - **Full SI2-Gr1 week** (S1 2026/2027, official photo): 27 entries in `campus.json`, `groupDaysComplete.SI2-Gr1 = [1…6]`; uploaded to the `campus-data` bucket. A slot split between sub-groups is stored once per room (both rooms occupied) and shown as one course naming both (« Labo Telecom2 / Info 2 »).
  - **Campy:** no suggestion chips; MC avatar in the header and beside every answer; deterministic greetings in Derja / French / English; `campy-ask` v2 (campus / general / none, answers in the user's language); « Campy IA » vs « Campy IA · vérifié sur les données »; English wording of the deterministic answers.
  - **Guard:** per-mention meaning for every intent (see Campy IA).
  - **Router:** taw / win / wyn = 0.5, wa9tech = 1, cours / séance / emploi / jadwel strong, English keywords.
  - **Document import:** gallery only (one « GALERIE » button; pull-down to dismiss); `file_picker` removed.
  - **Reminders:** tests through a fake notifications plugin (`test/unit/reminders_test.dart`).
  - **Migrations:** the two placeholder files are kept; local = remote (6 versions).
  - **Keyboard:** on every screen the composer / answer field / form footer stays right above the keyboard; Campy scrolls to the latest message when it opens.
- Live proof (4 Dec 2026, from the dev machine; no phone connected):
  - Anonymous sign-in, REST `POST /auth/v1/signup` with the project's publishable key: **422 `signup_disabled`** (the previous round got `anonymous_provider_disabled`). Supabase creates anonymous users only when « Allow new users to sign up » is also on. **Mes données would show « Cloud · Connexion refusée par le serveur ».** Fix: Dashboard › Authentication › Sign In / Providers: « Allow new users to sign up » ON and « Allow anonymous sign-ins » ON.
  - Because of that, `campy-ask` and `doc-extract` could not be called with a user JWT, and Gemini was not exercised.
  - Remote row counts (read-only query): `auth.users` 0 (anonymous 0), `ai_calls` 0, `files` 0, `releves` 0, `campy_messages` 0, `profiles` 0.
  - **Not run (needs the phone):** fresh install → Cloud · Connecté; the 4 Campy questions; the gallery import of the official timetable (form pre-filled + saved); a relevé row; « Don't keep activities » → Capture. Result: **NOT DONE**. The document import is therefore **not proven live** and must not be shipped as working until a real timetable image fills the form and saves.

- **Blank screen (found on the phone, 4 Dec 2026 15:20, fixed):** the first fix-round-2 APK was built with an empty `flutter_assets` (directories, no files — the build folder lives in OneDrive), so `campus.json` could not load and `AppState.init` never finished. Fix: `flutter clean` + rebuild; the APK must contain 20 `flutter_assets` files incl. `assets/data/campus.json` (checked for the 3 APKs). A start-up failure now shows « Données du campus illisibles. Réinstalle la dernière version de l'application. » instead of a blank page (`test/widget/startup_error_test.dart`). Version bumped to `1.0.1+2` (arm64 versionCode 2002 > 2001) so it installs over the broken build with `adb install -r`, keeping the student's data; checked on the phone (versionCode 2002, the registration draft was kept, the keyboard keeps « SUIVANT » visible). The old universal `app-release.apk` (versionCode 1) cannot be installed over it: Android refuses downgrades.
- R8 was stripping ML Kit's component registrars (on-device OCR could not start in release): `-keep class com.google.mlkit.** { *; }` added to `proguard-rules.pro`; the warnings are gone from logcat.

**Fix round 1 (4 Dec 2026)**

- Built:
  - the real cloud link state in Mes données; sign-in at start, not only when something is queued;
  - shared relevés (crowd) as a third source, with contradictions never recommended;
  - a guard that checks meaning: rooms in any spelling normalised to the 26 ids, an unknown room rejected, a room that isn't free named only with a negation;
  - weighted router intents (strong keywords 2, context words 1);
  - a foreground campus sync every 2 min and on resume (new announcements notified while the app is open);
  - « Rappels approximatifs » + « Autoriser l'heure exacte » (on tap only);
  - `doc-extract` refuses groups outside the 12; the migration history was repaired.
- Not done:
  - **Demo-day data:** `docs/survey_2026-12-05.json` and `docs/edt_SI2-Gr1.pdf` are not in the repo, so `campus.json` is unchanged.
  - **Device checks** (smoke test on the phone, « Don't keep activities »): no phone was connected. See the final report.

**Final round (4 Dec 2026)**

- Built:
  - a scored Campy router with Derja keywords (`test/unit/route_test.dart`);
  - recovery of a capture lost when Android kills the app during the camera (`pendingCapture` + `retrieveLostData`, « Photo perdue — reprends la photo »);
  - Cours falls back to the group's verified timetable when the profile has none, and shows « Prochain jour avec cours : … »;
  - the live relevé (« Libre maintenant » / « Occupée », current slot only, verified data wins, conflicts shown as `[À CONFIRMER · relevé contredit l'emploi]`);
  - entrance animations replay on every screen change (reduce-motion honoured);
  - announcement notifications (none on first launch, then one per new id, badge until Infos is opened);
  - the optional Supabase cloud copy (see Backend).
- Cut:
  - **PDF timetable import.** `docs/edt_SI2-Gr1.pdf` is not in the repo, so the parser could not be checked against the official layout. No package, UI or string was added.
  - **`minSdk = 23`.** Flutter 3.50 rewrites it to 24 at build time.
- Data: **SI2-Gr1 week NOT transcribed (official PDF missing).** `campus.json` is unchanged; a test locks the reference values.

## Last round (4 Dec 2026, night) — what changed

- **Import:** the reader is no longer told to read only the profile's group; the app compares headers itself. A level (« SI2 ») covers its groups; « (TP1+TP2) » is ignored. A student with no group gets it from the document.
- **Phone, low memory:** Android killed the app while the file picker was open (`exit-info`: LOW_MEMORY), losing the file. Own picker in `MainActivity` (replaces `file_picker`); the pick is resumed after the restart.
- **Salles:** a room with no booking in the known timetables is green, labelled « libre selon les emplois du temps connus, non vérifiée sur place » (only some groups' timetables are known). The latest relevé wins.
- **Ligne du jour:** outside teaching hours it shows the next teaching day, labelled.
- **Toi:** prénom and group optional (« Plus tard »; « Bonjour. »).
- **Campy:** conversations saved, « Historique » list; « + » takes an image or a PDF; no memorisation methods (the revision of the student's own page instead).
- **Capture:** a page that is not the stored one is read by `doc-extract` and quizzed in Campy; a wrong answer is reminded at J+2.
- **Account (optional):** « Mes données » → « Créer un compte » / « Se connecter ». Needs Supabase « Confirm email » **off** (Dashboard → Authentication).
- **Announcements, app closed:** a WorkManager job (about every 15 minutes, with network; Android may delay it, and a force-stopped app gets none) syncs `campus.json` and notifies ids never seen.

## Final round (5 Dec 2026) — what changed

- **Timetable is the student's own:** a new student has an empty Cours (« Aucun emploi du temps pour le moment » + « Importer ton emploi du temps (photo) »). `campus.json` holds shared data for the rooms only; it is never a student's week.
- **Exams are the student's own** too: a campus exam appears once they add or import that subject (verified values still win).
- **Matières:** each subject of the timetable has a gallery of its course materials (Capture pages, Campy « + » files, and « + Ajouter » in the gallery: camera, gallery photo or PDF), in the order added and numbered from 1. A question that names a subject is answered from that subject's materials (`page` sent to `campy-chat`). Stored on the phone only.
- **Cours:** the next exam as one orange card, every other as a short row by date; the six slots on two rows.
- **Exam review:** each missing field is a row to fill; the Examens review shows no week grid; no « À CONFIRMER » bracket text in the exam flow.
- **Accueil:** the card shows the real decision, outside teaching hours that of the next teaching day; no placeholder. A long exam subject gets the full width.
- **Toi:** both « Créer un compte » and « J’ai déjà un compte » are buttons in an optional « Compte » card; « Plus tard » skips.
- **Mes données:** Profil → Données → Compte → Danger; changes save as you go. Every sheet follows the finger on its handle.
- **Campy:** explains first, then asks once « T7eb nquizik 3lih ? »; another subject or « Changer de sujet » stops a quiz; « + » shows up to 4 files with a message field before anything is sent; a conversation can be deleted (hold or swipe).
- « 2 min bark » is Derja for « just 2 minutes » (the quick-revision link of the decision card), not a typo.
- Guide pictures: `assets/onboarding/` holds app renders with sample data; replace them with real screenshots under the same names.

## Admin and club spaces (5 Dec 2026)

- **Database** (`supabase/migrations/20261205153000_shared_campus.sql`): roles (`user_roles`), groups, rooms, sessions, exams, announcements, push tokens. Row Level Security: everyone signed in reads; an admin writes; a club writes its own « Club » / « Événement » announcements. A room or a group already taken is refused by the server. Proof: `supabase/tests/shared_campus_rules.sql` (rolled back).
- **In the app:** « Compte admin ou club » (first screen, or Mes données). The account’s role opens the admin dashboard (sessions: create, move, cancel; exams; announcements; rooms; groups; accounts; free room for a slot) or the club space. Its session is separate from the student’s and is not kept after a restart.
- **Accounts** are created in the Supabase dashboard (« Confirm email » off); the first role is set in the SQL editor on `public.user_roles`.
- Push notifications: see below.

## The student reads the shared database (5 Dec 2026)

- With the cloud built in, groups, rooms, sessions, exams and announcements come from the database (`lib/data/db_campus.dart`), live through Supabase Realtime; hours, surveys and holidays stay from the bundled `campus.json`. The last read is cached: the app works offline. This replaces the earlier « empty timetable for a new student » rule.
- **Timetable and exams** are those published for the student's class (picked from the list, or typed). A course of the student's own import is added only for another subject at a free time.
- **Cours:** day tabs; « Cours déplacé » and « Annulé ». **Accueil:** the next class under the decision card. **Salles:** now, or a chosen day and slot (free = no class and no exam; the 15 revision rooms). **Infos:** categories Scolarité / Club / Événement; an announcement for one class is shown to it only.

## Push notifications (5 Dec 2026)

- **What is sent:** a session or an exam published, moved or cancelled → its class; an announcement → everyone, or its class (not to a phone that switched « Annonces en notification » off); every day at 18:00 (Tunis), tomorrow's exams → their class.
- **How:** database triggers and a `pg_cron` job call the Edge Function `notify` (`supabase/migrations/20261205180000_push.sql`), which sends through FCM. The database proves itself with a secret generated in `push_config`, readable by no user. The phone stores its token and class in `push_tokens`.
- **Needed to activate:** `android/app/google-services.json` (package `tn.nexora.moncampus`, git-ignored) before building, and the project secret `FCM_SERVICE_ACCOUNT`. Without them nothing is pushed: the app keeps its local exam reminders and the live update while open, and the function answers « skipped ».
- **Checked on 5 Dec** (Galaxy A16, app in the background): a test announcement for SI2-Gr1 reached the phone as an FCM notification (then deleted). **Not checked:** app swiped away from the recent apps, a moved or cancelled session, an exam, the 18:00 reminder. Android stops push for a force-stopped app.
- A build with the cloud no longer reads the online `campus.json` in the background.

## Revision rules (5 Dec 2026, afternoon)

- **Salles** lists the 15 revision rooms only; computer rooms and labs are locked outside TP sessions (they stay in timetables and room pickers).
- **« Va en Salle X pour réviser »** appears only during a trou: at least an hour free between two classes of the day. In class, in a short break or before the first class the card says what comes next. After the last class it previews the next teaching day. Without an imported timetable it asks for one.
- **Holidays** (`campus.json` → `holidays`): no room; « Reprise : … » and the next exam. An online copy without the key keeps the bundled dates.
- **« 2 min quiz »:** one question from the student's own materials, two minutes, « Juste » / « Pas tout à fait ».
- **Infos:** « ✕ » removes an announcement from this phone's list only.

## 4. DATA TO FILL BEFORE FILMING (in priority order)

The app runs on the phone's real clock. Without the data below (or, for the timetable and exams, the student's own entries) it honestly shows "Va en [À CONFIRMER · salle]". SI2-Gr1's full week is now in `campus.json`, so every course shows its room; but one group's timetable proves no room free, so **the home decision still needs a survey or a relevé for the slot you film.**

1. **Saturday 5 December**: a Saturday survey (`surveys`, dated Saturday, taken during the slot you will film — a survey is valid only within its own slot), **or** the timetables of the other 11 groups for Saturday plus `timetablesComplete."6": true` once every group is entered. On camera, a relevé (« Libre maintenant ») also makes a room the decision, labelled « relevé par toi ».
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

## 5. [À CONFIRMER] list

| Shown | JSON path that fills it |
|---|---|
| `[À CONFIRMER · salle]` (Archi) | `campus.json` → `exams[id=archi].room`, or the student in Inscription · Examens (shown « saisi par toi ») |
| `[À CONFIRMER · date]` (Réseaux) | `campus.json` → `exams[id=reseaux].date` (+ `time`; the J-7/J-1/H-2 reminders follow), or the student in Inscription · Examens |
| `[À CONFIRMER · salle]` on a course | the student picks the room in the course sheet |
| `{n} min · [À CONFIRMER · page à réviser]`, « RÉVISION · [À CONFIRMER · page à réviser] » | a profile other than the seed notes' owner: a captured page with its stored lines and quiz in `student.json` |
| `Tombe souvent : [À CONFIRMER · anciens DS]` | `campus.json` → `exams[id=algo].tombe` |
| Algo II capture reference | `campus.json` → `exams[id=algo].captureRef` |
| `[À CONFIRMER · date limite]` | `campus.json` → `announcements[id=a1].deadline` |
| `[À CONFIRMER · phrase salles · Plan B]` | `campus.json` → `surveys[…].freeUntil["Salle 8"]` = end of day |
| `[À CONFIRMER · salle]` on the home screen | a survey for the current slot (`surveys`), a relevé (own or another student's), or `timetablesComplete[weekday] = true` once every group's timetable of that day is known |
| `[À CONFIRMER · emploi du temps]`, `[À CONFIRMER · phrase cours]` | other groups: `campus.json` → `timetable` + `groupDaysComplete`. SI2-Gr1's week is filled. `phrase cours` stays while classes remain today (no verified sentence for that case) |
| Rooms marked "non vérifiée" | a survey for the slot, or `timetablesComplete[weekday] = true` |
| Unrecognised page: `[À CONFIRMER · ch. · p.]` + questions `[À CONFIRMER]` | `student.json` → `pages[]` / `quiz{}` for that page (questions are never generated) |

## 6. Test results

```
flutter analyze            → No issues found!
flutter test               → +321: All tests passed!   (5 Dec 2026)
flutter build apk --release --split-per-abi --dart-define-from-file=supabase.env.json
                           → app-arm64-v8a-release.apk (34.6 MB, the one to submit)
                             version 1.6.0+12 → versionCode 2012 (arm64)
```

Live checks of the final round (4 Dec 2026): « Cloud · Connecté (anonyme) », « Don't keep activities » capture and the animations were checked on an Android emulator with the release APK. On the phone, a fresh install created one anonymous user and the registration worked.

Gemini, on the emulator with `GEMINI_MODEL=gemini-3.5-flash`: 8 of 8 Campy messages (Derja general, French campus, English campus, refusal, twice each) were answered in the right language, 3 to 10 s each, with no overload; a **generated test image** (not the official timetable) was read into the week grid in 7 s. `gemini-3.5-flash-lite` was tried first and dropped: 4 of 10 chat calls ended on the fallback (`503 high demand`).

Phone fixes (4 Dec, evening): the design is back to its state before the final round (home, Salles, Infos, Cours, Capture and quiz goldens equal the old ones pixel for pixel); the Accueil camera is gone; Campy is a plain chatbot with « + ». The official SI2-Gr1 timetable photo was read 27/27 on the emulator; the exam calendar was tested with a generated image (4/4).

## 7. Écarts

**Final round**

- Campy has no chips. The quiz is reached by Capture, « 2 min bark » or by asking how to revise; a quiz is finished before asking Campy something else.
- A word that is only a context word (taw, where…) still routes alone, because the existing router rows require it.
- A plain mention of a taken room is accepted when a cited course or exam fact names it (« your TP is in … »).
- A course that starts on a slot but ends elsewhere keeps its real hours.
- The relevé buttons keep the 3px shadow (their own rule), next to the one-primary-shadow rule.
- No `docs/edt_SI2-Gr1.*` and no `docs/survey_2026-12-05.json`: no campus data changed.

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

**Inscription (registration form)**

- **Accueil.** The preview card (« Dès … » / « Va en … ») is hidden until a profile exists. Accueil is only shown before registration, so in practice it is hidden.
- **Student without the seed notes (new copy).** Home hero: « `{revisionMinutes} min` · [À CONFIRMER · page à réviser] ». Campy card: « RÉVISION · [À CONFIRMER · page à réviser] », « {n} page(s) », button « Capturer une page ». « 2 min bark » opens Capture instead of a quiz.
- **New occupancy copy.** Trust « occupée selon ton emploi du temps », sheet « Occupée · selon ton emploi du temps » / « Occupée selon ton emploi du temps. ».
- **The student's own day.** A weekday on which the student entered at least one course counts as their complete day (« Plus de cours aujourd'hui », « Lyoum kmelt », next class); it is labelled as their data (« Outil · ton emploi du temps »). A weekday with no course entered stays unknown (placeholders). Without this, a student-entered timetable could never produce those lines, and §5.2 asks for them.
- **Occupancy scope.** A student's course makes its room occupied at its own slot only. It never makes a room « réservée bientôt » (that would steer the student away from their own next room) and never makes one free.
- **Exam date bound.** « today → 2027-07-31 » is checked when the student saves the exam. On load only the upper bound is checked: a saved exam does not become invalid once it is past; it simply leaves the list of upcoming exams.
- **`exams[].groups`.** An exam without this key would be visible to every group. All three exams carry `["SI2-Gr1"]`.
- **Changing groupe** in step 1 removes the completions of the previous group's exams.
- **Importer** replaces any course on the same (day, slot). An imported course left unchanged keeps « vérifié »; edited, it becomes the student's (`source: user`).
- **Summary counts.** « {m} examens » counts the student's own exams; completed fields of campus exams are counted in « {k} champs complétés ».
- **Mes données** opens on the review step (the « C'est noté » stamp heads it too), with chips Toi / Cours / Examens to reach steps 1–3.
- **Date picker.** Flutter's Material date picker, in French (`GlobalMaterialLocalizations`) and themed to the notebook (paper, ink, green selection, Bricolage header, no elevation, no ripple). Its layout stays Material's.
- **Time wheels.** The value stays [À CONFIRMER · heure] until the student turns or taps a wheel, so the wheel's resting position (07:00) is never saved as a default.
- **Forbidden values** are also refused inside typed text (matière, abréviation): « valeur non reconnue ».
- **Captured page counts** are now stored apart from the seeded counts (`captured` in `mc.user.v1`); a pre-registration `counts` entry is ignored. `UserRepository` no longer exposes `profile`: `AppState.profile` reads `ProfileRepository`.
- **Router.** « taw », « win », « wyn » are salles context words worth 0.5: alone they still route to salles (a question with only « taw » is answered by the router, never by Campy IA), but they never outweigh another keyword.
- **`timetablesComplete['SI2-Gr1']`** was not added: `timetablesComplete` is keyed by weekday and means « every group's timetable of that day is known », which would make every unlisted room free. One group's week proves no room free, so only `groupDaysComplete.SI2-Gr1` is set. The home decision card therefore still shows `[À CONFIRMER · salle]` on a day with no survey and no relevé (own or another student's); every course of the week now has its room.
- **Split slots** (two rooms or two subjects for sub-groups): stored once per room; the student's day shows one course naming both; « Importer » brings a same-subject split slot without a room (the student picks theirs) and skips a two-subject slot (Thu 10:10 and 13:30).
- **Subject names** of the new entries are the photo's text as printed (« Programation java », « Théorie Lang et Auto », « Gestion d'entrepri »…); the three subjects already verified keep their full names.
- **« Salle D » vs « salle d'info ».** A letter glued to an apostrophe or another letter is not Salle A–E; « Salle D » followed by a space and a word still counts as the room (stricter than « space + non-letter », so an uncited « Salle D fergha » can never slip through).
- **Campy chip row.** The bottom row keeps only « Rivezli » / « Rja3 … » (the revision flow); the 3 question chips are gone.
- **`doc-extract` group check.** It compares against the exact list of the 12 group ids rather than the regex `^[A-Z0-9]{2,4}-Gr\d{1,2}$`, which would have refused SI3, TIC3 and TIC1-Grp3.
- **Crowd relevés** are read only for the current slot, every 2 min while Maintenant or Salles is visible. A relevé changed in the same slot updates the same row (same `local_id`), as the unique index requires.
- **Fast path** is 4 taps to the last step (groupe · Suivant · Plus tard · Plus tard) + « Voir ma décision »: « Suivant » is needed to leave step 1.
- **Tests.** The inscription goldens are taken at 390×844; the guideline checks (overflow, font ≥ 12, tap targets, slate/amber text) run at 360×640, 390×844 and 412×915, text ×1 and ×1.3. The integration test keeps the profile in memory, so a device's real registration is never touched; the disk storage is covered by the `LocalProfileRepository` unit tests.

**Outside §2/§6/§8 (a problem in the HTML, fixed)**

- **Campy toast.** In the HTML the toast sits 88px from the bottom, over the composer, for 6 s, so "Vérifier" cannot be tapped. In Campy it now drops from the top (the HTML's `drop` keyframe). It stays at the bottom on every other screen.

## 8. Three-minute video script

Filmed on the real phone, in real time, release APK built with `--dart-define-from-file=supabase.env.json`, animations at 1x. Start from a fresh install. **Just before filming, try the three typed questions: a failed model call shows the router answer or « Ma na3rafch » (retake).**

| Time | Shot |
|---|---|
| 0:00 | Fresh install → « Aziz » → SI2-Gr1 → « Importer (photos ou PDF) » → the real timetable photo → week grid → C'est noté |
| 0:30 | The decision (from the real survey; with none, from a live relevé, shown « relevé par toi ») |
| 0:50 | Salles: a room → « Libre maintenant » → « Relevé · HH:MM » (a second phone only after signing in is checked on it) |
| 1:20 | Campy, typed: « fasserli kifeh el commutateur yab3ath el trame », « quel est mon prochain examen ? », « where can I study now? » (each verified once on the emulator, 4 Dec) |
| 1:50 | Photo of p.19 → quiz → Chouf → Ekteb « Pas tout à fait » → J+2 |
| 2:35 | The announcement switch and badge (a new announcement only if it is real and sourced) |
| 2:50 | Mes données: « Cloud · Connecté (anonyme) » |

**Pitch line (Data & IA):** « OCR sur l'appareil, Campy répond depuis les vraies données du campus avec l'outil affiché, correction Ekteb déterministe — zéro donnée inventée. »

## 9. Submission checklist (Sunday 6 December, evening, iz-academy.com)

- [ ] GitHub link. Check that `key.properties` and `*.jks` are **not** in the repo.
- [ ] APK: `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (`flutter build apk --release --split-per-abi --dart-define-from-file=supabase.env.json`)
- [ ] Video (3 min, filmed in the app, after the data in §4 is filled in)

Store description: « MON CAMPUS — Tfakker bel Derja. Ekteb bel français. Une décision, pas un tableau de bord. »

Fonts: Bricolage Grotesque, Inter and IBM Plex Mono, bundled under the SIL Open Font License (`assets/fonts/OFL-*.txt`).
