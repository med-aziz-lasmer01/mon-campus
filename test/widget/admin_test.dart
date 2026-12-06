// The admin and club spaces, against an in-memory server. The real rights and
// conflicts are the database's (supabase/tests/shared_campus_rules.sql).
import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:mon_campus/admin/admin_repo.dart';
import 'package:mon_campus/l10n/strings_fr.dart';

import 'harness.dart';

class FakeAdmin implements AdminRepo {
  @override
  Future<void> deleteAll(String table) async {}

  FakeAdmin(this.role);
  String role;
  @override
  bool get configured => true;
  @override
  String? email;
  @override
  String? get uid => 'me';
  final tables = <String, List<AdminRow>>{
    'groupes': [
      {'id': 'G1'},
    ],
    'salles': [
      {'id': 'Amphi', 'type': 'AMPHI'},
      {'id': 'Salle 1', 'type': 'SALLES'},
    ],
    'seances': [
      {
        'id': 's1',
        'groupe_id': 'G1',
        'matiere': 'Réseaux',
        'salle_id': 'Amphi',
        'jour': 3,
        'debut': '08:30:00',
        'fin': '10:00:00',
        'statut': 'prevu',
      },
    ],
    'examens': [],
    'annonces': [],
  };
  String? refuse;

  @override
  Future<String> signIn(String email, String password) async {
    if (password != 'ok') {
      throw const AdminError('E-mail ou mot de passe incorrect');
    }
    this.email = email;
    return role;
  }

  @override
  Future<void> signOut() async => email = null;
  @override
  Future<List<AdminRow>> list(String table) async => [
    for (final r in tables[table] ?? const <AdminRow>[]) Map.of(r),
  ];
  @override
  Future<void> save(
    String table,
    AdminRow row, {
    String key = 'id',
    bool insert = false,
  }) async {
    if (refuse != null) throw AdminError(refuse!);
    final t = tables.putIfAbsent(table, () => []);
    if (!insert && row[key] != null) {
      t.removeWhere((r) => r[key] == row[key]);
    }
    t.add({'id': 'n${t.length}', ...row});
  }

  @override
  Future<void> delete(String table, Object id, {String key = 'id'}) async =>
      tables[table]!.removeWhere((r) => r[key] == id);
  @override
  Future<List<AdminRow>> accounts() async => [
    {'user_id': 'u2', 'email': 'a@b.c', 'role': 'etudiant', 'groupe': 'G1'},
  ];
  @override
  Future<void> setRole(String userId, String role) async {}
}

Future<void> login(WidgetTester t, String password) async {
  await t.enterText(find.byType(TextField).first, 'x@campus.test');
  await t.enterText(find.byType(TextField).last, password);
  await t.tap(find.text(S.seConnecter.toUpperCase()));
  await settle(t);
}

void main() {
  testWidgets('admin: login, groups first, a conflict is shown, then saved', (
    t,
  ) async {
    final repo = FakeAdmin('admin');
    final app = await pumpApp(t, adminRepo: repo);
    app.openAdmin();
    await settle(t);
    await login(t, 'non');
    expect(find.text('E-mail ou mot de passe incorrect'), findsOneWidget);
    await login(t, 'ok');
    // straight on the groups: no dashboard
    expect(app.admin.page, 'groupes');
    expect(find.text('Tableau de bord'), findsNothing);
    expect(find.text('+ NOUVEAU GROUPE'), findsOneWidget);
    Future<void> menu() async {
      await t.tap(find.byKey(const ValueKey('admin-menu')));
      await settle(t);
    }

    await menu();
    for (final p in [
      'groupes', 'seances', 'examens', 'annonces', 'salles', 'comptes', 'libre',
    ]) {
      expect(find.byKey(ValueKey('admin-$p')), findsOneWidget, reason: p);
    }
    expect(find.text(S.seDeconnecter), findsOneWidget);
    // Android back, then a tap outside: the drawer closes first
    await t.binding.handlePopRoute();
    await settle(t);
    expect([app.screen, app.admin.page, app.admin.drawer], [13, 'groupes', false]);
    await menu();
    await t.tapAt(const Offset(370, 400));
    await settle(t);
    expect(app.admin.drawer, isFalse);
    await menu();
    await t.tap(find.byKey(const ValueKey('admin-seances')));
    await settle(t);
    expect([app.admin.page, app.admin.drawer], ['seances', false]);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(app.admin.page, 'groupes');
    app.admin.groupe = 'G1';
    app.admin.open('seances');
    await settle(t);
    app.admin.open('seance', repo.tables['seances']!.first);
    await settle(t);
    repo.refuse = 'Salle déjà prise : Amphi (X G2, 08:30–10:00)';
    await app.admin.save('seances', app.admin.form, list: 'seances');
    await settle(t);
    expect(find.textContaining('Salle déjà prise'), findsOneWidget);
    expect(app.admin.page, 'seance', reason: 'back to the form');
    repo.refuse = null;
    app.admin.form['statut'] = 'annule';
    await app.admin.save('seances', app.admin.form, list: 'seances');
    await settle(t);
    expect(app.admin.page, 'seances');
    expect(repo.tables['seances']!.single['statut'], 'annule');
    // a cancelled session frees its room; an exam takes one
    final wed = DateTime(2026, 12, 2);
    app.admin.open('libre');
    await settle(t);
    expect(app.admin.freeRooms(wed, 510, 600), ['Amphi', 'Salle 1']);
    app.admin.examens = [
      {
        'date': '2026-12-02',
        'debut': '08:30:00',
        'salle_id': 'Salle 1',
        'statut': 'prevu',
      },
    ];
    expect(app.admin.freeRooms(wed, 510, 600), ['Amphi']);
    await finish(t, app);
  });

  testWidgets('club: publishes and searches a room, nothing else', (t) async {
    final app = await pumpApp(t, adminRepo: FakeAdmin('club'));
    app.openAdmin();
    await settle(t);
    await login(t, 'ok');
    expect(find.text('Espace club'), findsOneWidget);
    expect(find.byKey(const ValueKey('admin-menu')), findsNothing);
    expect(find.byKey(const ValueKey('admin-annonces')), findsOneWidget);
    expect(find.byKey(const ValueKey('admin-libre')), findsOneWidget);
    for (final p in ['seances', 'examens', 'salles', 'groupes', 'comptes']) {
      expect(find.byKey(ValueKey('admin-$p')), findsNothing, reason: p);
    }
    app.admin.open('annonce');
    await settle(t);
    expect(find.text('Scolarité'), findsNothing);
    await finish(t, app);
  });

  testWidgets('a student account never sees the space', (t) async {
    final app = await pumpApp(t, adminRepo: FakeAdmin('etudiant'));
    app.openAdmin();
    await settle(t);
    await login(t, 'ok');
    expect(find.text('Ce compte n’est ni admin ni club'), findsOneWidget);
    expect(app.admin.page, 'login');
    expect(find.text('Tableau de bord'), findsNothing);
    await finish(t, app);
  });
}
