import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_repository.dart';

/// A uuid v4 made on the phone (local_id): retries never duplicate a row.
String newLocalId([Random? r]) {
  final rnd = r ?? Random.secure();
  final b = List<int>.generate(16, (_) => rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Persistent outbox (SharedPreferences). Every save stays local first;
/// items are then uploaded in the background, in order, with backoff on
/// failure and a retry on every connectivity change. Never blocks the UI.
class CloudOutbox extends ChangeNotifier {
  CloudOutbox(this.cloud, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const queueKey = 'cloud.outbox.v1';
  static const journalKey = 'cloud.journal.v1';
  static const syncKey = 'cloud.lastSync';

  final CloudRepository cloud;
  final DateTime Function() _now;
  final List<Map<String, dynamic>> _queue = [];

  /// What was handed to the cloud, per table and local_id (restore merges
  /// against it, never overwriting a local item).
  final Map<String, Map<String, Map<String, dynamic>>> journal = {};
  DateTime? lastSync;
  bool _busy = false;
  int _fails = 0;
  Timer? _retry;
  StreamSubscription<bool>? _sub;

  bool get enabled => cloud.enabled && !_dead;
  bool _dead = false;
  void _notify() {
    if (!_dead) notifyListeners();
  }

  int get pending => _queue.length;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      _queue
        ..clear()
        ..addAll([
          for (final x in jsonDecode(p.getString(queueKey) ?? '[]') as List)
            Map<String, dynamic>.from(x as Map),
        ]);
      journal.clear();
      (jsonDecode(p.getString(journalKey) ?? '{}') as Map).forEach(
        (t, m) => journal[t as String] = {
          for (final e in (m as Map).entries)
            e.key as String: Map<String, dynamic>.from(e.value as Map),
        },
      );
      final s = p.getString(syncKey);
      lastSync = s == null ? null : DateTime.tryParse(s);
    } catch (e) {
      debugPrint('outbox illisible: $e');
    }
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(queueKey, jsonEncode(_queue));
    await p.setString(journalKey, jsonEncode(journal));
    if (lastSync != null) {
      await p.setString(syncKey, lastSync!.toIso8601String());
    }
  }

  /// Flushes now and on every return of the network ([load] first).
  Future<void> start() async {
    if (!enabled) return;
    _sub = cloud.online.listen((on) {
      if (on) {
        _fails = 0;
        unawaited(connect().then((_) => flush()));
      }
    });
    await connect();
    unawaited(flush());
  }

  /// Opens the anonymous session now (not only when something is queued),
  /// so Mes données shows the real state.
  Future<void> connect() async {
    if (!enabled || cloud.uid != null) return;
    await cloud.signIn();
    _notify();
  }

  /// Queues a row (and optionally a file to upload first). [file] =
  /// (local path, kind, extension, mime).
  void add(
    String table,
    Map<String, dynamic> row, {
    (String, String, String, String)? file,
  }) {
    if (!enabled) return;
    final r = Map<String, dynamic>.from(row);
    if (table != CloudTables.profiles) {
      r['local_id'] ??= newLocalId();
      journal.putIfAbsent(table, () => {})[r['local_id'] as String] = r;
    }
    _queue.add({
      'table': table,
      'row': r,
      if (file != null)
        'file': {
          'path': file.$1,
          'kind': file.$2,
          'ext': file.$3,
          'mime': file.$4,
        },
    });
    unawaited(_persist().then((_) => flush()));
    _notify();
  }

  /// Uploads the queue in order. Stops at the first failure and retries
  /// later with backoff (2 s, 4 s, … up to 5 min).
  Future<void> flush() async {
    if (!enabled || _busy || _queue.isEmpty) return;
    _busy = true;
    try {
      if (cloud.uid == null && !await cloud.signIn()) {
        throw const SocketException('pas de session');
      }
      final uid = cloud.uid!;
      while (_queue.isNotEmpty) {
        final item = _queue.first;
        final table = item['table'] as String;
        final row = Map<String, dynamic>.from(item['row'] as Map);
        final f = item['file'] as Map?;
        if (f != null) {
          final path = '$uid/${f['kind']}/${row['local_id']}.${f['ext']}'; // RLS: uid first
          await cloud.uploadFile(
            path,
            f['path'] as String,
            f['mime'] as String,
          );
          row['storage_path'] = path;
          final local = File(f['path'] as String);
          row['bytes'] = local.existsSync() ? local.lengthSync() : null;
        }
        if (table == CloudTables.profiles) {
          row['id'] = uid;
        } else {
          row['owner'] = uid;
        }
        await cloud.upsertRow(table, row);
        _queue.removeAt(0);
        await _persist();
      }
      _fails = 0;
      lastSync = _now();
      await _persist();
    } catch (e) {
      debugPrint('cloud: en attente ($e)');
      _fails++;
      _retry?.cancel();
      _retry = Timer(
        Duration(seconds: min(300, 1 << min(_fails, 9))),
        () => unawaited(flush()),
      );
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Rows of [table] from the cloud that are not known locally (by
  /// local_id): restore adds them, it never overwrites a local item.
  Future<List<Map<String, dynamic>>> missing(String table) async {
    final known = journal[table] ?? const {};
    final out = <Map<String, dynamic>>[];
    for (final r in await cloud.rows(table)) {
      final id = r['local_id'];
      if (id is String && !known.containsKey(id)) {
        journal.putIfAbsent(table, () => {})[id] = r;
        out.add(r);
      }
    }
    await _persist();
    _notify();
    return out;
  }

  /// Another account on this phone: nothing queued or remembered for the
  /// previous one.
  Future<void> reset() async {
    _retry?.cancel();
    _queue.clear();
    journal.clear();
    lastSync = null;
    final p = await SharedPreferences.getInstance();
    await p.remove(syncKey);
    await _persist();
    _notify();
  }

  /// "Effacer mes données du cloud": rows and files on the server; the
  /// local data stays.
  Future<void> eraseCloud() async {
    if (!enabled) return;
    if (cloud.uid == null && !await cloud.signIn()) {
      throw const SocketException('pas de session');
    }
    await cloud.eraseAll();
    _queue.clear();
    journal.clear();
    lastSync = null;
    final p = await SharedPreferences.getInstance();
    await p.remove(syncKey);
    await _persist();
    _notify();
  }

  @override
  void dispose() {
    _dead = true;
    _retry?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
