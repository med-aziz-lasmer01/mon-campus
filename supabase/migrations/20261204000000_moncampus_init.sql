-- Mon Campus · per-student private cloud backup.
-- Applied to Supabase project "mon campus" (ref heogeggqxccgvfegizrg) on 2026-12-04.
-- The phone is the source of truth; the cloud is a private copy (local-first).

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  prenom text,
  groupe text,
  data jsonb not null default '{}'::jsonb,      -- full profile.json ("saisi par toi")
  updated_at timestamptz not null default now()
);

create table public.files (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  local_id text not null,                        -- id generated on the phone, makes upload retries idempotent
  kind text not null check (kind in ('photo_note','pdf_timetable','pdf_exam','other')),
  storage_path text not null,                    -- "<owner>/<kind>/<local_id>.<ext>" in bucket user-files
  mime text not null,
  bytes bigint check (bytes is null or bytes >= 0),
  matiere text,
  page_id text,
  recognised boolean,                            -- OCR result for photo_note, null if not run
  created_at timestamptz not null default now(),
  unique (owner, local_id)
);

create table public.campy_messages (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  local_id text not null,
  tool text not null check (tool in ('examens','cours','salles','annonces','ekteb','quiz','capture','none')),
  role text not null check (role in ('student','campy')),
  body text not null,
  meta jsonb not null default '{}'::jsonb,       -- chips, grading, source labels
  created_at timestamptz not null default now(),
  unique (owner, local_id)
);

create table public.ekteb_results (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  local_id text not null,
  page_id text not null,
  item text not null,
  answer text not null,
  score numeric check (score is null or (score >= 0 and score <= 1)),
  created_at timestamptz not null default now(),
  unique (owner, local_id)
);

create table public.releves (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  local_id text not null,
  room text not null,
  day date not null,
  slot smallint not null check (slot between 0 and 5),
  state text not null check (state in ('free','occupied')),
  at timestamptz not null default now(),
  unique (owner, local_id)
);

create index files_owner_idx on public.files(owner);
create index campy_messages_owner_idx on public.campy_messages(owner, created_at);
create index ekteb_results_owner_idx on public.ekteb_results(owner);
create index releves_owner_idx on public.releves(owner, day, slot);

alter table public.profiles enable row level security;
alter table public.files enable row level security;
alter table public.campy_messages enable row level security;
alter table public.ekteb_results enable row level security;
alter table public.releves enable row level security;

create policy profiles_own on public.profiles for all to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy files_own on public.files for all to authenticated
  using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy campy_own on public.campy_messages for all to authenticated
  using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy ekteb_own on public.ekteb_results for all to authenticated
  using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy releves_own on public.releves for all to authenticated
  using (owner = (select auth.uid())) with check (owner = (select auth.uid()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('user-files', 'user-files', false, 20971520,
   array['image/jpeg','image/png','image/webp','application/pdf']),
  ('campus-data', 'campus-data', true, 1048576, array['application/json']);

create policy user_files_select on storage.objects for select to authenticated
  using (bucket_id = 'user-files' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy user_files_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'user-files' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy user_files_update on storage.objects for update to authenticated
  using (bucket_id = 'user-files' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy user_files_delete on storage.objects for delete to authenticated
  using (bucket_id = 'user-files' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- Security advisor fix: the project's auto-RLS helper must not be callable over the API.
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
