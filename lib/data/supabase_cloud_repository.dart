import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_repository.dart';
import 'db_campus.dart';

/// Supabase backend: anonymous auth (the session is persisted by
/// supabase_flutter), tables with Row Level Security per student, private
/// bucket `user-files`. URL and key come from --dart-define-from-file.
class SupabaseCloudRepository implements CloudRepository, CloudAccount {
  @override
  Future<void> deleteConversation(String id) async {
    final owner = uid;
    if (owner == null) return;
    await client
        .from(CloudTables.messages)
        .delete()
        .eq('owner', owner)
        .eq('meta->>conv', id);
  }

  SupabaseCloudRepository(this.client);
  final SupabaseClient client;

  static const url = String.fromEnvironment('SUPABASE_URL');
  static const key = String.fromEnvironment('SUPABASE_KEY');
  static bool get configured => url.isNotEmpty && key.isNotEmpty;

  @override
  bool get enabled => true;

  @override
  String? get uid => client.auth.currentUser?.id;

  CloudLink _link = CloudLink.offline;
  @override
  CloudLink get link =>
      client.auth.currentUser != null ? CloudLink.connected : _link;

  final _signingIn = SingleFlight<bool>();

  @override
  Future<bool> signIn() => _signingIn.run(_signIn);

  Future<bool> _signIn() async {
    if (client.auth.currentUser != null) return true;
    try {
      await client.auth.signInAnonymously();
      _link = client.auth.currentUser != null
          ? CloudLink.connected
          : CloudLink.refused;
    } on AuthException catch (e) {
      // the server answered: anonymous sign-ins disabled, bad key, …
      debugPrint('cloud: connexion refusée (${e.statusCode} ${e.code})');
      _link = CloudLink.refused;
    } catch (e) {
      debugPrint('cloud: hors ligne ($e)');
      _link = CloudLink.offline; // no network: stay local, retry later
    }
    return client.auth.currentUser != null;
  }

  @override
  String? get email {
    final u = client.auth.currentUser;
    final e = u?.email;
    return u == null || u.isAnonymous || e == null || e.isEmpty ? null : e;
  }

  @override
  Future<String?> signUp(String email, String password) => _auth(() async {
    if (!await signIn()) return 'network';
    final r = await client.auth.updateUser(
      UserAttributes(email: email, password: password),
    );
    // with "Confirm email" on, the address stays pending
    return r.user?.email == email.toLowerCase() ? null : 'confirm';
  });

  @override
  Future<String?> logIn(String email, String password) => _auth(() async {
    await client.auth.signInWithPassword(email: email, password: password);
    return null;
  });

  @override
  Future<void> logOut() async {
    try {
      // this phone only; the data stays in the cloud
      await client.auth.signOut(scope: SignOutScope.local);
    } catch (e) {
      debugPrint('cloud: déconnexion ($e)');
    }
  }

  /// The link of the reset e-mail (declared in the manifest, and allowed in
  /// Supabase → Authentication → URL Configuration → Redirect URLs).
  static const resetLink = 'tn.nexora.moncampus://reset';

  @override
  Future<String?> resetPassword(String email) async {
    try {
      await client.auth.resetPasswordForEmail(email, redirectTo: resetLink);
      return null;
    } on AuthException catch (e) {
      debugPrint('cloud: réinitialisation (${e.statusCode} ${e.code})');
      if (e.statusCode == '429') return 'rate';
      return switch (e.code) {
        'email_address_invalid' || 'validation_failed' => 'email',
        'over_email_send_rate_limit' => 'rate',
        _ => e.statusCode == null ? 'network' : 'other',
      };
    } catch (e) {
      debugPrint('cloud: réinitialisation ($e)');
      return 'network';
    }
  }

  @override
  Future<String?> updatePassword(String password) => _auth(() async {
    await client.auth.updateUser(UserAttributes(password: password));
    return null;
  });

  @override
  Stream<void> get passwordRecovery => client.auth.onAuthStateChange
      .where((s) => s.event == AuthChangeEvent.passwordRecovery)
      .map((_) {});

  @override
  Future<String> role() async => '${await client.rpc('my_role')}';

  @override
  Future<bool> guideSeen() async {
    final id = uid;
    if (id == null) return false;
    try {
      final row = await client
          .from(CloudTables.profiles)
          .select('guide_seen')
          .eq('id', id)
          .maybeSingle();
      return row?['guide_seen'] == true;
    } catch (e) {
      debugPrint('guide: $e');
      return false;
    }
  }

