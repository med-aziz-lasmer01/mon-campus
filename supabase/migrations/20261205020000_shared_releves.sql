-- Mon Campus · shared relevés: any signed-in student may READ today's relevés
-- (Africa/Tunis). Insert / update / delete stay owner-only (policy releves_own).
create policy releves_read_today on public.releves for select to authenticated
  using (day = (now() at time zone 'Africa/Tunis')::date);

-- one relevé per student, room, day and slot (a change updates the same row)
create unique index releves_one_per_slot on public.releves(owner, room, day, slot);
