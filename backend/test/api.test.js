const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const path = require('node:path');
const { openTestDb, initDb, seedDepartments, getMeta, SCHEMA_VERSION } = require('../src/db');
const { databaseConfig } = require('../src/bootstrap');
const { toPgParams } = require('../src/postgres');
const { parseDate, dhakaYear } = require('../src/model');
const { createApp } = require('../src/app');
const { fakeFirebase } = require('./fake-firebase');

const firebase = fakeFirebase();

let server;
let base;
let db;

before(async () => {
  // A real Postgres (PGlite) in memory: same SQL as Supabase.
  db = openTestDb();
  seedDepartments(db);
  const app = createApp(db, { firebase });
  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', resolve);
  });
  base = `http://127.0.0.1:${server.address().port}/api`;
});

after(() => {
  server.close();
  db.close();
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
    body: { name: 'Owner', email: 'owner@uni.edu', password: 'owner12', departmentCode: 'PSY' },
  });
  assert.equal(r.status, 201);
  assert.equal(r.body.user.role, 'admin');
  assert.equal(r.body.user.isSuper, true);
  // The main admin belongs to no department.
  assert.equal(r.body.user.departmentId, null);
  assert.equal(firebase.users.size, 1);
  state.super = (await login({ email: 'owner@uni.edu', password: 'owner12' })).body.token;
  assert.ok(state.super);

  const again = await call('POST', '/auth/setup', {
    body: { name: 'X', email: 'x@psy.edu', password: 'secret1', departmentCode: 'PSY' },
  });
  assert.equal(again.status, 409);
});

test('main admin makes the Psychology department admin', async () => {
  const r = await call('POST', `/departments/${state.deptId}/admins`, {
    token: state.super,
    body: { name: 'Admin', email: 'admin@psy.edu', password: 'secret1' },
  });
  assert.equal(r.status, 201, JSON.stringify(r.body));
  assert.equal(r.body.isApproved, true);
  state.admin = (await login({ email: 'admin@psy.edu', password: 'secret1' })).body.token;
  assert.ok(state.admin);
});