  @override
  Future<void> setGuideSeen() async {
    final id = uid;
    if (id == null) return;
    try {
      await client.from(CloudTables.profiles).upsert({
        'id': id,
        'guide_seen': true,
      });
    } catch (e) {
      debugPrint('guide: $e');
    }
  }

  Future<String?> _auth(Future<String?> Function() op) async {
    try {
      return await op();
    } on AuthException catch (e) {
      debugPrint('cloud: compte refusé (${e.statusCode} ${e.code})');
      return switch (e.code) {
        'email_exists' || 'user_already_exists' => 'taken',
        'weak_password' => 'password',
        'invalid_credentials' => 'bad',
        'email_not_confirmed' => 'confirm',
        'email_address_invalid' || 'validation_failed' => 'email',
        _ => e.statusCode == null ? 'network' : 'other',
      };
    } catch (e) {
      debugPrint('cloud: compte ($e)');
      return 'network';
    }
  }

  @override
  Future<void> upsertRow(String table, Map<String, dynamic> row) => client
      .from(table)
      .upsert(
        row,
        onConflict: table == CloudTables.profiles ? 'id' : 'owner,local_id',
      );

  @override
  Future<void> uploadFile(String path, String localPath, String mime) => client
      .storage
      .from(CloudTables.bucket)
      .upload(
        path,
        File(localPath),
        fileOptions: FileOptions(contentType: mime, upsert: true),
      );

  @override
  Future<List<Map<String, dynamic>>> rows(String table) async =>
      List<Map<String, dynamic>>.from(await client.from(table).select());

  @override
  Future<void> eraseAll() async {
    final u = uid;
    if (u == null) return;
    for (final kind in CloudTables.fileKinds) {
      final objs = await client.storage
          .from(CloudTables.bucket)
          .list(path: '$u/$kind');
      if (objs.isNotEmpty) {
        await client.storage.from(CloudTables.bucket).remove([
          for (final o in objs) '$u/$kind/${o.name}',
        ]);
      }
    }
    for (final t in CloudTables.all) {
      await client
          .from(t)
          .delete()
          .eq(t == CloudTables.profiles ? 'id' : 'owner', u);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> relevesOf(String day, int slot) async =>
      List<Map<String, dynamic>>.from(
        await client
            .from(CloudTables.releves)
            .select()
            .eq('day', day)
            .eq('slot', slot),
      );

  @override
  Stream<void> get campusChanges => _watch('campus-live', const [
    'groupes',
    'salles',
    'seances',
    'examens',
    'annonces',
  ]);

  Stream<void> _watch(String name, List<String> tables) {
    late final StreamController<void> c;
    RealtimeChannel? channel;
    c = StreamController<void>(
      onListen: () {
        var ch = client.channel(name);
        for (final table in tables) {
          ch = ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => c.add(null),
          );
        }
        channel = ch.subscribe();
      },
      onCancel: () async {
        final ch = channel;
        if (ch != null) await client.removeChannel(ch);
      },
    );
    return c.stream;
  }

  /// One read of the shared campus tables.
  Future<DbRows?> campusRows() async {
    if (uid == null && !await signIn()) return null;
    Future<List<Map<String, dynamic>>> all(String t) async =>
        List<Map<String, dynamic>>.from(await client.from(t).select());
    final r = await Future.wait([
      all('groupes'),
      all('salles'),
      all('seances'),
      all('examens'),
      all('annonces'),
    ]);
    return (
      groupes: r[0],
      salles: r[1],
      seances: r[2],
      examens: r[3],
      annonces: r[4],
    );
  }

  @override
  Stream<void> get releveChanges {
    late final StreamController<void> c;
    RealtimeChannel? channel;
    c = StreamController<void>(
      onListen: () {
        channel = client
            .channel('releves-live')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: CloudTables.releves,
              callback: (_) => c.add(null),
            )
            .subscribe();
      },
      onCancel: () async {
        final ch = channel;
        if (ch != null) await client.removeChannel(ch);
      },
    );
    return c.stream;
  }

  @override
  Stream<bool> get online => Connectivity().onConnectivityChanged.map(
    (r) => r.any((x) => x != ConnectivityResult.none),
  );
}
