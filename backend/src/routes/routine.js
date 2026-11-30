const express = require('express');
const { requireRole } = require('../auth');
const { tx } = require('../db');
const { bad, conflict, notFound } = require('../errors');
const {
  DAYS, newId, toSchedule, str, normalizeCode, parseDay, parseSlot, parseCsv,
} = require('../model');

const label = (d) => d[0].toUpperCase() + d.slice(1);
const fmt = (m) => {
  const h = Math.floor(m / 60);
  const mm = String(m % 60).padStart(2, '0');
  return `${h % 12 === 0 ? 12 : h % 12}:${mm} ${h >= 12 ? 'PM' : 'AM'}`;
};

/**
 * Same rule as the app: one room, or one teacher, can only have
 * one class at a time. Returns a message, or null if [s] is free.
 */
function findClash(s, others) {
  for (const o of others) {
    if (o.id === s.id || o.day !== s.day) continue;
    if (!(s.start_minutes < o.end_minutes && o.start_minutes < s.end_minutes)) continue;
    const when = `${label(o.day)}, ${fmt(o.start_minutes)} - ${fmt(o.end_minutes)}`;
    if (o.room.trim().toLowerCase() === s.room.trim().toLowerCase()) {
      return `${o.room} is already booked for ${o.course_code} on ${when}.`;
    }
    if (o.teacher_id === s.teacher_id) {
      return `This teacher already has ${o.course_code} on ${when}.`;
    }
  }
  return null;
}

