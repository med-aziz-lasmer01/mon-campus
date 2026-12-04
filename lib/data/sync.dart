import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;

import 'campus_repository.dart';

/// Optional sync of campus.json from --dart-define=CAMPUS_JSON_URL.
/// Without a URL the app is fully offline and screen 9 never appears.
class CampusSync {
  CampusSync(this.repo, {String? url, this.client})
    : url = (url == null || url.isEmpty) ? null : url;

  static const defineUrl = String.fromEnvironment('CAMPUS_JSON_URL');

  final CampusRepository repo;
  final String? url;
  final http.Client? client;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  bool get enabled => url != null;

  /// Fetches, validates and caches. Returns true when new data was applied.
  Future<bool> run() async {
    if (url == null) return false;
    try {
      final c = client ?? http.Client();
      final res = await c
          .get(Uri.parse(url!))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return false;
      await repo.applyJson(res.body);
      return true;
    } catch (_) {
      return false; // offline or invalid: the cached copy stays
    }
  }

  /// Calls [onChange] with `online` on every connectivity change.
  Future<void> watch(void Function(bool online) onChange) async {
    if (url == null) return;
    final c = Connectivity();
    bool online(List<ConnectivityResult> r) =>
        r.any((x) => x != ConnectivityResult.none);
    onChange(online(await c.checkConnectivity()));
    _sub = c.onConnectivityChanged.listen((r) => onChange(online(r)));
  }

  void dispose() => _sub?.cancel();
}
