import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/models.dart' show Day;
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import '../widgets/basics.dart';
import '../widgets/chrome.dart';
import '../widgets/exam_sheet.dart' show notebookDate;
import '../widgets/form_bits.dart';
import 'admin_controller.dart';
import 'admin_import.dart';

const _days = ['LUN', 'MAR', 'MER', 'JEU', 'VEN', 'SAM'];
const _types = ['Cr', 'TD', 'TP'];
const _categories = ['Scolarité', 'Club', 'Événement'];
const _roles = {'etudiant': 'Étudiant', 'admin': 'Admin', 'club': 'Club'};
const _statuts = {'prevu': '', 'deplace': 'Déplacé', 'annule': 'Annulé'};

String _hm(Object? t) => t == null ? '—' : '$t'.substring(0, 5);

/// Screen 13 · the admin space, or the club space: the account's role opens
/// the right one.
class AdminScreen extends StatelessWidget {
  const AdminScreen(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = app.admin;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Scr(
        overlay: [if (c.drawer) Positioned.fill(child: _drawer(c))],
        body: Body(
          refresh: false,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          gap: 12,
          children: [
            _head(c),
            if (c.error != null)
              Semantics(
                liveRegion: true,
                child: NoteCard(
                  shadow: false,
                  border: K.red,
                  child: Text(c.error!, style: T.body(16, w: FontWeight.w600)),
                ),
              ),
            if (c.done != null)
              Semantics(
                liveRegion: true,
                child: Text(c.done!, style: T.mono(14, w: FontWeight.w700)),
              ),
            if (c.busy) Text('…', style: T.title(20)),
            ..._page(context, c),
          ],
        ),
      ),
    );
  }

  Widget _head(AdminController c) {
    final title = switch (c.page) {
      'login' => 'Compte admin ou club',
      'home' => 'Espace club',
      'seances' => 'Emploi du temps',
      'seance' => 'Séance',
      'examens' => 'Examens',
      'examen' => 'Examen',
      'annonces' => 'Annonces',
      'annonce' => 'Publier une annonce',
      'salles' => 'Salles',
      'salle' => 'Salle',
      'groupes' => 'Groupes',
      'groupe' => 'Groupe',
      'comptes' => 'Comptes',
      'import' => 'Vérifier l’import',
      _ => 'Salle libre',
    };
    final heading = Semantics(
      header: true,
      child: Text(title, style: T.title(28, h: 1.1)),
    );
    // the admin lands on the groups: the other sections are in the drawer
    final root = c.isAdmin && c.page == 'groupes';
    return TopH(
      left: !root
          ? heading
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Press(
                  key: const ValueKey('admin-menu'),
                  onTap: c.openDrawer,
                  label: 'Menu',
                  excludeSemantics: true,
                  color: null,
                  noBorder: true,
                  shadow: 0,
                  // drawn: the app's fonts have no ≡
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(width: 22, height: 3, color: K.ink),
                    ],
                  ),
                ),
                heading,
              ],
            ),
      // a signed-in account has nothing behind its first page
      right: app.account != null && app.staff && (root || c.page == 'home')
          ? const SizedBox.shrink()
          : TextBtn(
              S.retour,
              onTap: () {
                if (!c.back()) app.leaveAdmin();
              },
            ),
    );
  }

  List<Widget> _page(BuildContext context, AdminController c) =>
      switch (c.page) {
        'login' => _login(c),
        'home' => _home(c),
        'seances' => _seances(c),
        'seance' => _seance(c),
        'examens' => _examens(c),
        'examen' => _examen(context, c),
        'annonces' => _annonces(c),
        'annonce' => _annonce(c),
        'salles' => _salles(c),
        'salle' => _salle(c),
        'groupes' => _groupes(c),
        'groupe' => _groupe(c),
        'comptes' => _comptes(c),
        'import' => _import(context, c),
        _ => _libre(context, c),
      };

  // ------------------------------------------------------------ login, home
  List<Widget> _login(AdminController c) => [
    NoteField(
      label: S.email,
      hint: S.emailHint,
      value: c.mail,
      onChanged: (v) => c.mail = v,
      capitalization: TextCapitalization.none,
      keyboard: TextInputType.emailAddress,
      action: TextInputAction.next,
    ),
    NoteField(
      label: S.motDePasse,
      hint: S.motDePasseHint,
      value: c.password,
      onChanged: (v) => c.password = v,
      capitalization: TextCapitalization.none,
      obscure: true,
    ),
    Btn(
      S.seConnecter,
      wide: true,
      minHeight: 56,
      enabled: !c.busy,
      onTap: c.signIn,
    ),
    Text(
      'Les comptes admin et club sont créés par l’administration.',
      style: T.body(14, h: 1.4, c: K.muted),
    ),
  ];

  /// The admin's sections, from the left; a tap outside closes it.
  Widget _drawer(AdminController c) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth * .84 > 320 ? 320.0 : box.maxWidth * .84;
      final pad = MediaQuery.paddingOf(context);
      const sections = [
        ('groupes', 'Groupes', 'Liste modifiable'),
        ('seances', 'Emploi du temps', 'Créer, déplacer, annuler'),
        ('examens', 'Examens', 'Planifier un examen et sa salle'),
        ('annonces', 'Publier une annonce', 'Pour tous ou un groupe'),
        ('salles', 'Salles', 'Nom, révision ou cours seulement'),
        ('comptes', 'Comptes', 'Rôles des comptes'),
        ('libre', 'Salle libre', 'Choisir un jour et un créneau'),
      ];
      final panel = Container(
        width: width,
        padding: EdgeInsets.fromLTRB(
          16,
          (pad.top < 32 ? 32 : pad.top) + 8,
          16,
          pad.bottom + 12,
        ),
        decoration: const BoxDecoration(
          color: K.paper,
          border: Border(right: BorderSide(color: K.ink, width: 2)),
          boxShadow: K.shadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              '${c.repo.email ?? ''} · ${_roles[c.role]}',
              style: T.mono(12, c: K.muted),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(right: 4, bottom: 4),
                children: [
                  for (final (page, title, sub) in sections)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _tile(
                        title,
                        sub,
                        () => c.section(page),
                        key: ValueKey('admin-$page'),
                      ),
                    ),
                ],
              ),
            ),
            TextBtn(S.seDeconnecter, onTap: c.signOut),
          ],
        ),
      );
      return Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        label: 'Menu',
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('admin-outside'),
                onTap: c.closeDrawer,
                child: ColoredBox(color: K.inkA(.3)),
              ),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: -1, end: 0),
              duration: Duration(milliseconds: app.reduceMotion ? 0 : 200),
              curve: Curves.easeOut,
              builder: (_, t, child) => Positioned(
                left: t * width,
                top: 0,
                bottom: 0,
                child: child!,
              ),
              child: panel,
            ),
          ],
        ),
      );
    },
  );

  /// The club's space (the admin has the drawer instead).
  List<Widget> _home(AdminController c) => [
    Text(
      '${c.repo.email ?? ''} · ${_roles[c.role]}',
      style: T.mono(14, c: K.muted),
    ),
    _nav(c, 'annonces', 'Publier une annonce', 'Les événements de ton club'),
    _nav(c, 'libre', 'Salle libre', 'Choisir un jour et un créneau'),
    TextBtn(S.seDeconnecter, onTap: c.signOut),
  ];

  Widget _nav(AdminController c, String page, String title, String sub) =>
      _tile(title, sub, () => c.open(page), key: ValueKey('admin-$page'));

  Widget _tile(String title, String sub, VoidCallback onTap, {Key? key}) =>
      Press(
        key: key,
        onTap: onTap,
        align: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: T.body(16, w: FontWeight.w700, h: 1.3)),
              if (sub.isNotEmpty)
                Text(sub, style: T.mono(12, c: K.muted, h: 1.4)),
            ],
          ),
        ),
      );

  /// A row of chips: one value chosen.
  Widget _chips<V>(
    String label,
    Map<V, String> items,
    V? selected,
    ValueChanged<V> onPick,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      FieldLabel(label),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in items.entries)
            PickChip(
              e.value,
              on: e.key == selected,
              onTap: () => onPick(e.key),
            ),
        ],
      ),
    ],
  );

  Map<String, String> _groupItems(AdminController c) => {
    for (final g in c.groupes) '${g['id']}': '${g['id']}',
  };

  Widget _text(
    AdminController c,
    String field,
    String label, {
    String hint = '',
    TextCapitalization caps = TextCapitalization.sentences,
    TextInputType? keyboard,
  }) => NoteField(
    key: ValueKey('${c.page}-$field'),
    label: label,
    hint: hint,
    value: '${c.form[field] ?? ''}',
    onChanged: (v) => c.form[field] = v,
    capitalization: caps,
    keyboard: keyboard,
  );

  String? _clean(Object? v) {
    final s = '${v ?? ''}'.trim();
    return s.isEmpty ? null : s;
  }

  Widget _save(AdminController c, VoidCallback onTap, [String? label]) => Btn(
    label ?? S.enregistrer,
    wide: true,
    minHeight: 56,
    enabled: !c.busy,
    onTap: onTap,
  );


  // ------------------------------------------------------------ sessions
  List<Widget> _seances(AdminController c) {
    final mine = [
      for (final s in c.seances)
        if (s['groupe_id'] == c.groupe) s,
    ];
    return [
      ..._importButtons(c, 'Importer un emploi du temps', exams: false),
      if (!c.confirmAll)
        Btn('Supprimer tous les emplois', wide: true, onTap: () {
          c.confirmAll = true;
          c.touch();
        })
      else ...[
        Text(
          'Êtes-vous sûr ? Cette action supprime tous les emplois.',
          style: T.body(16, w: FontWeight.w700),
        ),
        Btn('Oui, tout supprimer', wide: true, onTap: c.removeAll),
        Btn('Annuler', wide: true, onTap: () {
          c.confirmAll = false;
          c.touch();
        }),
      ],
      _chips('Groupe', _groupItems(c), c.groupe, (g) {
        c.groupe = g;
        c.touch();
      }),
      if (c.groupe == null)
        Text('Choisis un groupe.', style: T.body(16))
      else ...[
        Btn('+ Nouvelle séance', wide: true, onTap: () => c.open('seance')),
        if (mine.isEmpty && !c.busy)
          Text('Aucune séance.', style: T.body(16)),
        for (final s in mine)
          _tile(
            '${_days[(s['jour'] as int) - 1]} ${_hm(s['debut'])}–${_hm(s['fin'])} · ${s['matiere']}',
            [
              s['type'],
              s['salle_id'] ?? 'salle —',
              if (s['sous_groupe'] != null) 'sous-groupe ${s['sous_groupe']}',
              if (s['statut'] != 'prevu') _statuts[s['statut']],
            ].nonNulls.join(' · '),
            () => c.open('seance', s),
          ),
      ],
    ];
  }

  List<Widget> _seance(AdminController c) {
    final f = c.form;
    final slots = app.campus.slots;
    final old = f['id'] == null
        ? null
        : c.seances.where((s) => s['id'] == f['id']).firstOrNull;
    final slot = slots.indexWhere((s) => F.hm(s.start) == _hm(f['debut']));
    void send({String? statut}) {
      final matiere = _clean(f['matiere']);
      if (f['groupe_id'] == null || matiere == null || f['debut'] == null) {
        return c.fail('Groupe, matière et créneau sont obligatoires');
      }
      final moved =
          old != null &&
          (old['jour'] != f['jour'] ||
              _hm(old['debut']) != _hm(f['debut']) ||
              old['salle_id'] != f['salle_id']);
      c.save('seances', {
        if (f['id'] != null) 'id': f['id'],
        'groupe_id': f['groupe_id'],
        'matiere': matiere,
        'type': f['type'],
        'enseignant': _clean(f['enseignant']),
        'salle_id': f['salle_id'],
        'jour': f['jour'],
        'debut': _hm(f['debut']),
        'fin': _hm(f['fin']),
        'statut': statut ?? (moved ? 'deplace' : f['statut'] ?? 'prevu'),
      }, list: 'seances', ok: moved ? 'Séance déplacée' : 'Enregistré');
    }

    return [
      if (f['statut'] != null && f['statut'] != 'prevu')
        Text(_statuts[f['statut']]!, style: T.mono(14, w: FontWeight.w700)),
      _chips(
        'Groupe',
        _groupItems(c),
        f['groupe_id'] as String?,
        (g) => c.set('groupe_id', g),
      ),
      _text(c, 'matiere', S.matiere, hint: S.matHint),
      _chips(
        S.type,
        {for (final t in _types) t: t},
        f['type'] as String?,
        (t) => c.set('type', t),
      ),
      _text(
        c,
        'enseignant',
        'Enseignant (facultatif)',
        caps: TextCapitalization.words,
      ),
      _chips(
        'Jour',
        {for (var i = 0; i < _days.length; i++) i + 1: _days[i]},
        f['jour'] as int?,
        (d) => c.set('jour', d),
      ),
      _chips(
        'Créneau',
        {for (var i = 0; i < slots.length; i++) i: F.slot(slots[i])},
        slot < 0 ? null : slot,
        (i) {
          f['debut'] = F.hm(slots[i].start);
          c.set('fin', F.hm(slots[i].end));
        },
      ),
      _chips(S.salle, {
        for (final r in c.salles) '${r['id']}': '${r['id']}',
      }, f['salle_id'] as String?, (r) => c.set('salle_id', r)),
      _save(c, send),
      if (f['id'] != null) ...[
        Btn(
          f['statut'] == 'annule' ? 'Rétablir la séance' : 'Annuler la séance',
          kind: BtnKind.sec,
          wide: true,
          onTap: () =>
              send(statut: f['statut'] == 'annule' ? 'prevu' : 'annule'),
        ),
        TextBtn(
          S.supprimer,
          color: K.red,
          onTap: () => c.remove('seances', f['id'] as Object, list: 'seances'),
        ),
      ],
    ];
  }

  // ------------------------------------------------------------ exams
  List<Widget> _examens(AdminController c) => [
    Btn('+ Planifier un examen', wide: true, onTap: () => c.open('examen')),
    if (c.examens.isEmpty && !c.busy)
      Text(S.aucunExamen, style: T.body(16)),
    for (final e in c.examens)
      _tile(
        '${e['matiere']} · ${e['groupe_id']}',
        [
          e['date'] == null ? 'date —' : F.dayCaps(Day.parse('${e['date']}')),
          _hm(e['debut']),
          e['salle_id'] ?? 'salle —',
          if (e['statut'] != 'prevu') _statuts[e['statut']],
        ].join(' · '),
        () => c.open('examen', e),
      ),
  ];

  List<Widget> _examen(BuildContext context, AdminController c) {
    final f = c.form;
    final slots = app.campus.slots;
    final old = f['id'] == null
        ? null
        : c.examens.where((e) => e['id'] == f['id']).firstOrNull;
    final slot = slots.indexWhere((s) => F.hm(s.start) == _hm(f['debut']));
    // the class of an exam: the whole group, or a TP subgroup written in the
    // subject like the timetable does: « Examen TP Java (TP1) »
    if (f['tp'] == null) {
      final m = RegExp(r'^(.*?)\s*\((TP[12])\)$').firstMatch('${f['matiere'] ?? ''}');
      f['tp'] = m?.group(2) ?? '';
      if (m != null) f['matiere'] = m.group(1);
    }
    f['salle_txt'] ??= f['salle_id'] ?? '';
    void send({String? statut}) {
      final base = _clean(f['matiere']);
      if (f['groupe_id'] == null || base == null) {
        return c.fail('Groupe et matière sont obligatoires');
      }
      final matiere = f['tp'] == '' ? base : '$base (${f['tp']})';
      final typed = '${f['salle_txt']}'.trim().toLowerCase();
      if (typed.isNotEmpty) {
        final hit = c.salles
            .where((r) => '${r['id']}'.toLowerCase() == typed)
            .firstOrNull;
        if (hit == null) return c.fail('Salle inconnue : ${f['salle_txt']}');
        f['salle_id'] = hit['id'];
      }
      final moved =
          old != null &&
          (old['date'] != f['date'] ||
              _hm(old['debut']) != _hm(f['debut']) ||
              old['salle_id'] != f['salle_id']);
      c.save('examens', {
        if (f['id'] != null) 'id': f['id'],
        'groupe_id': f['groupe_id'],
        'matiere': matiere,
        'date': f['date'],
        'debut': f['debut'] == null ? null : _hm(f['debut']),
        'fin': f['fin'] == null ? null : _hm(f['fin']),
        'salle_id': f['salle_id'],
        'statut': statut ?? (moved ? 'deplace' : f['statut'] ?? 'prevu'),
      }, list: 'examens');
    }

    return [
      ..._importButtons(c, 'Importer des examens', exams: true),
      _chips(
        'Groupe',
        _groupItems(c),
        f['groupe_id'] as String?,
        (g) => c.set('groupe_id', g),
      ),
      _text(c, 'matiere', S.matiere, hint: S.matHint),
      _chips(
        'Classe',
        const {'': 'Tout le groupe', 'TP1': 'TP1', 'TP2': 'TP2'},
        '${f['tp']}',
        (v) => c.set('tp', v),
      ),
      const FieldLabel(S.date),
      Btn(
        f['date'] == null
            ? S.choisirDate
            : F.dayCaps(Day.parse('${f['date']}')),
        kind: BtnKind.sec,
        wide: true,
        onTap: () async {
          final d = await notebookDate(context, app.today, f['date'] as String?);
          if (d != null) c.set('date', d);
        },
      ),
      _chips(
        'Heure',
        {for (var i = 0; i < slots.length; i++) i: F.slot(slots[i])},
        slot < 0 ? null : slot,
        (i) {
          f['debut'] = F.hm(slots[i].start);
          c.set('fin', F.hm(slots[i].end));
        },
      ),
      _chips(S.salle, {
        for (final r in c.salles) '${r['id']}': '${r['id']}',
      }, f['salle_id'] as String?, (r) {
        f['salle_txt'] = r;
        c.set('salle_id', r);
      }),
      _text(c, 'salle_txt', 'Salle (à écrire)', hint: 'Salle 5'),
      _save(c, send),
      if (f['id'] != null) ...[
        Btn(
          f['statut'] == 'annule' ? 'Rétablir l’examen' : 'Annuler l’examen',
          kind: BtnKind.sec,
          wide: true,
          onTap: () =>
              send(statut: f['statut'] == 'annule' ? 'prevu' : 'annule'),
        ),
        TextBtn(
          S.supprimer,
          color: K.red,
          onTap: () => c.remove('examens', f['id'] as Object, list: 'examens'),
        ),
      ],
    ];
  }

  // ------------------------------------------------------------ announcements
  List<Widget> _annonces(AdminController c) {
    final shown = [
      for (final a in c.annonces)
        if (c.isAdmin || a['auteur_id'] == c.repo.uid) a,
    ];
    return [
      Btn('+ Publier une annonce', wide: true, onTap: () => c.open('annonce')),
      if (shown.isEmpty && !c.busy) Text(S.aucuneAnnonce, style: T.body(16)),
      for (final a in shown)
        _tile(
          '${a['titre']}',
          '${a['categorie']} · ${a['cible'] ?? 'tous'}',
          () => c.open('annonce', a),
        ),
    ];
  }

  List<Widget> _annonce(AdminController c) {
    final f = c.form;
    return [
      _text(c, 'titre', 'Titre'),
      _text(c, 'texte', 'Texte'),
      _chips(
        'Catégorie',
        {
          for (final k in _categories)
            // a club publishes its events, nothing else
            if (c.isAdmin || k == 'Événement') k: k,
        },
        f['categorie'] as String?,
        (k) => c.set('categorie', k),
      ),
      _chips<String>(
        'Cible',
        {'': 'Tous', ..._groupItems(c)},
        (f['cible'] as String?) ?? '',
        (g) => c.set('cible', g.isEmpty ? null : g),
      ),
      _text(
        c,
        'source_url',
        'Lien du post (Facebook)',
        hint: 'https://… (facultatif)',
        caps: TextCapitalization.none,
        keyboard: TextInputType.url,
      ),
      _save(c, () {
        final titre = _clean(f['titre']);
        if (titre == null) {
          return c.fail('Le titre est obligatoire');
        }
        final url = _clean(f['source_url']);
        if (url != null && !RegExp(r'^https?://\S+$').hasMatch(url)) {
          return c.fail('Le lien doit commencer par https://');
        }
        c.save('annonces', {
          if (f['id'] != null) 'id': f['id'],
          'titre': titre,
          'texte': _clean(f['texte']),
          'categorie': f['categorie'],
          'cible': f['cible'],
          'source_url': url,
        }, list: 'annonces', ok: 'Annonce publiée');
      }, f['id'] == null ? 'Publier' : null),
      if (f['id'] != null)
        TextBtn(
          S.supprimer,
          color: K.red,
          onTap: () =>
              c.remove('annonces', f['id'] as Object, list: 'annonces'),
        ),
    ];
  }

  // ------------------------------------------------------------ import
  /// Admin only: one document (photo or PDF) at a time.
  List<Widget> _importButtons(
    AdminController c,
    String label, {
    required bool exams,
  }) => !c.isAdmin || c.reader == null
      ? const []
      : [
          Btn(
            label,
            kind: BtnKind.sec,
            wide: true,
            enabled: !c.busy,
            onTap: () => c.pickImport(exams: exams),
          ),
          TextBtn(
            'Avec l’appareil photo',
            onTap: () => c.pickImport(exams: exams, camera: true),
          ),
        ];

  List<Widget> _import(BuildContext context, AdminController c) {
    final d = c.import;
    if (d == null) return const [];
    final tbc = '[À CONFIRMER]';
    String line(ImportRow r) => [
      if (!d.exams) r.jour == null ? tbc : _days[r.jour! - 1],
      if (d.exams) r.date == null ? 'date $tbc' : r.date!,
      if (d.exams)
        r.debut ?? 'heure $tbc'
      else
        '${r.debut ?? tbc}–${r.fin ?? tbc}',
      r.salle ??
          (r.salleLue == null ? 'salle $tbc' : '« ${r.salleLue} » inconnue'),
      if (!d.exams) ?r.type,
    ].join(' · ');
    return [
      Text(
        d.groupRead == null
            ? 'Aucun groupe lu dans l’en-tête : choisis-le.'
            : 'Groupe lu dans le document : ${d.groupRead}',
        style: T.body(14, w: FontWeight.w600, h: 1.4),
      ),
      FieldLabel(d.exams ? 'Groupe(s) concerné(s)' : 'Groupe à confirmer'),
      if (c.groupes.isEmpty)
        Text('Crée d’abord le groupe dans « Groupes ».', style: T.body(14)),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final g in c.groupes)
            PickChip(
              '${g['id']}',
              on: d.groups.contains('${g['id']}'),
              onTap: () {
                final id = '${g['id']}';
                if (d.exams) {
                  d.groups.contains(id)
                      ? d.groups.remove(id)
                      : d.groups.add(id);
                } else {
                  d.groups
                    ..clear()
                    ..add(id);
                }
                c.touch();
              },
            ),
        ],
      ),
      for (final (i, r) in d.rows.indexed) ...[
        _tile(
          r.mat.trim().isEmpty ? 'Matière $tbc' : r.mat,
          [line(r), if (r.refused != null) 'Refusé : ${r.refused}'].join('\n'),
          () {
            d.open = d.open == i ? null : i;
            c.touch();
          },
          key: ValueKey('import-$i'),
        ),
        if (d.open == i) ..._importRow(context, c, d, r),
      ],
      Btn(
        d.groups.isEmpty
            ? 'Choisis le groupe'
            : 'Confirmer · ${d.groups.join(', ')}',
        wide: true,
        minHeight: 56,
        enabled: !c.busy,
        onTap: c.confirmImport,
      ),
    ];
  }

  List<Widget> _importRow(
    BuildContext context,
    AdminController c,
    ImportDraft d,
    ImportRow r,
  ) {
    final slots = app.campus.slots;
    final at = slots.indexWhere((s) => F.hm(s.start) == r.debut);
    void set(VoidCallback f) {
      f();
      r.refused = null;
      c.touch();
    }

    return [
      NoteField(
        key: ValueKey('import-mat-${identityHashCode(r)}'),
        label: S.matiere,
        hint: S.matHint,
        value: r.mat,
        onChanged: (v) => r.mat = v,
      ),
      if (!d.exams) ...[
        _chips<int>(
          'Jour',
          {for (var i = 0; i < _days.length; i++) i + 1: _days[i]},
          r.jour,
          (v) => set(() => r.jour = v),
        ),
        _chips<String>(
          S.type,
          {for (final t in _types) t: t},
          r.type,
          (v) => set(() => r.type = v),
        ),
      ] else
        NoteField(
          key: ValueKey('import-date-${identityHashCode(r)}'),
          label: 'Date (AAAA-MM-JJ)',
          hint: '',
          value: r.date ?? '',
          onChanged: (v) =>
              r.date = DateTime.tryParse(v.trim()) == null ? null : v.trim(),
          keyboard: TextInputType.datetime,
        ),
      _chips<int>(
        'Créneau',
        {for (var i = 0; i < slots.length; i++) i: F.slot(slots[i])},
        at < 0 ? null : at,
        (v) => set(() {
          r.debut = F.hm(slots[v].start);
          if (!d.exams) r.fin = F.hm(slots[v].end);
        }),
      ),
      _chips<String>(
        S.salle,
        {for (final s in c.salles) '${s['id']}': '${s['id']}'},
        r.salle,
        (v) => set(() => r.salle = v),
      ),
      TextBtn(
        'Retirer cette ligne',
        color: K.red,
        onTap: () => set(() {
          d.rows.remove(r);
          d.open = null;
        }),
      ),
    ];
  }

  // ------------------------------------------------------------ rooms, groups
  List<Widget> _salles(AdminController c) => [
    Btn('+ Nouvelle salle', wide: true, onTap: () => c.open('salle')),
    for (final r in c.salles)
      _tile(
        '${r['id']}',
        r['revision'] == false ? 'Cours seulement' : 'Salle de révision',
        () => c.open('salle', {...r, 'old': r['id']}),
      ),
  ];

  /// The name only, and whether students may revise there.
  List<Widget> _salle(AdminController c) {
    final f = c.form;
    final isNew = f['old'] == null;
    return [
      if (isNew)
        _text(c, 'id', 'Nom de la salle', caps: TextCapitalization.words)
      else
        Text('${f['id']}', style: T.title(20)),
      _chips<bool>(
        'Écran Salles (révision)',
        const {true: 'Révision', false: 'Cours seulement'},
        f['revision'] != false,
        (v) => c.set('revision', v),
      ),
      _save(c, () {
        final id = _clean(f['id']);
        if (id == null) {
          return c.fail('Le nom de la salle est obligatoire');
        }
        c.save('salles', {
          'id': id,
          'nom': id,
          'revision': f['revision'] != false,
        }, insert: isNew, list: 'salles');
      }),
      if (!isNew)
        TextBtn(
          S.supprimer,
          color: K.red,
          onTap: () => c.remove('salles', f['id'] as Object, list: 'salles'),
        ),
    ];
  }

  List<Widget> _groupes(AdminController c) => [
    Btn('+ Nouveau groupe', wide: true, onTap: () => c.open('groupe')),
    for (final g in c.groupes)
      _tile(
        '${g['id']}',
        [
          g['filiere'] ?? 'filière —',
          g['niveau'] == null ? 'niveau —' : 'niveau ${g['niveau']}',
        ].join(' · '),
        () => c.open('groupe', {...g, 'old': g['id']}),
      ),
  ];

  List<Widget> _groupe(AdminController c) {
    final f = c.form;
    final isNew = f['old'] == null;
    return [
      if (isNew)
        _text(c, 'id', 'Nom du groupe', caps: TextCapitalization.none)
      else
        Text('${f['id']}', style: T.title(20)),
      _text(c, 'filiere', 'Filière (facultatif)'),
      _text(
        c,
        'niveau',
        'Niveau (facultatif)',
        keyboard: TextInputType.number,
      ),
      _save(c, () {
        final id = _clean(f['id']);
        if (id == null) {
          return c.fail('Le nom du groupe est obligatoire');
        }
        c.save('groupes', {
          'id': id,
          'nom': id,
          'filiere': _clean(f['filiere']),
          'niveau': int.tryParse('${f['niveau'] ?? ''}'),
        }, insert: isNew, list: 'groupes');
      }),
      if (!isNew) ...[
        Text(
          'Supprimer un groupe supprime aussi ses séances et examens.',
          style: T.body(14, c: K.muted),
        ),
        TextBtn(
          S.supprimer,
          color: K.red,
          onTap: () => c.remove('groupes', f['id'] as Object, list: 'groupes'),
        ),
      ],
    ];
  }

  // ------------------------------------------------------------ accounts
  List<Widget> _comptes(AdminController c) => [
    for (final a in c.comptes)
      NoteCard(
        shadow: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text('${a['email']}', style: T.body(16, w: FontWeight.w600)),
            if (a['groupe'] != null && '${a['groupe']}'.isNotEmpty)
              Text('${a['groupe']}', style: T.mono(12, c: K.muted)),
            if (a['user_id'] == c.repo.uid)
              Text(
                '${_roles[a['role']]} · ton compte',
                style: T.mono(14, w: FontWeight.w700),
              )
            else
              Wrap(
                spacing: 8,
                children: [
                  for (final r in _roles.entries)
                    PickChip(
                      r.value,
                      on: a['role'] == r.key,
                      onTap: () => c.setRole('${a['user_id']}', r.key),
                    ),
                ],
              ),
          ],
        ),
      ),
  ];

  // ------------------------------------------------------------ free rooms
  List<Widget> _libre(BuildContext context, AdminController c) {
    final slots = app.campus.slots;
    final t = app.today;
    final day = c.libreDate ?? DateTime(t.y, t.m, t.d);
    final slot = slots[c.libreSlot];
    final free = c.freeRooms(day, slot.start, slot.end);
    final d = Day(day.year, day.month, day.day);
    return [
      Btn(
        F.dayCaps(d),
        kind: BtnKind.sec,
        wide: true,
        onTap: () async {
          final iso = await notebookDate(context, app.today, d.iso);
          if (iso == null) return;
          c.libreDate = DateTime.parse(iso);
          c.touch();
        },
      ),
      _chips(
        'Créneau',
        {for (var i = 0; i < slots.length; i++) i: F.slot(slots[i])},
        c.libreSlot,
        (i) {
          c.libreSlot = i;
          c.touch();
        },
      ),
      Text(
        '${free.length} salles libres · sans séance ni examen',
        style: T.mono(14, w: FontWeight.w700),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final r in free)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                border: Border.all(color: K.ink, width: 2),
                borderRadius: BorderRadius.circular(K.r6),
              ),
              child: Text(r, style: T.mono(14, w: FontWeight.w600)),
            ),
        ],
      ),
    ];
  }
}
