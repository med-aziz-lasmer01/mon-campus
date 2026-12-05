// The optional e-mail account: sign up keeps the data, sign in brings it
// back. In-memory backend only.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/data/chat_history.dart';
import 'package:mon_campus/data/cloud_repository.dart';
import 'package:mon_campus/data/models/profile.dart';
import 'package:mon_campus/l10n/strings_fr.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/profiles.dart';
import '../helpers.dart';
import 'cloud_test.dart' show FakeCloud, idle;

class AccountCloud extends FakeCloud implements CloudAccount {
  final accounts = <String, String>{};
  String? mail;
  @override
  String? get email => mail;
  @override
  Future<String?> signUp(String email, String password) async {
    if (accounts.containsKey(email)) return 'taken';
    accounts[email] = password;
    await signIn();
    mail = email;
    return null;
  }

  @override
  Future<String?> logIn(String email, String password) async {
    if (accounts[email] != password) return 'bad';
    mail = email;
    return null;
  }

  @override
  Future<void> logOut() async => mail = null;

  final resets = <String>[];
  final recovery = StreamController<void>.broadcast();
  @override
  Future<String?> resetPassword(String email) async {
    resets.add(email);
    return null;
  }

  @override
  Future<String?> updatePassword(String password) async {
    if (mail == null) return 'other';
    accounts[mail!] = password;
    return null;
  }

  @override
  Stream<void> get passwordRecovery => recovery.stream;

  /// The role of each address (students unless said).
  final roles = <String, String>{};
  final guided = <String>{};
  @override
  Future<String> role() async => roles[mail] ?? 'etudiant';
  @override
  Future<bool> guideSeen() async => guided.contains(mail);
  @override
  Future<void> setGuideSeen() async => guided.add(mail!);
}

