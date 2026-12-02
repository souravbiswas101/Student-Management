-- =============================================================================
-- Departments: overview counts for the central admin, safe delete, and
-- semesters 1–8 created automatically for every new department.
-- =============================================================================

-- ----------------------------------------------------- semester titles ----
create function private.semester_title(n smallint)
returns text
language sql immutable
set search_path = ''
as $$
  select format('%s Year %s Semester',
                (array['1st', '2nd', '3rd', '4th'])[(n + 1) / 2],
                case when n % 2 = 1 then '1st' else '2nd' end)
$$;

-- New department → semesters 1..8.
create function private.create_semesters()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  insert into public.semesters (department_id, number, title)
  select new.id, n, private.semester_title(n::smallint)
  from generate_series(1, 8) as n
  on conflict (department_id, number) do nothing;
  return new;
end;
$$;

create trigger create_semesters
  after insert on public.departments
  for each row execute function private.create_semesters();

-- ----------------------------------------------------- delete guard -------
-- A department can only be deleted while it has no people, teachers,
-- courses, routines or notices (its empty semesters go with it).
create function private.department_contents(dept uuid)
returns text[]
language plpgsql stable security definer
set search_path = ''
as $$
declare
  parts text[] := '{}';
  n int;
begin
  select count(*) into n from public.profiles where department_id = dept;
  if n > 0 then
    parts := parts || format('%s %s', n, case when n = 1 then 'account' else 'accounts' end);
  end if;
  select count(*) into n from public.teachers where department_id = dept;
  if n > 0 then
    parts := parts || format('%s %s', n, case when n = 1 then 'teacher' else 'teachers' end);
  end if;
  select count(*) into n
  from public.courses c join public.semesters s on s.id = c.semester_id
  where s.department_id = dept;
  if n > 0 then
    parts := parts || format('%s %s', n, case when n = 1 then 'course' else 'courses' end);
  end if;
  select count(*) into n from public.routines where department_id = dept;
  if n > 0 then
    parts := parts || format('%s %s', n, case when n = 1 then 'routine' else 'routines' end);
  end if;
  select count(*) into n from public.notices where department_id = dept;
  if n > 0 then
    parts := parts || format('%s %s', n, case when n = 1 then 'notice' else 'notices' end);
  end if;
  return parts;
end;
$$;

create function private.guard_department_delete()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  parts text[] := private.department_contents(old.id);
begin
  if cardinality(parts) > 0 then
    raise exception 'Can''t delete %: it still has %. Move or remove them first.',
      old.code, array_to_string(parts, ', ')
      using errcode = 'P0001';
  end if;
  return old;
end;
$$;

create trigger guard_department_delete
  before delete on public.departments
  for each row execute function private.guard_department_delete();

-- --------------------------------------------------------- overview -------
-- One row per department with the numbers the admin screens need.
-- SECURITY INVOKER: counts follow the caller's RLS, so they are complete
-- for the central admin (the only screen that uses them).
-- Only active accounts count as students / lab admins.
create function public.department_overview()
returns table (
  id            uuid,
  name          text,
  code          text,
  description   text,
  student_count int,
  lab_admins    jsonb,
  teacher_count int,
  course_count  int,
  routine_count int,
  notice_count  int
)
language sql stable
set search_path = ''
as $$
  select
    d.id, d.name, d.code, d.description,
    (select count(*) from public.profiles p
      where p.department_id = d.id and p.role = 'student' and p.is_active)::int,
    coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name,
                                          'email', p.email) order by p.name)
      from public.profiles p
      where p.department_id = d.id and p.role = 'lab_admin' and p.is_active
    ), '[]'::jsonb),
    (select count(*) from public.teachers t where t.department_id = d.id)::int,
    (select count(*) from public.courses c
       join public.semesters s on s.id = c.semester_id
      where s.department_id = d.id)::int,
    (select count(*) from public.routines r where r.department_id = d.id)::int,
    (select count(*) from public.notices n where n.department_id = d.id)::int
  from public.departments d
  order by d.name
$$;

create function public.university_stats()
returns table (
  department_count              int,
  student_count                 int,
  lab_admin_count               int,
  departments_without_lab_admin int
)
language sql stable
set search_path = ''
as $$
  select
    (select count(*) from public.departments)::int,
    (select count(*) from public.profiles
      where role = 'student' and is_active)::int,
    (select count(*) from public.profiles
      where role = 'lab_admin' and is_active)::int,
    (select count(*) from public.departments d
      where not exists (
        select 1 from public.profiles p
        where p.department_id = d.id and p.role = 'lab_admin' and p.is_active
      ))::int
$$;

revoke execute on function public.department_overview() from anon;
revoke execute on function public.university_stats() from anon;
