-- Mon Campus · the shared campus database of the conception: roles, groups,
-- rooms, sessions, exams, announcements. Everyone signed in reads; only an
-- admin writes (a club writes its own event announcements). A room or a group
-- already taken is refused by the server.

-- ------------------------------------------------------------ roles
-- Kept apart from `profiles` (which a student writes): a role is never
-- self-assigned.
create table public.user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'etudiant' check (role in ('etudiant','admin','club')),
  updated_at timestamptz not null default now()
);

-- the signed-in user's role; an anonymous session is always a student
create function public.my_role() returns text
language sql stable security definer set search_path = '' as $$
  select case
    when coalesce((select auth.jwt() ->> 'is_anonymous')::boolean, false) then 'etudiant'
    else coalesce((select r.role from public.user_roles r where r.user_id = (select auth.uid())), 'etudiant')
  end
$$;
revoke execute on function public.my_role() from public, anon;
grant execute on function public.my_role() to authenticated;

alter table public.user_roles enable row level security;
create policy roles_read on public.user_roles for select to authenticated
  using (user_id = (select auth.uid()) or (select public.my_role()) = 'admin');
create policy roles_admin on public.user_roles for all to authenticated
  using ((select public.my_role()) = 'admin')
  with check ((select public.my_role()) = 'admin');

