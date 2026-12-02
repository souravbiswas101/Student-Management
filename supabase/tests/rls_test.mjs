// Runs the migration + seed on an in-memory Postgres (PGlite) with a small
// stand-in for Supabase's auth/storage schemas, then checks the RLS rules
// as each seeded user.
//
//   node supabase/tests/rls_test.mjs
//
// Uses the PGlite copy installed in backend/node_modules (devDependency).
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..', '..');
const pg = join(root, 'backend/node_modules/@electric-sql/pglite/dist');
const { PGlite } = await import(join(pg, 'index.js'));
const { pgcrypto } = await import(join(pg, 'contrib/pgcrypto.js'));
const { pg_trgm } = await import(join(pg, 'contrib/pg_trgm.js'));

const db = new PGlite({ extensions: { pgcrypto, pg_trgm } });

// --- Minimal Supabase platform stand-in ------------------------------------
await db.exec(`
  create role anon nologin;
  create role authenticated nologin;
  create role service_role nologin bypassrls;
  create schema extensions;
  create schema auth;
  create schema storage;
  grant usage on schema public, auth, storage, extensions
    to anon, authenticated, service_role;

  create table auth.users (
    instance_id uuid, id uuid primary key, aud text, role text,
    email text unique, encrypted_password text, email_confirmed_at timestamptz,
    raw_app_meta_data jsonb, raw_user_meta_data jsonb,
    created_at timestamptz, updated_at timestamptz,
    confirmation_token text, recovery_token text,
    email_change_token_new text, email_change text
  );
  create table auth.identities (
    id uuid primary key, user_id uuid references auth.users on delete cascade,
    provider_id text, identity_data jsonb, provider text,
    last_sign_in_at timestamptz, created_at timestamptz, updated_at timestamptz
  );
  create function auth.uid() returns uuid language sql stable as $$
    -- same shape as Supabase's auth.uid()
    select coalesce(
      nullif(current_setting('request.jwt.claim.sub', true), ''),
      nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'
    )::uuid
  $$;
  grant execute on function auth.uid() to anon, authenticated;

  create table storage.buckets (
    id text primary key, name text, public boolean,
    file_size_limit bigint, allowed_mime_types text[]
  );
  create table storage.objects (
    id uuid primary key default gen_random_uuid(),
    bucket_id text references storage.buckets, name text
  );
  alter table storage.objects enable row level security;
  grant all on storage.objects to authenticated;

  alter default privileges in schema public
    grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public
    grant all on functions to anon, authenticated, service_role;
`);

const sql = (f) => readFileSync(join(root, 'supabase', f), 'utf8');
for (const f of readdirSync(join(root, 'supabase/migrations')).sort()) {
  await db.exec(sql(`migrations/${f}`));
}
await db.exec(sql('seed.sql'));

// --- Helpers -----------------------------------------------------------------
const ID = {
  admin: 'a0000000-0000-4000-8000-000000000001',
  lab: 'a0000000-0000-4000-8000-000000000002',
  student: 'a0000000-0000-4000-8000-000000000003',
};
const DEPT = {
  CSE: 'd0000000-0000-4000-8000-000000000001',
  EEE: 'd0000000-0000-4000-8000-000000000002',
};

/** Run `fn` inside a transaction as the given user, then roll back. */
async function as(who, fn) {
  return db.transaction(async (tx) => {
    if (who === 'anon') {
      await tx.exec(`set local role anon`);
    } else {
      await tx.query(`select set_config('request.jwt.claims', $1, true)`, [
        JSON.stringify({ sub: ID[who], role: 'authenticated' }),
      ]);
      await tx.exec(`set local role authenticated`);
    }
    const q = async (text, params) => (await tx.query(text, params)).rows;
    const result = await fn(q);
    await tx.rollback();
    return result;
  });
}

async function fails(who, text, params, pattern) {
  let error;
  try {
    await as(who, (q) => q(text, params));
  } catch (e) {
    error = e;
  }
  assert.ok(error, `expected failure as ${who}: ${text}`);
  if (pattern) assert.match(error.message, pattern);
}

const count = async (who, text, params) =>
  as(who, async (q) => Number((await q(text, params))[0].n));

let passed = 0;
async function test(name, fn) {
  try {
    await fn();
    passed++;
    console.log(`ok   ${name}`);
  } catch (e) {
    console.log(`FAIL ${name}\n     ${e.message}`);
    process.exitCode = 1;
  }
}

