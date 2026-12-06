// The admin / club side of the shared campus database. It keeps its own
// session, apart from the student's: signing in here never touches the
// student's anonymous session or data. Every right is checked by the server
// (Row Level Security); the app only hides what a role cannot do.
import 'package:supabase_flutter/supabase_flutter.dart';

/// A refusal to show as it is (a conflict message of the server, no rights…).
class AdminError implements Exception {
  const AdminError(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef AdminRow = Map<String, dynamic>;

abstract class AdminRepo {
  /// Built with the cloud config.
  bool get configured;

  /// The signed-in account, or null.
  String? get email;
  String? get uid;

  /// Signs in and returns the role: 'admin' | 'club' | 'etudiant'.
  Future<String> signIn(String email, String password);
  Future<void> signOut();

  Future<List<AdminRow>> list(String table);

  /// Inserts [row] when [insert] or when it has no [key], else updates the row
  /// of that key.
  Future<void> save(
    String table,
    AdminRow row, {
    String key = 'id',
    bool insert = false,
  });
  Future<void> delete(String table, Object id, {String key = 'id'});
  Future<void> deleteAll(String table);

  /// E-mail accounts with their role (admin only).
  Future<List<AdminRow>> accounts();
  Future<void> setRole(String userId, String role);
}

class NoAdmin implements AdminRepo {
  const NoAdmin();
  static const _off = AdminError('Pas de serveur dans cette version');
  @override
  bool get configured => false;
  @override
  String? get email => null;
  @override
  String? get uid => null;
  @override
  Future<String> signIn(String email, String password) async => throw _off;
  @override
  Future<void> signOut() async {}
  @override
  Future<List<AdminRow>> list(String table) async => throw _off;
  @override
  Future<void> save(
    String table,
    AdminRow row, {
    String key = 'id',
    bool insert = false,
  }) async => throw _off;
  @override
  Future<void> delete(String table, Object id, {String key = 'id'}) async =>
      throw _off;
  @override
  Future<void> deleteAll(String table) async => throw _off;
  @override
  Future<List<AdminRow>> accounts() async => throw _off;
  @override
  Future<void> setRole(String userId, String role) async => throw _off;
}

class SupabaseAdminRepo implements AdminRepo {
  /// The app's own client: one session, kept across launches; the account's
  /// role opens the right space.
  SupabaseAdminRepo(this._client);
  final SupabaseClient _client;

  @override
  bool get configured => true;
  @override
  String? get email => _client.auth.currentUser?.email;
  @override
  String? get uid => _client.auth.currentUser?.id;

  static const _timeout = Duration(seconds: 12);

  Future<T> _run<T>(Future<T> Function() f) async {
    try {
      return await f().timeout(_timeout);
    } on AuthException catch (e) {
      throw AdminError(
        e.code == 'invalid_credentials'
            ? 'E-mail ou mot de passe incorrect'
            : e.code == 'email_not_confirmed'
            ? 'E-mail non confirmé'
            : 'Connexion refusée',
      );
    } on PostgrestException catch (e) {
      throw AdminError(switch (e.code) {
        'P0001' => e.message, // « Salle déjà prise : … »
        '42501' => 'Droits insuffisants',
        '23505' => 'Existe déjà',
        '23503' => 'Utilisé ailleurs : impossible',
        _ => 'Le serveur a refusé (${e.code})',
      });
    } on AdminError {
      rethrow;
    } catch (_) {
      throw const AdminError('Pas de réseau : réessaie');
    }
  }

  @override
  Future<String> signIn(String email, String password) => _run(() async {
    await _client.auth.signInWithPassword(email: email, password: password);
    return await _client.rpc('my_role') as String;
  });

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
  }

  @override
  Future<List<AdminRow>> list(String table) => _run(
    () async => List<AdminRow>.from(await _client.from(table).select()),
  );

  @override
  Future<void> save(
    String table,
    AdminRow row, {
    String key = 'id',
    bool insert = false,
  }) => _run(() async {
    final id = row[key];
    // a rule that hides the row makes an update touch nothing: said so
    final done = insert || id == null
        ? await _client.from(table).insert(row).select()
        : await _client.from(table).update(row).eq(key, id).select();
    if (done.isEmpty) throw const AdminError('Droits insuffisants');
  });

  @override
  Future<void> delete(String table, Object id, {String key = 'id'}) => _run(
    () async {
      final done = await _client.from(table).delete().eq(key, id).select();
      if (done.isEmpty) throw const AdminError('Droits insuffisants');
    },
  );

  @override
  Future<void> deleteAll(String table) => _run(() async {
    await _client.from(table).delete().not('id', 'is', null);
  });

  @override
  Future<List<AdminRow>> accounts() => _run(
    () async => List<AdminRow>.from(await _client.rpc('admin_accounts') as List),
  );

  @override
  Future<void> setRole(String userId, String role) => _run(() async {
    final done = await _client.from('user_roles').upsert({
      'user_id': userId,
      'role': role,
    }).select();
    if (done.isEmpty) throw const AdminError('Droits insuffisants');
  });
}