test('the main admin never works inside a department', async () => {
  for (const [method, path] of [
    ['GET', '/courses'],
    ['POST', '/courses'],
    ['GET', '/teachers'],
    ['GET', '/schedules'],
    ['GET', '/users'],
    ['GET', '/explore/search?q=psy'],
    ['POST', '/admin/erase'],
  ]) {
    // Also with the old "open a department" header.
    const r = await call(method, path, {
      token: state.super,
      dept: state.deptId,
      body: method === 'GET' ? undefined : {},
    });
    assert.equal(r.status, 403, `${method} ${path}`);
    assert.match(r.body.error, /departments and accounts only/);
  }
  const convert = await call('POST', '/import/convert', {
    token: state.super,
    body: { kind: 'syllabus', fileName: 'x.txt', data: Buffer.from('x').toString('base64') },
  });
  assert.equal(convert.status, 403);
  assert.equal((await call('GET', '/departments', { token: state.super })).status, 200);
  assert.equal((await call('GET', '/accounts', { token: state.super })).status, 200);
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
  assert.equal(r.body.user.isApproved, false);
  state.student = (await login({ email: 'stu@psy.edu', password: 'study12' })).body.token;

  // Waiting for the main admin: logged in, but no data yet.
  const waiting = await call('GET', '/schedules', { token: state.student });
  assert.equal(waiting.status, 403);
  assert.match(waiting.body.error, /waiting for approval/);
  const me = await call('GET', '/auth/me', { token: state.student });
  assert.equal(me.body.isApproved, false);

  const pending = await call('GET', '/accounts?status=pending', { token: state.super });
  assert.deepEqual(pending.body.map((u) => u.email), ['stu@psy.edu']);
  assert.equal(pending.body[0].department.code, 'PSY');
  // Department admins can't approve.
  assert.equal((await call('POST', `/accounts/${r.body.user.id}/approve`, { token: state.admin })).status, 403);
  const ok = await call('POST', `/accounts/${r.body.user.id}/approve`, { token: state.super });
  assert.equal(ok.status, 200);
  assert.equal(ok.body.isApproved, true);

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

test('a course has one mid and one final: second one is 409 (POST and PUT)', async () => {
  const exam = (courseCode, type) => ({ courseCode, type, date: '2026-12-20', start: '10:00', end: '12:00', room: 'Hall 2' });

  // POST: PSY 112 already has a mid (previous test), in any spelling.
  const dupPost = await call('POST', '/exams', { token: state.admin, body: exam('psy-112', 'Mid Term') });
  assert.equal(dupPost.status, 409, JSON.stringify(dupPost.body));
  assert.match(dupPost.body.error, /PSY 112 already has a mid-term exam/);

  // PUT: moving another course's mid onto PSY 112 is refused too.
  const other = await call('POST', '/exams', { token: state.admin, body: exam('PSY 102', 'mid') });
  assert.equal(other.status, 201, JSON.stringify(other.body));
  const dupPut = await call('PUT', `/exams/${other.body.id}`, { token: state.admin, body: exam('PSY 112', 'mid') });
  assert.equal(dupPut.status, 409);
  const unchanged = await call('GET', '/exams?courseCode=PSY 102', { token: state.admin });
  assert.equal(unchanged.body.length, 1);

  // Editing an exam in place (same course + type) is still fine.
  const mid = (await call('GET', '/exams?courseCode=PSY 112', { token: state.admin })).body.find((e) => e.type === 'mid');
  const edit = await call('PUT', `/exams/${mid.id}`, { token: state.admin, body: { ...exam('PSY 112', 'mid'), date: '2026-12-11' } });
  assert.equal(edit.status, 200, JSON.stringify(edit.body));
  assert.equal(edit.body.date, '2026-12-11');

  assert.equal((await call('DELETE', `/exams/${other.body.id}`, { token: state.admin })).status, 204);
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
    token: state.super, body: { code: 'cse', name: 'Department of CSE', faculty: 'Faculty of Engineering' },
  });
  assert.equal(add.status, 201);
  assert.equal(add.body.code, 'CSE');
  state.cse = add.body.id;

  const dup = await call('POST', '/departments', { token: state.super, body: { code: 'CSE', name: 'X' } });
  assert.equal(dup.status, 409);

  const up = await call('POST', '/departments/upload', {
    token: state.super,
    body: { csv: 'code,name,faculty\nPHY,Department of Physics,Faculty of Science\nCSE,Computer Science & Engineering,Faculty of Engineering\n' },
  });
  assert.equal(up.status, 200);
  assert.deepEqual(up.body, { added: 1, updated: 1 });

  const list = (await call('GET', '/departments', { token: state.super })).body;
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
    token: state.super, body: { name: 'CSE Admin', email: 'admin@cse.edu', password: 'secret1' },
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

  // The main admin is in no department's account list and can't be
  // changed by a department admin.
  const users = (await call('GET', '/users', { token: state.admin })).body;
  assert.ok(users.every((u) => !u.isSuper));
  const main = (await call('GET', '/auth/me', { token: state.super })).body;
  const kick = await call('PATCH', `/users/${main.id}`, { token: state.admin, body: { isActive: false } });
  assert.equal(kick.status, 404);
});

test('X-Department-Id no longer opens a department', async () => {
  const add = await call('POST', '/courses', {
    token: state.super,
    dept: state.cse,
    body: { code: 'CSE 101', title: 'Structured Programming', credit: 3, semester: 1 },
  });
  assert.equal(add.status, 403);
  // A department admin's header is ignored too: their own department only.
  const viaHeader = await call('POST', '/courses', {
    token: state.admin,
    dept: state.cse,
    body: { code: 'PSY 901', title: 'Own department', credit: 3, semester: 1 },
  });
  assert.equal(viaHeader.status, 201);
  assert.equal((await call('GET', '/courses', { token: state.cseAdmin })).body.length, 0);
});

