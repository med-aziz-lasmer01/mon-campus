// State of the admin / club space: which page, what it holds, the open form.
import 'package:flutter/foundation.dart';

import 'admin_import.dart';
import 'admin_repo.dart';

/// 'login' | 'home' | 'seances' | 'seance' | 'examens' | 'examen' |
/// 'annonces' | 'annonce' | 'salles' | 'salle' | 'groupes' | 'groupe' |
/// 'comptes' | 'libre'
class AdminController extends ChangeNotifier {
  AdminController(this.repo);
  final AdminRepo repo;

  /// The app's own sign-out when the account is the app's session.
  Future<void> Function()? onSignOut;

  /// An admin or club account already signed in: its space.
  void resume(String r) {
    role = r;
    drawer = false;
    _stack
      ..clear()
      ..add(landing);
    touch();
    load(landing);
  }

  final List<String> _stack = ['login'];
  String get page => _stack.last;
  String role = 'etudiant';
  bool busy = false;
  String? error, done;

  String mail = '', password = '';

  /// The open form (a row of the table being written).
  AdminRow form = {};

  List<AdminRow> groupes = [],
      salles = [],
      seances = [],
      examens = [],
      annonces = [],
      comptes = [];

  /// Filter of the session and exam lists.
  String? groupe;

  /// Reads documents the admin picks (set by the app). Null result: nothing
  /// picked.
  Future<ImportDraft?> Function(bool exams, bool camera, List<String> groups,
      List<String> rooms)? reader;

  /// The import being checked (page 'import').
  ImportDraft? import;

  /// "Importer un emploi du temps" / "Importer des examens".
  Future<void> pickImport({required bool exams, bool camera = false}) async {
    final read = reader;
    if (read == null || busy || !isAdmin) return;
    ImportDraft? d;
    final ok = await _try(() async {
      groupes = await repo.list('groupes')
        ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
      salles = await repo.list('salles');
      d = await read(
        exams,
        camera,
        [for (final g in groupes) '${g['id']}'],
        [for (final r in salles) '${r['id']}'],
      );
    });
    final draft = d;
    if (!ok || draft == null) return;
    if (draft.rows.isEmpty) {
      return fail('Rien de lisible dans ce document : saisis à la main');
    }
    import = draft;
    _stack.add('import');
    touch();
  }

  /// Writes the verified rows; the refused ones stay, with the reason.
  Future<void> confirmImport() async {
    final d = import;
    if (d == null || busy) return;
    if (d.groups.isEmpty) return fail('Confirme le groupe');
    if (!d.ready) {
      return fail('Complète ou retire les lignes « À CONFIRMER »');
    }
    busy = true;
    error = done = null;
    notifyListeners();
    final table = d.exams ? 'examens' : 'seances';
    var saved = 0;
    final refused = <ImportRow>{};
    for (final (row, data) in importWrites(d)) {
      try {
        await repo.save(table, data, insert: true);
        saved++;
        row.refused = null;
      } on AdminError catch (e) {
        row.refused = e.message;
        refused.add(row);
      } catch (e) {
        debugPrint('import: $e');
        row.refused = 'Erreur : réessaie';
        refused.add(row);
      }
    }
    busy = false;
    d.rows.removeWhere((r) => !refused.contains(r));
    d.open = null;
    if (d.rows.isEmpty) {
      import = null;
      _stack.removeLast();
      await load(table);
      done = '$saved enregistré${saved > 1 ? 's' : ''}';
    } else {
      error = '$saved enregistré${saved > 1 ? 's' : ''}, '
          '${d.rows.length} refusé${d.rows.length > 1 ? 's' : ''} (voir les lignes)';
    }
    notifyListeners();
  }

  /// "Salle libre": the chosen day and slot.
  DateTime? libreDate;
  int libreSlot = 0;

  bool get isAdmin => role == 'admin';

  /// The first page: the groups for the admin, the club's own space else.
  String get landing => isAdmin ? 'groupes' : 'home';

  /// The admin's sections drawer.
  bool drawer = false;

  void openDrawer() {
    drawer = true;
    touch();
  }

  void closeDrawer() {
    drawer = false;
    touch();
  }

  /// A section picked in the drawer: the groups stay behind it.
  void section(String p) {
    drawer = false;
    _stack
      ..clear()
      ..add(landing);
    if (p == landing) {
      touch();
      load(p);
    } else {
      open(p);
    }
  }

  void touch() {
    error = null;
    done = null;
    notifyListeners();
  }

  /// A form that cannot be sent: say why.
  void fail(String message) {
    error = message;
    done = null;
    notifyListeners();
  }

  void set(String field, Object? value) {
    form[field] = value;
    touch();
  }

  /// False when there is nothing left to go back to (leave the space).
  bool back() {
    // the drawer closes first
    if (drawer) {
      closeDrawer();
      return true;
    }
    if (_stack.length <= 1 || page == 'home') return false;
    _stack.removeLast();
    touch();
    return true;
  }

