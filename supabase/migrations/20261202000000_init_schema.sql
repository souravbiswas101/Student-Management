-- =============================================================================
-- Student Management System: schema, relations, RLS.
--
-- Roles (profiles.role):
--   central_admin  university-wide; full access to everything.
--   lab_admin      writes only rows of their own department.
--   student        read-only: courses, syllabus, teachers, published routines,
--                  published notices of any department.
--
-- Helper functions live in schema `private` (not exposed by the API).
-- They are SECURITY DEFINER so policies can look up the caller's profile
-- without recursing into profiles' own RLS.
-- =============================================================================

create extension if not exists pgcrypto with schema extensions;

create schema if not exists private;
grant usage on schema private to authenticated;

-- ---------------------------------------------------------------- enums ----
create type public.user_role as enum ('central_admin', 'lab_admin', 'student');
create type public.course_type as enum ('theory', 'lab');
create type public.routine_type as enum ('class', 'mid_term', 'final');

-- ------------------------------------------------------- shared trigger ----
create function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ================================================================= tables ===

create table public.departments (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(trim(name)) > 0),
  code        text not null unique
              check (code ~ '^[A-Z0-9-]{2,12}$'),
  description text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.profiles (
  id               uuid primary key references auth.users (id) on delete cascade,
  name             text not null,
  email            text not null unique,
  role             public.user_role not null default 'student',
  -- RESTRICT: a department with people in it can't be deleted by accident.
  department_id    uuid references public.departments (id) on delete restrict,
  student_id       text,
  current_semester smallint check (current_semester between 1 and 8),
  is_active        boolean not null default true,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  constraint central_admin_has_no_department
    check (role <> 'central_admin' or department_id is null),
  constraint lab_admin_has_department
    check (role <> 'lab_admin' or department_id is not null),
  constraint student_id_unique_in_department
    unique (department_id, student_id)
);

create table public.semesters (
  id            uuid primary key default gen_random_uuid(),
  department_id uuid not null references public.departments (id) on delete cascade,
  number        smallint not null check (number between 1 and 8),
  title         text not null,
  unique (department_id, number),
  -- target for composite foreign keys (semester must match department)
  unique (id, department_id)
);

create table public.courses (
  id          uuid primary key default gen_random_uuid(),
  semester_id uuid not null references public.semesters (id) on delete cascade,
  code        text not null,
  title       text not null,
  credit      numeric(3, 1) not null check (credit > 0 and credit <= 12),
  type        public.course_type not null default 'theory',
  created_at  timestamptz not null default now(),
  unique (semester_id, code)
);

create table public.syllabus (
  id         uuid primary key default gen_random_uuid(),
  course_id  uuid not null unique references public.courses (id) on delete cascade,
  content    text,
  -- object path inside the "syllabus" storage bucket:
  -- <department_id>/<course_id>/<file>.pdf
  pdf_path   text,
  updated_at timestamptz not null default now(),
  check (content is not null or pdf_path is not null)
);

create table public.teachers (
  id            uuid primary key default gen_random_uuid(),
  department_id uuid not null references public.departments (id) on delete cascade,
  name          text not null,
  designation   text not null,
  email         text,
  phone         text,
  created_at    timestamptz not null default now(),
  unique (department_id, email)
);

create table public.academic_sessions (
  id         uuid primary key default gen_random_uuid(),
  name       text not null unique,          -- e.g. "Fall 2026"
  is_current boolean not null default false,
  created_at timestamptz not null default now()
);
-- At most one current session.
create unique index academic_sessions_one_current
  on public.academic_sessions (is_current) where is_current;