// --- Seed shape ----------------------------------------------------------------
await test('seed: 3 departments, 24 semesters, 30 teachers, 3 profiles', async () => {
  const r = (await db.query(`select
      (select count(*) from departments) d, (select count(*) from semesters) s,
      (select count(*) from teachers) t, (select count(*) from profiles) p,
      (select count(*) from courses) c`)).rows[0];
  assert.deepEqual([r.d, r.s, r.t, r.p].map(Number), [3, 24, 30, 3]);
  assert.ok(Number(r.c) > 100, `courses: ${r.c}`);
});

await test('seed: every semester has courses', async () => {
  const empty = (await db.query(`select count(*) n from semesters s
    where not exists (select 1 from courses c where c.semester_id = s.id)`)).rows[0].n;
  assert.equal(Number(empty), 0);
});

await test('seed: one profile per role', async () => {
  const rows = (await db.query(`select role, count(*) n from profiles group by role order by role`)).rows;
  assert.deepEqual(rows.map((r) => [r.role, Number(r.n)]),
    [['central_admin', 1], ['lab_admin', 1], ['student', 1]]);
});

// --- Anonymous -------------------------------------------------------------------
await test('anon reads nothing', async () => {
  await fails('anon', `select * from departments`, [], /permission denied/);
});

// --- Student -------------------------------------------------------------------
await test('student reads every department’s courses and teachers', async () => {
  assert.equal(await count('student', `select count(*) n from departments`), 3);
  assert.equal(await count('student', `select count(*) n from teachers`), 30);
  assert.ok((await count('student', `select count(*) n from courses`)) > 100);
  assert.equal(await count('student', `select count(*) n from syllabus`), 1);
});

await test('student sees published routines only, not drafts', async () => {
  assert.equal(await count('student', `select count(*) n from routines`), 1);
  assert.equal(await count('student', `select count(*) n from routine_entries`), 8);
});

await test('student sees published notices only', async () => {
  assert.equal(await count('student', `select count(*) n from notices`), 4);
});

await test('student cannot see exam duties', async () => {
  assert.equal(await count('student', `select count(*) n from exam_duties`), 0);
});

await test('student sees only their own profile', async () => {
  const rows = await as('student', (q) => q(`select id from profiles`));
  assert.deepEqual(rows.map((r) => r.id), [ID.student]);
});

await test('student cannot write anything', async () => {
  for (const stmt of [
    `update courses set title = 'x'`,
    `update profiles set name = 'x'`,
    `delete from notices`,
    `update teachers set phone = '0'`,
  ]) {
    const n = await as('student', async (q) => {
      await q(stmt);
      return Number((await q(`select count(*) n from courses where title = 'x'`))[0].n);
    });
    assert.equal(n, 0, stmt);
  }
  await fails('student',
    `insert into teachers (department_id, name, designation) values ($1, 'X', 'Lecturer')`,
    [DEPT.CSE], /row-level security/);
});

await test('student cannot make themself an admin', async () => {
  const role = await as('student', async (q) => {
    await q(`update profiles set role = 'central_admin' where id = $1`, [ID.student]);
    return (await q(`select role from profiles where id = $1`, [ID.student]))[0].role;
  });
  assert.equal(role, 'student');
});

// --- Lab admin -------------------------------------------------------------------
await test('lab admin writes in own department', async () => {
  await as('lab', async (q) => {
    await q(`insert into teachers (department_id, name, designation) values ($1, 'New', 'Lecturer')`, [DEPT.CSE]);
    const r = await q(`update courses set title = title || ' (rev)'
      where semester_id in (select id from semesters where department_id = $1) returning id`, [DEPT.CSE]);
    assert.ok(r.length > 40);
    await q(`update routines set is_published = true where department_id = $1`, [DEPT.CSE]);
    await q(`insert into notices (department_id, title) values ($1, 'Lab notice')`, [DEPT.CSE]);
  });
});

await test('lab admin cannot touch another department', async () => {
  const changed = await as('lab', async (q) => (await q(
    `update courses set title = 'x'
     where semester_id in (select id from semesters where department_id = $1) returning id`,
    [DEPT.EEE])).length);
  assert.equal(changed, 0);
  await fails('lab',
    `insert into teachers (department_id, name, designation) values ($1, 'X', 'Lecturer')`,
    [DEPT.EEE], /row-level security/);
  await fails('lab',
    `insert into notices (department_id, title) values (null, 'University-wide')`,
    [], /row-level security/);
});

await test('lab admin cannot move a row into another department', async () => {
  await fails('lab',
    `update teachers set department_id = $1 where department_id = $2`,
    [DEPT.EEE, DEPT.CSE], /row-level security/);
});

