-- The admin decides which rooms are offered for revision (the Salles screen);
-- the others only show in the timetables.
alter table public.salles
  add column revision boolean not null default true;

-- A club publishes event announcements, nothing else.
drop policy if exists annonces_club on public.annonces;
create policy annonces_club on public.annonces for all to authenticated
  using (public.my_role() = 'club' and auteur_id = (select auth.uid())
         and categorie = 'Événement')
  with check (public.my_role() = 'club' and auteur_id = (select auth.uid())
              and categorie = 'Événement');