-- "Comptes": e-mail accounts and their role, for the admin only
create function public.admin_accounts()
returns table (user_id uuid, email text, role text, groupe text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.my_role() <> 'admin' then
    raise exception 'Réservé à l''admin' using errcode = '42501';
  end if;
  return query
    select u.id, u.email::text, coalesce(r.role, 'etudiant'), p.groupe
    from auth.users u
    left join public.user_roles r on r.user_id = u.id
    left join public.profiles p on p.id = u.id
    where u.email is not null and u.email <> ''
    order by u.email;
end
$$;
revoke execute on function public.admin_accounts() from public, anon;
grant execute on function public.admin_accounts() to authenticated;

-- ------------------------------------------------------------ campus
create table public.groupes (
  id text primary key,
  filiere text,
  niveau smallint,
  nom text not null
);

create table public.salles (
  id text primary key,
  nom text not null,
  type text not null default 'SALLES' check (type in ('SALLES','INFO','LABOS','AMPHI')),
  batiment text,          -- unknown stays null
  capacite integer check (capacite is null or capacite > 0)
);

create table public.seances (
  id uuid primary key default gen_random_uuid(),
  groupe_id text not null references public.groupes(id) on update cascade on delete cascade,
  sous_groupe text,       -- null = the whole group (parallel TPs otherwise)
  matiere text not null check (length(trim(matiere)) > 0),
  matiere_court text,
  type text check (type in ('Cr','TD','TP')),
  enseignant text,
  salle_id text references public.salles(id) on update cascade on delete set null,
  jour smallint not null check (jour between 1 and 7),
  debut time not null,
  fin time not null,
  statut text not null default 'prevu' check (statut in ('prevu','deplace','annule')),
  updated_at timestamptz not null default now(),
  check (fin > debut)
);
create index seances_groupe_idx on public.seances(groupe_id, jour);
create index seances_salle_idx on public.seances(salle_id, jour);

create table public.examens (
  id uuid primary key default gen_random_uuid(),
  ref text unique,        -- id in campus.json, for the seeded exams
  groupe_id text not null references public.groupes(id) on update cascade on delete cascade,
  matiere text not null check (length(trim(matiere)) > 0),
  matiere_court text,
  date date,
  debut time,
  fin time,
  salle_id text references public.salles(id) on update cascade on delete set null,
  statut text not null default 'prevu' check (statut in ('prevu','deplace','annule')),
  updated_at timestamptz not null default now(),
  check (fin is null or debut is null or fin > debut)
);
create index examens_groupe_idx on public.examens(groupe_id, date);

create table public.annonces (
  id uuid primary key default gen_random_uuid(),
  ref text unique,
  titre text not null check (length(trim(titre)) > 0),
  texte text,
  categorie text not null check (categorie in ('Scolarité','Club','Événement')),
  cible text references public.groupes(id) on update cascade on delete cascade, -- null = tous
  auteur_id uuid default auth.uid() references auth.users(id) on delete set null,
  date timestamptz not null default now(),
  date_limite text
);
create index annonces_date_idx on public.annonces(date desc);

-- the phone's push token (conception: users.fcmToken), owner only
create table public.push_tokens (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  token text not null,
  groupe_id text,
  updated_at timestamptz not null default now()
);

-- ------------------------------------------------------------ rules
alter table public.groupes enable row level security;
alter table public.salles enable row level security;
alter table public.seances enable row level security;
alter table public.examens enable row level security;
alter table public.annonces enable row level security;
alter table public.push_tokens enable row level security;

create policy groupes_read on public.groupes for select to authenticated using (true);
create policy salles_read on public.salles for select to authenticated using (true);
create policy seances_read on public.seances for select to authenticated using (true);
create policy examens_read on public.examens for select to authenticated using (true);
create policy annonces_read on public.annonces for select to authenticated using (true);

create policy groupes_admin on public.groupes for all to authenticated
  using ((select public.my_role()) = 'admin') with check ((select public.my_role()) = 'admin');
create policy salles_admin on public.salles for all to authenticated
  using ((select public.my_role()) = 'admin') with check ((select public.my_role()) = 'admin');
create policy seances_admin on public.seances for all to authenticated
  using ((select public.my_role()) = 'admin') with check ((select public.my_role()) = 'admin');
create policy examens_admin on public.examens for all to authenticated
  using ((select public.my_role()) = 'admin') with check ((select public.my_role()) = 'admin');
create policy annonces_admin on public.annonces for all to authenticated
  using ((select public.my_role()) = 'admin') with check ((select public.my_role()) = 'admin');
create policy annonces_club on public.annonces for all to authenticated
  using ((select public.my_role()) = 'club' and auteur_id = (select auth.uid()))
  with check ((select public.my_role()) = 'club' and auteur_id = (select auth.uid())
              and categorie in ('Club','Événement'));

create policy push_own on public.push_tokens for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- ------------------------------------------------------------ conflicts
-- "Salle ou horaire déjà pris ?" — checked by the server on every write.
create function public.check_seance() returns trigger
language plpgsql set search_path = '' as $$
declare o record;
begin
  new.updated_at := now();
  if new.statut = 'annule' then return new; end if;
  perform pg_advisory_xact_lock(hashtext('seance-' || new.jour));
  if new.salle_id is not null then
    select s.* into o from public.seances s
      where s.id <> new.id and s.statut <> 'annule' and s.salle_id = new.salle_id
        and s.jour = new.jour and s.debut < new.fin and new.debut < s.fin
      limit 1;
    if found then
      raise exception 'Salle déjà prise : % (% %, %–%)', new.salle_id, o.matiere, o.groupe_id,
        to_char(o.debut, 'HH24:MI'), to_char(o.fin, 'HH24:MI') using errcode = 'P0001';
    end if;
  end if;
  select s.* into o from public.seances s
    where s.id <> new.id and s.statut <> 'annule' and s.groupe_id = new.groupe_id
      and s.jour = new.jour and s.debut < new.fin and new.debut < s.fin
      and (s.sous_groupe is null or new.sous_groupe is null or s.sous_groupe = new.sous_groupe)
    limit 1;
  if found then
    raise exception 'Groupe déjà occupé : % a % (%–%)', new.groupe_id, o.matiere,
      to_char(o.debut, 'HH24:MI'), to_char(o.fin, 'HH24:MI') using errcode = 'P0001';
  end if;
  return new;
end
$$;
create trigger seances_check before insert or update on public.seances
  for each row execute function public.check_seance();

-- An exam takes its room for [debut, fin]; without an end, 90 minutes are
-- assumed for this check only. It may replace its own group's class.
create function public.check_examen() returns trigger
language plpgsql set search_path = '' as $$
declare o record; t_end time;
begin
  new.updated_at := now();
  if new.statut = 'annule' or new.date is null or new.debut is null then return new; end if;
  perform pg_advisory_xact_lock(hashtext('examen-' || new.date));
  t_end := coalesce(new.fin, new.debut + interval '90 minutes');
  select e.* into o from public.examens e
    where e.id <> new.id and e.statut <> 'annule' and e.date = new.date and e.debut is not null
      and (e.groupe_id = new.groupe_id or (new.salle_id is not null and e.salle_id = new.salle_id))
      and e.debut < t_end and new.debut < coalesce(e.fin, e.debut + interval '90 minutes')
    limit 1;
  if found then
    raise exception '% : examen % (% %, %)',
      case when o.groupe_id = new.groupe_id then 'Groupe déjà occupé' else 'Salle déjà prise' end,
      o.matiere, o.groupe_id, to_char(o.date, 'DD/MM'), to_char(o.debut, 'HH24:MI')
      using errcode = 'P0001';
  end if;
  if new.salle_id is not null then
    select s.* into o from public.seances s
      where s.statut <> 'annule' and s.salle_id = new.salle_id and s.groupe_id <> new.groupe_id
        and s.jour = extract(isodow from new.date)
        and s.debut < t_end and new.debut < s.fin
      limit 1;
    if found then
      raise exception 'Salle déjà prise : % (séance % %, %–%)', new.salle_id, o.matiere,
        o.groupe_id, to_char(o.debut, 'HH24:MI'), to_char(o.fin, 'HH24:MI') using errcode = 'P0001';
    end if;
  end if;
  return new;
end
$$;
create trigger examens_check before insert or update on public.examens
  for each row execute function public.check_examen();

-- ------------------------------------------------------------ live
alter publication supabase_realtime add table
  public.groupes, public.salles, public.seances, public.examens, public.annonces;


-- ------------------------------------------------------------ seed

-- from assets/data/campus.json only; unknown values stay null

insert into public.groupes (id, filiere, niveau, nom) values
  ('SI1-Gr1', 'SI', 1, 'SI1-Gr1'),
  ('SI1-Gr2', 'SI', 1, 'SI1-Gr2'),
  ('SI1-Gr3', 'SI', 1, 'SI1-Gr3'),
  ('SI1-Gr4', 'SI', 1, 'SI1-Gr4'),
  ('SI1-Gr5', 'SI', 1, 'SI1-Gr5'),
  ('SI2-Gr1', 'SI', 2, 'SI2-Gr1'),
  ('SI3', 'SI', 3, 'SI3'),
  ('TIC1-Gr1', 'TIC', 1, 'TIC1-Gr1'),
  ('TIC1-Gr2', 'TIC', 1, 'TIC1-Gr2'),
  ('TIC1-Grp3', 'TIC', 1, 'TIC1-Grp3'),
  ('TIC2-Gr1', 'TIC', 2, 'TIC2-Gr1'),
  ('TIC3', 'TIC', 3, 'TIC3');

insert into public.salles (id, nom, type) values
  ('Salle 1', 'Salle 1', 'SALLES'),
  ('Salle 2', 'Salle 2', 'SALLES'),
  ('Salle 3', 'Salle 3', 'SALLES'),
  ('Salle 4', 'Salle 4', 'SALLES'),
  ('Salle 5', 'Salle 5', 'SALLES'),
  ('Salle 7', 'Salle 7', 'SALLES'),
  ('Salle 8', 'Salle 8', 'SALLES'),
  ('Salle A', 'Salle A', 'SALLES'),
  ('Salle B', 'Salle B', 'SALLES'),
  ('Salle C', 'Salle C', 'SALLES'),
  ('Salle D', 'Salle D', 'SALLES'),
  ('Salle E', 'Salle E', 'SALLES'),
  ('Salle L1', 'Salle L1', 'SALLES'),
  ('Salle L2', 'Salle L2', 'SALLES'),
  ('Info 1', 'Info 1', 'INFO'),
  ('Info 2', 'Info 2', 'INFO'),
  ('Info 3', 'Info 3', 'INFO'),
  ('Info 4', 'Info 4', 'INFO'),
  ('Info 5', 'Info 5', 'INFO'),
  ('Info 6', 'Info 6', 'INFO'),
  ('LP3', 'LP3', 'LABOS'),
  ('Labo Telecom2', 'Labo Telecom2', 'LABOS'),
  ('Labo Electro', 'Labo Electro', 'LABOS'),
  ('Labo Phys 1', 'Labo Phys 1', 'LABOS'),
  ('Labo Phys 2', 'Labo Phys 2', 'LABOS'),
  ('Amphi', 'Amphi', 'AMPHI');

insert into public.seances
  (groupe_id, sous_groupe, matiere, matiere_court, type, salle_id, jour, debut, fin) values
  ('SI1-Gr5', null, 'Analyse 1', 'Analyse 1', 'TD', 'Salle 4', 3, '11:50', '13:20'),
  ('SI2-Gr1', '1', 'Programation java', 'Java', 'TP', 'Labo Telecom2', 1, '08:30', '10:00'),
  ('SI2-Gr1', '2', 'Programation java', 'Java', 'TP', 'Info 2', 1, '08:30', '10:00'),
  ('SI2-Gr1', '1', 'Programation java', 'Java', 'TP', 'Info 1', 1, '10:10', '11:40'),
  ('SI2-Gr1', '2', 'Programation java', 'Java', 'TP', 'Info 2', 1, '10:10', '11:40'),
  ('SI2-Gr1', null, 'Proba et statistique', 'Proba', 'TD', 'Salle 5', 1, '13:30', '15:00'),
  ('SI2-Gr1', null, 'Théorie Lang et Auto', 'Théorie Lang', 'Cr', 'Amphi', 1, '15:10', '16:40'),
  ('SI2-Gr1', null, 'Dévelop mobile', 'Dév mobile', 'Cr', 'Amphi', 1, '16:50', '18:20'),
  ('SI2-Gr1', null, 'Théorie Lang et Auto', 'Théorie Lang', 'TD', 'Salle 2', 2, '08:30', '10:00'),
  ('SI2-Gr1', null, 'Conception des systèmes d''information', 'Conception', 'TD', 'Salle A', 2, '10:10', '11:40'),
  ('SI2-Gr1', null, 'Programation java', 'Java', 'Cr', 'Amphi', 2, '15:10', '16:40'),
  ('SI2-Gr1', null, 'Conception des systèmes d''information', 'Conception', 'Cr', 'Amphi', 3, '08:30', '10:00'),
  ('SI2-Gr1', null, 'Ingénierie des bases de données', 'Ing. BD', 'Cr', 'Amphi', 3, '10:10', '11:40'),
  ('SI2-Gr1', null, 'JEE', 'JEE', 'TP', 'Labo Telecom2', 4, '08:30', '10:00'),
  ('SI2-Gr1', '1', 'Services des réseaux', 'Réseaux', 'TP', 'Info 3', 4, '10:10', '11:40'),
  ('SI2-Gr1', '2', 'JEE', 'JEE', 'TP', 'Info 4', 4, '10:10', '11:40'),
  ('SI2-Gr1', '1', 'Graphe et optimisat', 'Graphe', 'TD', 'Salle B', 4, '13:30', '15:00'),
  ('SI2-Gr1', '2', 'Services des réseaux', 'Réseaux', 'TP', 'Info 3', 4, '13:30', '15:00'),
  ('SI2-Gr1', '1', 'Dévelop mobile', 'Dév mobile', 'TP', 'Labo Telecom2', 4, '15:10', '16:40'),
  ('SI2-Gr1', '2', 'Dévelop mobile', 'Dév mobile', 'TP', 'Info 2', 4, '15:10', '16:40'),
  ('SI2-Gr1', null, 'Gestion d''entrepri', 'Gestion', 'Cr', 'Amphi', 4, '16:50', '18:20'),
  ('SI2-Gr1', null, 'Ingénierie des bases de données', 'Ing. BD', 'TP', 'Info 6', 5, '08:30', '10:00'),
  ('SI2-Gr1', null, 'Ingénierie des bases de données', 'Ing. BD', 'TP', 'Info 2', 5, '10:10', '11:40'),
  ('SI2-Gr1', null, 'Anglais 3', 'Anglais 3', 'TD', 'Salle 1', 5, '13:30', '15:00'),
  ('SI2-Gr1', null, 'JEE', 'JEE', 'Cr', 'Amphi', 5, '16:50', '18:20'),
  ('SI2-Gr1', null, 'Graphe et optimisat', 'Graphe', 'Cr', 'Amphi', 6, '08:30', '10:00'),
  ('SI2-Gr1', null, 'Proba et statistique', 'Proba', 'Cr', 'Amphi', 6, '10:10', '11:40'),
  ('SI2-Gr1', null, 'Services des réseaux', 'Réseaux', 'Cr', 'Amphi', 6, '11:50', '13:20');

insert into public.examens (ref, groupe_id, matiere, matiere_court, date, debut, salle_id) values
  ('algo', 'SI2-Gr1', 'Algorithmes II', 'ALGO II', '2026-12-08', '08:30', 'Amphi'),
  ('archi', 'SI2-Gr1', 'Architecture des systèmes', null, '2026-12-16', '10:00', null),
  ('reseaux', 'SI2-Gr1', 'Services des réseaux', null, null, null, null);

insert into public.annonces (ref, titre, texte, categorie, date, date_limite) values
  ('a1', 'Inscription session S1 ouverte', null, 'Scolarité', '2026-12-02T09:15:00+01:00', null),
  ('a2', 'Hackathon Smart Campus — 5-6 déc.', null, 'Événement', '2026-12-01T14:00:00+01:00', null);
