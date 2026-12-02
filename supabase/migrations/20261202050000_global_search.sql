-- =============================================================================
-- Global search for every signed-in role, the course page RPC, the teacher's
-- weekly classes, and tighter EXECUTE grants on all read RPCs.
--
-- All functions here are SECURITY INVOKER (RLS applies) with an empty
-- search_path. Drafts (unpublished routines) are only returned to people
-- who manage that department (private.can_manage) — RLS enforces the same.
-- No profile data (emails, phones of students) is ever returned.
-- =============================================================================

create extension if not exists pg_trgm with schema extensions;

-- "PSY 102", "psy102", "psy-102" → "PSY102".
create function private.norm_code(code text)
returns text
language sql immutable
set search_path = ''
as $$ select upper(regexp_replace(coalesce(code, ''), '[[:space:]-]+', '', 'g')) $$;

create index if not exists courses_code_norm_trgm
  on public.courses using gin (private.norm_code(code) extensions.gin_trgm_ops);
create index if not exists courses_title_trgm
  on public.courses using gin (title extensions.gin_trgm_ops);
create index if not exists teachers_name_trgm
  on public.teachers using gin (name extensions.gin_trgm_ops);
create index if not exists departments_name_trgm
  on public.departments using gin (name extensions.gin_trgm_ops);

-- ------------------------------------------------------------- search ------
-- Courses rank: exact code > code prefix > title prefix > anywhere.
-- At most 20 results per group, whatever the caller asks for.
create or replace function public.search_catalog(p_query text, p_limit int default 8)
returns jsonb
language plpgsql stable
set search_path = ''
as $$
declare
  q      text := trim(coalesce(p_query, ''));
  lim    int := least(greatest(coalesce(p_limit, 8), 1), 20);
  pat    text;
  prefix text;
  nq     text;
  npat   text;
begin
  if length(q) < 2 then
    return jsonb_build_object('teachers', '[]'::jsonb, 'courses', '[]'::jsonb,
                              'departments', '[]'::jsonb);
  end if;
  pat := private.like_pattern(q);          -- %q%
  prefix := substr(pat, 2);                -- q%
  nq := private.norm_code(q);
  npat := private.like_pattern(nq);

  return jsonb_build_object(
    'teachers', coalesce((
      select jsonb_agg(x.item order by x.rank, x.name)
      from (
        select t.name,
          case when t.name ilike prefix then 0
               when t.name ilike '% ' || prefix then 1
               else 2 end as rank,
          jsonb_build_object('id', t.id, 'name', t.name,
                             'designation', t.designation,
                             'department_id', d.id,
                             'department_code', d.code) as item
        from public.teachers t join public.departments d on d.id = t.department_id
        where t.name ilike pat
        order by rank, t.name
        limit lim
      ) x
    ), '[]'::jsonb),

    'courses', coalesce((
      select jsonb_agg(x.item order by x.rank, x.code)
      from (
        select c.code,
          case when nq <> '' and private.norm_code(c.code) = nq then 0
               when nq <> '' and private.norm_code(c.code) like substr(npat, 2) then 1
               when c.title ilike prefix then 2
               else 3 end as rank,
          jsonb_build_object('id', c.id, 'code', c.code, 'title', c.title,
                             'semester_number', s.number,
                             'department_id', d.id,
                             'department_code', d.code) as item
        from public.courses c
        join public.semesters s on s.id = c.semester_id
        join public.departments d on d.id = s.department_id
        where (nq <> '' and private.norm_code(c.code) like npat)
           or c.title ilike pat
        order by rank, c.code
        limit lim
      ) x
    ), '[]'::jsonb),

    'departments', coalesce((
      select jsonb_agg(x.item order by x.rank, x.name)
      from (
        select d.name,
          case when upper(d.code) = upper(q) then 0
               when d.code ilike prefix or d.name ilike prefix then 1
               else 2 end as rank,
          jsonb_build_object('id', d.id, 'name', d.name, 'code', d.code,
                             'description', d.description) as item
        from public.departments d
        where d.name ilike pat or d.code ilike pat
        order by rank, d.name
        limit lim
      ) x
    ), '[]'::jsonb)
  );
end;
$$;

-- --------------------------------------------------------- course page -----
-- Everything about one course for the current session. Null when the
-- course doesn't exist (or isn't visible).
create function public.course_overview(p_course uuid)
returns jsonb
language plpgsql stable
set search_path = ''
as $$
declare
  c      public.courses%rowtype;
  s      public.semesters%rowtype;
  d      public.departments%rowtype;
  sess   public.academic_sessions%rowtype;
  manage boolean;
