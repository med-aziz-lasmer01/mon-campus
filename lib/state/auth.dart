part of 'app_state.dart';

/// The sign-in screen: "Créer un compte" | "Se connecter", then — for an
/// account with no profile yet — the name and the class only.
class AuthDraft {
  AuthDraft({
    this.create = true,
    this.profileOnly = false,
    this.forgot = false,
    this.newPassword = false,
  });
  bool create, profileOnly;

  /// "Mot de passe oublié" (the e-mail only) · the new password after the
  /// link of the e-mail · the request was accepted.
  bool forgot, newPassword, sent = false;
  bool show = false, busy = false;
  String mail = '', password = '', nom = '', groupe = '';
  String? error;
}

const roleKey = 'mc.role';

extension AuthFlow on AppState {
  /// With the cloud, the app is used signed in (the session is kept on the
  /// phone: once, until "Se déconnecter").
  bool get needsSignIn => account != null && accountEmail == null;

  /// The signed-in account is an admin's or a club's.
  bool get staff => staffRole == 'admin' || staffRole == 'club';

  void openAuth({bool create = true}) {
    auth = AuthDraft(create: create);
    show(14);
  }

  void authForgot() {
    auth = AuthDraft(create: false, forgot: true)..mail = auth?.mail ?? '';
    _render();
  }

  /// "Retour" of the forgotten password: the sign-in form again.
  void authBackToSignIn() {
    auth = AuthDraft(create: false)..mail = auth?.mail ?? '';
    _render();
  }

  /// The reset link of the e-mail opened the app: the new password.
  void openNewPassword() {
    auth = AuthDraft(create: false, newPassword: true);
    show(14);
  }

  Future<void> _submitForgot(AuthDraft a, CloudAccount acc) async {
    final mail = a.mail.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mail)) {
      a.error = S.emailInvalide;
      return _render();
    }
    a
      ..busy = true
      ..sent = false
      ..error = null;
    _render();
    final failed = await acc.resetPassword(mail);
    a.busy = false;
    a.sent = failed == null;
    a.error = switch (failed) {
      null => null,
      'email' => S.emailInvalide,
      'rate' => S.tropDEmails,
      'network' => S.errReseau,
      _ => S.errEnvoi,
    };
    _render();
  }

  Future<void> _submitNewPassword(AuthDraft a, CloudAccount acc) async {
    if (a.password.length < 6) {
      a.error = S.errMotDePasse;
      return _render();
    }
    a
      ..busy = true
      ..error = null;
    _render();
    final failed = await acc.updatePassword(a.password);
    if (failed != null) {
      a
        ..busy = false
        ..error = failed == 'network' ? S.errReseau : S.errLienExpire;
      return _render();
    }
    // signs in again with the new password
    await acc.logOut();
    await _setRole(null);
    auth = AuthDraft(create: false);
    show(14);
    showToast(S.motDePasseChange);
  }

  /// "J'ai déjà un compte" on the profile page: leaves the session that has
  /// no profile and opens the sign-in form.
  Future<void> authOtherAccount() async {
    await account?.logOut();
    await _setRole(null);
    openAuth(create: false);
  }

  void authMode(bool create) {
    auth!
      ..create = create
      ..error = null;
    _render();
  }

  void authEye() {
    auth!.show = !auth!.show;
    _render();
  }

  void authSet({String? mail, String? password, String? nom, String? groupe}) {
    final a = auth!;
    a
      ..mail = mail ?? a.mail
      ..password = password ?? a.password
      ..nom = nom ?? a.nom
      ..groupe = groupe ?? a.groupe
      ..error = null;
    _render();
  }

  Future<void> authSubmit() async {
    final a = auth, acc = account;
    if (a == null || acc == null || a.busy) return;
    if (a.forgot) return _submitForgot(a, acc);
    if (a.newPassword) return _submitNewPassword(a, acc);
    final mail = a.mail.trim().toLowerCase();
    final askProfile = a.profileOnly || a.create;
    String? why;
    if (!a.profileOnly) {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mail)) {
        why = S.errEmail;
      } else if (a.password.length < 6) {
        why = S.errMotDePasse;
      }
    }
    if (why == null && askProfile) {
      why = PV.prenom(a.nom);
      // the class is picked from the admin's list, never typed
      if (why == null && !campus.groups.contains(a.groupe)) {
        why = S.errClasseVide;
      }
    }
    if (why != null) {
      a.error = why;
      return _render();
    }
    a.busy = true;
    a.error = null;
    _render();
    try {
      if (!a.profileOnly) {
        // what this phone holds reaches the account it belongs to first
        await outbox.flush();
        final failed = a.create
            ? await acc.signUp(mail, a.password)
            : await acc.logIn(mail, a.password);
        if (failed != null) {
          a.error = AppState._accountErrorOf(failed);
          return;
        }
        final role = await acc.role();
        if (role == 'admin' || role == 'club') {
          await _enterStaff(role);
          return;
        }
        await _setRole(null);
        if (!a.create) {
          await profiles.clear();
          await _restoreAccountData();
          if (sp == null) {
            a.profileOnly = true;
            return;
          }
          return await _enterStudent();
        }
      }
      await _saveStudent(a.nom.trim(), a.groupe.trim());
      await _enterStudent();
    } catch (e) {
      debugPrint('connexion: $e');
      a.error = S.errReseau;
    } finally {
      a.busy = false;
      _render();
    }
  }

  Future<void> _saveStudent(String nom, String groupe) async {
    final at = clock.now().toIso8601String();
    final p = StudentProfile(
      createdAt: sp?.createdAt ?? at,
      updatedAt: at,
      prenom: nom,
      groupe: groupe,
      timetable: sp?.timetable ?? const [],
      exams: sp?.exams ?? const [],
      skipped: const Skipped(timetable: true, exams: true),
    );
    await profiles.save(p);
    _pushProfile(p);
    await profiles.clearDraft();
    _reseed();
  }

  /// A student enters: the guide once per account, then Accueil.
  Future<void> _enterStudent() async {
    auth = null;
    ob = null;
    final seen = await account!.guideSeen();
    final prefs = await SharedPreferences.getInstance();
    guideSeen = seen;
    if (seen) {
      await _setGuide(seen: true);
      show(_homeScreen);
    } else {
      await prefs.remove(AppState.guideSeenKey);
      await _setGuide(pending: true);
      guideStep = 0;
      show(11);
    }
    unawaited(runSync());
    unawaited(_dataChanged());
  }

  Future<void> _setRole(String? role) async {
    staffRole = role;
    final prefs = await SharedPreferences.getInstance();
    role == null
        ? await prefs.remove(roleKey)
        : await prefs.setString(roleKey, role);
  }

  Future<void> _enterStaff(String role) async {
    await _setRole(role);
    auth = null;
    ob = null;
    admin.resume(role);
    show(13);
  }

  /// "Se déconnecter" (student or staff): nothing of the account stays on
  /// the phone.
  Future<void> signOut() async {
    final acc = account;
    if (acc == null) return;
    _pushKey = null;
    await push.unregister();
    await acc.logOut();
    await outbox.reset();
    await profiles.clear();
    await profiles.clearDraft();
    await history.clear();
    chat.clearAsk();
    await _setRole(null);
    ob = null;
    auth = null;
    show(1);
  }
}
