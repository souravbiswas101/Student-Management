const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const path = require('node:path');
const { openDb, openTurso, seedDepartments } = require('../src/db');
const { createApp } = require('../src/app');
const { fakeFirebase } = require('./fake-firebase');

const firebase = fakeFirebase();

let server;
let base;
let fakeTurso;
let db;

/** TEST_TURSO=1 runs every test against the Turso adapter (fake server). */
async function openTestDb() {
  if (!process.env.TEST_TURSO) return openDb(':memory:');
  fakeTurso = spawn(process.execPath, [path.join(__dirname, 'fake-turso.js')], { stdio: ['ignore', 'pipe', 'inherit'] });
  const url = await new Promise((resolve) => {
    fakeTurso.stdout.on('data', (d) => {
      const m = /READY (\S+)/.exec(String(d));
      if (m) resolve(m[1]);
    });
  });
  return openTurso(url, 'test-token');
}

before(async () => {
  db = await openTestDb();
  seedDepartments(db);
  const app = createApp(db, { firebase });
  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', resolve);
  });
  base = `http://127.0.0.1:${server.address().port}/api`;
});

after(() => {
  server.close();
  fakeTurso?.kill();
});

async function call(method, path, { token, body, dept } = {}) {
  const res = await fetch(base + path, {
    method,
    headers: {
      'content-type': 'application/json',
      ...(token ? { authorization: `Bearer ${token}` } : {}),
      ...(dept ? { 'x-department-id': String(dept) } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}

/**
 * What the app does to log in: Firebase sign-in, then POST /auth/session
 * with the chosen role / department. Returns { status, body: { user, token } }.
 */
async function login({ email, password, role, departmentId }) {
  const fb = firebase.signIn(email, password);
  if (fb.error) return { status: fb.error === 'user-disabled' ? 403 : 401, body: { error: fb.error } };
  const r = await call('POST', '/auth/session', { token: fb.token, body: { role, departmentId } });
  return { status: r.status, body: { ...r.body, token: fb.token } };
}

const state = {};

test('psychology syllabus is seeded and needs a first admin', async () => {
  const r = await call('GET', '/auth/status');
  assert.equal(r.status, 200);
  assert.equal(r.body.needsSetup, true);
  const psy = r.body.departments.find((d) => d.code === 'PSY');
  assert.ok(psy);
  state.deptId = psy.id;
});

test('setup creates the first admin once', async () => {
  const r = await call('POST', '/auth/setup', {
    body: { name: 'Admin', email: 'admin@psy.edu', password: 'secret1', departmentCode: 'PSY' },
  });
  assert.equal(r.status, 201);
  assert.equal(r.body.user.role, 'admin');
  assert.equal(r.body.user.isSuper, true);
  assert.equal(firebase.users.size, 1);
  state.admin = (await login({ email: 'admin@psy.edu', password: 'secret1' })).body.token;
  assert.ok(state.admin);

  const again = await call('POST', '/auth/setup', {
    body: { name: 'X', email: 'x@psy.edu', password: 'secret1', departmentCode: 'PSY' },
  });
  assert.equal(again.status, 409);
});

test('api needs a valid Firebase token', async () => {
  assert.equal((await call('GET', '/courses')).status, 401);
  assert.equal((await call('GET', '/courses', { token: 'nope' })).status, 401);
  const r = await call('GET', '/courses', { token: state.admin });
  assert.equal(r.status, 200);
  assert.equal(r.body.length, 51);
  assert.ok(r.body.some((c) => c.code === 'PSY 102' && c.title === 'Introduction to Psychology I'));
});

test('admin adds teachers; teacher can log in with role check', async () => {
  for (const [name, email] of [['Dr. Rahima Khatun', 'rahima@psy.edu'], ['Kamal Hossain', 'kamal@psy.edu']]) {
    const r = await call('POST', '/teachers', {
      token: state.admin,
      body: { name, email, designation: 'Lecturer', password: 'teach123' },
    });
    assert.equal(r.status, 201, JSON.stringify(r.body));
    assert.equal(r.body.department, 'Department of Psychology');
  }
  const wrongRole = await login({ email: 'rahima@psy.edu', password: 'teach123', role: 'admin' });
  assert.equal(wrongRole.status, 403);
  const ok = await login({ email: 'rahima@psy.edu', password: 'teach123', role: 'teacher' });
  assert.equal(ok.status, 200);
  assert.equal(ok.body.user.role, 'teacher');
  state.teacher = ok.body.token;
  state.teacherId = ok.body.user.teacherId;
});

test('student registers and is read-only', async () => {
  const r = await call('POST', '/auth/register', {
    body: { name: 'Student', email: 'stu@psy.edu', password: 'study12', departmentId: state.deptId },
  });
  assert.equal(r.status, 201);
  assert.equal(r.body.user.role, 'student');
  state.student = (await login({ email: 'stu@psy.edu', password: 'study12' })).body.token;

  assert.equal((await call('GET', '/schedules', { token: state.student })).status, 200);
  const write = await call('POST', '/courses', {
    token: state.student,
    body: { code: 'PSY 999', title: 'X', credit: 3, semester: 1 },
  });
  assert.equal(write.status, 403);
  assert.equal((await call('GET', '/users', { token: state.student })).status, 403);
});

test('teacher cannot change the routine', async () => {
  const r = await call('POST', '/schedules', {
    token: state.teacher,
    body: { courseCode: 'PSY 102', teacherId: state.teacherId, day: 'sunday', startMinutes: 540, endMinutes: 600, room: '301' },
  });
  assert.equal(r.status, 403);
});

test('admin adds a class; clashes are blocked', async () => {
  const add = await call('POST', '/schedules', {
    token: state.admin,
    body: { courseCode: 'psy-102', teacherId: state.teacherId, day: 'sunday', startMinutes: 540, endMinutes: 630, room: 'Room 301' },
  });
  assert.equal(add.status, 201, JSON.stringify(add.body));
  assert.equal(add.body.courseCode, 'PSY 102');
  state.classId = add.body.id;

  const sameRoom = await call('POST', '/schedules', {
    token: state.admin,
    body: { courseCode: 'PSY 112', teacher: 'kamal@psy.edu', day: 'sun', start: '10:00', end: '11:00', room: 'room 301' },
  });
  assert.equal(sameRoom.status, 409);
  assert.match(sameRoom.body.error, /already booked/);

  const edit = await call('PUT', `/schedules/${state.classId}`, {
    token: state.admin,
    body: { courseCode: 'PSY 102', teacherId: state.teacherId, day: 'sunday', start: '9:00', end: '10:00', room: 'Room 302' },
  });
  assert.equal(edit.status, 200);
  assert.equal(edit.body.room, 'Room 302');
});

test('routine upload is all-or-nothing and supports replace', async () => {
  const badCsv = [
    'course,teacher,day,start,end,room',
    'PSY 112,kamal@psy.edu,Mon,9:00 AM,10:00 AM,Room 101',
    'PSY 999,kamal@psy.edu,Mon,11:00,12:00,Room 101',
  ].join('\n');
  const bad = await call('POST', '/schedules/upload', { token: state.admin, body: { csv: badCsv } });
  assert.equal(bad.status, 400);
  assert.match(bad.body.error, /Row 3/);
  assert.equal((await call('GET', '/schedules', { token: state.admin })).body.length, 1);

  const goodCsv = [
    'Course Code,Teacher,Day,Start Time,End Time,Room',
    'PSY 112,Kamal Hossain,Mon,9:00 AM,10:00 AM,Room 101',
    '"PSY 120","rahima@psy.edu",tuesday,13:00,14:30,"Lab, 2"',
  ].join('\r\n');
  const ok = await call('POST', '/schedules/upload', {
    token: state.admin,
    body: { csv: goodCsv, mode: 'replace' },
  });
  assert.equal(ok.status, 200, JSON.stringify(ok.body));
  assert.equal(ok.body.added, 2);
  const list = (await call('GET', '/schedules', { token: state.student })).body;
  assert.equal(list.length, 2);
  assert.deepEqual(list.map((s) => s.day), ['monday', 'tuesday']);
  assert.equal(list[1].room, 'Lab, 2');
});

test('exams: admin adds mid and final; search by course code shows them', async () => {
  for (const type of ['mid', 'final']) {
    const r = await call('POST', '/exams', {
      token: state.admin,
      body: { courseCode: 'PSY 112', type, date: type === 'mid' ? '2026-12-10' : '2027-02-01', start: '10:00', end: '12:00', room: 'Hall 1' },
    });
    assert.equal(r.status, 201, JSON.stringify(r.body));
  }
  const badType = await call('POST', '/exams', {
    token: state.admin,
    body: { courseCode: 'PSY 112', type: 'quiz', date: '2026-12-10', start: '10:00', end: '11:00' },
  });
  assert.equal(badType.status, 400);

  const s = await call('GET', '/search?q=psy112', { token: state.student });
  assert.equal(s.status, 200);
  assert.equal(s.body.courses.length, 1);
  assert.deepEqual(s.body.courses[0].exams.map((e) => e.type), ['mid', 'final']);
  assert.equal(s.body.courses[0].classes.length, 1);
});

test('search by teacher name returns their full routine', async () => {
  const s = await call('GET', '/search?q=kamal', { token: state.teacher });
  assert.equal(s.body.teachers.length, 1);
  assert.equal(s.body.teachers[0].classes.length, 1);
  assert.equal(s.body.teachers[0].classes[0].courseCode, 'PSY 112');
});

test('admin turning access off invalidates the teacher token at once', async () => {
  const users = (await call('GET', '/users', { token: state.admin })).body;
  const acc = users.find((u) => u.email === 'rahima@psy.edu');
  const off = await call('PATCH', `/users/${acc.id}`, { token: state.admin, body: { isActive: false } });
  assert.equal(off.status, 200);
  assert.equal((await call('GET', '/courses', { token: state.teacher })).status, 401);
  const again = await login({ email: 'rahima@psy.edu', password: 'teach123' });
  assert.equal(again.status, 403);
});

test('admin resetting a password ends the old session', async () => {
  const users = (await call('GET', '/users', { token: state.admin })).body;
  const acc = users.find((u) => u.email === 'stu@psy.edu');
  const old = state.student;
  const r = await call('PATCH', `/users/${acc.id}`, { token: state.admin, body: { password: 'newpass1' } });
  assert.equal(r.status, 200);
  assert.equal((await call('GET', '/courses', { token: old })).status, 401);
  assert.equal((await login({ email: 'stu@psy.edu', password: 'study12' })).status, 401);
  const fresh = await login({ email: 'stu@psy.edu', password: 'newpass1' });
  assert.equal(fresh.status, 200);
  state.student = fresh.body.token;
});

test('an account made before Firebase moves over with its old password', async () => {
  const bcrypt = require('bcryptjs');
  db.prepare(
    `INSERT INTO users (id, department_id, name, email, password_hash, role)
     VALUES ('usr_old', ?, 'Old Student', 'old@psy.edu', ?, 'student')`,
  ).run(state.deptId, bcrypt.hashSync('oldpass1', 4));
  assert.equal((await login({ email: 'old@psy.edu', password: 'oldpass1' })).status, 401);
  const wrong = await call('POST', '/auth/migrate', { body: { email: 'old@psy.edu', password: 'nope123' } });
  assert.equal(wrong.status, 401);
  const ok = await call('POST', '/auth/migrate', { body: { email: 'old@psy.edu', password: 'oldpass1' } });
  assert.equal(ok.status, 200);
  const r = await login({ email: 'old@psy.edu', password: 'oldpass1', role: 'student' });
  assert.equal(r.status, 200);
  assert.equal(r.body.user.email, 'old@psy.edu');
  // Only once.
  assert.equal((await call('POST', '/auth/migrate', { body: { email: 'old@psy.edu', password: 'oldpass1' } })).status, 401);
});

test('a Firebase login without an EduTrack account is refused', async () => {
  await firebase.createUser({ email: 'stranger@x.com', password: 'secret1' });
  const r = await login({ email: 'stranger@x.com', password: 'secret1' });
  assert.equal(r.status, 401);
});

test('deleting a course removes its classes and exams', async () => {
  const del = await call('DELETE', `/courses/${encodeURIComponent('PSY 112')}`, { token: state.admin });
  assert.equal(del.status, 204);
  const list = (await call('GET', '/schedules', { token: state.admin })).body;
  assert.ok(list.every((s) => s.courseCode !== 'PSY 112'));
  assert.equal((await call('GET', '/exams', { token: state.admin })).body.length, 0);
});

test('last admin cannot be disabled', async () => {
  const users = (await call('GET', '/users', { token: state.admin })).body;
  const me = users.find((u) => u.role === 'admin');
  const r = await call('PATCH', `/users/${me.id}`, { token: state.admin, body: { isActive: false } });
  assert.equal(r.status, 400);
});

// ---------- Departments, main admin, file import ----------

test('main admin adds departments one by one and from a file', async () => {
  const add = await call('POST', '/departments', {
    token: state.admin, body: { code: 'cse', name: 'Department of CSE', faculty: 'Faculty of Engineering' },
  });
  assert.equal(add.status, 201);
  assert.equal(add.body.code, 'CSE');
  state.cse = add.body.id;

  const dup = await call('POST', '/departments', { token: state.admin, body: { code: 'CSE', name: 'X' } });
  assert.equal(dup.status, 409);

  const up = await call('POST', '/departments/upload', {
    token: state.admin,
    body: { csv: 'code,name,faculty\nPHY,Department of Physics,Faculty of Science\nCSE,Computer Science & Engineering,Faculty of Engineering\n' },
  });
  assert.equal(up.status, 200);
  assert.deepEqual(up.body, { added: 1, updated: 1 });

  const list = (await call('GET', '/departments', { token: state.admin })).body;
  assert.equal(list.length, 3);
  assert.equal(list.find((d) => d.code === 'PSY').courses > 40, true);

  const status = (await call('GET', '/auth/status')).body;
  assert.equal(status.needsSetup, false);
  assert.equal(status.departments.find((d) => d.code === 'CSE').hasAdmin, false);
});

test('only the main admin manages departments; setup is closed', async () => {
  assert.equal((await call('GET', '/departments', { token: state.student })).status, 403);
  const setup = await call('POST', '/auth/setup', {
    body: { name: 'Y', email: 'y@cse.edu', password: 'secret1', departmentCode: 'CSE' },
  });
  assert.equal(setup.status, 409);
});

test('department admin works only in their department', async () => {
  const add = await call('POST', `/departments/${state.cse}/admins`, {
    token: state.admin, body: { name: 'CSE Admin', email: 'admin@cse.edu', password: 'secret1' },
  });
  assert.equal(add.status, 201);

  const wrong = await login({ email: 'admin@cse.edu', password: 'secret1', role: 'admin', departmentId: state.deptId });
  assert.equal(wrong.status, 403);
  assert.match(wrong.body.error, /Computer Science/);

  const ok = await login({ email: 'admin@cse.edu', password: 'secret1', role: 'admin', departmentId: state.cse });
  assert.equal(ok.status, 200);
  assert.equal(ok.body.user.isSuper, false);
  state.cseAdmin = ok.body.token;

  // Their syllabus is empty — PSY data is not visible.
  assert.equal((await call('GET', '/courses', { token: state.cseAdmin })).body.length, 0);
  // The header is ignored for non-main admins.
  assert.equal((await call('GET', '/courses', { token: state.cseAdmin, dept: state.deptId })).body.length, 0);
  assert.equal((await call('GET', '/departments', { token: state.cseAdmin })).status, 403);

  // Main admin can't be changed by a department admin.
  const users = (await call('GET', '/users', { token: state.admin })).body;
  const main = users.find((u) => u.isSuper);
  const psyAdmin2 = await call('POST', '/users', {
    token: state.admin, body: { name: 'PSY 2', email: 'admin2@psy.edu', password: 'secret1' },
  });
  assert.equal(psyAdmin2.status, 201);
  const t2 = (await login({ email: 'admin2@psy.edu', password: 'secret1' })).body.token;
  const kick = await call('PATCH', `/users/${main.id}`, { token: t2, body: { isActive: false } });
  assert.equal(kick.status, 400);
});

test('main admin opens another department with X-Department-Id', async () => {
  const add = await call('POST', '/courses', {
    token: state.admin,
    dept: state.cse,
    body: { code: 'CSE 101', title: 'Structured Programming', credit: 3, semester: 1 },
  });
  assert.equal(add.status, 201);
  assert.equal((await call('GET', '/courses', { token: state.cseAdmin })).body.length, 1);
  // Own department unchanged.
  const psy = (await call('GET', '/courses', { token: state.admin })).body;
  assert.ok(psy.every((c) => c.code !== 'CSE 101'));
});

test('department with accounts cannot be deleted; empty one can', async () => {
  assert.equal((await call('DELETE', `/departments/${state.cse}`, { token: state.admin })).status, 400);
  const phy = (await call('GET', '/departments', { token: state.admin })).body.find((d) => d.code === 'PHY');
  assert.equal((await call('DELETE', `/departments/${phy.id}`, { token: state.admin })).status, 204);
});

test('import/convert reads text, CSV with other headers and grids', async () => {
  const b64 = (s) => Buffer.from(s).toString('base64');
  const txt = await call('POST', '/import/convert', {
    token: state.admin,
    body: {
      kind: 'syllabus',
      fileName: 'syllabus.txt',
      data: b64('1st Year - 1st Semester\n  PSY 102  Introduction to Psychology I   Marks 100  Credit 3\n2nd Year 1st Semester\nPSY 210 | Basic Psychometrics | 100 | 3\n'),
    },
  });
  assert.equal(txt.status, 200, txt.body.error);
  assert.equal(txt.body.rows, 2);
  assert.match(txt.body.csv, /PSY 102,Introduction to Psychology I,3,1,100/);
  assert.match(txt.body.csv, /PSY 210,Basic Psychometrics,3,3,100/);

  const csv = await call('POST', '/import/convert', {
    token: state.admin,
    body: { kind: 'routine', fileName: 'r.csv', data: b64('Course Code;Course Teacher;Day;Time;Room No\nPSY 102;Kamal Hossain;Sunday;9.00-10.30 AM;301\n') },
  });
  assert.equal(csv.status, 200, csv.body.error);
  assert.match(csv.body.csv, /PSY 102,kamal@psy\.edu,Sun,9:00 AM,10:30 AM,301/);

  const grid = await call('POST', '/import/convert', {
    token: state.admin,
    body: { kind: 'routine', fileName: 'grid.txt', data: b64('Day\t9:00-10:30\t11:00-12:30\nMonday\tPSY 102 (RK) R-301\t\n') },
  });
  assert.equal(grid.status, 200, grid.body.error);
  assert.match(grid.body.csv, /PSY 102,rahima@psy\.edu,Mon,9:00,10:30,Room 301/);

  const pic = await call('POST', '/import/convert', {
    token: state.admin, body: { kind: 'routine', fileName: 'photo.png', data: b64('\x89PNG....') },
  });
  assert.equal(pic.status, 400);
  assert.equal((await call('POST', '/import/convert', { token: state.student, body: { kind: 'routine', fileName: 'a.csv', data: b64('x') } })).status, 403);
});

test('exam routine: convert any file, then upload (add, update, default type)', async () => {
  const b64 = (x) => Buffer.from(x).toString('base64');
  const conv = await call('POST', '/import/convert', {
    token: state.admin,
    body: {
      kind: 'exams',
      fileName: 'final.txt',
      data: b64('Final Examination 2026\nTime: 10:00 AM - 1:00 PM\nTuesday, 15 Dec 2026  PSY 102  Introduction to Psychology I  Room 301\n17/12/2026 PSY 120 Human Physiology Hall 2\n'),
    },
  });
  assert.equal(conv.status, 200, conv.body.error);
  assert.match(conv.body.csv, /PSY 102,final,2026-12-15,10:00 AM,1:00 PM,Room 301/);
  assert.match(conv.body.csv, /PSY 120,final,2026-12-17,10:00 AM,1:00 PM,Hall 2/);

  const up = await call('POST', '/exams/upload', { token: state.admin, body: { csv: conv.body.csv } });
  assert.equal(up.status, 200, up.body.error);
  assert.deepEqual(up.body, { added: 2, updated: 0 });

  // Same course + type again → updated, not doubled. Missing type → defaultType.
  const again = await call('POST', '/exams/upload', {
    token: state.admin,
    body: { csv: 'course,date,time,room\nPSY 102,16/12/2026,2:00-5:00,Room 305\nPSY 120,20 Dec 2026,10:00-11:00,\n', defaultType: 'mid' },
  });
  assert.deepEqual(again.body, { added: 2, updated: 0 });
  const fix = await call('POST', '/exams/upload', {
    token: state.admin,
    body: { csv: 'course,type,date,start,end\nPSY 102,Final Exam,18-12-2026,10:00,1:00 PM\n' },
  });
  assert.deepEqual(fix.body, { added: 0, updated: 1 });
  const all = (await call('GET', '/exams', { token: state.admin })).body;
  assert.equal(all.length, 4);
  assert.equal(all.find((e) => e.courseCode === 'PSY 102' && e.type === 'final').date, '2026-12-18');

  // Bad row → nothing saved.
  const bad = await call('POST', '/exams/upload', {
    token: state.admin, body: { csv: 'course,type,date,start,end\nPSY 999,mid,2026-12-01,10:00,11:00\n' },
  });
  assert.equal(bad.status, 400);
  assert.equal((await call('POST', '/exams/upload', { token: state.student, body: { csv: 'x' } })).status, 403);

  // Replace: old mid exams go, finals stay.
  const rep = await call('POST', '/exams/upload', {
    token: state.admin, body: { csv: 'course,type,date,start,end\nPSY 150,mid,2027-01-05,10:00,11:00\n', mode: 'replace' },
  });
  assert.equal(rep.status, 200);
  const after = (await call('GET', '/exams', { token: state.admin })).body;
  assert.deepEqual(after.filter((e) => e.type === 'mid').map((e) => e.courseCode), ['PSY 150']);
  assert.equal(after.filter((e) => e.type === 'final').length, 2);
});

test('deleting a teacher removes the Firebase login; a leftover login is taken over', async () => {
  const add = await call('POST', '/teachers', {
    token: state.admin, body: { name: 'Temp Teacher', email: 'temp@psy.edu', password: 'temp123' },
  });
  assert.equal(add.status, 201);
  assert.ok(await firebase.findUidByEmail('temp@psy.edu'));
  assert.equal((await call('DELETE', `/teachers/${add.body.id}`, { token: state.admin })).status, 204);
  assert.equal(await firebase.findUidByEmail('temp@psy.edu'), null);

  // stranger@x.com exists only in Firebase: the admin's password wins.
  const t = await call('POST', '/teachers', {
    token: state.admin, body: { name: 'Stranger', email: 'stranger@x.com', password: 'admin99' },
  });
  assert.equal(t.status, 201, JSON.stringify(t.body));
  assert.equal((await login({ email: 'stranger@x.com', password: 'secret1' })).status, 401);
  assert.equal((await login({ email: 'stranger@x.com', password: 'admin99', role: 'teacher' })).status, 200);
});
