const express = require('express');
const { requireRole } = require('../auth');
const { bad, conflict, notFound } = require('../errors');
const { tx } = require('../db');
const { splitRange } = require('../importers');
const { newId, toExam, str, normalizeCode, parseExam, parseExamType, parseCsv } = require('../model');

/** Mid-term and final exams. GET for everyone logged in; changes are Admin only. */
module.exports = function examRoutes(db) {
  const r = express.Router();

  function toRow(body, dept, id) {
    const e = parseExam(body);
    if (!e.courseCode) throw bad('Course is required.');
    const course = db.prepare('SELECT code FROM courses WHERE department_id = ? AND code = ?').get(dept, e.courseCode);
    if (!course) throw bad(`Course ${e.courseCode} is not in the syllabus.`);
    return { id, dept, ...e, courseCode: course.code };
  }

  /** A course has one mid and one final (same rule as the upload). */
  function ensureNoOtherExam(e) {
    const other = db
      .prepare('SELECT 1 FROM exams WHERE department_id = ? AND course_code = ? AND type = ? AND id != ?')
      .get(e.dept, e.courseCode, e.type, e.id);
    if (other) {
      const label = e.type === 'mid' ? 'mid-term' : 'final';
      throw conflict(`${e.courseCode} already has a ${label} exam. Edit that one instead.`);
    }
  }

  // Optional: ?courseCode=PSY%20102
  r.get('/', (req, res) => {
    const rows = db
      .prepare('SELECT * FROM exams WHERE department_id = ? ORDER BY date, start_minutes')
      .all(req.user.department_id);
    const code = req.query.courseCode ? normalizeCode(req.query.courseCode) : null;
    res.json(rows.filter((e) => !code || e.course_code.toUpperCase() === code).map(toExam));
  });

  r.post('/', requireRole('admin'), (req, res) => {
    const e = toRow(req.body, req.user.department_id, str(req.body.id) || newId('exm'));
    ensureNoOtherExam(e);
    db.prepare(
      `INSERT INTO exams (id, department_id, course_code, type, date, start_minutes, end_minutes, room, note)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(e.id, e.dept, e.courseCode, e.type, e.date, e.start, e.end, e.room, e.note);
    res.status(201).json(toExam(db.prepare('SELECT * FROM exams WHERE id = ?').get(e.id)));
  });

  r.put('/:id', requireRole('admin'), (req, res) => {
    const old = db
      .prepare('SELECT * FROM exams WHERE id = ? AND department_id = ?')
      .get(req.params.id, req.user.department_id);
    if (!old) throw notFound('Exam not found.');
    const e = toRow(req.body, req.user.department_id, old.id);
    ensureNoOtherExam(e);
    db.prepare(
      `UPDATE exams SET course_code = ?, type = ?, date = ?, start_minutes = ?, end_minutes = ?, room = ?, note = ?
        WHERE id = ?`,
    ).run(e.courseCode, e.type, e.date, e.start, e.end, e.room, e.note, e.id);
    res.json(toExam(db.prepare('SELECT * FROM exams WHERE id = ?').get(e.id)));
  });

  /**
   * Upload an exam routine (mid-term and/or final).
   * Body: { csv: "course,type,date,start,end,room,note\n…" } or { rows: [...] },
   *       defaultType?: "mid" | "final"  (for rows without a type)
   *       mode?: "replace" — first delete the old exams of the types in the file
   * A course has one mid and one final, so a row for an existing
   * course + type updates it. All-or-nothing.
   */
  r.post('/upload', requireRole('admin'), (req, res) => {
    const dept = req.user.department_id;
    const input = Array.isArray(req.body.rows) ? req.body.rows : parseCsv(req.body.csv ?? '');
    if (input.length === 0) throw bad('The file has no rows.');
    const fallback = parseExamType(req.body.defaultType);
    const errors = [];
    const exams = [];
    const seen = new Set();
    input.forEach((row, i) => {
      try {
        const range = !row.start && !row.end && !row.startMinutes ? splitRange(row.time) : null;
        const body = {
          ...row,
          ...(range ? { start: range[0], end: range[1] } : {}),
          courseCode: row.courseCode ?? row.course ?? row.coursecode ?? row.code,
          type: parseExamType(row.type ?? row.exam ?? row.examtype) ?? fallback,
        };
        const e = toRow(body, dept, newId('exm'));
        const key = `${e.courseCode.toUpperCase()}|${e.type}`;
        if (seen.has(key)) throw bad(`${e.courseCode} ${e.type} exam is in the file twice.`);
        seen.add(key);
        exams.push(e);
      } catch (err) {
        errors.push(`Row ${i + 2}: ${err.message}`);
      }
    });
    if (errors.length) {
      throw bad(`Nothing was saved. Fix these rows:\n${errors.slice(0, 10).join('\n')}`, errors);
    }

    let added = 0;
    let updated = 0;
    tx(db, () => {
      if (req.body.mode === 'replace') {
        for (const type of new Set(exams.map((e) => e.type))) {
          db.prepare('DELETE FROM exams WHERE department_id = ? AND type = ?').run(dept, type);
        }
      }
      for (const e of exams) {
        const old = db
          .prepare('SELECT id FROM exams WHERE department_id = ? AND course_code = ? AND type = ?')
          .get(dept, e.courseCode, e.type);
        if (old) {
          db.prepare(
            'UPDATE exams SET date = ?, start_minutes = ?, end_minutes = ?, room = ?, note = ? WHERE id = ?',
          ).run(e.date, e.start, e.end, e.room, e.note, old.id);
          updated++;
        } else {
          db.prepare(
            `INSERT INTO exams (id, department_id, course_code, type, date, start_minutes, end_minutes, room, note)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          ).run(e.id, dept, e.courseCode, e.type, e.date, e.start, e.end, e.room, e.note);
          added++;
        }
      }
    });
    res.json({ added, updated });
  });

  r.delete('/:id', requireRole('admin'), (req, res) => {
    const info = db
      .prepare('DELETE FROM exams WHERE id = ? AND department_id = ?')
      .run(req.params.id, req.user.department_id);
    if (info.changes === 0) throw notFound('Exam not found.');
    res.status(204).end();
  });

  return r;
};
