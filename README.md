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

- **1 · Toi (required).** Prénom (letters, Arabic script, space, hyphen, apostrophe; 1–30) and one of the 12 groups (no default). « Suivant → » stays disabled until both are valid.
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
- **Seed notes:** p.19, its quiz and the page counts of `student.json` belong to `owner` (Aziz · SI2-Gr1). They load only for a matching profile (case-insensitive prénom, exact groupe). Anyone else starts with 0 pages: the Campy card offers « Capturer une page » and Abda opens Capture.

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

## Import d'un document (inscription)

In the Cours and Examens steps, in this order:

1. « Importer » the verified timetable of the group (when `campus.json` has one).
2. « Importer mon document »: a sheet with ONE choice, « GALERIE » (the photo library: a photo or a screenshot of the document). No camera, no PDF. The sheet closes with « Annuler » or by pulling its handle down.
3. « Saisir à la main »: the manual form, unchanged.

- **Flow:** the file is copied locally, then uploaded to `user-files/<uid>/img_{timetable|exam}/<local_id>.<ext>` with a `files` row (awaited). Then the Edge Function `doc-extract` reads it with Gemini: temperature 0, 30 s, JSON schema, « Ne devine jamais ». The thinking scribble shows while it reads.
- **Validation in Dart** (`lib/logic/doc_import.dart`), before anything is shown:
  - weekday 1–6;
  - the start time must be one of the 6 slot starts, else slot `null` + flagged;
  - the room must be a normalised exact match to one of the 26 rooms, else `null`;
  - the type must be Cr/TD/TP, else `null`;
  - an empty matière drops the row;
  - two rows on the same day and slot are both flagged « conflit »;
  - exam dates must parse, fall within the academic year (Sep–Jul) and be ≥ yesterday, else `null`;
  - `HH:MM` times, else `null`.
- **Review:** valid rows pre-fill the existing form, tagged « lu dans ton document · à vérifier ». Rows missing a slot or type, or in conflict, are listed « À vérifier » (dashed) until the student completes them. An exam whose matière matches a verified exam of the group completes that exam's null fields. Verified values still win, and the conflict is shown.
- **Nothing reaches the profile before « C'est noté ».** Confirmed rows are the student's data (`source: document`, shown « importé de ton document »); they never become verified.
- **Failures:**
  - offline or no cloud config: the button is disabled, with « Il faut du réseau pour lire un document »;
  - 429: « Limite atteinte pour aujourd'hui — saisis à la main »;
  - unreadable, 0 valid rows or timeout: « Je n'ai pas pu lire ton document — saisis-le à la main ».
- **Server:**
  - `supabase/migrations/20261205010000_doc_kinds.sql` adds the `img_timetable` and `img_exam` file kinds.
  - `supabase/functions/doc-extract/index.ts`:
    - requires the user JWT;
    - accepts only a path under `<uid>/`;
    - allows 10 reads per student per 24 h (`ai_calls`);
    - accepts files ≤ 15 MB, pdf/jpeg/png/webp only.
  - Deploy:

  ```bash
  npx supabase db push
  npx supabase functions deploy doc-extract
  ```

## Campy IA

Campy = a plain chatbot (messages + composer, no suggestion chips; the MC app icon is its avatar). Deterministic router + tools first; a bare greeting gets a deterministic reply in its language; Gemini (server-side, key never in the app) only for the rest; every AI reply checked against the campus facts; offline = router only.

- **Flow** (`lib/state/app_state.dart` · `_answerAsk`):
  1. `route(q)` hits → the existing deterministic answer; the model is not called. English questions get English wording (`lib/l10n/strings_en.dart`), same facts; the campus data stays in French. A message that is only a greeting (aslema, ahla, selem, saha, marhaba · bonjour, salut, bonsoir, coucou · hello, hi, hey) → « Aslema! Chnowa t7eb ta3ref 3al campus? » / « Bonjour ! Que veux-tu savoir sur le campus ? » / « Hello! What do you want to know about the campus? », no model call.
  2. Otherwise, when the cloud config is present, the device is online and the anonymous session exists, the app sends `{q, group, facts}` to the Edge Function `campy-ask`. The facts are at most 40, with stable ids (`dec:now`, `cal:now`, `salles:counts`, `salle:Salle 7`, `cours:wd3s0`, `ex:algo`, `ann:a1`), built from the same engines as the screens; a null field is written `[À CONFIRMER]`. Never the name, photos, notes, profile or Campy history.
  3. The model answers in the user's language with `intent` = `campus` (from the facts, cited), `general` (greeting, culture, advice, motivation; may cite nothing) or `none`.
  4. The reply is checked by `lib/ai/llm_guard.dart`, for both intents. Every `fact_id` must exist in the pack (a campus reply needs at least one). Every time, number, date, room name and subject name in the sentence must appear in the cited facts; a room outside the 26 is rejected. Each room mention is judged by the words next to it (3 tokens, same clause): next to « fergha / libre / emchi / rou7 / a9ra / nqra » it must be ok/me; a room that isn't free passes only with a negation next to it (« mouch fergha », « réservée »…) or as a plain mention backed by a cited course/exam fact. « S1 » and « salle d'info » are not rooms.
  5. **campus accepted:** the answer card shows the model's sentence, the app's own text for the cited facts, the tool chip and action of the most cited tool, and « Campy IA · vérifié sur les données ». **general accepted:** the sentence with « Campy IA » only (no tool chip). **campus rejected** with valid facts: the deterministic answer of that tool. **Otherwise** (none, error, quota, timeout of 9 s, offline): « Ma na3rafch. Je réponds seulement avec les données du campus. »
