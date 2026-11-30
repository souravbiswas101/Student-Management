const express = require('express');
const { requireRole } = require('../auth');
const { tx } = require('../db');
const { bad, conflict, notFound } = require('../errors');
const { toCourse, parseCourse, parseCsv, normalizeCode } = require('../model');

/** The syllabus. GET for everyone logged in; changes are Admin only. */
module.exports = function courseRoutes(db) {
  const r = express.Router();
  const getOne = db.prepare('SELECT * FROM courses WHERE department_id = ? AND code = ?');

  const find = (req) => {
    const c = getOne.get(req.user.department_id, normalizeCode(req.params.code));
    if (!c) throw notFound('Course not found.');
    return c;
  };

  r.get('/', (req, res) => {
    const rows = db
      .prepare('SELECT * FROM courses WHERE department_id = ? ORDER BY semester, code')
      .all(req.user.department_id);
    res.json(rows.map(toCourse));
  });

  r.get('/:code', (req, res) => res.json(toCourse(find(req))));

  const insert = (dept, c) =>
    db.prepare(
      `INSERT INTO courses (department_id, code, title, credit, marks, semester, description)
       VALUES (?, ?, ?, ?, ?, ?, ?)`,
    ).run(dept, c.code, c.title, c.credit, c.marks, c.semester, c.description);

  const update = (dept, c) =>
    db.prepare(
      `UPDATE courses SET title = ?, credit = ?, marks = ?, semester = ?, description = ?
        WHERE department_id = ? AND code = ?`,
    ).run(c.title, c.credit, c.marks, c.semester, c.description, dept, c.code);

  r.post('/', requireRole('admin'), (req, res) => {
    const c = parseCourse(req.body);
    if (getOne.get(req.user.department_id, c.code)) {
      throw conflict(`Course code ${c.code} already exists.`);
    }
    insert(req.user.department_id, c);
    res.status(201).json(toCourse(getOne.get(req.user.department_id, c.code)));
  });

  r.put('/:code', requireRole('admin'), (req, res) => {
    const existing = find(req);
    const c = parseCourse(req.body, { code: existing.code });
    update(req.user.department_id, c);
    res.json(toCourse(getOne.get(req.user.department_id, c.code)));
  });

  // Also removes its classes and exams (ON DELETE CASCADE).
  r.delete('/:code', requireRole('admin'), (req, res) => {
    const c = find(req);
    db.prepare('DELETE FROM courses WHERE department_id = ? AND code = ?').run(req.user.department_id, c.code);
    res.status(204).end();
  });

  /**
   * Upload a whole syllabus.
   * Body: { csv: "code,title,credit,semester,marks,description\n..." } or { rows: [...] }
   * Existing codes are updated, new ones added. All-or-nothing.
   */
  r.post('/upload', requireRole('admin'), (req, res) => {
    const rows = Array.isArray(req.body.rows) ? req.body.rows : parseCsv(req.body.csv ?? '');
    if (rows.length === 0) throw bad('The file has no rows.');
    const errors = [];
    const courses = [];
    rows.forEach((row, i) => {
      try {
        courses.push(parseCourse(row));
      } catch (e) {
        errors.push(`Row ${i + 2}: ${e.message}`);
      }
    });
    if (errors.length) throw bad(`Nothing was saved. Fix these rows:\n${errors.slice(0, 10).join('\n')}`, errors);

    let added = 0;
    let updated = 0;
    tx(db, () => {
      for (const c of courses) {
        if (getOne.get(req.user.department_id, c.code)) {
          update(req.user.department_id, c);
          updated++;
        } else {
          insert(req.user.department_id, c);
          added++;
        }
      }
    });
    res.json({ added, updated });
  });

  return r;
};
