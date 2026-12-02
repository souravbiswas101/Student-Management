-- =============================================================================
-- Student home screen in one call.
--
-- Returns the signed-in user's whole weekly class routine (published only),
-- upcoming exams, and the latest notices. The app picks "today" itself, so
-- a copy saved on the phone stays correct on later days while offline.
-- SECURITY INVOKER: everything goes through the caller's RLS.
-- =============================================================================

create function public.student_overview(p_today date default current_date)
returns jsonb
language plpgsql stable
set search_path = ''
as $$
declare
  me   public.profiles%rowtype;
  dept public.departments%rowtype;
  sess public.academic_sessions%rowtype;
  sem  public.semesters%rowtype;
begin
  select * into me from public.profiles where id = auth.uid();
  if not found then
    return null;
  end if;
  select * into dept from public.departments where id = me.department_id;
  select * into sess from public.academic_sessions where is_current;
  select * into sem from public.semesters
  where department_id = me.department_id and number = me.current_semester;

  return jsonb_build_object(
    'name', me.name,
    'department_id', dept.id,
    'department_code', dept.code,
    'department_name', dept.name,
    'semester', me.current_semester,
    'session', sess.name,

    -- Every class of the week for this semester (published routine).
    'classes', coalesce((
      select jsonb_agg(x.item order by x.day, x.starts)
      from (
        select e.day_of_week as day, e.start_time as starts,
          jsonb_build_object(
            'day_of_week', e.day_of_week,
            'start_time', e.start_time,
            'end_time', e.end_time,
            'room', e.room,
            'course_code', c.code,
            'course_title', c.title,
            'course_type', c.type,
            'teacher', t.name
          ) as item
        from public.routine_entries e
        join public.routines r on r.id = e.routine_id
        join public.courses c on c.id = e.course_id
        left join public.course_assignments ca
          on ca.course_id = c.id and ca.session_id = r.session_id
        left join public.teachers t on t.id = ca.teacher_id
        where r.department_id = me.department_id
          and r.semester_id = sem.id
          and r.session_id = sess.id
          and r.type = 'class'
          and r.is_published
      ) x
    ), '[]'::jsonb),

    -- Next exams from p_today (published mid-term / final routines).
    'exams', coalesce((
      select jsonb_agg(x.item order by x.day, x.starts)
      from (
        select e.exam_date as day, e.start_time as starts,
          jsonb_build_object(
            'exam_date', e.exam_date,
            'start_time', e.start_time,
            'end_time', e.end_time,
            'room', e.room,
            'course_code', c.code,
            'course_title', c.title,
            'exam_type', r.type
          ) as item
        from public.routine_entries e
        join public.routines r on r.id = e.routine_id
        join public.courses c on c.id = e.course_id
        where r.department_id = me.department_id
          and r.semester_id = sem.id
          and r.session_id = sess.id
          and r.type in ('mid_term', 'final')
          and r.is_published
          and e.exam_date >= p_today
        order by e.exam_date, e.start_time
        limit 10
      ) x
    ), '[]'::jsonb),

    -- Pinned first, then newest: university-wide + own department.
    'notices', coalesce((
      select jsonb_agg(to_jsonb(x) - 'sort_pinned' order by x.sort_pinned desc,
                       x.published_at desc)
      from (
        select n.id, n.department_id, n.title, n.body, n.category,
               n.is_pinned, n.attachment_path, n.published_at,
               n.is_pinned as sort_pinned
        from public.notices n
        where n.published_at is not null
          and n.published_at <= now()
          and (n.department_id is null or n.department_id = me.department_id)
        order by n.is_pinned desc, n.published_at desc
        limit 6
      ) x
    ), '[]'::jsonb)
  );
end;
$$;

revoke execute on function public.student_overview(date) from anon;