void main() {
  test('sign up → sign out → new phone signs in → data is back', () async {
    final cloud = AccountCloud()..up = true;
    final app = await makeApp(cloud: cloud);
    await idle();
    app.submit('aslema');
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    app.mesDonnees();
    app.obAccount(create: true);
    app.obAccountMail('essai@exemple.test');
    app.obAccountPassword('motdepasse');
    await app.obAccountSubmit();
    await idle();
    expect(app.accountEmail, 'essai@exemple.test');
    final courses = app.sp!.timetable.length, name = app.sp!.prenom;
    await app.obLogOut();
    expect(app.accountEmail, isNull);
    app.dispose();

    final other = await makeApp(cloud: cloud, profiles: MemProfiles());
    cloud.guided.add('essai@exemple.test'); // it saw the guide before
    other.startOnboarding();
    expect(other.screen, 14, reason: 'one sign-in screen');
    other.authMode(false);

    other.authSet(mail: 'essai@exemple.test', password: 'mauvais-mot');
    await other.authSubmit();
    expect(other.auth!.error, S.errIdentifiants);
    other.authSet(password: 'motdepasse');
    await other.authSubmit();
    await idle();
    // an account with data: straight to Accueil, never the guide again
    expect(other.screen, isNot(anyOf(11, 14)));
    expect(other.guideSeen, isTrue);
    expect(other.sp!.prenom, name);
    expect(other.sp!.timetable.length, courses);
    expect(other.history.all.single.lines.first.text, 'aslema');
    other.dispose();
  });

  test('sign up asks name and class; the guide once per account', () async {
    final cloud = AccountCloud()..up = true;
    final app = await makeApp(cloud: cloud, profiles: MemProfiles());
    app.startOnboarding();
    app.authSet(mail: 'gg@exemple.test', password: 'motdepasse');
    await app.authSubmit();
    expect(app.auth!.error, S.errPrenomVide);
    app.authSet(nom: 'Gg', groupe: 'XYZ'); // not in the list
    await app.authSubmit();
    expect(app.auth!.error, S.errClasseVide);
    app.authSet(groupe: 'SI2-Gr1');
    await app.authSubmit();
    await idle();
    expect([app.screen, app.sp!.prenom, app.sp!.groupe], [11, 'Gg', 'SI2-Gr1']);
    // the student enters nothing: the class's published week and exams
    expect(app.studentEntry, isFalse);
    expect(app.merged.own, isNotEmpty);
    expect(app.exams, hasLength(3));
    app.finishGuide();
    // after the guide, straight to Accueil (the decision)
    expect(app.screen, anyOf(2, 3, 9));
    await idle();
    expect(cloud.guided, contains('gg@exemple.test'));
    // the next launch: signed in already, no login, no guide
    final profiles = app.profiles;
    app.dispose();
    final again = await makeApp(cloud: cloud, profiles: profiles);
    expect(again.screen, 1, reason: 'the splash first');
    again.startOnboarding();
    expect(again.screen, anyOf(2, 3, 9), reason: 'straight to Accueil');
    await again.signOut();
    expect([again.screen, again.sp, again.accountEmail], [1, null, null]);
    again.dispose();
  });

  test('an admin account opens the admin space, and again after a restart',
      () async {
    final cloud = AccountCloud()..up = true;
    cloud.accounts['admin@exemple.test'] = 'motdepasse';
    cloud.roles['admin@exemple.test'] = 'admin';
    final app = await makeApp(cloud: cloud, profiles: MemProfiles());
    app.startOnboarding();
    app.authMode(false);
    app.authSet(mail: 'admin@exemple.test', password: 'motdepasse');
    await app.authSubmit();
    expect(
      [app.screen, app.admin.page, app.admin.role],
      [13, 'groupes', 'admin'],
    );
    app.dispose();
    final again = await makeApp(
      cloud: cloud,
      profiles: MemProfiles(),
      prefs: {roleKey: 'admin'}, // kept on the phone
    );
    expect(again.screen, 1);
    again.startOnboarding();
    expect([again.screen, again.staff], [13, true]);
    again.dispose();
  });

  test('forgotten password: e-mail only, then the new one from the link',
      () async {
    final cloud = AccountCloud()..up = true;
    cloud.accounts['gg@exemple.test'] = 'ancien-mot';
    final app = await makeApp(cloud: cloud, profiles: MemProfiles());
    app.startOnboarding();
    app.authMode(false);
    app.authForgot();
    app.authSet(mail: 'pas-un-email');
    await app.authSubmit();
    expect([app.auth!.error, cloud.resets], [S.emailInvalide, isEmpty]);
    app.authSet(mail: 'gg@exemple.test');
    await app.authSubmit();
    expect([app.auth!.sent, cloud.resets], [true, ['gg@exemple.test']]);
    app.authBackToSignIn();
    expect(app.auth!.forgot, isFalse);
    // the link of the e-mail opens the app, signed in to reset
    cloud.mail = 'gg@exemple.test';
    cloud.recovery.add(null);
    await idle();
    expect([app.screen, app.auth!.newPassword], [14, true]);
    app.authSet(password: 'nouveau-mot');
    await app.authSubmit();
    expect(cloud.accounts['gg@exemple.test'], 'nouveau-mot');
    expect([cloud.mail, app.auth!.newPassword], [null, false]);
    app.dispose();
  });

  test('stuck on the profile page: the sign-in link works', () async {
    final cloud = AccountCloud()..up = true;
    cloud.accounts['admin@exemple.test'] = 'motdepasse';
    cloud.roles['admin@exemple.test'] = 'admin';
    cloud.mail = 'autre@exemple.test'; // signed in, no profile on the phone
    final app = await makeApp(cloud: cloud, profiles: MemProfiles());
    app.startOnboarding();
    expect(app.auth!.profileOnly, isTrue);
    await app.authOtherAccount();
    expect(
      [cloud.mail, app.screen, app.auth!.create, app.auth!.profileOnly],
      [null, 14, false, false],
    );
    app.authSet(mail: 'admin@exemple.test', password: 'motdepasse');
    await app.authSubmit();
    expect([app.screen, app.admin.page], [13, 'groupes']);
    app.dispose();
  });

  test('a conversation survives a restart; the list reopens it', () async {
    final app = await makeApp();
    app.reduceMotion = true;
    Future<void> say(String q) async {
      app.submit(q);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }

    await say('wyn n3adi taw');
    await say('wa9tech el devoir');
    app.newConversation();
    await say('chnowa el annonces');
    expect(app.history.all.length, 2);
    final a = app.history.all.first.id;
    final saved = (await SharedPreferences.getInstance()).getString(
      ChatHistory.key,
    )!;
    app.dispose();

    final again = await makeApp(prefs: {ChatHistory.key: saved});
    expect(again.history.all.length, 2);
    expect(again.chat.askTurns.first.text, 'chnowa el annonces');
    again.openConversation(a);
    expect(
      [for (final t in again.chat.askTurns) if (t.role == 'student') t.text],
      ['wyn n3adi taw', 'wa9tech el devoir'],
    );
    again.dispose();
  });

  test('asking how to memorise → the revision of the own page', () async {
    final app = await makeApp();
    app.reduceMotion = true;
    app.submit('kifeh n7fedh el cours ?');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    // one concrete next step: no method, no refusal, nothing starts by itself
    expect(app.history.current!.lines.last.text, S.coachAvecPage['aeb']);
    expect(app.chat.composer, 'ask');
    app.dispose();
  });

  test('skipping the group: nothing blocks, no name in the greeting', () async {
    final app = await makeApp(profiles: MemProfiles());
    app.startOnboarding();
    expect(app.step1Ok, isTrue);
    app.obLater();
    app.obLater();
    app.obLater();
    await app.obFinish();
    expect(app.screen, 11); // the guide, then Accueil
    app.finishGuide();
    final StudentProfile p = app.sp!;
    expect([p.prenom, p.groupe, app.screen], ['', '', 2]);
    app.dispose();
  });
}
