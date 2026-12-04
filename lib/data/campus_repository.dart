import 'models.dart';

/// Campus data (rooms, slots, timetables, surveys, exams, announcements).
abstract class CampusRepository {
  CampusData get data;
  Future<void> load();

  List<Room> rooms() => data.rooms;
  List<Slot> slots() => data.slots;
  List<Exam> exams() => data.exams;
  List<Announcement> announcements() => data.announcements;

  /// Known timetable entries of [group] on [date]'s weekday.
  List<TimetableEntry> timetable(String group, Day date) => data.timetable
      .where((e) => e.group == group && e.weekday == date.weekday)
      .toList();

  /// Survey valid at [t] (same day, same slot).
  Survey? surveyFor(Wall t);

  /// Rooms occupied at [t] according to known timetables and the survey in use.
  Set<String> occupancyAt(Wall t);

  /// Replaces the data with a validated copy (sync). Throws [SchemaError] when invalid;
  /// the last valid copy is kept.
  Future<void> applyJson(String json);
}
