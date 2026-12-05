# Mon Campus

**Une décision, pas un tableau de bord.** Application Android de l'équipe **NEXORA** — Hackathon Tech Day, FST Sidi Bouzid (5–6 décembre 2026).

## Le problème

L'emploi du temps change, les annonces se perdent, et personne ne sait quelle salle est libre. Mon Campus réunit l'emploi du temps et les examens **de ton groupe**, les annonces, les salles libres et un assistant, avec des notifications envoyées par le serveur. Quand il y a un trou entre deux cours, l'accueil propose une salle pour réviser.

## Écrans

| Accueil | Emploi du temps | Salles libres | Annonces |
|---|---|---|---|
| <img src="test/golden/goldens/board/02_base.png" width="200" alt="Accueil"> | <img src="test/golden/goldens/board/04_base.png" width="200" alt="Cours"> | <img src="test/golden/goldens/board/05_base.png" width="200" alt="Salles"> | <img src="test/golden/goldens/board/06_base.png" width="200" alt="Infos"> |

Images rendues par les tests (mercredi 2 décembre, 11:30).

## Une app, trois rôles

| Rôle | Ce qu'il fait |
|---|---|
| **Étudiant** | Crée son compte (e-mail, mot de passe, nom, groupe), voit le guide une seule fois. Voit l'emploi du temps (cours déplacés / annulés) et les examens publiés, lit les annonces (Scolarité, Club, Événement), cherche une salle libre pour un créneau, reçoit les notifications, interroge Campy. |
| **Admin** | Se connecte au même écran, arrive sur les groupes (menu ≡ pour le reste) : crée, déplace ou annule séances et examens ; publie des annonces pour tous ou un groupe ; gère salles (nom, révision ou cours seulement), groupes et rôles ; importe l’emploi du temps d’un groupe ou les examens depuis une photo / un PDF, vérifié avant d’être enregistré ; cherche une salle libre. |
| **Club** | Publie les annonces de ses événements (catégorie Événement) avec le lien du post ; cherche une salle libre. |

**Les salles, les groupes, les emplois du temps et les annonces viennent tous de l'admin** : l'application ne suppose pas les salles d'une faculté. Une base vide donne une application vide. La session reste ouverte jusqu'à « Se déconnecter ». « Mot de passe oublié ? » envoie un lien par e-mail qui ouvre l’app pour choisir le nouveau (ajouter `tn.nexora.moncampus://reset` aux Redirect URLs de Supabase ; l’envoi intégré de Supabase est limité aux adresses de l’équipe, un SMTP est nécessaire pour tous).

Chaque droit est vérifié **par la base** (Row Level Security) ; l'application ne fait que masquer ce qu'un rôle ne peut pas faire.

## Architecture

```mermaid
flowchart LR
  S["Espace étudiant<br/>(Flutter)"] -- "lit + temps réel" --> B
  A["Espace admin / club<br/>(même app)"] -- "écrit" --> B
  subgraph B["Supabase"]
    Auth["Auth + rôles"]
    DB[("PostgreSQL<br/>RLS + règles de conflit")]
    N["Edge Function notify"]
    C["Edge Functions Campy<br/>campy-chat · doc-extract"]
    DB -- "triggers · pg_cron 18:00" --> N
  end
  N -- "FCM" --> P["Notification sur le téléphone"]
  S -- "question + faits de la base" --> C
```

- **Salle libre** = ni séance ni examen sur le créneau, parmi les salles que l’admin a marquées « révision » (à la FST : 15 ; les salles info et les labos non).
- **« Salle ou horaire déjà pris ? »** : la base refuse l'écriture (« Salle déjà prise : … », « Groupe déjà occupé : … »).
- **Hors ligne** : la dernière lecture de la base reste en cache sur le téléphone.
- **Campy** répond sur le téléphone à « J'ai cours demain ? » et « Quelle salle est libre à 11:50 ? » à partir des données publiées ; les autres questions passent par un modèle dont chaque réponse est vérifiée contre ces données.
- **Rien n'est inventé** : une valeur inconnue s'affiche « à confirmer ».

## Modèle de données

| Table | Colonnes principales |
|---|---|
| `user_roles` | `user_id`, `role` (etudiant · admin · club) — à part du profil : un étudiant ne peut pas se donner un rôle |
| `groupes` | `id`, `filiere`, `niveau`, `nom` |
| `salles` | `id`, `nom`, `revision` (écran Salles ou non) |
| `seances` | `groupe_id`, `matiere`, `type`, `enseignant`, `salle_id`, `jour`, `debut`, `fin`, `statut` (prevu · deplace · annule) |
| `examens` | `groupe_id`, `matiere`, `date`, `debut`, `fin`, `salle_id`, `statut` |
| `annonces` | `titre`, `texte`, `categorie`, `cible` (vide = tous), `auteur_id`, `date`, `source_url` |
| `profiles` | `id`, `prenom` (nom complet), `groupe`, `guide_seen` |
| `push_tokens` | `user_id`, `token`, `groupe_id`, `annonces` |

