-- The announcement's source (the Facebook post), and the guide shown once per
-- account.
alter table public.annonces
  add column source_url text
  check (source_url is null or source_url ~* '^https?://');

alter table public.profiles
  add column guide_seen boolean not null default false;
