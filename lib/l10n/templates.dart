// ignore_for_file: non_constant_identifier_names
// Computed copy. Every count, room, date and time arrives as a parameter.
import '../data/models.dart';
import 'strings_fr.dart';

/// À CONFIRMER placeholder marker, rendered by `Tx` as "[À CONFIRMER · label]".
String AC([String? label]) => '⟦${label ?? ''}⟧';

/// V(): the value, or its placeholder when null. Never a guess, never a blank.
String V(Object? v, String label) => v == null ? AC(label) : '$v';
String acText(String label) =>
    '[À CONFIRMER${label.isEmpty ? '' : ' · $label'}]';

const _jAbbr = ['LUN.', 'MAR.', 'MER.', 'JEU.', 'VEN.', 'SAM.', 'DIM.'];
const _jFull = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];
const _mAbbr = [
  'JANV',
  'FÉVR',
  'MARS',
  'AVR',
  'MAI',
  'JUIN',
  'JUIL',
  'AOÛT',
  'SEPT',
  'OCT',
  'NOV',
  'DÉC',
];
const _mFull = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

abstract final class F {
  static String hm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${m.remainder(60).toString().padLeft(2, '0')}';
  static String dur(int m) => m < 60
      ? '$m min'
      : '${m ~/ 60} h${m.remainder(60) != 0 ? ' ${m.remainder(60).toString().padLeft(2, '0')}' : ''}';
  static String jour(Day d) => _jAbbr[d.weekday - 1]; // "MER."
  static String jourFull(Day d) => _jFull[d.weekday - 1]; // "mercredi"
  /// "MER. 2 DÉC"
  static String dayCaps(Day d) => '${jour(d)} ${d.d} ${_mAbbr[d.m - 1]}';

  /// "mercredi 2 décembre"
  static String dayLong(Day d) => '${jourFull(d)} ${d.d} ${_mFull[d.m - 1]}';

  /// "vendredi 4 déc"
  static String dayShort(Day d) =>
      '${jourFull(d)} ${d.d} ${_mAbbr[d.m - 1].toLowerCase()}';

  /// "mer. 2 déc"
  static String dayAbbr(Day d) =>
      '${jour(d).toLowerCase()} ${d.d} ${_mAbbr[d.m - 1].toLowerCase()}';

  /// "02/12"
  static String ddmm(Day d) =>
      '${d.d.toString().padLeft(2, '0')}/${d.m.toString().padLeft(2, '0')}';
  static String pages(int n) => '$n page${n > 1 ? 's' : ''}';
  static String slot(Slot s) => '${hm(s.start)}–${hm(s.end)}';
}

abstract final class Tpl {
  /// A course's hours: its official slot, or its real hours.
  static String when(TimetableEntry e, List<Slot> slots) => e.start == null
      ? F.slot(slots[e.slot])
      : e.end == null
      ? F.hm(e.start!)
      : '${F.hm(e.start!)}–${F.hm(e.end!)}';

  /// A course's room on its card: one of the 26, the student's own room
  /// name (said so), or À CONFIRMER.
  static String courseRoom(TimetableEntry e) =>
      e.room ??
      (e.roomText != null
          ? '${e.roomText} · ${S.salleDeTonEmploi}'
          : AC(L.acSalle));

  static String autreGroupe(String doc, String mine) =>
      'Had el document mta3 $doc, mouch $mine. Nkammel ?';

  static String nonEnregistres(int n) => n == 1
      ? '1 ligne sans heure ou matière : non enregistrée'
      : '$n lignes sans heure ou matière : non enregistrées';

  static String docEnEchec(int n) =>
      n == 1 ? '1 fichier non lu' : '$n fichiers non lus';

  // Accueil
  static String des(String t) => 'Dès $t';
  // Maintenant
  static String salut(String p, bool soir) {
    final h = soir ? 'Bonsoir' : 'Bonjour';
    return p.isEmpty ? '$h.' : '$h, $p.';
  }

  static String bonjour(String p) => p.isEmpty ? 'Bonjour.' : 'Bonjour, $p.';
  static String taDecisionDes(String t) => 'Ta prochaine décision · dès $t';
  static const taDecisionTitre = 'Ta prochaine décision';

