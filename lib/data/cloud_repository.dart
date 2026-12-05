// Private cloud backup of what the student created. Local-first: the phone
// is the source of truth; the cloud is a copy (see CloudOutbox).

/// The real state of the link to the backend (shown in Mes données).
enum CloudLink {
  /// Built without the cloud config.
  off,

  /// Not tried yet / no network.
  offline,

  /// Signed in (anonymous session).
  connected,

  /// The server refused the session (e.g. anonymous sign-ins disabled).
  refused,
}

/// Concurrent callers share the running attempt: two sign-ins at the same
/// time would each create an anonymous account on the server.
class SingleFlight<T> {
  Future<T>? _running;
  Future<T> run(Future<T> Function() op) =>
      _running ??= op().whenComplete(() => _running = null);
}

/// Transport to the backend. Every row belongs to the signed-in student
/// (Row Level Security on the server).
abstract class CloudRepository {
  /// False when the app was built without the cloud config.
  bool get enabled;

  /// The anonymous user's id, once signed in.
  String? get uid;

  /// Result of the last sign-in attempt.
  CloudLink get link;

  /// Silent anonymous sign-in (kept across launches). True when signed in.
  Future<bool> signIn();

  /// Insert or update. Conflict key: `id` for profiles, `(owner, local_id)`
  /// for every other table, so a retried upload never makes a second row.
  Future<void> upsertRow(String table, Map<String, dynamic> row);

  /// Uploads a local file to the private bucket at [path]
  /// (`<uid>/<kind>/<local_id>.<ext>`).
  Future<void> uploadFile(String path, String localPath, String mime);

  /// The student's rows of [table].
  Future<List<Map<String, dynamic>>> rows(String table);

  /// Deletes the student's rows and stored files.
  Future<void> eraseAll();

  /// Deletes the Campy messages of one conversation.
  Future<void> deleteConversation(String id);

  /// Every student's relevés of [day] (YYYY-MM-DD) in [slot] (shared read
  /// policy: today only).
  Future<List<Map<String, dynamic>>> relevesOf(String day, int slot);

  /// Connectivity changes (true = online).
  Stream<bool> get online;

  /// A relevé changed on the server (any student): Supabase Realtime.
  Stream<void> get releveChanges;

  /// The admin changed the shared campus tables: Supabase Realtime.
  Stream<void> get campusChanges;
}

/// The optional e-mail account (backup and recovery). The app works without
/// it. Every call returns null on success, else: 'email' | 'password' |
/// 'taken' | 'bad' | 'confirm' | 'network' | 'other'.
abstract class CloudAccount {
  /// The account's e-mail; null while anonymous.
  String? get email;

  /// Attaches the e-mail and password to the current (anonymous) account, so
  /// its data stays.
  Future<String?> signUp(String email, String password);
  Future<String?> logIn(String email, String password);
  Future<void> logOut();

  /// Sends the reset e-mail. Null when the server accepted the request (it
  /// does not say whether the address has an account), else 'email' |
  /// 'rate' | 'network' | 'other'.
  Future<String?> resetPassword(String email);

  /// The new password, after the reset link opened the app.
  Future<String?> updatePassword(String password);

  /// The reset link was opened on this phone.
  Stream<void> get passwordRecovery;

  /// 'etudiant' | 'admin' | 'club' of the signed-in account.
  Future<String> role();

  /// The first guide, kept per account on the server.
  Future<bool> guideSeen();
  Future<void> setGuideSeen();
}

/// Cloud OFF (no config, and in tests): the app behaves exactly as without
/// a backend.
class NoCloud implements CloudRepository {
  @override
  Future<void> deleteConversation(String id) async {}
  const NoCloud();
  @override
  bool get enabled => false;
  @override
  String? get uid => null;
  @override
  CloudLink get link => CloudLink.off;
  @override
  Future<bool> signIn() async => false;
  @override
  Future<void> upsertRow(String table, Map<String, dynamic> row) async {}
  @override
  Future<void> uploadFile(String path, String localPath, String mime) async {}
  @override
  Future<List<Map<String, dynamic>>> rows(String table) async => const [];
  @override
  Future<void> eraseAll() async {}
  @override
  Future<List<Map<String, dynamic>>> relevesOf(String day, int slot) async =>
      const [];
  @override
  Stream<bool> get online => const Stream.empty();
  @override
  Stream<void> get releveChanges => const Stream.empty();
  @override
  Stream<void> get campusChanges => const Stream.empty();
}

/// The tables of the backend (supabase/migrations/…_moncampus_init.sql).
abstract final class CloudTables {
  static const profiles = 'profiles';
  static const files = 'files';
  static const messages = 'campy_messages';
  static const ekteb = 'ekteb_results';
  static const releves = 'releves';
  static const all = [files, messages, ekteb, releves, profiles];
  static const bucket = 'user-files';
  static const fileKinds = [
    'photo_note',
    'pdf_timetable',
    'pdf_exam',
    'img_timetable',
    'img_exam',
    'other',
  ];
}