test('department with accounts cannot be deleted; empty one can', async () => {
  assert.equal((await call('DELETE', `/departments/${state.cse}`, { token: state.super })).status, 400);
  const phy = (await call('GET', '/departments', { token: state.super })).body.find((d) => d.code === 'PHY');
  assert.equal((await call('DELETE', `/departments/${phy.id}`, { token: state.super })).status, 204);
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

test('/auth/setup: two requests at the same time make only one main admin', async () => {
  // A fresh server whose Firebase is slow, so both requests pass the
  // first "no admin yet" check before either saves its account.
  const fb = fakeFirebase();
  const createUser = fb.createUser;
  fb.createUser = async (args) => {
    await new Promise((r) => setTimeout(r, 30));
    return createUser(args);
  };
  const fresh = openTestDb();
  seedDepartments(fresh);
  const srv = createApp(fresh, { firebase: fb, logRequests: false }).listen(0, '127.0.0.1');
  await new Promise((r) => srv.once('listening', r));
  const url = `http://127.0.0.1:${srv.address().port}/api/auth/setup`;
  const setup = (email) =>
    fetch(url, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ name: 'Admin', email, password: 'secret1', departmentCode: 'PSY' }),
    }).then((r) => r.status);
  try {
    const statuses = (await Promise.all([setup('a@psy.edu'), setup('b@psy.edu')])).sort();
    assert.deepEqual(statuses, [201, 409]);
    assert.equal(fresh.prepare("SELECT COUNT(*) AS n FROM users WHERE role = 'admin'").get().n, 1);
    // The loser's Firebase login is removed again.
    assert.equal(fb.users.size, 1);
    // And once an admin exists, setup stays closed.
    assert.equal(await setup('c@psy.edu'), 409);
  } finally {
    srv.close();
    fresh.close();
  }
});

test('a known database skips schema and seed at start (one query each)', () => {
  assert.equal(getMeta(db, 'schema_version'), SCHEMA_VERSION);
  assert.ok(getMeta(db, 'seed_hash'));
  let calls = 0;
  const counting = {
    exec: (sql) => { calls++; return db.exec(sql); },
    prepare: (sql) => { calls++; return db.prepare(sql); },
  };
  initDb(counting);
  assert.equal(calls, 1);
  calls = 0;
  assert.equal(seedDepartments(counting), false);
  assert.equal(calls, 1);

  // A new / changed seed file is still loaded.
  const dir = require('node:fs').mkdtempSync(path.join(require('node:os').tmpdir(), 'seed-'));
  require('node:fs').writeFileSync(path.join(dir, 'tst.json'), JSON.stringify({
    code: 'TSTX', name: 'Seed Test', courses: [{ code: 'TST 101', title: 'T', credit: 3, semester: 1 }],
  }));
  assert.equal(seedDepartments(db, dir), true);
  assert.ok(db.prepare("SELECT 1 FROM departments WHERE code = 'TSTX'").get());
  assert.equal(seedDepartments(db, dir), false);
  // Clean up so other runs see the normal seed.
  const id = db.prepare("SELECT id FROM departments WHERE code = 'TSTX'").get().id;
  db.prepare('DELETE FROM courses WHERE department_id = ?').run(id);
  db.prepare('DELETE FROM departments WHERE id = ?').run(id);
});