create table public.course_assignments (
  course_id  uuid not null references public.courses (id) on delete cascade,
  teacher_id uuid not null references public.teachers (id) on delete cascade,
  session_id uuid not null references public.academic_sessions (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (course_id, session_id)          -- one teacher per course per session
);

create table public.routines (
  id            uuid primary key default gen_random_uuid(),
  department_id uuid not null references public.departments (id) on delete cascade,
  semester_id   uuid not null,
  session_id    uuid not null references public.academic_sessions (id) on delete cascade,
  type          public.routine_type not null,
  is_published  boolean not null default false,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  foreign key (semester_id, department_id)
    references public.semesters (id, department_id) on delete cascade,
  unique (semester_id, session_id, type)
);

create table public.routine_entries (
  id          uuid primary key default gen_random_uuid(),
  routine_id  uuid not null references public.routines (id) on delete cascade,
  course_id   uuid not null references public.courses (id) on delete cascade,
  -- class routines use day_of_week (ISO: 1 = Monday ... 7 = Sunday);
  -- exam routines use exam_date. Exactly one is set (checked by trigger
  -- against the routine type).
  day_of_week smallint check (day_of_week between 1 and 7),
  exam_date   date,
  start_time  time not null,
  end_time    time not null,
  room        text,
  check (end_time > start_time),
  check (num_nonnulls(day_of_week, exam_date) = 1)
);

create table public.exam_duties (
  id               uuid primary key default gen_random_uuid(),
  teacher_id       uuid not null references public.teachers (id) on delete cascade,
  routine_entry_id uuid not null references public.routine_entries (id) on delete cascade,
  room             text,
  note             text,
  unique (teacher_id, routine_entry_id)
);

create table public.notices (
  id              uuid primary key default gen_random_uuid(),
  -- null = university-wide notice (central admin only)
  department_id   uuid references public.departments (id) on delete cascade,
  title           text not null,
  body            text not null default '',
  category        text not null default 'general'
                  check (category in ('general', 'academic', 'exam', 'class',
                                      'admission', 'event', 'urgent')),
  is_pinned       boolean not null default false,
  -- object path inside the "notices" storage bucket
  attachment_path text,
  -- null = draft; visible to students once published_at <= now()
  published_at    timestamptz,
  created_by      uuid references public.profiles (id) on delete set null
                  default auth.uid(),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

-- ---------------------------------------------------------------- indexes ---
create index on public.profiles (department_id);
create index on public.semesters (department_id);
create index on public.courses (semester_id);
create index on public.teachers (department_id);
create index on public.course_assignments (teacher_id);
create index on public.course_assignments (session_id);
create index on public.routines (department_id);
create index on public.routines (session_id);
create index on public.routine_entries (routine_id);
create index on public.routine_entries (course_id);
create index on public.exam_duties (routine_entry_id);
create index on public.exam_duties (teacher_id);
create index on public.notices (department_id, published_at desc);

-- -------------------------------------------------------- updated_at -------
create trigger set_updated_at before update on public.departments
  for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.profiles
  for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.syllabus
  for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.routines
  for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.notices
  for each row execute function private.set_updated_at();

-- ======================================================= helper functions ===

-- Caller's role; null when not signed in, no profile, or deactivated.
create function private.my_role()
returns public.user_role
language sql stable security definer
set search_path = ''
as $$
  select p.role from public.profiles p
  where p.id = auth.uid() and p.is_active
$$;

create function private.my_department()
returns uuid
language sql stable security definer
set search_path = ''
as $$
  select p.department_id from public.profiles p
  where p.id = auth.uid() and p.is_active
$$;

create function private.is_central_admin()
returns boolean
language sql stable
set search_path = ''
as $$
  select coalesce(private.my_role() = 'central_admin', false)
$$;

-- Central admin: any department (and null = university-wide).
-- Lab admin: only their own department.
create function private.can_manage(dept uuid)
returns boolean
language sql stable
set search_path = ''
as $$
  select private.is_central_admin()
      or (dept is not null
          and private.my_role() = 'lab_admin'
          and dept = private.my_department())
$$;

-- Department lookups for child tables (security definer so they see rows
-- the caller may not be allowed to read directly).
create function private.semester_department(semester uuid)
returns uuid
language sql stable security definer
set search_path = ''
as $$ select department_id from public.semesters where id = semester $$;

create function private.course_department(course uuid)
returns uuid
language sql stable security definer
set search_path = ''
as $$
  select s.department_id
  from public.courses c join public.semesters s on s.id = c.semester_id
  where c.id = course
$$;

create function private.routine_department(routine uuid)
returns uuid
language sql stable security definer
set search_path = ''
as $$ select department_id from public.routines where id = routine $$;

create function private.routine_is_published(routine uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$ select coalesce((select is_published from public.routines where id = routine), false) $$;

create function private.entry_routine(entry uuid)
returns uuid
language sql stable security definer
set search_path = ''
as $$ select routine_id from public.routine_entries where id = entry $$;

grant execute on all functions in schema private to authenticated;

-- ============================================================ integrity =====

-- Only a central admin may change role or department. Server-side contexts
-- (service role, SQL editor, the signup trigger) have no auth.uid() and are
-- allowed; anonymous API callers can't reach UPDATE at all (no policy).
create function private.guard_profile_changes()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is null or private.is_central_admin() then
    return new;
  end if;
  if new.role is distinct from old.role then
    raise exception 'Only a central admin can change a role'
      using errcode = '42501';
  end if;
  if new.department_id is distinct from old.department_id then
    raise exception 'Only a central admin can change a department'
      using errcode = '42501';
  end if;
  if new.id <> old.id or new.email <> old.email then
    raise exception 'id and email can not be changed here'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger guard_profile_changes before update on public.profiles
  for each row execute function private.guard_profile_changes();

-- A course is taught by a teacher of the same department.
create function private.check_course_assignment()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if private.course_department(new.course_id) is distinct from
     (select department_id from public.teachers where id = new.teacher_id) then
    raise exception 'Teacher and course must belong to the same department'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger check_course_assignment
  before insert or update on public.course_assignments
  for each row execute function private.check_course_assignment();

-- Entry's course belongs to the routine's semester; class routines use
-- day_of_week, exam routines use exam_date.
create function private.check_routine_entry()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  r public.routines%rowtype;
begin
  select * into r from public.routines where id = new.routine_id;
  if not exists (
    select 1 from public.courses
    where id = new.course_id and semester_id = r.semester_id
  ) then
    raise exception 'Course is not in this routine''s semester'
      using errcode = '23514';
  end if;
  if r.type = 'class' and new.day_of_week is null then
    raise exception 'Class routine entries need day_of_week'
      using errcode = '23514';
  end if;
  if r.type <> 'class' and new.exam_date is null then
    raise exception 'Exam routine entries need exam_date'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger check_routine_entry
  before insert or update on public.routine_entries
  for each row execute function private.check_routine_entry();

-- Exam duty: an exam entry, and a teacher of the same department.
create function private.check_exam_duty()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  r public.routines%rowtype;
begin
  select * into r from public.routines
  where id = private.entry_routine(new.routine_entry_id);
  if r.type = 'class' then
    raise exception 'Exam duties only apply to mid-term or final routines'
      using errcode = '23514';
  end if;
  if r.department_id is distinct from
     (select department_id from public.teachers where id = new.teacher_id) then
    raise exception 'Teacher must belong to the routine''s department'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger check_exam_duty
  before insert or update on public.exam_duties
  for each row execute function private.check_exam_duty();

-- ======================================================= signup → profile ===
-- Every new auth user gets a student profile. Role is never taken from
-- user metadata. A valid department_id in metadata is accepted at signup.
create function private.handle_new_user()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  dept uuid;
begin
  if meta ->> 'department_id' ~*
     '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    select id into dept from public.departments
    where id = (meta ->> 'department_id')::uuid;
  end if;

  insert into public.profiles (id, name, email, role, department_id, student_id)
  values (
    new.id,
    coalesce(nullif(trim(meta ->> 'name'), ''), split_part(new.email, '@', 1)),
    new.email,
    'student',
    dept,
    nullif(trim(meta ->> 'student_id'), '')
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- Central admin switches the current session (RLS still applies).
create function public.set_current_session(p_session_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if not private.is_central_admin() then
    raise exception 'Only a central admin can change the current session'
      using errcode = '42501';
  end if;
  update public.academic_sessions set is_current = false where is_current;
  update public.academic_sessions set is_current = true where id = p_session_id;
end;
$$;

-- ================================================================== RLS =====
alter table public.departments        enable row level security;
alter table public.profiles           enable row level security;
alter table public.semesters          enable row level security;
alter table public.courses            enable row level security;
alter table public.syllabus           enable row level security;
alter table public.teachers           enable row level security;
alter table public.academic_sessions  enable row level security;
alter table public.course_assignments enable row level security;
alter table public.routines           enable row level security;
alter table public.routine_entries    enable row level security;
alter table public.exam_duties        enable row level security;
alter table public.notices            enable row level security;

-- Nothing is readable without signing in.
revoke all on all tables in schema public from anon;

-- ---- departments: everyone reads; only central admin writes.
create policy "departments: signed-in users read"
  on public.departments for select to authenticated using (true);
create policy "departments: central admin writes"
  on public.departments for all to authenticated
  using ((select private.is_central_admin()))
  with check ((select private.is_central_admin()));

-- ---- profiles
create policy "profiles: read own"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()));
create policy "profiles: central admin reads all"
  on public.profiles for select to authenticated
  using ((select private.is_central_admin()));
create policy "profiles: lab admin reads own department"
  on public.profiles for select to authenticated
  using ((select private.my_role()) = 'lab_admin'
         and department_id = (select private.my_department()));
create policy "profiles: central admin writes"
  on public.profiles for all to authenticated
  using ((select private.is_central_admin()))
  with check ((select private.is_central_admin()));
-- Lab admin may edit students of their department (e.g. current_semester,
-- is_active). Role/department changes are blocked by the trigger.
create policy "profiles: lab admin updates own department students"
  on public.profiles for update to authenticated
  using ((select private.my_role()) = 'lab_admin'
         and role = 'student'
         and department_id = (select private.my_department()))
  with check (role = 'student'
              and department_id = (select private.my_department()));

-- ---- semesters / teachers: everyone reads; department managers write.
create policy "semesters: signed-in users read"
  on public.semesters for select to authenticated using (true);
create policy "semesters: department managers insert"
  on public.semesters for insert to authenticated
  with check (private.can_manage(department_id));
create policy "semesters: department managers update"
  on public.semesters for update to authenticated
  using (private.can_manage(department_id))
  with check (private.can_manage(department_id));
create policy "semesters: department managers delete"
  on public.semesters for delete to authenticated
  using (private.can_manage(department_id));

create policy "teachers: signed-in users read"
  on public.teachers for select to authenticated using (true);
create policy "teachers: department managers insert"
  on public.teachers for insert to authenticated
  with check (private.can_manage(department_id));
create policy "teachers: department managers update"
  on public.teachers for update to authenticated
  using (private.can_manage(department_id))
  with check (private.can_manage(department_id));
create policy "teachers: department managers delete"
  on public.teachers for delete to authenticated
  using (private.can_manage(department_id));

-- ---- courses (department via semester)
create policy "courses: signed-in users read"
  on public.courses for select to authenticated using (true);
create policy "courses: department managers insert"
  on public.courses for insert to authenticated
  with check (private.can_manage(private.semester_department(semester_id)));
create policy "courses: department managers update"
  on public.courses for update to authenticated
  using (private.can_manage(private.semester_department(semester_id)))
  with check (private.can_manage(private.semester_department(semester_id)));
create policy "courses: department managers delete"
  on public.courses for delete to authenticated
  using (private.can_manage(private.semester_department(semester_id)));

-- ---- syllabus (department via course)
create policy "syllabus: signed-in users read"
  on public.syllabus for select to authenticated using (true);
create policy "syllabus: department managers insert"
  on public.syllabus for insert to authenticated
  with check (private.can_manage(private.course_department(course_id)));
create policy "syllabus: department managers update"
  on public.syllabus for update to authenticated
  using (private.can_manage(private.course_department(course_id)))
  with check (private.can_manage(private.course_department(course_id)));
create policy "syllabus: department managers delete"
  on public.syllabus for delete to authenticated
  using (private.can_manage(private.course_department(course_id)));

-- ---- academic sessions: global; central admin writes.
create policy "sessions: signed-in users read"
  on public.academic_sessions for select to authenticated using (true);
create policy "sessions: central admin writes"
  on public.academic_sessions for all to authenticated
  using ((select private.is_central_admin()))
  with check ((select private.is_central_admin()));

-- ---- course assignments (department via course)
create policy "assignments: signed-in users read"
  on public.course_assignments for select to authenticated using (true);
create policy "assignments: department managers insert"
  on public.course_assignments for insert to authenticated
  with check (private.can_manage(private.course_department(course_id)));
create policy "assignments: department managers update"
  on public.course_assignments for update to authenticated
  using (private.can_manage(private.course_department(course_id)))
  with check (private.can_manage(private.course_department(course_id)));
create policy "assignments: department managers delete"
  on public.course_assignments for delete to authenticated
  using (private.can_manage(private.course_department(course_id)));

-- ---- routines: published ones are public to signed-in users; drafts only
-- to their department's managers.
create policy "routines: read published or managed"
  on public.routines for select to authenticated
  using (is_published or private.can_manage(department_id));
create policy "routines: department managers insert"
  on public.routines for insert to authenticated
  with check (private.can_manage(department_id));
create policy "routines: department managers update"
  on public.routines for update to authenticated
  using (private.can_manage(department_id))
  with check (private.can_manage(department_id));
create policy "routines: department managers delete"
  on public.routines for delete to authenticated
  using (private.can_manage(department_id));

-- ---- routine entries (department via routine)
create policy "entries: read when routine published or managed"
  on public.routine_entries for select to authenticated
  using (private.routine_is_published(routine_id)
         or private.can_manage(private.routine_department(routine_id)));
create policy "entries: department managers insert"
  on public.routine_entries for insert to authenticated
  with check (private.can_manage(private.routine_department(routine_id)));
create policy "entries: department managers update"
  on public.routine_entries for update to authenticated
  using (private.can_manage(private.routine_department(routine_id)))
  with check (private.can_manage(private.routine_department(routine_id)));
create policy "entries: department managers delete"
  on public.routine_entries for delete to authenticated
  using (private.can_manage(private.routine_department(routine_id)));

-- ---- exam duties: staff only (department via entry → routine)
create policy "duties: department managers read"
  on public.exam_duties for select to authenticated
  using (private.can_manage(
    private.routine_department(private.entry_routine(routine_entry_id))));
create policy "duties: department managers insert"
  on public.exam_duties for insert to authenticated
  with check (private.can_manage(
    private.routine_department(private.entry_routine(routine_entry_id))));
create policy "duties: department managers update"
  on public.exam_duties for update to authenticated
  using (private.can_manage(
    private.routine_department(private.entry_routine(routine_entry_id))))
  with check (private.can_manage(
    private.routine_department(private.entry_routine(routine_entry_id))));
create policy "duties: department managers delete"
  on public.exam_duties for delete to authenticated
  using (private.can_manage(
    private.routine_department(private.entry_routine(routine_entry_id))));

-- ---- notices: published ones are public to signed-in users.
-- department_id null (university-wide) is managed by central admin only.
create policy "notices: read published or managed"
  on public.notices for select to authenticated
  using ((published_at is not null and published_at <= now())
         or private.can_manage(department_id));
create policy "notices: department managers insert"
  on public.notices for insert to authenticated
  with check (private.can_manage(department_id));
create policy "notices: department managers update"
  on public.notices for update to authenticated
  using (private.can_manage(department_id))
  with check (private.can_manage(department_id));
create policy "notices: department managers delete"
  on public.notices for delete to authenticated
  using (private.can_manage(department_id));

-- ============================================================== storage =====
-- Private buckets. Object paths start with the department id:
--   syllabus/<department_id>/<course_id>/<file>.pdf
--   notices/<department_id or "university">/<notice_id>/<file>
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('syllabus', 'syllabus', false, 20971520, array['application/pdf']),
  ('notices', 'notices', false, 20971520, null)
on conflict (id) do nothing;

create function private.storage_folder_department(object_name text)
returns uuid
language sql immutable
set search_path = ''
as $$
  select case
    when split_part(object_name, '/', 1) ~*
         '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then split_part(object_name, '/', 1)::uuid
  end
$$;
grant execute on function private.storage_folder_department(text) to authenticated;

create policy "files: signed-in users read syllabus and notices"
  on storage.objects for select to authenticated
  using (bucket_id in ('syllabus', 'notices'));
create policy "files: department managers upload"
  on storage.objects for insert to authenticated
  with check (bucket_id in ('syllabus', 'notices')
              and private.can_manage(private.storage_folder_department(name)));
create policy "files: department managers update"
  on storage.objects for update to authenticated
  using (bucket_id in ('syllabus', 'notices')
         and private.can_manage(private.storage_folder_department(name)))
  with check (bucket_id in ('syllabus', 'notices')
              and private.can_manage(private.storage_folder_department(name)));
create policy "files: department managers delete"
  on storage.objects for delete to authenticated
  using (bucket_id in ('syllabus', 'notices')
         and private.can_manage(private.storage_folder_department(name)));
