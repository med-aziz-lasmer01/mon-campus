-- Mon Campus · live relevés: a change of a relevé reaches the other phones at
-- once (Supabase Realtime). Row Level Security still applies to what each
-- student receives (policy releves_read_today).
alter publication supabase_realtime add table public.releves;
