// The optional e-mail account: sign up keeps the data, sign in brings it
// back. In-memory backend only.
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
    other.startOnboarding();
    other.obAccount(create: false); // "J'ai déjà un compte"

    other.obAccountMail('essai@exemple.test');
    other.obAccountPassword('mauvais-mot');
    await other.obAccountSubmit();
    expect(other.ob!.account!.error, S.errIdentifiants);
    other.obAccountPassword('motdepasse');
    await other.obAccountSubmit();
    await idle();
    // an account with data: straight to Accueil, never the guide
    expect(other.screen, isNot(11));
    expect(other.guideSeen, isTrue);
    expect(other.sp!.prenom, name);
    expect(other.sp!.timetable.length, courses);
    expect(other.history.all.single.lines.first.text, 'aslema');
    other.dispose();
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
