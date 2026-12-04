import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/cloud_outbox.dart';
import '../data/cloud_repository.dart';
import '../data/doc_source.dart';

/// Reads a timetable or an exam list in a document (server-side model,
/// Edge Function doc-extract). The app validates everything it returns.
abstract class DocExtractor {
  /// Cloud config present, device online, session open.
  bool get active;

  /// Uploads [doc] to the student's private bucket (awaited), records it in
  /// `files`, then asks doc-extract to read it. Returns the raw JSON
  /// ({unreadable: true, error} on any failure).
  Future<Map<String, dynamic>> extract(
    PickedDoc doc, {
    required String kind, // 'auto' | 'notes' | 'timetable' | 'exams'
    required String group,
    required List<String> rooms,
    required List<List<String>> slots,
  });
}

class NoDocExtractor implements DocExtractor {
  const NoDocExtractor();
  @override
  bool get active => false;
  @override
  Future<Map<String, dynamic>> extract(
    PickedDoc doc, {
    required String kind,
    required String group,
    required List<String> rooms,
    required List<List<String>> slots,
  }) async => {'unreadable': true, 'error': 'off'};
}

class SupabaseDocExtractor implements DocExtractor {
  SupabaseDocExtractor(this.client, this.cloud) {
    Connectivity().checkConnectivity().then(_set);
    _sub = Connectivity().onConnectivityChanged.listen(_set);
  }
  final SupabaseClient client;
  final CloudRepository cloud;
  bool _online = false;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  void _set(List<ConnectivityResult> r) =>
      _online = r.any((x) => x != ConnectivityResult.none);

  @override
  bool get active => _online && cloud.enabled;

  @override
  Future<Map<String, dynamic>> extract(
    PickedDoc doc, {
    required String kind,
    required String group,
    required List<String> rooms,
    required List<List<String>> slots,
  }) async {
    try {
      if (cloud.uid == null && !await cloud.signIn()) {
        return {'unreadable': true, 'error': 'auth'};
      }
      final uid = cloud.uid!;
      final lid = newLocalId();
      final fileKind = kind == 'notes'
          ? 'photo_note'
          : '${doc.ext == 'pdf' ? 'pdf' : 'img'}_${kind == 'exams' ? 'exam' : 'timetable'}';
      final path = '$uid/$fileKind/$lid.${doc.ext}';
      await cloud.uploadFile(path, doc.path, doc.mime);
      final f = File(doc.path);
      await cloud.upsertRow(CloudTables.files, {
        'owner': uid,
        'local_id': lid,
        'kind': fileKind,
        'storage_path': path,
        'mime': doc.mime,
        'bytes': f.existsSync() ? f.lengthSync() : null,
      });
      final res = await client.functions.invoke(
        'doc-extract',
        body: {
          'path': path,
          'kind': kind,
          'group': group,
          'rooms': rooms,
          'slots': slots,
        },
      );
      final data = res.data;
      return data is Map
          ? Map<String, dynamic>.from(data)
          : {'unreadable': true, 'error': 'llm'};
    } on FunctionException catch (e) {
      return {'unreadable': true, 'error': e.status == 429 ? 'quota' : 'llm'};
    } catch (_) {
      return {'unreadable': true, 'error': 'network'};
    }
  }

  void dispose() => _sub?.cancel();
}
