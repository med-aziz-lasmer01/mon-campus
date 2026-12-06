-- The sign-up screen lists the classes before anyone is signed in:
-- public read of the group names only; writes stay admin-only.
drop policy if exists groupes_read on public.groupes;
create policy groupes_read on public.groupes for select to anon, authenticated using (true);
