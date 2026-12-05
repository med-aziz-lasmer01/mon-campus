import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;

import 'campus_repository.dart';

/// Optional sync of campus.json from --dart-define=CAMPUS_JSON_URL.
/// Without a URL the app is fully offline and screen 9 never appears.
class CampusSync {
  CampusSync(this.repo, {String? url, this.client, this.fetch})
    : url = (url == null || url.isEmpty) ? null : url;

  /// Reads the shared database as campus data (instead of [url]).
  final Future<String?> Function()? fetch;

  static const defineUrl = String.fromEnvironment('CAMPUS_JSON_URL');

  final CampusRepository repo;
  final String? url;
  final http.Client? client;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  bool get enabled => url != null || fetch != null;

  String? _etag, _last;

  /// Fetches, validates and caches. Only what changed is downloaded (the
  /// server answers 304 to the ETag of the last copy) and a body equal to the
  /// last one is not applied again. Returns true when new data was applied.
  Future<bool> run({Duration timeout = const Duration(seconds: 12)}) async {
    if (!enabled) return false;
    try {
      if (fetch case final read?) {
        final body = await read().timeout(timeout);
        if (body == null || body == _last) return false;
        await repo.applyJson(body);
        _last = body;
        return true;
      }
      final c = client ?? http.Client();
      final res = await c
          .get(
            Uri.parse(url!),
            headers: {'If-None-Match': ?_etag},
          )
          .timeout(timeout);
      if (res.statusCode != 200) return false; // 304: nothing changed
      _etag = res.headers['etag'];
      if (res.body == _last) return false;
      await repo.applyJson(res.body);
      _last = res.body;
      return true;
    } catch (_) {
      return false; // offline or invalid: the cached copy stays
    }
  }

  /// Calls [onChange] with `online` on every connectivity change.
  Future<void> watch(void Function(bool online) onChange) async {
    if (!enabled) return;
    final c = Connectivity();
    bool online(List<ConnectivityResult> r) =>
        r.any((x) => x != ConnectivityResult.none);
    onChange(online(await c.checkConnectivity()));
    _sub = c.onConnectivityChanged.listen((r) => onChange(online(r)));
  }

  void dispose() => _sub?.cancel();
}