test('DATABASE_URL is checked at start', () => {
  assert.throws(() => databaseConfig({}), /DATABASE_URL is not set/);
  assert.throws(() => databaseConfig({ DATABASE_URL: 'libsql://db.turso.io' }), /must start with postgresql:\/\//);
  assert.throws(
    () => databaseConfig({ DATABASE_URL: 'postgresql://postgres.abc:[YOUR-PASSWORD]@aws-0-ap-south-1.pooler.supabase.com:6543/postgres' }),
    /\[YOUR-PASSWORD\]/,
  );
  const url = 'postgresql://postgres.abc:pw@aws-0-ap-south-1.pooler.supabase.com:6543/postgres';
  assert.deepEqual(databaseConfig({ DATABASE_URL: ` ${url} ` }), { url, ca: null });
});

test('? placeholders become $1, $2 … (not inside quotes)', () => {
  assert.equal(
    toPgParams("SELECT * FROM users WHERE role = 'a?b' AND id = ? AND email = ?"),
    "SELECT * FROM users WHERE role = 'a?b' AND id = $1 AND email = $2",
  );
});

test('case-insensitive codes and emails (citext), constraint errors are 409', async () => {
  const c = await call('GET', '/courses/psy-102', { token: state.admin });
  assert.equal(c.status, 200);
  assert.equal(c.body.code, 'PSY 102');
  const dup = await call('POST', '/auth/register', {
    body: { name: 'Again', email: 'ADMIN@PSY.EDU', password: 'secret1', departmentId: state.deptId },
  });
  assert.equal(dup.status, 409);
  // A raw unique-key clash from Postgres also comes back as 409.
  const withExam = new Set((await call('GET', '/exams', { token: state.admin })).body.map((e) => e.courseCode));
  const free = (await call('GET', '/courses', { token: state.admin })).body.find((x) => !withExam.has(x.code)).code;
  const exam = (type) => ({ id: 'dup-id', courseCode: free, type, date: '2026-12-01', start: '9:00', end: '10:00' });
  const first = await call('POST', '/exams', { token: state.admin, body: exam('mid') });
  assert.equal(first.status, 201, JSON.stringify(first.body));
  const sameId = await call('POST', '/exams', { token: state.admin, body: exam('final') });
  assert.equal(sameId.status, 409);
  assert.equal(sameId.body.error, 'This conflicts with existing data.');
  assert.equal((await call('DELETE', '/exams/dup-id', { token: state.admin })).status, 204);
});

test('dates without a year use the year in Bangladesh, not the server (UTC)', () => {
  // 31 Dec 2026 20:00 UTC is already 1 Jan 2027, 02:00 in Dhaka.
  const newYearInDhaka = new Date(Date.UTC(2026, 11, 31, 20, 0));
  assert.equal(dhakaYear(newYearInDhaka), 2027);
  assert.equal(dhakaYear(new Date(Date.UTC(2026, 11, 31, 17, 59))), 2026);
  assert.equal(parseDate('15 Jan', dhakaYear(newYearInDhaka)), '2027-01-15');
});

test('bodies over the Vercel limit get a clear 413', async () => {
  const big = 'A'.repeat(5 * 1024 * 1024);
  const r = await call('POST', '/import/convert', { token: state.admin, body: { kind: 'routine', fileName: 'x.csv', data: big } });
  assert.equal(r.status, 413);
  assert.match(r.body.error, /max about 3 MB/);
});

test('Continue with Google: student signs up, teacher/admin must already exist', async () => {
  const google = async (email, name) => firebase.signInWithGoogle(email, name).token;

  // New Google user as student → account in the chosen department.
  const tok = await google('newstudent@gmail.com', 'Nusrat Jahan');
  const made = await call('POST', '/auth/google', { token: tok, body: { departmentId: state.deptId } });
  assert.equal(made.status, 201, JSON.stringify(made.body));
  assert.equal(made.body.user.role, 'student');
  assert.equal(made.body.user.name, 'Nusrat Jahan');
  const s = await call('POST', '/auth/session', { token: tok, body: { role: 'student', departmentId: state.deptId } });
  assert.equal(s.status, 200);
  // Calling it again just returns the same account.
  const again = await call('POST', '/auth/google', { token: tok, body: { departmentId: state.deptId } });
  assert.equal(again.status, 200);
  assert.equal(again.body.user.id, made.body.user.id);
  // Read-only like any student.
  assert.equal((await call('POST', '/courses', { token: tok, body: { code: 'X 1', title: 'x', credit: 1, semester: 1 } })).status, 403);

  // Unknown Google user trying the teacher login: no account.
  const stranger = await google('stranger.teacher@gmail.com', 'Who');
  const t = await call('POST', '/auth/session', { token: stranger, body: { role: 'teacher' } });
  assert.equal(t.status, 401);
  assert.match(t.body.error, /no EduTrack account/);

  // A teacher the admin added logs in with Google (same email → same login).
  const add = await call('POST', '/teachers', {
    token: state.admin, body: { name: 'G Teacher', email: 'gteacher@gmail.com', password: 'teach123' },
  });
  assert.equal(add.status, 201);
  const gt = await google('gteacher@gmail.com', 'G Teacher');
  const ok = await call('POST', '/auth/session', { token: gt, body: { role: 'teacher' } });
  assert.equal(ok.status, 200, JSON.stringify(ok.body));
  assert.equal(ok.body.user.role, 'teacher');
  // /auth/google never turns an existing teacher into a student.
  const noStudent = await call('POST', '/auth/google', { token: gt, body: { departmentId: state.deptId } });
  assert.equal(noStudent.body.user.role, 'teacher');
});

test('Google login links an account made before Firebase (verified email)', async () => {
  db.prepare(
    `INSERT INTO users (id, department_id, name, email, password_hash, role, is_active)
     VALUES ('usr-old-g', ?, 'Old Student', 'oldstudent@gmail.com', 'x', 'student', 1)`,
  ).run(state.deptId);
  const tok = firebase.signInWithGoogle('oldstudent@gmail.com', 'Old Student').token;
  const s = await call('POST', '/auth/session', { token: tok, body: { role: 'student' } });
  assert.equal(s.status, 200, JSON.stringify(s.body));
  assert.equal(s.body.user.id, 'usr-old-g');
});

test('Continue with Google as admin: main admin only on a brand-new server', async () => {
  // This server already has admins: Google can't make another one.
  const late = firebase.signInWithGoogle('late.admin@gmail.com', 'Late').token;
  const refused = await call('POST', '/auth/google', { token: late, body: { role: 'admin', departmentId: state.deptId } });
  assert.equal(refused.status, 401);
  assert.match(refused.body.error, /no EduTrack account/);

  // A fresh server: the first Google admin becomes the main admin.
  const fb = fakeFirebase();
  const fresh = openTestDb();
  seedDepartments(fresh);
  const srv = createApp(fresh, { firebase: fb, logRequests: false }).listen(0, '127.0.0.1');
  await new Promise((r) => srv.once('listening', r));
  const url = `http://127.0.0.1:${srv.address().port}/api`;
  const post = (p, token, body) => fetch(url + p, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
    body: JSON.stringify(body),
  }).then(async (r) => ({ status: r.status, body: await r.json() }));
  try {
    const dept = fresh.prepare("SELECT id FROM departments WHERE code = 'PSY'").get().id;
    const owner = fb.signInWithGoogle('owner@gmail.com', 'Owner').token;
    const made = await post('/auth/google', owner, { role: 'admin', departmentId: dept });
    assert.equal(made.status, 201, JSON.stringify(made.body));
    assert.equal(made.body.user.role, 'admin');
    assert.equal(made.body.user.isSuper, true);
    assert.equal((await post('/auth/session', owner, { role: 'admin' })).status, 200);
    // Setup is now closed for everyone else.
    const second = fb.signInWithGoogle('second@gmail.com', 'Second').token;
    assert.equal((await post('/auth/google', second, { role: 'admin', departmentId: dept })).status, 401);
  } finally {
    srv.close();
    fresh.close();
  }
});

