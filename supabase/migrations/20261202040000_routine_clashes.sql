-- =============================================================================
-- Routine rules enforced by the database (the app shows the same messages).
--
-- Days are ISO weekdays, as everywhere in this schema:
--   1 = Monday, 2 = Tuesday, 3 = Wednesday, 4 = Thursday,
--   5 = Friday, 6 = Saturday, 7 = Sunday.
-- Times and "today" are Asia/Dhaka.
--
-- Within one academic session, for overlapping times on the same day
-- (class routines) or the same date (mid-term / final routines):
--   * one semester can't have two things at once;
--   * one room (same department) can't be used twice;
--   * one teacher (from course_assignments) can't teach / sit two at once.
-- A new exam can't be on a date that has already passed.
-- =============================================================================

create function private.day_name(d smallint)
returns text
language sql immutable
set search_path = ''
as $$
  select (array['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday',
                'Saturday', 'Sunday'])[d]
$$;

-- "Sunday 10:00–11:00" or "Sun 13 Dec 10:00–11:30".
create function private.slot_label(
  d smallint, exam date, starts time, ends time
)
returns text
language sql immutable
set search_path = ''
as $$
  select coalesce(private.day_name(d), to_char(exam, 'Dy DD Mon'))
         || ' ' || to_char(starts, 'HH24:MI') || '–' || to_char(ends, 'HH24:MI')
$$;

create function private.dhaka_today()
returns date
language sql stable
set search_path = ''
as $$ select (now() at time zone 'Asia/Dhaka')::date $$;

-- SECURITY DEFINER: must see every routine of the session (including other
-- semesters' drafts) to find clashes. It only reads, and raises on clash.
create function private.check_routine_clash()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  r       public.routines%rowtype;
  clash   record;
  teacher uuid;
  tname   text;
begin
  select * into r from public.routines where id = new.routine_id;

  -- Exams can't be created in the past (by app users; seeds and the
  -- service role have no auth.uid()).
  if r.type <> 'class' and auth.uid() is not null
     and (tg_op = 'INSERT' or new.exam_date is distinct from old.exam_date)
     and new.exam_date < private.dhaka_today() then
    raise exception 'The exam date % has already passed.',
      to_char(new.exam_date, 'DD Mon YYYY')
      using errcode = '23514';
  end if;

  -- Same semester.
  select c.code, e.day_of_week, e.exam_date, e.start_time, e.end_time
    into clash
  from public.routine_entries e
  join public.routines r2 on r2.id = e.routine_id
  join public.courses c on c.id = e.course_id
  where e.id <> new.id
    and r2.session_id = r.session_id
    and r2.semester_id = r.semester_id
    and (r.type = 'class') = (r2.type = 'class')
    and (case when r.type = 'class' then e.day_of_week = new.day_of_week
              else e.exam_date = new.exam_date end)
    and e.start_time < new.end_time and new.start_time < e.end_time
  limit 1;
  if found then
    raise exception 'This semester already has % on %.', clash.code,
      private.slot_label(clash.day_of_week, clash.exam_date,
                         clash.start_time, clash.end_time)
      using errcode = '23P01';
  end if;

  -- Same room (rooms belong to the department).
  if nullif(trim(new.room), '') is not null then
    select c.code, e.day_of_week, e.exam_date, e.start_time, e.end_time
      into clash
    from public.routine_entries e
    join public.routines r2 on r2.id = e.routine_id
    join public.courses c on c.id = e.course_id
    where e.id <> new.id
      and r2.session_id = r.session_id
      and r2.department_id = r.department_id
      and (r.type = 'class') = (r2.type = 'class')
      and (case when r.type = 'class' then e.day_of_week = new.day_of_week
                else e.exam_date = new.exam_date end)
      and lower(trim(e.room)) = lower(trim(new.room))
      and e.start_time < new.end_time and new.start_time < e.end_time
    limit 1;
    if found then
      raise exception '% is already used by % on %.', trim(new.room), clash.code,
        private.slot_label(clash.day_of_week, clash.exam_date,
                           clash.start_time, clash.end_time)
        using errcode = '23P01';
    end if;
  end if;

  -- Same teacher (classes only: the course's teacher this session).
  if r.type = 'class' then
    select ca.teacher_id, t.name into teacher, tname
    from public.course_assignments ca
    join public.teachers t on t.id = ca.teacher_id
    where ca.course_id = new.course_id and ca.session_id = r.session_id;
    if teacher is not null then
      select c.code, e.day_of_week, e.exam_date, e.start_time, e.end_time
        into clash
      from public.routine_entries e
      join public.routines r2 on r2.id = e.routine_id
      join public.courses c on c.id = e.course_id
      join public.course_assignments ca
        on ca.course_id = e.course_id and ca.session_id = r2.session_id
      where e.id <> new.id
        and e.course_id <> new.course_id
        and r2.session_id = r.session_id
        and r2.type = 'class'
        and ca.teacher_id = teacher
        and e.day_of_week = new.day_of_week
        and e.start_time < new.end_time and new.start_time < e.end_time
      limit 1;
      if found then
        raise exception '% already teaches % on %.', tname, clash.code,
          private.slot_label(clash.day_of_week, clash.exam_date,
                             clash.start_time, clash.end_time)
          using errcode = '23P01';
      end if;
    end if;
  end if;

  return new;
end;
$$;

-- Named to run after check_routine_entry (triggers fire alphabetically).
create trigger routine_entry_clash
  before insert or update on public.routine_entries
  for each row execute function private.check_routine_clash();

-- Giving a course to a teacher can also make them teach two classes at
-- once: check that too.
create function private.check_assignment_clash()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  clash record;
  tname text;
begin
  select a.code as mine, b_code.code as theirs, e2.day_of_week,
         e2.start_time, e2.end_time
    into clash
  from public.routine_entries e1
  join public.routines r1 on r1.id = e1.routine_id
  join public.courses a on a.id = e1.course_id
  join public.course_assignments ca2
    on ca2.teacher_id = new.teacher_id
   and ca2.session_id = new.session_id
   and ca2.course_id <> new.course_id
  join public.routine_entries e2 on e2.course_id = ca2.course_id
  join public.routines r2 on r2.id = e2.routine_id
  join public.courses b_code on b_code.id = e2.course_id
  where e1.course_id = new.course_id
    and r1.session_id = new.session_id and r1.type = 'class'
    and r2.session_id = new.session_id and r2.type = 'class'
    and e1.day_of_week = e2.day_of_week
    and e1.start_time < e2.end_time and e2.start_time < e1.end_time
  limit 1;
  if found then
    select name into tname from public.teachers where id = new.teacher_id;
    raise exception '% already teaches % on % (same time as %).',
      tname, clash.theirs,
      private.slot_label(clash.day_of_week, null, clash.start_time, clash.end_time),
      clash.mine
      using errcode = '23P01';
  end if;
  return new;
end;
$$;

create trigger course_assignment_clash
  before insert or update on public.course_assignments
  for each row execute function private.check_assignment_clash();
