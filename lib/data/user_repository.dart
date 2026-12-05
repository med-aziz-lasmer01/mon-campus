import '../logic/status.dart';
import 'models.dart';

class Attempt {
  const Attempt({
    required this.day,
    required this.pageId,
    required this.k,
    required this.juste,
  });
  final Day day;
  final String pageId;
  final int k;
  final bool juste;
  Map<String, dynamic> toJson() => {
    'day': day.iso,
    'pageId': pageId,
    'k': k,
    'juste': juste,
  };
  static Attempt fromJson(Map<String, dynamic> j) => Attempt(
    day: Day.parse(j['day'] as String),
    pageId: j['pageId'] as String,
    k: j['k'] as int,
    juste: j['juste'] as bool,
  );
}

/// The student's own data and what they did in the app.
abstract class UserRepository {
  Future<void> load();
  Future<void> save();

  /// The seeded notes and their owner. Who the student is comes from the
  /// ProfileRepository (registration), never from here.
  StudentData get student;
  List<NotePage> get pages => student.pages;
  List<QuizItem> quiz(String pageId) => student.quiz[pageId] ?? const [];

  List<Mark> get reports;
  List<Mark> get checkins;

  /// Relevés made on site (free / occupied), per day and slot.
  List<Releve> get releves;
  List<Attempt> get attempts;

  /// examId → {J-7, J-1, H-2} → on/off
  Map<String, Map<String, bool>> get toggles;
  bool get notif;
  set notif(bool v);
  Set<String> get readIds;

  /// Announcements this student removed from their own list.
  Set<String> get dismissedIds;

  /// Announcement ids already seen (notified or present at first launch).
  Set<String> get notifiedIds;

  /// No local state was found on load (first launch on this phone).
  bool get firstLaunch;
  set firstLaunch(bool v);

  /// Pages captured on this device, per subject (seeded counts excluded).
  Map<String, int> get pageCounts;

  /// pageId → lines as read/corrected by the student ("Mal lu ?").
  Map<String, List<String?>> get lu;

  /// Copies a captured photo into app storage.
  Future<String?> storePhoto(String path, String matiere);

  /// Copies an imported document (timetable / exams) into app storage.
  Future<String?> storeImport(String path, String ext);
}
