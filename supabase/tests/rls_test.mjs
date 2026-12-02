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

const db = new PGlite({ extensions: { pgcrypto } });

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

console.log(`\n${passed} passed${process.exitCode ? ', some FAILED' : ''}`);