begin
  select * into c from public.courses where id = p_course;
  if not found then
    return null;
  end if;
  select * into s from public.semesters where id = c.semester_id;
  select * into d from public.departments where id = s.department_id;
  select * into sess from public.academic_sessions where is_current;
  manage := private.can_manage(d.id);

  return jsonb_build_object(
    'course', jsonb_build_object('id', c.id, 'semester_id', c.semester_id,
                                 'code', c.code, 'title', c.title,
                                 'credit', c.credit, 'type', c.type),
    'semester_number', s.number,
    'department', jsonb_build_object('id', d.id, 'name', d.name, 'code', d.code),
    'session', sess.name,
    'can_manage', manage,

    'teachers', coalesce((
      select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name,
                                          'designation', t.designation)
                       order by t.name)
      from public.course_assignments ca
      join public.teachers t on t.id = ca.teacher_id
      where ca.course_id = c.id and ca.session_id = sess.id
    ), '[]'::jsonb),

    -- Published routines; drafts only for the department's managers.
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object('day_of_week', e.day_of_week,
                                          'start_time', e.start_time,
                                          'end_time', e.end_time,
                                          'room', e.room,
                                          'draft', not r.is_published)
                       order by e.day_of_week, e.start_time)
      from public.routine_entries e
      join public.routines r on r.id = e.routine_id
      where e.course_id = c.id and r.session_id = sess.id and r.type = 'class'
        and (r.is_published or manage)
    ), '[]'::jsonb),

    'exams', coalesce((
      select jsonb_agg(jsonb_build_object('exam_date', e.exam_date,
                                          'start_time', e.start_time,
                                          'end_time', e.end_time,
                                          'room', e.room,
                                          'exam_type', r.type,
                                          'draft', not r.is_published)
                       order by e.exam_date, e.start_time)
      from public.routine_entries e
      join public.routines r on r.id = e.routine_id
      where e.course_id = c.id and r.session_id = sess.id and r.type <> 'class'
        and (r.is_published or manage)
    ), '[]'::jsonb),

    'syllabus', (
      select jsonb_build_object('content', y.content, 'pdf_path', y.pdf_path)
      from public.syllabus y where y.course_id = c.id
    )
  );
end;
$$;

-- -------------------------------------------------------- teacher page -----
-- Same as before, plus the teacher's weekly classes (published only).
create or replace function public.teacher_overview(p_teacher uuid)
returns jsonb
language plpgsql stable
set search_path = ''
as $$
declare
  t    public.teachers%rowtype;
  d    public.departments%rowtype;
  sess public.academic_sessions%rowtype;
begin
  select * into t from public.teachers where id = p_teacher;
  if not found then
    return null;
  end if;
  select * into d from public.departments where id = t.department_id;
  select * into sess from public.academic_sessions where is_current;

  return jsonb_build_object(
    'teacher', to_jsonb(t) - 'created_at',
    'department_code', d.code,
    'department_name', d.name,
    'session', sess.name,
    'courses', coalesce((
      select jsonb_agg(x.item order by x.n, x.code)
      from (
        select s.number as n, c.code,
          jsonb_build_object('id', c.id, 'code', c.code, 'title', c.title,
                             'semester_number', s.number,
                             'department_id', s.department_id,
                             'department_code', d.code) as item
        from public.course_assignments ca
        join public.courses c on c.id = ca.course_id
        join public.semesters s on s.id = c.semester_id
        where ca.teacher_id = t.id and ca.session_id = sess.id
      ) x
    ), '[]'::jsonb),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object('day_of_week', e.day_of_week,
                                          'start_time', e.start_time,
                                          'end_time', e.end_time,
                                          'room', e.room,
                                          'course_code', c.code,
                                          'course_title', c.title,
                                          'course_type', c.type)
                       order by e.day_of_week, e.start_time)
      from public.course_assignments ca
      join public.courses c on c.id = ca.course_id
      join public.routine_entries e on e.course_id = c.id
      join public.routines r on r.id = e.routine_id
      where ca.teacher_id = t.id and ca.session_id = sess.id
        and r.session_id = sess.id and r.type = 'class' and r.is_published
    ), '[]'::jsonb),
    'duties', coalesce((
      select jsonb_agg(x.item order by x.day, x.starts)
      from (
        select e.exam_date as day, e.start_time as starts,
          jsonb_build_object('exam_date', e.exam_date,
                             'start_time', e.start_time,
                             'end_time', e.end_time,
                             'room', coalesce(ed.room, e.room),
                             'note', ed.note,
                             'course_code', c.code,
                             'course_title', c.title,
                             'exam_type', r.type) as item
        from public.exam_duties ed
        join public.routine_entries e on e.id = ed.routine_entry_id
        join public.routines r on r.id = e.routine_id
        join public.courses c on c.id = e.course_id
        where ed.teacher_id = t.id
          and r.session_id = sess.id
          and r.is_published
      ) x
    ), '[]'::jsonb)
  );
end;
$$;

-- --------------------------------------------------------- EXECUTE --------
-- Functions are executable by PUBLIC by default (anon included). Only
-- signed-in users may call these.
do $$
declare
  fn text;
begin
  foreach fn in array array[
    'public.department_overview()',
    'public.university_stats()',
    'public.student_overview(date)',
    'public.search_catalog(text, int)',
    'public.teacher_overview(uuid)',
    'public.course_overview(uuid)',
    'public.set_current_session(uuid)'
  ] loop
    execute format('revoke execute on function %s from public, anon', fn);
    execute format('grant execute on function %s to authenticated', fn);
  end loop;
end;
$$;