/** The class routine. GET for everyone logged in; changes are Admin only. */
module.exports = function routineRoutes(db) {
  const r = express.Router();
  const all = (dept) => db.prepare('SELECT * FROM schedules WHERE department_id = ?').all(dept);
  const dayOrder = (d) => DAYS.indexOf(d);
  const sort = (rows) =>
    rows.sort((a, b) => dayOrder(a.day) - dayOrder(b.day) || a.start_minutes - b.start_minutes);

  /** Turns request JSON into a DB row; checks course, teacher, day, time, room. */
  function toRow(body, dept, id, where = 'Class') {
    const courseCode = normalizeCode(body.courseCode ?? body.course ?? body.coursecode);
    if (!courseCode) throw bad(`${where}: course is required.`);
    const course = db.prepare('SELECT code FROM courses WHERE department_id = ? AND code = ?').get(dept, courseCode);
    if (!course) throw bad(`${where}: course ${courseCode} is not in the syllabus.`);

    const teacherKey = str(body.teacherId ?? body.teacher ?? body.teacheremail ?? body.teachername);
    if (!teacherKey) throw bad(`${where}: teacher is required.`);
    const teachers = db
      .prepare(
        `SELECT id FROM teachers WHERE department_id = ?
            AND (id = ? OR email = ? COLLATE NOCASE OR name = ? COLLATE NOCASE)`,
      )
      .all(dept, teacherKey, teacherKey, teacherKey);
    if (teachers.length === 0) throw bad(`${where}: teacher "${teacherKey}" was not found.`);
    if (teachers.length > 1) throw bad(`${where}: more than one teacher is called "${teacherKey}" — use the email.`);

    const day = parseDay(body.day);
    if (!day) throw bad(`${where}: day "${str(body.day)}" is not valid (use Sat, Sun, Mon …).`);
    const { start, end } = parseSlot(body, where);
    const room = str(body.room);
    if (!room) throw bad(`${where}: room is required.`);

    return {
      id,
      department_id: dept,
      course_code: course.code,
      teacher_id: teachers[0].id,
      day,
      start_minutes: start,
      end_minutes: end,
      room,
    };
  }

  const insert = (s) =>
    db.prepare(
      `INSERT INTO schedules (id, department_id, course_code, teacher_id, day, start_minutes, end_minutes, room)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(s.id, s.department_id, s.course_code, s.teacher_id, s.day, s.start_minutes, s.end_minutes, s.room);

  // Optional filters: ?day=monday&teacherId=...&courseCode=PSY%20102
  r.get('/', (req, res) => {
    let rows = all(req.user.department_id);
    if (req.query.day) rows = rows.filter((s) => s.day === parseDay(req.query.day));
    if (req.query.teacherId) rows = rows.filter((s) => s.teacher_id === req.query.teacherId);
    if (req.query.courseCode) {
      const code = normalizeCode(req.query.courseCode);
      rows = rows.filter((s) => s.course_code.toUpperCase() === code);
    }
    res.json(sort(rows).map(toSchedule));
  });

  r.post('/', requireRole('admin'), (req, res) => {
    const dept = req.user.department_id;
    const s = toRow(req.body, dept, str(req.body.id) || newId('sch'));
    if (db.prepare('SELECT 1 FROM schedules WHERE id = ?').get(s.id)) throw conflict('This class already exists.');
    const clash = findClash(s, all(dept));
    if (clash) throw conflict(clash);
    insert(s);
    res.status(201).json(toSchedule(s));
  });

  r.put('/:id', requireRole('admin'), (req, res) => {
    const dept = req.user.department_id;
    const existing = db.prepare('SELECT * FROM schedules WHERE id = ? AND department_id = ?').get(req.params.id, dept);
    if (!existing) throw notFound('Class not found.');
    const s = toRow(req.body, dept, existing.id);
    const clash = findClash(s, all(dept));
    if (clash) throw conflict(clash);
    db.prepare(
      `UPDATE schedules SET course_code = ?, teacher_id = ?, day = ?, start_minutes = ?, end_minutes = ?, room = ?
        WHERE id = ?`,
    ).run(s.course_code, s.teacher_id, s.day, s.start_minutes, s.end_minutes, s.room, s.id);
    res.json(toSchedule(s));
  });

  r.delete('/:id', requireRole('admin'), (req, res) => {
    const info = db
      .prepare('DELETE FROM schedules WHERE id = ? AND department_id = ?')
      .run(req.params.id, req.user.department_id);
    if (info.changes === 0) throw notFound('Class not found.');
    res.status(204).end();
  });

  /**
   * Upload a routine file.
   * Body: { csv: "course,teacher,day,start,end,room\n...", mode: "append" | "replace" }
   *   or  { rows: [{ courseCode, teacher, day, start, end, room }], mode }
   * "replace" deletes the old routine first. Every row is checked (course,
   * teacher, time, clashes) and nothing is saved if any row is wrong.
   */
  r.post('/upload', requireRole('admin'), (req, res) => {
    const dept = req.user.department_id;
    const mode = req.body.mode === 'replace' ? 'replace' : 'append';
    const input = Array.isArray(req.body.rows) ? req.body.rows : parseCsv(req.body.csv ?? '');
    if (input.length === 0) throw bad('The file has no rows.');

    const errors = [];
    const accepted = mode === 'replace' ? [] : all(dept);
    const fresh = [];
    input.forEach((row, i) => {
      const where = `Row ${i + 2}`;
      try {
        const s = toRow(row, dept, newId('sch'), where);
        const clash = findClash(s, accepted);
        if (clash) throw bad(`${where}: ${clash}`);
        accepted.push(s);
        fresh.push(s);
      } catch (e) {
        errors.push(e.message);
      }
    });
    if (errors.length) {
      throw bad(`Nothing was saved. Fix these rows:\n${errors.slice(0, 10).join('\n')}`, errors);
    }

    tx(db, () => {
      if (mode === 'replace') db.prepare('DELETE FROM schedules WHERE department_id = ?').run(dept);
      fresh.forEach(insert);
    });
    res.json({ added: fresh.length, mode });
  });

  // Admin: delete the whole routine of the department.
  r.delete('/', requireRole('admin'), (req, res) => {
    const info = db.prepare('DELETE FROM schedules WHERE department_id = ?').run(req.user.department_id);
    res.json({ deleted: info.changes });
  });

  return r;
};

module.exports.findClash = findClash;
