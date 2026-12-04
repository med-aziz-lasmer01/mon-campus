// English wording of Campy's deterministic answers (used when the question
// is in English). Same facts, same conditions as the Derja templates in
// templates.dart; the campus data itself stays in French.
abstract final class En {
  static String examens(int n, String djName) =>
      'You have $n exams. Nearest: $djName.';
  static String cours(String hm) =>
      "You're done for today. No class after $hm.";
  static String salles(String room) =>
      '$room is free until the end of the day.';
  static String sallesPlanB(String reported, String room) =>
      '$reported is taken, but $room is free until the end of the day.';
  static String annonces(int n, String titre) =>
      '$n announcements. New: $titre.';
  static String annoncesSansNouvelle(int n) => '$n announcements.';
  static const voirCours = 'SEE MY CLASSES';
  static const voirInfos = 'SEE THE NEWS';
  static const voirSalles = 'SEE THE ROOMS';
  static const jyVais = "I'M GOING";
}
