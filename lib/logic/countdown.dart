import '../data/models.dart';

/// J-N: calendar days from [today] to the exam date.
int jMinus(Day date, Day today) => date.diff(today);

/// Upcoming exams: date ≥ today, or date not yet confirmed (null).
List<Exam> upcoming(List<Exam> exams, Day today) => [
  for (final e in exams)
    if (e.date == null || e.date!.compareTo(today) >= 0) e,
];

/// Nearest dated upcoming exam.
Exam? nearest(List<Exam> exams, Day today) {
  Exam? best;
  for (final e in upcoming(exams, today)) {
    if (e.date != null && (best == null || e.date!.compareTo(best.date!) < 0)) {
      best = e;
    }
  }
  return best;
}

/// J+2 revision date.
Day jPlus2(Day attempt) => attempt.add(2);