await test('lab admin cannot edit departments or sessions', async () => {
  assert.equal(await as('lab', async (q) =>
    (await q(`update departments set name = 'x' returning id`)).length), 0);
  await fails('lab', `insert into academic_sessions (name) values ('Spring 2027')`, [],
    /row-level security/);
});

await test('lab admin sees own department’s drafts and duties, not others’', async () => {
  assert.equal(await count('lab', `select count(*) n from routines`), 2);
  assert.equal(await count('lab', `select count(*) n from exam_duties`), 4);
  assert.equal(await count('lab', `select count(*) n from notices`), 5);
});

await test('lab admin cannot change roles or departments', async () => {
  await fails('lab', `update profiles set role = 'lab_admin' where id = $1`,
    [ID.student], /central admin/);
  await fails('lab', `update profiles set department_id = $1 where id = $2`,
    [DEPT.EEE, ID.student], /row-level security|central admin/);
  // Own admin row isn't writable by a lab admin at all: 0 rows, role unchanged.
  const role = await as('lab', async (q) => {
    await q(`update profiles set role = 'central_admin' where id = $1`, [ID.lab]);
    return (await q(`select role from profiles where id = $1`, [ID.lab]))[0].role;
  });
  assert.equal(role, 'lab_admin');
});

await test('lab admin can update a student’s semester in own department', async () => {
  const sem = await as('lab', async (q) => {
    await q(`update profiles set current_semester = 6 where id = $1`, [ID.student]);
    return (await q(`select current_semester from profiles where id = $1`, [ID.student]))[0];
  });
  assert.equal(sem.current_semester, 6);
});

await test('lab admin cannot assign another department’s teacher', async () => {
  await fails('lab', `
    insert into course_assignments (course_id, teacher_id, session_id)
    select c.id, t.id, '5e000000-0000-4000-8000-000000000001'
    from courses c join semesters s on s.id = c.semester_id,
         teachers t
    where s.department_id = $1 and t.department_id = $2 limit 1`,
    [DEPT.CSE, DEPT.EEE], /same department|row-level security/);
});

// --- Central admin --------------------------------------------------------------
await test('central admin manages departments and profiles', async () => {
  await as('admin', async (q) => {
    await q(`insert into departments (name, code) values ('Mathematics', 'MATH')`);
    await q(`update profiles set role = 'lab_admin', department_id = $1 where id = $2`,
      [DEPT.EEE, ID.student]);
    const r = (await q(`select role, department_id from profiles where id = $1`, [ID.student]))[0];
    assert.deepEqual([r.role, r.department_id], ['lab_admin', DEPT.EEE]);
    assert.equal((await q(`select count(*) n from profiles`))[0].n, 3);
    await q(`insert into notices (department_id, title, published_at) values (null, 'All', now())`);
  });
});

await test('central admin switches the current session', async () => {
  const cur = await as('admin', async (q) => {
    await q(`select public.set_current_session('5e000000-0000-4000-8000-000000000001')`);
    return (await q(`select name from academic_sessions where is_current`)).map((r) => r.name);
  });
  assert.deepEqual(cur, ['Spring 2026']);
  await fails('lab', `select public.set_current_session('5e000000-0000-4000-8000-000000000001')`,
    [], /central admin/);
});

await test('deactivated admin loses access', async () => {
  await db.query(`update profiles set is_active = false where id = $1`, [ID.lab]);
  try {
    assert.equal(await as('lab', async (q) =>
      (await q(`update teachers set phone = '1' where department_id = $1 returning id`, [DEPT.CSE])).length), 0);
  } finally {
    await db.query(`update profiles set is_active = true where id = $1`, [ID.lab]);
  }
});

// --- Integrity ------------------------------------------------------------------
await test('signup trigger creates a student profile and ignores a role in metadata', async () => {
  await db.query(`insert into auth.users (id, email, raw_user_meta_data)
    values ('b0000000-0000-4000-8000-000000000009', 'new@example.edu',
            jsonb_build_object('name', 'New Student', 'role', 'central_admin',
                               'department_id', $1::text))`, [DEPT.EEE]);
  const p = (await db.query(`select name, role, department_id from profiles where email = 'new@example.edu'`)).rows[0];
  assert.deepEqual([p.name, p.role, p.department_id], ['New Student', 'student', DEPT.EEE]);
});

await test('class entries need a day; exam entries need a date', async () => {
  await fails('admin', `insert into routine_entries (routine_id, course_id, exam_date, start_time, end_time)
    select 'f0000000-0000-4000-8000-000000000001', course_id, '2026-12-01', '09:00', '10:00'
    from routine_entries limit 1`, [], /day_of_week/);
});

