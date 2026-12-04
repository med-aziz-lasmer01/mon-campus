import '../data/models.dart';
import '../logic/status.dart';
import 'grading.dart';
import 'lang.dart';
import 'ocr_matcher.dart';

export 'lang.dart' show Lang;

/// Campy's answer to an ASK message. `dj` and `facts` may contain AC() markers.
class Answer {
  const Answer({
    required this.key,
    required this.dj,
    this.tool,
    this.facts = const [],
    this.act,
    this.ai = false,
    this.general = false,
    this.tools = const [],
    this.suggest = const [],
    this.lang = '',
  });
  final String key;
  final String dj;
  final String? tool;
  final List<String> facts;

  /// (button label, action) — action is 'go4', 'go6' or 'go:{room}'.
  final (String, String)? act;

  /// Campy IA: the sentence came from the model and passed the guard.
  final bool ai;

  /// A general (non-campus) model reply: labelled "réponse générale", never
  /// "données du campus", no tool chip.
  final bool general;

  /// Model replies only: the tool chips of the cited facts, up to 3 follow-up
  /// questions and the reply's language ("ar" renders right to left).
  final List<String> tools, suggest;
  final String lang;
}

/// Everything Campy may cite, computed by the app from Clock + data.
class AskContext {
  const AskContext({
    required this.today,
    required this.nowMin,
    required this.exams,
    required this.nearest,
    required this.group,
    required this.edtTool,
    required this.examTool,
    required this.slots,
    required this.classesToday,
    required this.todayComplete,
    required this.next,
    required this.room,
    required this.reported,
    required this.roomTrust,
    required this.roomEod,
    required this.counts,
    required this.avoided,
    required this.surveyMin,
    required this.annCount,
    required this.latestUnread,
  });
  final Day today;
  final int nowMin;
  final List<Exam> exams; // upcoming, data order
  final Exam? nearest;
  final String group;

  /// Tool chip texts: the student's own data, verified data, or both (§5.4).
  final String edtTool, examTool;
  final List<Slot> slots;
  final List<TimetableEntry> classesToday;
  final bool todayComplete;
  final ({Day day, TimetableEntry e})? next;
  final String? room; // decision room
  final String? reported; // room the user reported (Plan B state)
  final String roomTrust;
  final bool roomEod; // decision room's survey freeUntil == end of day
  final Counts counts;
  final ({String room, int at})? avoided;
  final int? surveyMin; // survey in use, or null when based on timetables
  final int annCount;
  final String? latestUnread;
}

class PageReading {
  const PageReading({
    required this.recognised,
    required this.ocrLines,
    this.page,
    this.match,
  });
  final bool recognised;
  final List<String> ocrLines;
  final NotePage? page;
  final PageMatch? match;
}

abstract class AiClient {
  /// §6.4 — keyword router + sentence templates, each under its condition.
  Answer route(String text, AskContext ctx);

  /// The deterministic answer of a tool key (examens, cours, salles, …),
  /// worded in [lang] (English variants; Derja/French otherwise).
  Answer answer(String key, AskContext ctx, {Lang lang = Lang.dj});

  /// On-device OCR of a photographed page, matched to the stored page.
  Future<PageReading> readPage(String imagePath, NotePage? expected);

  List<QuizItem> quiz(String pageId);

  Verdict checkDerja(QuizItem item, String text);

  Verdict gradeEkteb(QuizItem item, String text);
}