  /// The decision of another day: "demain dès 10:00", "lun. 7 déc dès 08:30".
  static String taDecisionJour(Day day, Day today, String t) =>
      '$taDecisionTitre · ${day.diff(today) == 0
          ? 'dès'
          : day.diff(today) == 1
          ? 'demain dès'
          : '${F.dayAbbr(day)} dès'} $t';
  static const aucuneSalle = 'Aucune salle libre connue pour ce créneau';
  static const importePourSavoir = 'Importe ton emploi pour savoir où aller';
  static String photographie(int min) =>
      '$min min · Photographie une page pour réviser';
  static const suiteInconnue = 'La suite n’est pas dans ton emploi';
  static String fichiers(int n, int pdf) {
    final photos = n - pdf;
    return '📎 ${[if (photos > 0) '$photos photo${photos > 1 ? 's' : ''}', if (pdf > 0) '$pdf PDF'].join(' · ')}';
  }

  static String prochainJourCours(Day d) =>
      'Prochain jour de cours : ${F.dayCaps(d)}';
  static String reprise(Day d) => 'Reprise : ${F.dayCaps(d)}';
  static String trouPlusTard(int a, int b) =>
      'Trou pour réviser : ${F.hm(a)}–${F.hm(b)}';
  static String enCours(String mat) => 'En cours : $mat';
  static String aVenir(int start, String mat) =>
      'Prochain cours ${F.hm(start)} : $mat';
  static String salleJusqua(String? room, int end) =>
      [?room, 'jusqu’à ${F.hm(end)}'].join(' · ');
  static String trouJusqua(int end) => 'Trou jusqu’à ${F.hm(end)}';
  static String nSupports(int n) =>
      n == 0 ? 'Aucun support' : '$n support${n > 1 ? 's' : ''}';
  static String supprimerUn(bool pdf) =>
      pdf ? 'Supprimer ce PDF ?' : 'Supprimer cette photo ?';
  static String supprimerGalerieQ(int n) =>
      'Es-tu sûr ? Cela supprime les $n supports de cette matière.';
  static String supprimerMatiereQ(int n) =>
      'Es-tu sûr ? Cela supprime la matière et tous ses supports ($n photos/PDF).';
  static String supportLabel(int n, bool pdf) =>
      'Support $n, ${pdf ? 'PDF' : 'photo'}';
  static String supportDate(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    return t == null
        ? ''
        : '${F.dayCaps(Day(t.year, t.month, t.day))} · ${F.hm(t.hour * 60 + t.minute)}';
  }

  static String revientLe(Day d) => 'Revient le ${F.dayCaps(d)} (J+2)';
  static String revisionPageTitre(String mat) => 'Révision · $mat';
  static String revisionPageCorps(String question) =>
      'Pas tout à fait la dernière fois : $question';
  static String pageEnvoyee(String mat) => 'Ma page · $mat';
  static String linkCompte(String email) => 'Cloud · Connecté · $email';
  static String ligneProchain(Day d) =>
      'Ligne du jour · prochain jour de cours : ${F.dayCaps(d)}';
  static String merciSignale(String p, String room) =>
      p.isEmpty ? 'Merci — $room signalée.' : 'Merci, $p — $room signalée.';
  static String why(int min, String mat, String chap) =>
      '`$min min` · $mat · $chap';
  static String whyQuestions(int n, int? p) =>
      '$n questions · tirées de ta page ${V(p, 'p.')}';
  static String rate(int n, int? p) =>
      "t'as raté $n question${n > 1 ? 's' : ''} · tirée${n > 1 ? 's' : ''} de ta page ${V(p, 'p.')}";
  static String planBReleve(String t) => 'Plan B · libre au relevé de `$t`';
  static const planBEdt = "Plan B · libre selon l'emploi du temps";
  static String evitee(String room, String t) =>
      'Évitée : **$room**, réservée à **$t**.';
  static String sallesLibres(int n) => '$n salles libres';
  static String annoncesN(int n) => '$n annonce${n > 1 ? 's' : ''}';
  static String examChip(String court, int j) => '$court · J-$j';
  static String annule(String room) => 'Annulé · $room redevient ta salle';
  static String verifieeTrust(String t) => 'Vérifiée sur place au relevé de $t';

  // Day line
  static String plusDeCours(String t) =>
      "Plus de cours aujourd'hui · libre dès $t";
  static String pause(String d, String a, String b) => 'Pause de $d · $a → $b';

  // Survey chip
  static String releve(Day d, int m) => 'RELEVÉ ${F.dayCaps(d)} · ${F.hm(m)}';

  // Trust
  static String libreTout(String jour, String t) =>
      'libre tout le $jour · vérifiée sur place $t';
  static String libreReleve(String t) => 'libre au relevé de $t';
  static const libreEdt = "libre selon l'emploi du temps";
  static String planBTrust(String t) => 'Plan B · libre au relevé de $t';
  static String meTrust(String t) => 'vérifiée par toi · $t';
  static const repTrust = "signalée occupée · à l'instant";
  static String soonTrust(String t) => 'libre, réservée à $t';
  static String occTrust(String t) => 'occupée au relevé de $t';
  static const occEdt = "occupée selon l'emploi du temps";
  static const nvTrust = 'non vérifiée';

  // Sheet
  static String sheetVerif(String t) => 'Vérifiée sur place · $t';
  static const sheetEdt = "Libre selon l'emploi du temps";

  /// No booking in the timetables the app has: not every group, not checked.
  static const libreConnus =
      'libre selon les emplois du temps connus, non vérifiée sur place';
  static const sheetConnus = 'Libre selon les emplois du temps connus';
  static const corpsConnus =
      "Non vérifiée sur place : les emplois du temps de tous les groupes ne sont pas connus. Fais un relevé en arrivant.";
  static String sheetMe(String t) => 'Vérifiée par toi · $t';
  static const sheetRep = "Signalée occupée · à l'instant";
  static String sheetSoon(String t) => 'Réservée bientôt · $t';
  static String sheetOcc(String t) => 'Occupée · relevé $t';
  static const sheetOccEdt = "Occupée · emploi du temps";
  static const sheetNv = 'Non vérifiée';
  static String libreToutJour(String jour) => 'Libre tout le $jour';
  static String libreAuReleve(String t) => 'Libre au relevé de $t';
  static String soonBody(String t, String what) =>
      'Libre maintenant, mais réservée à $t ($what) — évitée.';
  static String occBody(String t) => 'Occupée au relevé de $t.';
  static const occBodyEdt = "Occupée selon l'emploi du temps.";
  static String voir(String room) => 'Voir $room';

  // Salles
  static String counts(int l, int o, int nv) =>
      '$l libres · $o occupées · $nv non vérifiée';
  static String sfoot(int k) => '$k salles relevées sur place par NEXORA';

  // Toasts
  static String direction(String room, int min) => 'Direction $room · $min min';
  static String directionBonne(String room, String p) =>
      'Direction $room · bonne révision${p.isEmpty ? '' : ', $p'}';
  static String verifieeParToi(String room, String t) =>
      '$room · Vérifiée par toi · $t';
  static String pageAjoutee(String m, int n) =>
      'Page ajoutée · $m · ${F.pages(n)}';

  // Cours
  static String coursSub(Day d, String g) => '${F.dayCaps(d)} · $g';
  static String prochainCours(
    String jour,
    String hm,
    String type,
    String mat,
    String salle,
  ) => 'Prochain cours · $jour $hm · $type $mat · $salle';
  static String tombe(String? v) => 'Tombe souvent : ${V(v, 'anciens DS')}';
  static final String dateAC = 'date ${AC('date')}';
  static String prochainCreneau(String s) => 'Prochain créneau · $s';
  static String prochainJour(String j) => 'Prochain jour avec cours : $j';
  static String rappelsListe(List<String> t) => 'Rappels : ${t.join(' · ')}';

  static final String prochainAC = 'Prochain cours · ${AC('emploi du temps')}';
  static const prochainLead = 'Prochain cours';
  static String coursFact(String type, String mat, String slot, String room) =>
      '$type $mat · $slot · $room';
  static String nextFact(
    String lead,
    String jour,
    String hm,
    String type,
    String mat,
    String room,
  ) => '$lead · $jour $hm · $type $mat · $room';

  // Infos
  static String annTag(String kind, Day d, int m) =>
      '$kind · ${F.ddmm(d)} · ${F.hm(m)}';

  // Campy ASK (§6.4)
  static String examens(int n, String djName) =>
      'Andek $n devoirs. Lo9rab : $djName.';
  static String cours(String hm) => 'Lyoum kmelt. Ba3d $hm ma 3andekch cours.';
  static String salles(String room) => 'Ey ! $room fergha lin lekher nhar.';
  static String sallesPlanB(String reported, String room) =>
      '$reported m3abbia, ama $room fergha lin lekher nhar.';
  static String annonces(int n, String titre) => '$n annonces. Jdida : $titre.';
  static String annoncesSansNouvelle(int n) => '$n annonces.';
  static String outil(String t) => 'Outil · $t';
  static String edtGroupe(String g) => 'emploi du temps $g';
  static String releveSalles(String t) => 'relevé des salles · $t';

  // Campy quiz
  static String revision(String mat, String chap, int? p) =>
      'Révision · $mat · $chap · p.${V(p, 'p.')}';
  static String nQuestions(int n) => '$n questions';
  static String qLabel(int? p, int? n, int k) =>
      'Tirée de ta page · p.${V(p, 'p.')} · ligne ${V(n, 'ligne')} · $k/3';
  static String qLabelBark(int? n) =>
      '2 min · ligne ${V(n, 'ligne')} · 1 question';
  static String srcChip(String mat, int? p) =>
      'Ta page · $mat · p.${V(p, 'p.')}';
  static String srcHead(String mat, String chap, int? p) =>
      'Ta page · $mat · $chap · p.${V(p, 'p.')}';
  static String srcRef(Day? photo, int? n) =>
      'photo du ${photo == null ? AC('date') : F.dayAbbr(photo)} · ligne ${V(n, 'ligne')}';
  static String qk(int k) => 'Q$k/3';
  static String jawb(String prog) => 'Jaweb bel Derja · $prog';
  static String ekteb(String prog) => 'Ekteb bel français · $prog';
  static String corrigee(String prog) => '$prog corrigée';
  static String quizPause(String prog) => 'Quiz en pause · $prog';
  static String rja3(String prog) => 'Rja3 lel quiz · $prog';
  static String question(int k) => 'Question $k →';
  static String revient(Day d, int? p) =>
      'Revient ${F.dayShort(d)} · avec ta page ${V(p, 'p.')}';
  static String terme(String key, String snippet) =>
      'Terme manquant : « $key » — « $snippet »';
  static String fold(String q, int? n, String res, bool open) =>
      '$q · ligne ${V(n, 'ligne')} · $res ${open ? '▾' : '▸'}';
  static const String foldPasJuste = 'Pas tout à fait · J+2';
  static String chap(int? c) => c == null ? AC('ch.') : 'ch. $c';
  static String page(int? p) => p == null ? AC('p.') : 'p.$p';

  // Capture
  static String capSub(String m, int n) => '$m · ${F.pages(n)}';
  static String luRef(int n, int schemas) =>
      'lu : $n ligne${n > 1 ? 's' : ''} · $schemas schéma${schemas > 1 ? 's' : ''} gardé${schemas > 1 ? 's' : ''} en image';
  static String ln(int? n) => 'l.${V(n, 'ligne')}';

  // Inscription
  static String edtVerifie(String g, int n) =>
      'Emploi du temps vérifié · $g · $n cours';
  static String coursSaisis(int n) => '$n cours saisis';

  /// A document row that does not fit the form yet.
  static String docPending(
    String jour,
    String mat,
    String? slot,
    String? type,
    bool conflit,
  ) =>
      '$jour · ${V(type, 'type')} $mat · ${V(slot, 'créneau')}${conflit ? ' · conflit' : ''} · lu dans ton document · à vérifier';
  static String resumeId(String p, String g) =>
      [p, g].where((x) => x.isNotEmpty).join(' · ');
  static String groupeDetecte(String g) =>
      'Groupe détecté dans le document : $g';
  static String edtPublie(String groupe, int n) =>
      'L’emploi de $groupe est déjà publié : $n cours. Ajoute seulement ce qui manque.';
  static String resumeN(int n, int m) =>
      '$n cours · $m examen${m > 1 ? 's' : ''}';
  static String champs(int k) =>
      '$k champ${k > 1 ? 's' : ''} complété${k > 1 ? 's' : ''}';
  static String conflit(String x, String y) =>
      'Ta saisie : $x · donnée vérifiée : $y';
  static String ignorees(int n, String why) =>
      '$n entrée${n > 1 ? 's' : ''} ignorée${n > 1 ? 's' : ''} : $why';

  /// "Architecture des systèmes · salle : — · Ajouter la salle"
  static String aCompleter(String mat, String field) =>
      '$mat · $field : — · ${ajouterChamp(field)}';
  static String ajouterChamp(String field) => switch (field) {
    S.fDate => S.ajouterDate,
    S.fHeure => S.ajouterHeure,
    _ => S.ajouterSalle,
  };
  static String complete(String mat, String field, String v) =>
      '$mat · $field $v · saisi par toi';
  static String sheetCours(String jour, String slot) => '$jour · $slot';

  // Profile-sourced labels
  static const toolTonEdt = 'ton emploi du temps';
  static const toolTesExamens = 'tes examens';
  static const toolMixte = 'tes examens + calendrier vérifié';
  static const occUser = 'occupée selon ton emploi du temps';
  static String releveParToi(String t) => 'relevé par toi · $t';
  static String releveEtudiant(String t) => 'relevé par un étudiant · $t';
  static String releveEtudiantOcc(String t) =>
      'occupée · relevé par un étudiant · $t';
  static String sheetEtudiant(String t) => 'Relevé par un étudiant · $t';
  static String sheetEtudiantOcc(String t) =>
      'Occupée · relevé par un étudiant · $t';
  static String releveOcc(String t) => 'occupée · relevé par toi · $t';
  static String sheetReleve(String t) => 'Relevé par toi · $t';
  static String sheetReleveOcc(String t) => 'Occupée · relevé par toi · $t';
  static String releveToast(String room, String state, String t) =>
      '$room · $state · relevé par toi · $t';
  static const sheetOccUser = 'Occupée · selon ton emploi du temps';
  static const occBodyUser = 'Occupée selon ton emploi du temps.';

  // Notifications
  static String rappelTitre(String mat) => 'Examen · $mat';
  static String nouvelleAnnonce(String t) => 'Nouvelle annonce : $t';
  static String cloudOk(String t) => 'Sauvegardé dans le cloud · $t';
  static String cloudAttente(int n) =>
      'En attente de réseau · $n élément${n > 1 ? 's' : ''}';
  static String rappelCorps(String tag, String when) => '$tag · $when';
  static String revisionTitre(String mat, int? p) =>
      'Révision J+2 · $mat · p.${V(p, 'p.')}';
  static String revisionCorps(int k, int? n) =>
      'Q$k · ligne ${V(n, 'ligne')} revient aujourd\'hui';
}