await test('exam duties only on exam routines', async () => {
  await fails('admin', `insert into exam_duties (teacher_id, routine_entry_id)
    select t.id, e.id from teachers t, routine_entries e
    where e.routine_id = 'f0000000-0000-4000-8000-000000000001'
      and t.department_id = $1 limit 1`, [DEPT.CSE], /mid-term or final/);
});

await test('central admin cannot have a department', async () => {
  await fails('admin', `update profiles set department_id = $1 where id = $2`,
    [DEPT.CSE, ID.admin], /central_admin_has_no_department/);
});

await test('storage: lab admin uploads only into own department folder', async () => {
  await as('lab', (q) => q(`insert into storage.objects (bucket_id, name) values ('syllabus', $1)`,
    [`${DEPT.CSE}/course/file.pdf`]));
  await fails('lab', `insert into storage.objects (bucket_id, name) values ('syllabus', $1)`,
    [`${DEPT.EEE}/course/file.pdf`], /row-level security/);
  await fails('student', `insert into storage.objects (bucket_id, name) values ('syllabus', $1)`,
    [`${DEPT.CSE}/course/file.pdf`], /row-level security/);
});

// --- Department overview / delete guard ------------------------------------
await test('overview: counts and lab admins per department', async () => {
  const rows = await as('admin', (q) => q(`select * from department_overview()`));
  const byCode = Object.fromEntries(rows.map((r) => [r.code, r]));
  assert.deepEqual(rows.map((r) => r.code), ['BBA', 'CSE', 'EEE']);
  assert.equal(byCode.CSE.student_count, 1);
  assert.deepEqual(byCode.CSE.lab_admins.map((a) => a.name), ['CSE Lab Admin']);
  assert.equal(byCode.CSE.teacher_count, 10);
  assert.equal(byCode.CSE.routine_count, 2);
  assert.deepEqual(byCode.EEE.lab_admins, []);
});

await test('stats: departments, students, lab admins', async () => {
  const [s] = await as('admin', (q) => q(`select * from university_stats()`));
  assert.deepEqual(
    [s.department_count, s.student_count, s.lab_admin_count, s.departments_without_lab_admin],
    [3, 2, 1, 2]); // 2 students: seed + the signup-trigger test above
});

await test('new department gets semesters 1–8', async () => {
  const titles = await as('admin', async (q) => {
    const [d] = await q(`insert into departments (name, code) values ('Physics', 'PHY') returning id`);
    return (await q(`select title from semesters where department_id = $1 order by number`, [d.id]))
      .map((r) => r.title);
  });
  assert.equal(titles.length, 8);
  assert.equal(titles[0], '1st Year 1st Semester');
  assert.equal(titles[7], '4th Year 2nd Semester');
});

