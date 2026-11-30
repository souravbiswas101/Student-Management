const express = require('express');
const { requireRole } = require('../auth');
const { tx } = require('../db');
const { bad, conflict, notFound } = require('../errors');
const { newId, toTeacher, str, isEmail, requireFields } = require('../model');

/**
 * GET is for everyone logged in. Writes are Admin only.
 * A teacher profile and its login account are saved together.
 */
module.exports = function teacherRoutes(db, acc) {
  const r = express.Router();
  const deptName = (id) => db.prepare('SELECT name FROM departments WHERE id = ?').get(id).name;
  const accountOf = db.prepare('SELECT * FROM users WHERE teacher_id = ?');

  const find = (req) => {
    const t = db
      .prepare('SELECT * FROM teachers WHERE id = ? AND department_id = ?')
      .get(req.params.id, req.user.department_id);
    if (!t) throw notFound('Teacher not found.');
    return t;
  };

  const out = (t) => toTeacher(t, deptName(t.department_id));

  r.get('/', (req, res) => {
    const rows = db
      .prepare('SELECT * FROM teachers WHERE department_id = ? ORDER BY name')
      .all(req.user.department_id);
    const name = deptName(req.user.department_id);
    res.json(rows.map((t) => toTeacher(t, name)));
  });

  function readBody(body) {
    requireFields(body, [['name', 'Teacher name'], ['email', 'Email']]);
    const email = str(body.email);
    if (!isEmail(email)) throw bad('Enter a valid email.');
    return {
      name: str(body.name),
      email,
      designation: str(body.designation) || 'Lecturer',
      phone: str(body.phone),
      password: body.password == null ? '' : String(body.password),
      hasAccess: body.hasAccess !== false,
    };
  }

  function ensureEmailFree(email, ownerUserId) {
    const owner = db.prepare('SELECT id FROM users WHERE email = ?').get(email);
    if (owner && owner.id !== ownerUserId) throw conflict('This email is already registered.');
  }

  r.post('/', requireRole('admin'), async (req, res) => {
    const b = readBody(req.body);
    if (b.password.length < 6) throw bad('Set a login password (at least 6 characters).');
    ensureEmailFree(b.email, null);
    const id = str(req.body.id) || newId('tch');
    // Teacher profile and login are saved together.
    await acc.createAccount(
      {
        departmentId: req.user.department_id,
        name: b.name,
        email: b.email,
        password: b.password,
        role: 'teacher',
        isActive: b.hasAccess,
        teacherId: id,
      },
      () =>
        db.prepare(
          `INSERT INTO teachers (id, department_id, name, email, designation, phone)
           VALUES (?, ?, ?, ?, ?, ?)`,
        ).run(id, req.user.department_id, b.name, b.email, b.designation, b.phone),
    );
    res.status(201).json(out(db.prepare('SELECT * FROM teachers WHERE id = ?').get(id)));
  });

  // Empty password keeps the old one.
  r.put('/:id', requireRole('admin'), async (req, res) => {
    const t = find(req);
    const b = readBody(req.body);
    const account = accountOf.get(t.id);
    ensureEmailFree(b.email, account?.id ?? null);
    if (b.password && b.password.length < 6) throw bad('Password must be at least 6 characters.');
    const updateProfile = () =>
      db.prepare('UPDATE teachers SET name = ?, email = ?, designation = ?, phone = ? WHERE id = ?')
        .run(b.name, b.email, b.designation, b.phone, t.id);
    if (account) {
      const login = await acc.updateLogin(account, {
        name: b.name,
        email: b.email,
        password: b.password || null,
        isActive: b.hasAccess,
      });
      tx(db, () => {
        updateProfile();
        db.prepare(
          `UPDATE users SET name = ?, email = ?, is_active = ?, firebase_uid = COALESCE(?, firebase_uid),
                  tokens_valid_after = ?, password_hash = CASE WHEN ? THEN '' ELSE password_hash END
            WHERE id = ?`,
        ).run(b.name, b.email, b.hasAccess ? 1 : 0, login.firebaseUid, login.validAfter, b.password ? 1 : 0, account.id);
      });
    } else {
      if (!b.password) throw bad('Set a login password for the teacher.');
      await acc.createAccount(
        {
          departmentId: t.department_id,
          name: b.name,
          email: b.email,
          password: b.password,
          role: 'teacher',
          isActive: b.hasAccess,
          teacherId: t.id,
        },
        updateProfile,
      );
    }
    res.json(out(db.prepare('SELECT * FROM teachers WHERE id = ?').get(t.id)));
  });

  // Also removes the teacher's classes and login (ON DELETE CASCADE).
  r.delete('/:id', requireRole('admin'), async (req, res) => {
    const t = find(req);
    const account = accountOf.get(t.id);
    db.prepare('DELETE FROM teachers WHERE id = ?').run(t.id);
    await acc.deleteLogins([account?.firebase_uid]);
    res.status(204).end();
  });

  return r;
};
