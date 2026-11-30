const express = require('express');
const { hashPassword, requireSuper } = require('../auth');
const { tx } = require('../db');
const { bad, conflict, notFound } = require('../errors');
const { newId, toUser, toDepartment, str, isEmail, requireFields, parseCsv } = require('../model');

/**
 * Main admin only: the university's departments.
 *
 *   GET    /departments              list + counts
 *   POST   /departments              { code, name, faculty }
 *   POST   /departments/upload       { csv } or { rows } — many at once (code,name,faculty)
 *   PUT    /departments/:id          { code, name, faculty }
 *   DELETE /departments/:id          only when it has no accounts
 *   GET    /departments/:id/admins
 *   POST   /departments/:id/admins   { name, email, password } — the department's admin
 */
module.exports = function departmentRoutes(db) {
  const r = express.Router();
  r.use(requireSuper);

  const byId = db.prepare('SELECT * FROM departments WHERE id = ?');
  const byCode = db.prepare('SELECT * FROM departments WHERE code = ? COLLATE NOCASE');

  const find = (id) => {
    const d = byId.get(Number(id));
    if (!d) throw notFound('Department not found.');
    return d;
  };

  const withCounts = (d) => {
    const n = (sql) => db.prepare(sql).get(d.id).n;
    return {
      ...toDepartment(d),
      admins: n("SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'admin'"),
      teachers: n('SELECT COUNT(*) AS n FROM teachers WHERE department_id = ?'),
      students: n("SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'student'"),
      courses: n('SELECT COUNT(*) AS n FROM courses WHERE department_id = ?'),
      classes: n('SELECT COUNT(*) AS n FROM schedules WHERE department_id = ?'),
      hasAdmin: n("SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'admin'") > 0,
    };
  };

  function parseDept(body) {
    const d = {
      code: str(body.code).toUpperCase().replace(/\s+/g, ''),
      name: str(body.name),
      faculty: str(body.faculty),
    };
    if (!d.code) throw bad('Department code is required (e.g. CSE).');
    if (!/^[A-Z0-9&-]{2,10}$/.test(d.code)) throw bad('Code must be 2–10 letters or numbers, e.g. CSE.');
    if (!d.name) throw bad('Department name is required.');
    return d;
  }

  r.get('/', (_req, res) => {
    res.json(db.prepare('SELECT * FROM departments ORDER BY faculty, name').all().map(withCounts));
  });

  r.post('/', (req, res) => {
    const d = parseDept(req.body);
    if (byCode.get(d.code)) throw conflict(`Code ${d.code} is already used.`);
    const info = db.prepare('INSERT INTO departments (code, name, faculty) VALUES (?, ?, ?)').run(d.code, d.name, d.faculty);
    res.status(201).json(withCounts(byId.get(Number(info.lastInsertRowid))));
  });

  // Many departments from a file. Existing codes are updated.
  r.post('/upload', (req, res) => {
    const rows = Array.isArray(req.body.rows) ? req.body.rows : parseCsv(req.body.csv ?? '');
    if (rows.length === 0) throw bad('The file has no rows.');
    const errors = [];
    const parsed = [];
    const seen = new Set();
    rows.forEach((row, i) => {
      try {
        const d = parseDept(row);
        if (seen.has(d.code)) throw bad(`code ${d.code} is used twice.`);
        seen.add(d.code);
        parsed.push(d);
      } catch (e) {
        errors.push(`Row ${i + 2}: ${e.message}`);
      }
    });
    if (errors.length) throw bad(`Nothing was saved. Fix these rows:\n${errors.slice(0, 10).join('\n')}`, errors);
    let added = 0;
    let updated = 0;
    tx(db, () => {
      for (const d of parsed) {
        if (byCode.get(d.code)) {
          db.prepare('UPDATE departments SET name = ?, faculty = ? WHERE code = ? COLLATE NOCASE').run(d.name, d.faculty, d.code);
          updated++;
        } else {
          db.prepare('INSERT INTO departments (code, name, faculty) VALUES (?, ?, ?)').run(d.code, d.name, d.faculty);
          added++;
        }
      }
    });
    res.json({ added, updated });
  });

  r.put('/:id', (req, res) => {
    const existing = find(req.params.id);
    const d = parseDept(req.body);
    const clash = byCode.get(d.code);
    if (clash && clash.id !== existing.id) throw conflict(`Code ${d.code} is already used.`);
    db.prepare('UPDATE departments SET code = ?, name = ?, faculty = ? WHERE id = ?').run(d.code, d.name, d.faculty, existing.id);
    res.json(withCounts(byId.get(existing.id)));
  });

  r.delete('/:id', (req, res) => {
    const d = find(req.params.id);
    const users = db.prepare('SELECT COUNT(*) AS n FROM users WHERE department_id = ?').get(d.id).n;
    if (users > 0) {
      throw bad(`${d.name} still has ${users} account(s). Remove them first.`);
    }
    tx(db, () => {
      for (const t of ['exams', 'schedules', 'teachers', 'courses']) {
        db.prepare(`DELETE FROM ${t} WHERE department_id = ?`).run(d.id);
      }
      db.prepare('DELETE FROM departments WHERE id = ?').run(d.id);
    });
    res.status(204).end();
  });

  r.get('/:id/admins', (req, res) => {
    const d = find(req.params.id);
    const rows = db.prepare("SELECT * FROM users WHERE department_id = ? AND role = 'admin' ORDER BY name").all(d.id);
    res.json(rows.map((u) => toUser(u)));
  });

  r.post('/:id/admins', (req, res) => {
    const d = find(req.params.id);
    requireFields(req.body, [['name', 'Name'], ['email', 'Email'], ['password', 'Password']]);
    if (!isEmail(str(req.body.email))) throw bad('Enter a valid email.');
    if (String(req.body.password).length < 6) throw bad('Password must be at least 6 characters.');
    if (db.prepare('SELECT 1 FROM users WHERE email = ?').get(str(req.body.email))) {
      throw conflict('This email is already registered.');
    }
    const id = newId('usr');
    db.prepare(
      `INSERT INTO users (id, department_id, name, email, password_hash, role)
       VALUES (?, ?, ?, ?, ?, 'admin')`,
    ).run(id, d.id, str(req.body.name), str(req.body.email), hashPassword(req.body.password));
    res.status(201).json(toUser(db.prepare('SELECT * FROM users WHERE id = ?').get(id)));
  });

  return r;
};