- QUIZ and EKTEB never call the model; grading stays deterministic.
- Each turn goes to `campy_messages` through the outbox, with `meta: {llm, accepted, fact_ids, intent}`. The table's `tool` check is unchanged (no new migration): greetings and general replies are stored with `tool = 'none'`.
- **Server** (`supabase/`):
  - `migrations/20261205000000_ai_calls.sql`: the `ai_calls` table, RLS (owner select + insert), index `(owner, created_at)`.
  - `functions/campy-ask/index.ts`:
    - requires the user JWT (401 otherwise);
    - allows 40 `campy` calls per owner per 24 h (otherwise 429 `{"error":"quota"}`);
    - calls Gemini `generateContent` with the multilingual system instruction, temperature 0.3, an 8 s timeout and a JSON schema `{intent: campus|general|none, dj, fact_ids}`;
    - returns `{"intent":"none","dj":"","fact_ids":[],"error":"llm"}` on any model error.
  - `GEMINI_API_KEY` and `GEMINI_MODEL` are Supabase secrets only.
- **Deploy** (once, from a machine logged in to Supabase):

  ```bash
  npx supabase login
  npx supabase link --project-ref <project-ref>
  npx supabase migration list            # check the init migration is recorded remotely
  npx supabase db push
  npx supabase functions deploy campy-ask
  ```

## Demo

Before the demo, on the phone: Settings › Developer options › Window/Transition/Animator scale = 1x, battery saver OFF. With animations disabled by the system, the app intentionally shows no motion.

**Demo checklist**

- [ ] Animations at 1x, battery saver OFF.
- [ ] Salles → tap Salle 7 → « Libre maintenant » at the current slot: the decision card shows « Va en Salle 7 » with « relevé par toi · HH:MM ».
- [ ] Campy: ask « wyn n3adi taw » (routes to salles).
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
flutter test               → +218: All tests passed!   (4 Dec 2026, fix round 2; 128 → 141 → 152 → 174 → 218)
flutter build apk --release --split-per-abi --dart-define-from-file=supabase.env.json
                           → app-arm64-v8a-release.apk (33.4 MB, the one to submit)
                             app-armeabi-v7a-release.apk (27.4 MB) · app-x86_64-release.apk (35.2 MB)
                             version 1.0.1+2 → versionCode 2002 (arm64), 1002 (armeabi-v7a), 3002 (x86_64)
                             signed CN=NEXORA, package tn.nexora.moncampus, minSdk 24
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
- Release APK installed and launched on an Android emulator (API 37) with the real clock: Accueil, Maintenant, Cours and Campy render, with no crash in logcat. The `integration_test` files have not been run on a device: they run as widget tests in `flutter test`. On a test phone (it reinstalls the app): `flutter test integration_test -d <device>`.
- `test/golden/`: goldens of every BOARD and LOOP state at 390×844 (`test/golden/goldens/`), and of every registration step and sheet (`goldens/inscription/`).
- **Registration (44 new tests):**
  - `test/unit/profile_validator_test.dart`: empty matière, prénom with digits, weekday 7, slot 6, room « Salle 6 », duplicate (weekday, slot), exam time 25:00 and 10:03, a date before today: all rejected; a null room accepted; forbidden values refused in typed text; drops on load and their reasons.
  - `test/unit/merge_test.dart` (FixedClock Wed 2 Dec 2026 11:30): Aziz/SI2-Gr1 + « Importer » keeps every §9 assertion (14/11/1, Salle 7 dès 11:40, Salle 4 avoided, Plan B Salle 8 13/12, the day line, JEU. 08:30 TP JEE, J-6/J-14, the exact Derja lines); archi.room = « Salle B » shows « saisi par toi » with no placeholder; a conflicting value keeps the verified one and shows the conflict line; SI1-Gr2 hides the 3 SI2 exams and the seed notes (0 page, Abda → Capture); student courses are « occupée selon ton emploi du temps » and never free.
  - `test/unit/profile_storage_test.dart`: save → reload equality (atomic write, pointer, `onboarded`); a corrupt `profile.json` → Accueil + `profile.bad.json`; a dropped entry is logged; the draft survives a restart and reopens the form; Effacer.
  - `test/widget/guidelines_test.dart`: every step and sheet at 360×640, 390×844, 412×915, text ×1 and ×1.3; every screen of a student without the seed notes.
  - `test/widget/inscription_flow_test.dart` + `integration_test/inscription_test.dart` (by taps): fresh install → Importer → MER shows 2 courses → Archi salle = Salle B → C'est noté → « Bonjour, Aziz. », Va en Salle 7, dès 11:40 → Campy « Chnowa 3andi lyoum ? » with « Outil · ton emploi du temps » → Cours « Salle B · saisi par toi » → restart opens on the decision card → Modifier → Effacer → Accueil. Fast path (SI2-Gr1 and TIC3): 5 taps, then a free room in ≤ 3.
  - `test/unit/data_test.dart`: `lib/` contains neither « Aziz » nor « SI2-Gr1 »; the exams are scoped to SI2-Gr1; forbidden strings still 0.
