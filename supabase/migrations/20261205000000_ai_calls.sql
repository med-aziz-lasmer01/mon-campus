-- Mon Campus · Campy IA call log (rate limit per student, server-side model).
create table public.ai_calls (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  kind text not null check (kind in ('campy','timetable','exams')),
  created_at timestamptz not null default now()
);

create index ai_calls_owner_idx on public.ai_calls(owner, created_at);

alter table public.ai_calls enable row level security;

create policy ai_calls_select_own on public.ai_calls for select to authenticated
  using (owner = (select auth.uid()));
create policy ai_calls_insert_own on public.ai_calls for insert to authenticated
  with check (owner = (select auth.uid()));
