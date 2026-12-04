import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_repository.dart';

/// Supabase backend: anonymous auth (the session is persisted by
/// supabase_flutter), tables with Row Level Security per student, private
/// bucket `user-files`. URL and key come from --dart-define-from-file.
class SupabaseCloudRepository implements CloudRepository {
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
  Stream<bool> get online => Connectivity().onConnectivityChanged.map(
    (r) => r.any((x) => x != ConnectivityResult.none),
  );
}