- `test/widget/flow_test.dart` and `integration_test/app_test.dart`: the 10 steps of §11, by taps, with a FixedClock set to Wed 2 Dec 2026 11:30. On a device: `flutter test integration_test`.

## 7. Écarts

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
- **Student without the seed notes (new copy).** Home hero: « `{revisionMinutes} min` · [À CONFIRMER · page à réviser] ». Campy card: « RÉVISION · [À CONFIRMER · page à réviser] », « {n} page(s) », button « Capturer une page ». Abda, « 2 min bark » and « Rivezli » open Capture instead of a quiz.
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

Filmed on Saturday, on the real phone, in real time, with real data (release APK built with `--dart-define-from-file=supabase.env.json`, animations at 1x). Start from a fresh install.

| Time | Shot |
|---|---|
| 0:00 | Fresh install → prénom « Aziz » → SI2-Gr1 → « Importer mon document » → GALERIE → the official timetable photo → review: rows « lu dans ton document · à vérifier », [À CONFIRMER] fields completed by hand → C'est noté |
| 0:30 | Home: the decision from the Saturday survey (« Va en … », trust label) |
| 0:50 | Salles: a room → « Libre maintenant ». On a second phone, the same room shows « relevé par un étudiant · HH:MM » |
| 1:20 | Campy: « aslema » (deterministic greeting), « chnowa 3andi lyoum? » (router, tool chip), « kifeh net3allem java? » (« Campy IA »), « chnowa a9rab 7aja lazemni nhadharlha? » (« Campy IA · vérifié sur les données ») |
| 1:50 | Photo of p.19 → « Campy a lu ta page » → quiz → Chouf → Ekteb « Pas tout à fait » → corrections → J+2 |
| 2:35 | Upload a new `campus.json` with a 3rd announcement to the `campus-data` bucket → the notification arrives on the phone (foreground sync, ≤ 2 min) |
| 2:50 | Mes données: « Cloud · Connecté (anonyme) » and « Sauvegardé dans le cloud · HH:MM » |

**Pitch line (Data & IA):** « OCR sur l'appareil, Campy répond depuis les vraies données du campus avec l'outil affiché, correction Ekteb déterministe — zéro donnée inventée. »

## 9. Submission checklist (Sunday 6 December, evening, iz-academy.com)

- [ ] GitHub link. Check that `key.properties` and `*.jks` are **not** in the repo.
- [ ] APK: `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (`flutter build apk --release --split-per-abi --dart-define-from-file=supabase.env.json`)
- [ ] Video (3 min, filmed in the app, after the data in §4 is filled in)

Store description: « MON CAMPUS — Tfakker bel Derja. Ekteb bel français. Une décision, pas un tableau de bord. »

Fonts: Bricolage Grotesque, Inter and IBM Plex Mono, bundled under the SIL Open Font License (`assets/fonts/OFL-*.txt`).