  void open(String p, [AdminRow? row]) {
    _stack.add(p);
    form = row == null ? _blank(p) : Map.of(row);
    touch();
    load(p);
  }

  AdminRow _blank(String p) => switch (p) {
    'seance' => {'groupe_id': groupe, 'jour': 1, 'statut': 'prevu'},
    'examen' => {'groupe_id': groupe, 'statut': 'prevu'},
    'annonce' => {'categorie': isAdmin ? 'Scolarité' : 'Événement'},
    'salle' => {'revision': true},
    _ => {},
  };

  Future<bool> _try(Future<void> Function() f) async {
    busy = true;
    error = null;
    done = null;
    notifyListeners();
    try {
      await f();
      return true;
    } on AdminError catch (e) {
      error = e.message;
      return false;
    } catch (e) {
      debugPrint('admin: $e');
      error = 'Erreur : réessaie';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signIn() async {
    if (busy) return;
    final m = mail.trim().toLowerCase();
    if (m.isEmpty || password.isEmpty) {
      error = 'E-mail et mot de passe';
      return notifyListeners();
    }
    final ok = await _try(() async {
      final r = await repo.signIn(m, password);
      if (r != 'admin' && r != 'club') {
        await repo.signOut();
        throw const AdminError('Ce compte n’est ni admin ni club');
      }
      role = r;
    });
    if (!ok) return;
    password = '';
    drawer = false;
    _stack
      ..clear()
      ..add(landing);
    notifyListeners();
    await load(landing);
  }

  Future<void> signOut() async {
    final out = onSignOut;
    out == null ? await repo.signOut() : await out();
    role = 'etudiant';
    drawer = false;
    password = '';
    _stack
      ..clear()
      ..add('login');
    touch();
  }

  /// What [p] shows.
  Future<void> load(String p) => _try(() async {
    if (p == 'comptes') {
      comptes = await repo.accounts();
      return;
    }
    if (groupes.isEmpty || p == 'groupes' || p == 'home') {
      groupes = await repo.list('groupes')
        ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
    }
    if (salles.isEmpty || p == 'salles' || p == 'home') {
      salles = await repo.list('salles');
    }
    if (const {'seances', 'seance', 'libre'}.contains(p)) {
      seances = await repo.list('seances')
        ..sort(
          (a, b) => '${a['jour']}${a['debut']}'.compareTo(
            '${b['jour']}${b['debut']}',
          ),
        );
    }
    if (const {'examens', 'examen', 'libre'}.contains(p)) {
      examens = await repo.list('examens')
        ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    }
    if (const {'annonces', 'annonce'}.contains(p)) {
      annonces = await repo.list('annonces')
        ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
    }
  });

  /// "Enregistrer": the server checks the rights and the conflicts.
  Future<void> save(
    String table,
    AdminRow row, {
    bool insert = false,
    required String list,
    String ok = 'Enregistré',
  }) async {
    if (busy) return;
    if (!await _try(() => repo.save(table, row, insert: insert))) return;
    _stack.removeLast();
    await load(list);
    done = ok;
    notifyListeners();
  }

  Future<void> remove(
    String table,
    Object id, {
    required String list,
    bool pop = true,
  }) async {
    if (busy) return;
    if (!await _try(() => repo.delete(table, id))) return;
    if (pop) _stack.removeLast();
    await load(list);
    done = 'Supprimé';
    notifyListeners();
  }

  /// "Supprimer tous les emplois": asked once, then done in one action.
  bool confirmAll = false;

  Future<void> removeAll() async {
    if (busy) return;
    confirmAll = false;
    if (!await _try(() => repo.deleteAll('seances'))) return;
    await load('seances');
    done = 'Tous les emplois sont supprimés';
    notifyListeners();
  }

  Future<void> setRole(String userId, String r) async {
    if (!await _try(() => repo.setRole(userId, r))) return;
    await load('comptes');
    done = 'Rôle enregistré';
    notifyListeners();
  }

  // ------------------------------------------------------------ free rooms
  static int _min(Object? t) {
    final p = '$t'.split(':');
    return p.length < 2 ? -1 : int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  /// Rooms with no session (that weekday) and no exam (that date) between
  /// [from] and [to] minutes.
  List<String> freeRooms(DateTime day, int from, int to) {
    final iso =
        '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}';
    final taken = <Object?>{
      for (final s in seances)
        if (s['statut'] != 'annule' &&
            s['jour'] == day.weekday &&
            _min(s['debut']) < to &&
            from < _min(s['fin']))
          s['salle_id'],
      for (final e in examens)
        if (e['statut'] != 'annule' && e['date'] == iso && e['debut'] != null)
          if (_min(e['debut']) < to &&
              from <
                  (e['fin'] == null ? _min(e['debut']) + 90 : _min(e['fin'])))
            e['salle_id'],
    };
    return [
      for (final r in salles)
        if (!taken.contains(r['id'])) '${r['id']}',
    ];
  }
}
