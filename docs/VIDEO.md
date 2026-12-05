# Vidéo — 3 minutes (ordre de la conception)

## À préparer avant de filmer

1. Comptes **admin** (et club) créés, « Confirm email » désactivé, rôles posés dans `user_roles`.
2. La base a été vidée : l'admin saisit d'abord les salles (type INFO ou LABOS pour celles qui ne servent pas à réviser), les groupes, les séances et les examens.
3. Deux écrans : **A** = téléphone étudiant (groupe SI2-Gr1, notifications acceptées) ; **B** = admin (second téléphone ou émulateur sur le PC).
4. Choisir la séance à déplacer et noter son jour, son heure et sa salle, **pour la remettre après**.
5. Pour le rappel : il faut un examen daté du lendemain. Sans examen réel ce jour-là, en créer un nommé « Examen démo », puis le supprimer après le tournage.
6. Faire une répétition complète une fois.

## Script

| Temps | Écran | Action | Phrase dite |
|---|---|---|---|
| 0:00–0:15 | A | Accueil | « Mon Campus : une décision, pas un tableau de bord. » |
| 0:15–0:45 | B | Compte admin → Emploi du temps → déplacer une séance de SI2-Gr1 | « L'admin déplace un cours. La base vérifie que la salle est libre. » |
| 0:45–1:05 | A | La notification arrive ; ouvrir : Cours, « Cours déplacé » | « L'étudiant est prévenu et son écran est à jour. » |
| 1:05–1:35 | B puis A | Publier une annonce (Événement, tous) → notification → Infos, filtre | « Une annonce publiée, un push. » |
| 1:35–2:00 | A | Salles → jour et créneau → toucher une salle occupée puis une libre | « Libre, c'est ni cours ni examen. » |
| 2:00–2:15 | A | Notification « Examen demain » (envoyée à la demande, voir ci-dessous) | « Chaque soir, le serveur rappelle les examens du lendemain. » |
| 2:15–2:30 | A | Campy : « Est-ce que j'ai cours <jour du cours déplacé> ? » | « Campy répond avec les données publiées, cours déplacé compris. » |
| 2:30–3:00 | A | Trou : « Va en Salle 7 » ; « Libre maintenant » ; Matières → quiz | « Notre différence : la salle pour réviser pendant un trou, des relevés entre étudiants, et tes propres cours. » |

## Envoyer le rappel à la demande (pour le tournage)

Dans l'éditeur SQL de Supabase (le job planifié fait la même chose à 18:00) :

```sql
select public.send_push('{"kind":"rappel"}'::jsonb);
```

## Après le tournage

Remettre la séance à sa place, supprimer l'annonce et l'examen de démonstration.
