import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../logic/slots.dart';
import '../logic/status.dart';
import 'campus_repository.dart';
import 'models.dart';

/// Reads the bundled assets/data/campus.json, overlaid by the cached sync copy.
/// Invalid data never replaces the last valid copy.
class FileCampusRepository extends CampusRepository {
  FileCampusRepository({Future<String> Function()? bundled, this.cacheDir})
    : _bundled =
          bundled ?? (() => rootBundle.loadString('assets/data/campus.json'));

  final Future<String> Function() _bundled;

  /// Directory of the sync cache (app documents). Null: no cache.
  final Future<Directory?> Function()? cacheDir;
  CampusData? _data;

  @override
  CampusData get data => _data!;

  static CampusData parse(String json) {
    final j = jsonDecode(json);
    if (j is! Map<String, dynamic>) throw SchemaError('campus: objet attendu');
    return CampusData.fromJson(j);
  }

  Future<File?> _cacheFile() async {
    final d = await cacheDir?.call();
    return d == null ? null : File('${d.path}/campus_cache.json');
  }

  @override
  Future<void> load() async {
    _data = parse(await _bundled());
    try {
      final f = await _cacheFile();
      if (f != null && await f.exists()) _data = parse(await f.readAsString());
    } catch (e) {
      debugPrint('campus cache ignoré: $e');
    }
  }

  @override
  Future<void> applyJson(String json) async {
    final d = parse(json); // throws → last valid copy kept
    _data = d;
    final f = await _cacheFile();
    await f?.writeAsString(json);
  }

  @override
  Survey? surveyFor(Wall t) => StatusEngine(data).surveyFor(t);

  @override
  Set<String> occupancyAt(Wall t) {
    final s = slotAt(data.slots, t.min);
    if (s == null) return {};
    final st = StatusEngine(data);
    return {
      for (final r in data.roomIds)
        if (st.status(r, t) == RoomStatus.occ) r,
    };
  }
}