/// Accessibility labels and À CONFIRMER labels.
abstract final class L {
  static const revision = 'Révision';
  static String question(int k) => 'Question $k sur 3';
  static const chouf = 'Version française, 10 secondes';
  static String derja(int k) => 'Correction Derja, question $k';
  static String ekteb(int k, String v) => 'Correction Ekteb, question $k : $v';
  static String source(String mat, int? p) =>
      'Source : ta page, $mat, page ${p ?? acText('p.')}';
  static String corrigeLigne(int k) => 'Corrige la ligne $k';
  static const nonLue = 'non lue';
  static const navigation = 'Navigation';
  static String tempsRestant(int m, int s) => 'Temps restant $m min $s s';
  static String jMoins(int j) => 'J moins $j';
  static const tile = {
    'ok': 'vérifiée libre',
    'soon': 'libre, réservée bientôt',
    'occ': 'occupée',
    'nv': 'non vérifiée',
    'rep': "signalée occupée à l'instant",
    'me': 'vérifiée par toi',
  };
  static String countsTail(int o, int nv) =>
      ' libres · $o occupée${o == 1 ? '' : 's'} · $nv non vérifiée';
  // À CONFIRMER labels
  static const acLigneExacte = 'ligne exacte';
  static String acLigneManuscrite(int k) => 'ligne manuscrite $k';
  static const acTexteLu = 'texte lu';
  static const acQuestions = 'questions';
  static const acExamens = 'examens';
  static const acEdt = 'emploi du temps';
  static const acSalle = 'salle';
  static const acMatiere = 'matière';
  static const acContenu = 'contenu';
  static const acReleveConflit = "relevé contredit l'emploi";
  static const acPageRevision = 'page à réviser';
  static const acDateLimite = 'date limite';
}