test('main admin without a home department: every department can be deleted', async () => {
  const fb = fakeFirebase();
  const fresh = openTestDb();
  seedDepartments(fresh);
  const srv = createApp(fresh, { firebase: fb, logRequests: false }).listen(0, '127.0.0.1');
  await new Promise((r) => srv.once('listening', r));
  const url = `http://127.0.0.1:${srv.address().port}/api`;
  const req = (method, p, token, { body, dept } = {}) => fetch(url + p, {
    method,
    headers: {
      'content-type': 'application/json',
      authorization: `Bearer ${token}`,
      ...(dept ? { 'x-department-id': String(dept) } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  }).then(async (r) => ({ status: r.status, body: r.status === 204 ? null : await r.json() }));
  try {
    const psy = fresh.prepare("SELECT id FROM departments WHERE code = 'PSY'").get().id;
    const owner = fb.signInWithGoogle('owner@gmail.com', 'Owner').token;
    assert.equal((await req('POST', '/auth/google', owner, { body: { role: 'admin', departmentId: psy } })).status, 201);
    fresh.prepare('UPDATE users SET department_id = NULL WHERE is_super = 1').run();

    const s = await req('POST', '/auth/session', owner, { body: {} });
    assert.equal(s.status, 200);
    assert.equal(s.body.user.departmentId, null);

    // The main admin never opens a department's data.
    assert.equal((await req('GET', '/teachers', owner)).status, 403);
    assert.equal((await req('GET', '/courses', owner, { dept: psy })).status, 403);

    const cse = await req('POST', '/departments', owner, { body: { code: 'CSE', name: 'Computer Science', faculty: '' } });
    assert.equal(cse.status, 201, JSON.stringify(cse.body));
    assert.equal((await req('GET', '/departments', owner)).body.length, 2);
    assert.equal((await req('DELETE', `/departments/${psy}`, owner)).status, 204);
    assert.equal((await req('DELETE', `/departments/${cse.body.id}`, owner)).status, 204);
    assert.equal((await req('GET', '/departments', owner)).body.length, 0);
  } finally {
    srv.close();
    fresh.close();
  }
});

test('anyone can register without a department and explore every department', async () => {
  const fb = fakeFirebase();
  const fresh = openTestDb();
  seedDepartments(fresh);
  const srv = createApp(fresh, { firebase: fb, logRequests: false }).listen(0, '127.0.0.1');
  await new Promise((r) => srv.once('listening', r));
  const url = `http://127.0.0.1:${srv.address().port}/api`;
  const req = (method, p, token, body) => fetch(url + p, {
    method,
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  }).then(async (r) => ({ status: r.status, body: await r.json() }));
  try {
    const reg = await req('POST', '/auth/register', null, { name: 'New One', email: 'new@x.edu', password: 'secret1' });
    assert.equal(reg.status, 201, JSON.stringify(reg.body));
    assert.equal(reg.body.user.departmentId, null);
    const tok = fb.signIn('new@x.edu', 'secret1').token;
    const s = await req('POST', '/auth/session', tok, {});
    assert.equal(s.status, 200);
    assert.equal(s.body.user.role, 'student');
    assert.equal(s.body.user.isApproved, false);

    // Nothing until the main admin accepts the account.
    assert.equal((await req('GET', '/explore/search', tok)).status, 403);
    const owner = fb.signInWithGoogle('owner@gmail.com', 'Owner').token;
    assert.equal((await req('POST', '/auth/google', owner, { role: 'admin' })).status, 201);
    const waiting = await req('GET', '/accounts?status=pending', owner);
    assert.deepEqual(waiting.body.map((u) => u.email), ['new@x.edu']);
    assert.equal((await req('POST', `/accounts/${reg.body.user.id}/approve`, owner)).status, 200);

    // Own-department data needs a department; explore does not.
    assert.equal((await req('GET', '/courses', tok)).status, 400);
    const all = await req('GET', '/explore/search', tok);
    assert.equal(all.status, 200);
    assert.equal(all.body.departments.length, 1);
    assert.equal(all.body.departments[0].code, 'PSY');
    assert.ok(all.body.departments[0].courses > 0);

    const byDept = await req('GET', '/explore/search?q=psycho', tok);
    assert.equal(byDept.body.departments.length, 1);

    const byCode = await req('GET', '/explore/search?q=psy%20102', tok);
    assert.ok(byCode.body.courses.length >= 1);
    assert.equal(byCode.body.courses[0].department.code, 'PSY');
    assert.ok(Array.isArray(byCode.body.courses[0].classes));
    assert.ok(Array.isArray(byCode.body.courses[0].exams));

    const title = byCode.body.courses[0].course.title.slice(0, 8);
    const byTitle = await req('GET', `/explore/search?q=${encodeURIComponent(title)}`, tok);
    assert.ok(byTitle.body.courses.some((c) => c.course.title.startsWith(title)));

    const id = all.body.departments[0].id;
    const full = await req('GET', `/explore/departments/${id}`, tok);
    assert.equal(full.status, 200);
    assert.equal(full.body.department.code, 'PSY');
    assert.ok(full.body.courses.length > 0);
    for (const k of ['teachers', 'schedules', 'exams']) assert.ok(Array.isArray(full.body[k]));
    assert.equal((await req('GET', '/explore/departments/9999', tok)).status, 404);
    assert.equal((await req('GET', '/explore/search', null)).status, 401);
  } finally {
    srv.close();
    fresh.close();
  }
});

test('main admin makes a registered account a department admin, and removes it', async () => {
  const fb = fakeFirebase();
  const fresh = openTestDb();
  seedDepartments(fresh);
  const srv = createApp(fresh, { firebase: fb, logRequests: false }).listen(0, '127.0.0.1');
  await new Promise((r) => srv.once('listening', r));
  const url = `http://127.0.0.1:${srv.address().port}/api`;
  const req = (method, p, token, body) => fetch(url + p, {
    method,
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  }).then(async (r) => ({ status: r.status, body: r.status === 204 ? null : await r.json() }));
  try {
    const psy = fresh.prepare("SELECT id FROM departments WHERE code = 'PSY'").get().id;
    const owner = fb.signInWithGoogle('owner@gmail.com', 'Owner').token;
    await req('POST', '/auth/google', owner, { role: 'admin', departmentId: psy });
    const cse = (await req('POST', '/departments', owner, { code: 'CSE', name: 'Computer Science', faculty: '' })).body.id;

    // Someone registers on the general page (no department).
    await req('POST', '/auth/register', null, { name: 'Rafi', email: 'rafi@x.edu', password: 'secret1' });
    let tok = fb.signIn('rafi@x.edu', 'secret1').token;
    // Still waiting for approval: nothing yet.
    assert.equal((await req('POST', '/courses', tok, { code: 'CSE 101', title: 'Intro', credit: 3, semester: 1 })).status, 403);

    // Main admin: make that account CSE's admin — email only.
    const made = await req('POST', `/departments/${cse}/admins`, owner, { email: 'rafi@x.edu' });
    assert.equal(made.status, 200, JSON.stringify(made.body));
    assert.equal(made.body.role, 'admin');
    assert.equal(made.body.departmentId, cse);
    // Making someone a department admin also accepts their account.
    assert.equal(made.body.isApproved, true);
    assert.equal((await req('POST', `/departments/${cse}/admins`, owner, { email: 'rafi@x.edu' })).status, 409);
    const admins = await req('GET', `/departments/${cse}/admins`, owner);
    assert.deepEqual(admins.body.map((u) => u.email), ['rafi@x.edu']);

    // After logging in again: full control of CSE only.
    await new Promise((r) => setTimeout(r, 1100)); // a new login time
    tok = fb.signIn('rafi@x.edu', 'secret1').token;
    const s = await req('POST', '/auth/session', tok, {});
    assert.equal(s.body.user.role, 'admin');
    assert.equal(s.body.user.department.code, 'CSE');
    const course = await req('POST', '/courses', tok, { code: 'CSE 101', title: 'Intro', credit: 3, semester: 1 });
    assert.equal(course.status, 201, JSON.stringify(course.body));
    assert.equal((await req('GET', '/departments', tok)).status, 403);

    // A new email needs name + password.
    assert.equal((await req('POST', `/departments/${cse}/admins`, owner, { email: 'new@x.edu' })).status, 400);

    // Removed: back to a student of CSE (read-only).
    const userId = made.body.id;
    assert.equal((await req('DELETE', `/departments/${cse}/admins/${userId}`, owner)).status, 204);
    await new Promise((r) => setTimeout(r, 1100));
    tok = fb.signIn('rafi@x.edu', 'secret1').token;
    assert.equal((await req('POST', '/auth/session', tok, {})).body.user.role, 'student');
    assert.equal((await req('POST', '/courses', tok, { code: 'CSE 102', title: 'X', credit: 3, semester: 1 })).status, 403);
    assert.equal((await req('GET', `/departments/${cse}/admins`, owner)).body.length, 0);
  } finally {
    srv.close();
    fresh.close();
  }
});

test('main admin rejects a waiting account; approved ones are not deleted', async () => {
  const r = await call('POST', '/auth/register', {
    body: { name: 'Spam', email: 'spam@x.edu', password: 'secret1', departmentId: state.deptId },
  });
  assert.equal(r.status, 201);
  const before = firebase.users.size;
  assert.equal((await call('DELETE', `/accounts/${r.body.user.id}`, { token: state.admin })).status, 403);
  assert.equal((await call('DELETE', `/accounts/${r.body.user.id}`, { token: state.super })).status, 204);
  assert.equal(firebase.users.size, before - 1);
  assert.equal((await login({ email: 'spam@x.edu', password: 'secret1' })).status, 401);

  // An approved account can't be "rejected".
  const all = await call('GET', '/accounts?status=approved', { token: state.super });
  const stu = all.body.find((u) => u.email === 'stu@psy.edu');
  assert.ok(stu);
  assert.equal((await call('DELETE', `/accounts/${stu.id}`, { token: state.super })).status, 400);
  assert.ok(all.body.every((u) => !u.isSuper));
});
