-- Exam rooms by TP subgroup (read from the calendar's « Groupe → Salle »
-- table): {"TP1": "Salle 1", "TP2": "Salle 2", ...}. One room alone stays in salle_id.
alter table public.examens add column if not exists salles jsonb;

update public.examens
set salles = '{"TP1":"Salle 1","TP2":"Salle 2","TP3":"Salle 3","TP4":"Salle 4","TP5":"Salle 7","TP6":"Salle D","TP7":"Salle E","TP8":"L1"}'::jsonb
where salle_id is null and salles is null and date >= '2027-01-01' and date < '2027-02-01';
