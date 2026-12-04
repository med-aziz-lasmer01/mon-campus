-- Mon Campus · documents imported at registration (timetable / exams, PDF or image).
alter table public.files drop constraint if exists files_kind_check;
alter table public.files add constraint files_kind_check
  check (kind in ('photo_note','pdf_timetable','pdf_exam','img_timetable','img_exam','other'));
