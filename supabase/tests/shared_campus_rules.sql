-- Proves the access rules and the conflict checks of the shared campus tables.
-- Nothing is kept: the block ends with an exception that carries the results
-- and rolls every change back.
--   npx supabase db query --remote -f supabase/tests/shared_campus_rules.sql --yes
do $$
declare
  u uuid;
  r text := '';
  n int;
  owner_role text := current_user;
begin
  select id into u from auth.users order by created_at limit 1;

  -- a student (anonymous session)
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'is_anonymous', true)::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.seances;
  r := r || format('student reads %s sessions; ', n);
  begin
    insert into public.seances (groupe_id, matiere, salle_id, jour, debut, fin) values ('SI3', 'X', 'Salle 1', 1, '08:30', '10:00');
    r := r || 'FAIL student inserted a session; ';
  exception when insufficient_privilege then r := r || 'student insert refused; ';
  end;
  update public.annonces set titre = 'x';
  get diagnostics n = row_count;
  r := r || format('student updated %s announcements; ', n);
  begin
    insert into public.user_roles (user_id, role) values (u, 'admin');
    r := r || 'FAIL student made itself admin; ';
  exception when insufficient_privilege then r := r || 'self-promotion refused; ';
  end;
  begin
    perform * from public.admin_accounts();
    r := r || 'FAIL student listed accounts; ';
  exception when insufficient_privilege then r := r || 'accounts list refused; ';
  end;

  -- a role row does not help an anonymous session
  execute format('set local role %I', owner_role);
  insert into public.user_roles (user_id, role) values (u, 'admin') on conflict (user_id) do update set role = 'admin';
  execute 'set local role authenticated';
  r := r || format('anonymous with admin row is %s; ', public.my_role());

  -- the admin (e-mail account)
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'is_anonymous', false)::text, true);
  r := r || format('admin is %s; ', public.my_role());
  begin
    insert into public.seances (groupe_id, matiere, salle_id, jour, debut, fin) values ('SI3', 'X', 'Amphi', 3, '09:00', '10:30');
    r := r || 'FAIL room conflict accepted; ';
  exception when raise_exception then r := r || 'room conflict: "' || sqlerrm || '"; ';
  end;
  begin
    insert into public.seances (groupe_id, matiere, salle_id, jour, debut, fin) values ('SI2-Gr1', 'X', 'Salle E', 3, '09:00', '10:30');
    r := r || 'FAIL group conflict accepted; ';
  exception when raise_exception then r := r || 'group conflict: "' || sqlerrm || '"; ';
  end;
  begin
    insert into public.examens (groupe_id, matiere, date, debut, salle_id) values ('SI3', 'X', '2026-12-08', '09:00', 'Amphi');
    r := r || 'FAIL exam conflict accepted; ';
  exception when raise_exception then r := r || 'exam conflict: "' || sqlerrm || '"; ';
  end;
  insert into public.seances (groupe_id, matiere, salle_id, jour, debut, fin) values ('SI3', 'X', 'Salle E', 3, '09:00', '10:30');
  r := r || 'admin free slot accepted; ';
  update public.seances set statut = 'annule' where groupe_id = 'SI2-Gr1' and jour = 3 and debut = '08:30';
  insert into public.seances (groupe_id, matiere, salle_id, jour, debut, fin) values ('SI1-Gr1', 'Y', 'Amphi', 3, '08:30', '10:00');
  r := r || 'cancelled session frees its room; ';

  -- a club
  execute format('set local role %I', owner_role);
  update public.user_roles set role = 'club' where user_id = u;
  execute 'set local role authenticated';
  insert into public.annonces (titre, categorie) values ('Club test', 'Événement');
  r := r || 'club event accepted; ';
  begin
    insert into public.annonces (titre, categorie) values ('x', 'Club');
    r := r || 'FAIL club published outside Événement; ';
  exception when insufficient_privilege then r := r || 'club non-event refused; ';
  end;
  begin
    insert into public.annonces (titre, categorie) values ('x', 'Scolarité');
    r := r || 'FAIL club published Scolarité; ';
  exception when insufficient_privilege then r := r || 'club Scolarité refused; ';
  end;
  begin
    insert into public.seances (groupe_id, matiere, jour, debut, fin) values ('SI3', 'Z', 5, '08:30', '10:00');
    r := r || 'FAIL club inserted a session; ';
  exception when insufficient_privilege then r := r || 'club session refused; ';
  end;
  delete from public.annonces where ref = 'a1';
  get diagnostics n = row_count;
  r := r || format('club deleted %s admin announcements', n);

  raise exception 'RESULTS (rolled back): %', r;
end
$$;
