-- Push notifications (conception): the database calls the `notify` Edge
-- Function when a session, an exam or an announcement is published, and every
-- evening for tomorrow's exams.
create extension if not exists pg_net;
create extension if not exists pg_cron;
create extension if not exists pgcrypto with schema extensions;

-- the shared secret between the database and the function: generated here,
-- never written anywhere else; no policy, so no student or admin reads it
create table public.push_config (
  id boolean primary key default true check (id),
  secret text not null default encode(extensions.gen_random_bytes(24), 'hex')
);
alter table public.push_config enable row level security;
revoke all on public.push_config from anon, authenticated;
insert into public.push_config default values;

-- « Annonces en notification » switched off on the phone
alter table public.push_tokens add column annonces boolean not null default true;

create function public.send_push(body jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform net.http_post(
    url := 'https://heogeggqxccgvfegizrg.supabase.co/functions/v1/notify',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-push-secret', (select secret from public.push_config)),
    body := body);
end$$;
revoke all on function public.send_push(jsonb) from public, anon, authenticated;

create function public.notify_campus() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- a push that cannot be queued never blocks the publication
  begin
    perform public.send_push(jsonb_build_object(
      'table', tg_table_name,
      'type', tg_op,
      'record', to_jsonb(new),
      'old', case when tg_op = 'UPDATE' then to_jsonb(old) end));
  exception when others then
    raise warning 'push: %', sqlerrm;
  end;
  return null;
end$$;
revoke all on function public.notify_campus() from public, anon, authenticated;

create trigger seances_push after insert or update on public.seances
  for each row execute function public.notify_campus();
create trigger examens_push after insert or update on public.examens
  for each row execute function public.notify_campus();
create trigger annonces_push after insert on public.annonces
  for each row execute function public.notify_campus();

-- 18:00 in Tunis (UTC+1)
select cron.schedule('rappel-examens', '0 17 * * *',
  $cron$ select public.send_push('{"kind":"rappel"}'::jsonb) $cron$);