Schéma et règles : `supabase/migrations/` ; preuve des droits et des conflits : `supabase/tests/shared_campus_rules.sql` (tout est annulé à la fin du test).

## API

Pas de serveur REST écrit à la main : l'API est celle de Supabase (REST sur les tables, RPC, Edge Functions). Correspondance avec la conception :

| Conception | Ici |
|---|---|
| `POST /auth/register`, `/auth/login` | Supabase Auth par e-mail et mot de passe ; `rpc my_role` donne le rôle |
| `PUT /me/fcm-token` | upsert dans `push_tokens` |
| `GET /me/accueil`, `/seances`, `/examens`, `/annonces` | lecture des tables, puis temps réel (Realtime) |
| `GET /salles/libres` | calculé dans l'app à partir des séances et des examens |
| `POST /assistant` | réponse sur le téléphone, sinon `functions/campy-chat` |
| `POST/PUT/DELETE /seances`, `/examens`, `/annonces`, `/salles`, `/groupes`, `/users` | écritures sur les tables, filtrées par RLS |

## Notifications

Un appui sur la notification d’une annonce ouvre son post. Envoyées par le serveur (triggers + `pg_cron` → fonction `notify` → FCM) : séance ou examen créé, déplacé ou annulé → le groupe ; annonce publiée → tous ou le groupe ; chaque soir à 18:00, les examens du lendemain.

## Installer l'APK

1. Téléphone récent : `MonCampus-2.2.2-arm64.apk`. Sinon : `MonCampus-2.2.2-universel.apk` (installation neuve seulement, par-dessus la version arm64 Android la refuse).
2. Autoriser l'installation depuis cette source, ouvrir le fichier.
3. Accepter les notifications, « C'est parti », créer son compte ou se connecter.

## Lancer le projet

Flutter ≥ 3.50, Android SDK, JDK 17+.

```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi --dart-define-from-file=supabase.env.json   # arm64
flutter build apk --release --dart-define-from-file=supabase.env.json                   # universel
```

Fichiers à fournir, **jamais dans le dépôt** : `supabase.env.json` (`SUPABASE_URL`, `SUPABASE_KEY`), `android/app/google-services.json` (push), `android/key.properties` (signature). Côté Supabase, les secrets `GEMINI_API_KEY`, `GEMINI_MODEL`, `FCM_SERVICE_ACCOUNT`. Sans `supabase.env.json`, l'app tourne avec les données embarquées, sans espace admin ni notifications serveur.

**Comptes de test** : créés dans le tableau de bord Supabase (« Confirm email » désactivé), rôle posé dans `user_roles`. Les mots de passe ne sont pas dans le dépôt ; l'équipe les donne au jury.

> Windows : `flutter test` échoue si le chemin contient une apostrophe ; lancer depuis un lecteur `subst`.

## Limites, honnêtement

- Vérifié sur un téléphone (Galaxy A16), avant la version 2.1 : emploi du temps et examens publiés, salles libres par créneau, deux questions à Campy, une notification d'annonce avec l'app en arrière-plan.
- Pas de connexion Google (e-mail et mot de passe seulement). La première connexion demande le réseau.
- **Pas encore vérifié sur téléphone** : connexion avec un vrai compte admin ou club, modification par l'admin vue en direct par un étudiant, notification de cours déplacé, d'examen et rappel de 18:00, app retirée des applications récentes. Les règles et les textes sont couverts par des tests.
- Un téléphone « forcé à s'arrêter » dans les réglages ne reçoit plus de notification (règle Android).
- Les rappels du soir supposent un serveur Supabase actif ; le modèle de Campy dépend du quota gratuit de Gemini.

## En plus de la conception

Salle proposée pendant un trou (avec Plan B), relevés « Libre maintenant / Occupée » partagés entre étudiants, Matières (photos et PDF de cours), quiz à partir de ses propres notes, étudiant sans aucune saisie : tout vient de l’admin.

Notes d'ingénierie détaillées : [docs/DETAILS.md](docs/DETAILS.md) · script de la vidéo : [docs/VIDEO.md](docs/VIDEO.md).

Polices Bricolage Grotesque, Inter et IBM Plex Mono sous licence SIL Open Font (`assets/fonts/OFL-*.txt`).
