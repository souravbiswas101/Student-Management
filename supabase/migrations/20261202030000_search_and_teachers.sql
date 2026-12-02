-- =============================================================================
-- Student search, teacher page, and exam duties of published routines.
-- =============================================================================

-- Students (and everyone signed in) may see invigilation duties once the
-- exam routine is published. Drafts stay visible to department managers only.
create policy "duties: read when routine published"
  on public.exam_duties for select to authenticated
  using (private.routine_is_published(private.entry_routine(routine_entry_id)));

-- ILIKE pattern that matches [q] literally anywhere.
create function private.like_pattern(q text)
returns text
language sql immutable
set search_path = ''
as $$
  select '%' || replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_') || '%'
$$;

-- -------------------------------------------------------------- search -----
-- Teachers by name, courses by code (spaces optional) or title, departments
-- by name or code. Prefix matches first. Fewer than 2 characters: nothing.
create function public.search_catalog(p_query text, p_limit int default 8)
returns jsonb
language plpgsql stable
set search_path = ''
as $$
declare
  q       text := trim(coalesce(p_query, ''));
  pat     text;
  compact text;
  prefix  text;
begin
  if length(q) < 2 then
    return jsonb_build_object('teachers', '[]'::jsonb, 'courses', '[]'::jsonb,
                              'departments', '[]'::jsonb);
  end if;
  pat := private.like_pattern(q);
  compact := replace(pat, ' ', '');
  prefix := substr(pat, 2);   -- same without the leading %

  return jsonb_build_object(
    'teachers', coalesce((
      select jsonb_agg(x.item order by x.rank, x.name)
      from (
        select t.name, (t.name not ilike prefix)::int as rank,
          jsonb_build_object('id', t.id, 'name', t.name,
                             'designation', t.designation,
                             'department_id', d.id,
                             'department_code', d.code) as item
        from public.teachers t join public.departments d on d.id = t.department_id
        where t.name ilike pat
        order by rank, t.name
        limit p_limit
      ) x
    ), '[]'::jsonb),

    'courses', coalesce((
      select jsonb_agg(x.item order by x.rank, x.code)
      from (
        select c.code,
          (not (c.code ilike prefix or replace(c.code, ' ', '') ilike substr(compact, 2)))::int
            as rank,
          jsonb_build_object('id', c.id, 'code', c.code, 'title', c.title,
                             'semester_number', s.number,
                             'department_id', d.id,
                             'department_code', d.code) as item
        from public.courses c
        join public.semesters s on s.id = c.semester_id
        join public.departments d on d.id = s.department_id
        where c.code ilike pat
           or replace(c.code, ' ', '') ilike compact
           or c.title ilike pat
        order by rank, c.code
        limit p_limit
      ) x
    ), '[]'::jsonb),

    'departments', coalesce((
      select jsonb_agg(x.item order by x.rank, x.name)
      from (
        select d.name, (not (d.code ilike prefix or d.name ilike prefix))::int as rank,
          jsonb_build_object('id', d.id, 'name', d.name, 'code', d.code,
                             'description', d.description) as item
        from public.departments d
        where d.name ilike pat or d.code ilike pat
        order by rank, d.name
        limit p_limit
      ) x
    ), '[]'::jsonb)
  );
end;
$$;

-- ----------------------------------------------------------- teacher page --
-- A teacher, the courses they take this session, and their exam duties in
-- this session's published routines. Null when not found.
create function public.teacher_overview(p_teacher uuid)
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

revoke execute on function public.search_catalog(text, int) from anon;
revoke execute on function public.teacher_overview(uuid) from anon;