await test('department with data cannot be deleted, with the reason', async () => {
  await fails('admin', `delete from departments where code = 'CSE'`, [],
    /Can't delete CSE: it still has 2 accounts, 10 teachers, 46 courses, 2 routines, 2 notices/);
});

await test('empty department can be deleted (its semesters go too)', async () => {
  const left = await as('admin', async (q) => {
    const [d] = await q(`insert into departments (name, code) values ('Physics', 'PHY') returning id`);
    await q(`delete from departments where id = $1`, [d.id]);
    return (await q(`select count(*) n from semesters where department_id = $1`, [d.id]))[0].n;
  });
  assert.equal(Number(left), 0);
});

await test('lab admin cannot create or delete departments', async () => {
  await fails('lab', `insert into departments (name, code) values ('X', 'XX')`, [],
    /row-level security/);
  assert.equal(await as('lab', async (q) =>
    (await q(`delete from departments where code = 'BBA' returning id`)).length), 0);
});

// --- Student overview ---------------------------------------------------------
await test('student overview: week of classes with teachers, notices', async () => {
  const [{ o }] = await as('student', (q) =>
    q(`select student_overview('2026-12-06') o`));
  assert.equal(o.department_code, 'CSE');
  assert.equal(o.semester, 5);
  assert.equal(o.session, 'Fall 2026');
  assert.equal(o.classes.length, 8);
  const sunday = o.classes.filter((c) => c.day_of_week === 7);
  assert.deepEqual(sunday.map((c) => [c.start_time, c.course_code, c.teacher]), [
    ['09:00:00', 'CSE 3101', 'Dr. Tanvir Ahmed'],
    ['10:45:00', 'CSE 3103', 'Md. Rakibul Hasan'],
  ]);
  // Mid-term routine is a draft: students don't see its exams.
  assert.deepEqual(o.exams, []);
  // University-wide + own published notice; not the draft, not EEE/BBA.
  assert.deepEqual(o.notices.map((n) => n.title), [
    'Fall 2026 classes begin',
    '5th semester class routine published',
  ]);
});

await test('student overview: published exams from the given day', async () => {
  const exams = await as('student', async (q) => {
    // Publishing needs a manager: do it as superuser inside the transaction.
    await q(`reset role`);
    await q(`update routines set is_published = true
             where id = 'f0000000-0000-4000-8000-000000000002'`);
    await q(`set local role authenticated`);
    return (await q(`select student_overview('2026-12-14') o`))[0].o.exams;
  });
  assert.deepEqual(exams.map((e) => [e.exam_date, e.course_code, e.exam_type]), [
    ['2026-12-15', 'CSE 3103', 'mid_term'],
    ['2026-12-17', 'CSE 3105', 'mid_term'],
  ]);
});

await test('student overview: account without department still works', async () => {
  await db.query(`update profiles set department_id = null, current_semester = null
                  where id = $1`, [ID.student]);
  try {
    const [{ o }] = await as('student', (q) => q(`select student_overview() o`));
    assert.equal(o.department_code, null);
    assert.deepEqual(o.classes, []);
    assert.deepEqual(o.notices.map((n) => n.title), ['Fall 2026 classes begin']);
  } finally {
    await db.query(`update profiles set department_id = $1, current_semester = 5
                    where id = $2`, [DEPT.CSE, ID.student]);
  }
});

// --- Search / teacher page / published duties -----------------------------
await test('search: courses by code with or without space, or title', async () => {
  const run = async (text) => (await as('student', (q) =>
    q(`select search_catalog($1) r`, [text])))[0].r;
  let r = await run('cse 31');
  assert.ok(r.courses.length >= 6);
  assert.equal(r.courses[0].code, 'CSE 3101');
  r = await run('cse3105');
  assert.deepEqual(r.courses.map((c) => [c.code, c.department_code, c.semester_number]),
    [['CSE 3105', 'CSE', 5]]);
  r = await run('operating');
  assert.deepEqual(r.courses.map((c) => c.code), ['CSE 3101', 'CSE 3102']);
  r = await run('tanvir');
  assert.deepEqual(r.teachers.map((t) => [t.name, t.department_code]),
    [['Dr. Tanvir Ahmed', 'CSE']]);
  r = await run('electrical');
  assert.deepEqual(r.departments.map((d) => d.code), ['EEE']);
  r = await run('x');
  assert.deepEqual([r.teachers, r.courses, r.departments], [[], [], []]);
  r = await run('100%_');
  assert.deepEqual(r.courses, []);
});

await test('teacher page: courses this session, duties only when published', async () => {
  const sharminId = (await db.query(
    `select id from teachers where email = 'cse.sharmin@example.edu'`)).rows[0].id;
  const tanvirId = (await db.query(
    `select id from teachers where email = 'cse.tanvir@example.edu'`)).rows[0].id;
  const [{ o }] = await as('student', (q) =>
    q(`select teacher_overview($1) o`, [tanvirId]));
  assert.equal(o.teacher.name, 'Dr. Tanvir Ahmed');
  assert.equal(o.department_code, 'CSE');
  assert.deepEqual(o.courses.map((c) => [c.code, c.semester_number]), [['CSE 3101', 5]]);

  // Sharmin's duty is on the draft mid-term: hidden from students…
  let duties = (await as('student', (q) =>
    q(`select teacher_overview($1) o`, [sharminId])))[0].o.duties;
  assert.deepEqual(duties, []);
  assert.equal(await count('student', `select count(*) n from exam_duties`), 0);
  // …and visible once published.
  duties = await as('student', async (q) => {
    await q(`reset role`);
    await q(`update routines set is_published = true
             where id = 'f0000000-0000-4000-8000-000000000002'`);
    await q(`set local role authenticated`);
    return (await q(`select teacher_overview($1) o`, [sharminId]))[0].o.duties;
  });
  assert.deepEqual(duties.map((d) => [d.exam_date, d.room, d.course_code, d.note]),
    [['2026-12-13', 'Room 401', 'CSE 3101', 'Chief invigilator']]);
});

// --- Routine clashes (as the CSE lab admin) --------------------------------
// Seed: CSE 5th semester class routine (Fall 2026), e.g. CSE 3101 Sunday
// 09:00–10:30 in Room 301, taught by Dr. Tanvir Ahmed.
const FALL = '5e000000-0000-4000-8000-000000000002';
const CLASS_S5 = 'f0000000-0000-4000-8000-000000000001';
const MID_S5 = 'f0000000-0000-4000-8000-000000000002';

/** As the lab admin: a draft class routine for CSE 3rd semester. */
async function sem3Routine(q) {
  const [s] = await q(`select id from semesters where department_id = $1 and number = 3`, [DEPT.CSE]);
  const [r] = await q(`insert into routines (department_id, semester_id, session_id, type)
                       values ($1, $2, $3, 'class') returning id`, [DEPT.CSE, s.id, FALL]);
  const [c] = await q(`select id from courses where semester_id = $1 and code = 'CSE 2101'`, [s.id]);
  return { routine: r.id, course: c.id };
}
const courseId = async (q, code, sem = 5) => (await q(
  `select c.id from courses c join semesters s on s.id = c.semester_id
   where s.department_id = $1 and s.number = $2 and c.code = $3`, [DEPT.CSE, sem, code]))[0].id;
const entry = (q, routine, course, day, start, end, room) => q(
  `insert into routine_entries (routine_id, course_id, day_of_week, start_time, end_time, room)
   values ($1, $2, $3, $4, $5, $6) returning id`, [routine, course, day, start, end, room]);

async function clashMessage(fn) {
  try {
    await as('lab', fn);
  } catch (e) {
    return e.message;
  }
  return null;
}

await test('clash: same room, other semester', async () => {
  const msg = await clashMessage(async (q) => {
    const { routine, course } = await sem3Routine(q);
    await entry(q, routine, course, 7, '10:00', '11:00', 'room 301');
  });
  assert.equal(msg, 'room 301 is already used by CSE 3101 on Sunday 09:00–10:30.');
});

await test('clash: same semester at the same time', async () => {
  const msg = await clashMessage(async (q) =>
    entry(q, CLASS_S5, await courseId(q, 'CSE 3105'), 7, '10:00', '11:00', 'Room 999'));
  assert.equal(msg, 'This semester already has CSE 3101 on Sunday 09:00–10:30.');
});

await test('clash: same teacher in two classes', async () => {
  const msg = await clashMessage(async (q) => {
    const { routine, course } = await sem3Routine(q);
    await q(`insert into course_assignments (course_id, teacher_id, session_id)
             select $1, id, $2 from teachers where email = 'cse.tanvir@example.edu'`, [course, FALL]);
    await entry(q, routine, course, 7, '10:00', '11:00', 'Room 999');
  });
  assert.equal(msg, 'Dr. Tanvir Ahmed already teaches CSE 3101 on Sunday 09:00–10:30.');
});

await test('clash: assigning a teacher who is busy then', async () => {
  const msg = await clashMessage(async (q) => {
    const { routine, course } = await sem3Routine(q);
    await entry(q, routine, course, 7, '09:30', '10:00', 'Room 999');
    await q(`insert into course_assignments (course_id, teacher_id, session_id)
             select $1, id, $2 from teachers where email = 'cse.tanvir@example.edu'`, [course, FALL]);
  });
  assert.equal(msg,
    'Dr. Tanvir Ahmed already teaches CSE 3101 on Sunday 09:00–10:30 (same time as CSE 2101).');
});

await test('no clash: back-to-back, other day, or editing itself', async () => {
  const msg = await clashMessage(async (q) => {
    const { routine, course } = await sem3Routine(q);
    await entry(q, routine, course, 7, '10:30', '10:45', 'Room 301'); // touches, no overlap
    await entry(q, routine, course, 5, '09:00', '10:30', 'Room 301'); // Friday
    await q(`update routine_entries set room = room where routine_id = $1`, [CLASS_S5]);
  });
  assert.equal(msg, null);
});

await test('exams: no past dates; same semester same date clashes', async () => {
  const past = await clashMessage(async (q) => q(
    `insert into routine_entries (routine_id, course_id, exam_date, start_time, end_time, room)
     values ($1, $2, '2020-01-05', '10:00', '11:30', 'Room 401')`,
    [MID_S5, await courseId(q, 'CSE 3107')]));
  assert.equal(past, 'The exam date 05 Jan 2020 has already passed.');

  const same = await clashMessage(async (q) => q(
    `insert into routine_entries (routine_id, course_id, exam_date, start_time, end_time, room)
     values ($1, $2, '2026-12-13', '11:00', '12:00', 'Room 999')`,
    [MID_S5, await courseId(q, 'CSE 3107')]));
  assert.equal(same, 'This semester already has CSE 3101 on Sun 13 Dec 10:00–11:30.');
});

await test('lab admin cannot write another department\'s courses or routines', async () => {
  await fails('lab', `insert into courses (semester_id, code, title, credit)
    select id, 'EEE 9999', 'X', 3 from semesters where department_id = $1 and number = 1`,
    [DEPT.EEE], /row-level security/);
  await fails('lab', `insert into routines (department_id, semester_id, session_id, type)
    select department_id, id, $2, 'class' from semesters where department_id = $1 and number = 1`,
    [DEPT.EEE, FALL], /row-level security/);
  // A CSE routine can't point at an EEE semester either (composite FK).
  await fails('lab', `insert into routines (department_id, semester_id, session_id, type)
    select $1, id, $3, 'class' from semesters where department_id = $2 and number = 1`,
    [DEPT.CSE, DEPT.EEE, FALL], /foreign key|violates/);
  // Sessions are the central admin's: updates touch nothing.
  assert.equal(await as('lab', async (q) =>
    (await q(`update academic_sessions set name = 'X' returning id`)).length), 0);
});

await test('lab admin: full CRUD on own courses, syllabus, teachers, assignments, routines', async () => {
  await as('lab', async (q) => {
    const [sem] = await q(`select id from semesters where department_id = $1 and number = 7`, [DEPT.CSE]);
    const [c] = await q(`insert into courses (semester_id, code, title, credit, type)
                         values ($1, 'CSE 4199', 'Special Topic', 3, 'theory') returning id`, [sem.id]);
    await q(`update courses set title = 'Special Topics' where id = $1`, [c.id]);
    await q(`insert into syllabus (course_id, content) values ($1, '# Unit 1')`, [c.id]);
    await q(`update syllabus set pdf_path = $2 where course_id = $1`, [c.id, `${DEPT.CSE}/${c.id}/s.pdf`]);
    const [t] = await q(`insert into teachers (department_id, name, designation)
                         values ($1, 'New Teacher', 'Lecturer') returning id`, [DEPT.CSE]);
    await q(`update teachers set phone = '+880' where id = $1`, [t.id]);
    await q(`insert into course_assignments (course_id, teacher_id, session_id) values ($1, $2, $3)`,
      [c.id, t.id, FALL]);
    const [r] = await q(`insert into routines (department_id, semester_id, session_id, type)
                         values ($1, $2, $3, 'final') returning id`, [DEPT.CSE, sem.id, FALL]);
    const [e] = await q(`insert into routine_entries (routine_id, course_id, exam_date, start_time, end_time, room)
                         values ($1, $2, '2027-06-01', '10:00', '13:00', 'Hall 1') returning id`, [r.id, c.id]);
    await q(`update routine_entries set room = 'Hall 2' where id = $1`, [e.id]);
    await q(`update routines set is_published = true where id = $1`, [r.id]);
    await q(`insert into storage.objects (bucket_id, name) values ('syllabus', $1)`, [`${DEPT.CSE}/${c.id}/s.pdf`]);
    await q(`delete from routine_entries where id = $1`, [e.id]);
    await q(`delete from course_assignments where course_id = $1`, [c.id]);
    await q(`delete from teachers where id = $1`, [t.id]);
    const gone = await q(`delete from courses where id = $1 returning id`, [c.id]);
    assert.equal(gone.length, 1);
  });
});

await test('student can write none of the routine tables', async () => {
  for (const stmt of [
    `insert into routines (department_id, semester_id, session_id, type)
       select department_id, id, '${FALL}', 'final' from semesters where department_id = '${DEPT.CSE}' and number = 7`,
    `insert into routine_entries (routine_id, course_id, day_of_week, start_time, end_time)
       select '${CLASS_S5}', id, 5, '09:00', '10:00' from courses where code = 'CSE 3101' limit 1`,
    `insert into course_assignments (course_id, teacher_id, session_id)
       select c.id, t.id, '${FALL}' from courses c, teachers t where c.code = 'CSE 3103' and t.email = 'cse.sadia@example.edu' limit 1`,
    `insert into syllabus (course_id, content) select id, 'x' from courses where code = 'CSE 3103' limit 1`,
  ]) {
    await fails('student', stmt, [], /row-level security/);
  }
  for (const stmt of [
    `update routines set is_published = false`,
    `delete from routine_entries`,
    `update courses set credit = 1`,
  ]) {
    assert.equal(await as('student', async (q) => (await q(`${stmt} returning 1`)).length), 0, stmt);
  }
});

// --- Global search / course page --------------------------------------------
const search = async (who, text, limit = 20) => (await as(who, (q) =>
  q(`select search_catalog($1, $2) r`, [text, limit])))[0].r;

await test('search: code with space, without, or with a hyphen', async () => {
  for (const text of ['CSE 3101', 'cse3101', 'cse-3101', ' Cse - 3101 ']) {
    const r = await search('student', text);
    assert.equal(r.courses[0].code, 'CSE 3101', text);
    assert.equal(r.courses[0].department_code, 'CSE');
    assert.equal(r.courses[0].semester_number, 5);
  }
  const title = await search('student', 'operating sys');
  assert.deepEqual(title.courses.map((c) => c.code), ['CSE 3101', 'CSE 3102']);
});

await test('search: exact code > code prefix > title prefix > anywhere', async () => {
  const codes = await as('lab', async (q) => {
    const [sem] = await q(`select id from semesters where department_id = $1 and number = 7`, [DEPT.CSE]);
    for (const [code, title] of [['CSE 31', 'Exact'], ['ZZZ 1', 'cse 31 at the start'],
                                 ['ZZZ 2', 'about cse 31']]) {
      await q(`insert into courses (semester_id, code, title, credit) values ($1, $2, $3, 3)`,
        [sem.id, code, title]);
    }
    return (await q(`select search_catalog('cse 31', 20) r`))[0].r.courses.map((c) => c.code);
  });
  assert.equal(codes[0], 'CSE 31');
  assert.deepEqual(codes.slice(1, 7), ['CSE 3101', 'CSE 3102', 'CSE 3103', 'CSE 3104', 'CSE 3105', 'CSE 3107']);
  assert.deepEqual(codes.slice(-2), ['ZZZ 1', 'ZZZ 2']);
});

await test('search: results capped at 20, no profile data', async () => {
  const r = await search('student', 'cse', 1000);
  assert.equal(r.courses.length, 20);
  const text = JSON.stringify(r);
  assert.ok(!text.includes('student.cse@example.edu'));
  assert.ok(!text.includes('+8801'));
});

await test('course page: drafts only for the department\'s managers', async () => {
  const id = (await db.query(`select c.id from courses c join semesters s on s.id = c.semester_id
    where s.department_id = $1 and c.code = 'CSE 3101'`, [DEPT.CSE])).rows[0].id;
  const [{ o: stu }] = await as('student', (q) => q(`select course_overview($1) o`, [id]));
  assert.equal(stu.course.code, 'CSE 3101');
  assert.equal(stu.department.code, 'CSE');
  assert.equal(stu.semester_number, 5);
  assert.equal(stu.can_manage, false);
  assert.deepEqual(stu.teachers.map((t) => t.name), ['Dr. Tanvir Ahmed']);
  assert.deepEqual(stu.classes.map((c) => [c.day_of_week, c.start_time, c.draft]),
    [[3, '09:00:00', false], [7, '09:00:00', false]]);
  assert.deepEqual(stu.exams, []); // the mid-term routine is a draft
  assert.match(stu.syllabus.content, /Process management/);

  const [{ o: lab }] = await as('lab', (q) => q(`select course_overview($1) o`, [id]));
  assert.equal(lab.can_manage, true);
  assert.deepEqual(lab.exams.map((e) => [e.exam_date, e.exam_type, e.draft]),
    [['2026-12-13', 'mid_term', true]]);
  assert.equal(JSON.stringify(stu).includes('@example.edu'), false);
});

await test('teacher page: weekly classes from published routines', async () => {
  const tanvir = (await db.query(`select id from teachers where email = 'cse.tanvir@example.edu'`)).rows[0].id;
  const [{ o }] = await as('student', (q) => q(`select teacher_overview($1) o`, [tanvir]));
  assert.deepEqual(o.classes.map((c) => [c.day_of_week, c.course_code, c.room]),
    [[3, 'CSE 3101', 'Room 301'], [7, 'CSE 3101', 'Room 301']]);
});

await test('anon can call none of the read RPCs', async () => {
  for (const call of [`search_catalog('cse')`, `course_overview(gen_random_uuid())`,
                      `teacher_overview(gen_random_uuid())`, `student_overview()`,
                      `department_overview()`, `university_stats()`]) {
    await fails('anon', `select ${call}`, [], /permission denied/);
  }
});

console.log(`\n${passed} passed${process.exitCode ? ', some FAILED' : ''}`);
