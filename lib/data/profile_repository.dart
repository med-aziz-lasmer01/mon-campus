import 'models.dart';
import 'models/profile.dart';

/// The student's registration: stored on the device only (no account, no
/// network). Validated against the campus data on load.
abstract class ProfileRepository {
  /// Reads the stored profile. Never throws: an unreadable profile is kept
  /// aside and the app falls back to the registration form.
  Future<void> load(CampusData campus);

  /// Null until the student is registered.
  StudentProfile? get profile;
  bool get onboarded;

  /// Why entries were dropped on load (one reason per entry).
  List<String> get dropped;

  /// Writes the profile and marks the student as registered.
  Future<void> save(StudentProfile p);

  /// Deletes the profile; the student is no longer registered.
  Future<void> clear();

  Future<ProfileDraft?> loadDraft();
  Future<void> saveDraft(ProfileDraft d);
  Future<void> clearDraft();
}
