const express = require('express');
const { requireRole } = require('../auth');
const { bad, conflict, notFound } = require('../errors');
const { toUser, str, isEmail, requireFields } = require('../model');

/** Admin only: every account of the admin's department. */
module.exports = function userRoutes(db, acc) {
  const r = express.Router();
  r.use(requireRole('admin'));

  const find = (req) => {
    const u = db
      .prepare('SELECT * FROM users WHERE id = ? AND department_id = ?')
      .get(req.params.id, req.user.department_id);
    if (!u) throw notFound('Account not found.');
    if (u.is_super && !req.user.is_super) throw bad('Only the main admin can change the main admin account.');
    return u;
  };

  const activeAdmins = (deptId) =>
    db
      .prepare("SELECT COUNT(*) AS n FROM users WHERE department_id = ? AND role = 'admin' AND is_active = 1")
      .get(deptId).n;

  const ensureNotLastAdmin = (u) => {
    if (u.role === 'admin' && u.is_active && activeAdmins(u.department_id) <= 1) {
      throw bad('At least one active admin is required.');
    }
  };

  r.get('/', (req, res) => {
    const rows = db
      .prepare('SELECT * FROM users WHERE department_id = ? ORDER BY role, name')
      .all(req.user.department_id);
    res.json(rows.map((u) => toUser(u)));
  });

  // Create another admin (teachers come from /teachers, students self-register).
  r.post('/', async (req, res) => {
    requireFields(req.body, [['name', 'Name'], ['email', 'Email'], ['password', 'Password']]);
    if (!isEmail(str(req.body.email))) throw bad('Enter a valid email.');
    if (String(req.body.password).length < 6) throw bad('Password must be at least 6 characters.');
    if (db.prepare('SELECT 1 FROM users WHERE email = ?').get(str(req.body.email))) {
      throw conflict('This email is already registered.');
    }
    const id = await acc.createAccount({
      departmentId: req.user.department_id,
      name: str(req.body.name),
      email: str(req.body.email),
      password: String(req.body.password),
      role: 'admin',
    });
    res.status(201).json(toUser(db.prepare('SELECT * FROM users WHERE id = ?').get(id)));
  });

  // { isActive?: bool, password?: string }
  r.patch('/:id', async (req, res) => {
    const u = find(req);
    const change = {};
    if (typeof req.body.isActive === 'boolean' && req.body.isActive !== !!u.is_active) {
      if (u.id === req.user.id) throw bad('You cannot turn off your own access.');
      if (!req.body.isActive) ensureNotLastAdmin(u);
      change.isActive = req.body.isActive;
    }
    if (req.body.password != null) {
      if (String(req.body.password).length < 6) throw bad('Password must be at least 6 characters.');
      change.password = String(req.body.password);
    }
    if (Object.keys(change).length) {
      const login = await acc.updateLogin(u, change);
      db.prepare(
        `UPDATE users SET is_active = ?, firebase_uid = COALESCE(?, firebase_uid),
                tokens_valid_after = ?, password_hash = CASE WHEN ? THEN '' ELSE password_hash END
          WHERE id = ?`,
      ).run(
        (change.isActive ?? !!u.is_active) ? 1 : 0,
        login.firebaseUid,
        login.validAfter,
        change.password ? 1 : 0,
        u.id,
      );
    }
    res.json(toUser(db.prepare('SELECT * FROM users WHERE id = ?').get(u.id)));
  });

  r.delete('/:id', async (req, res) => {
    const u = find(req);
    if (u.id === req.user.id) throw bad('You cannot delete your own account.');
    if (u.role === 'teacher') throw bad('Delete the teacher from the Teachers list instead.');
    ensureNotLastAdmin(u);
    db.prepare('DELETE FROM users WHERE id = ?').run(u.id);
    await acc.deleteLogins([u.firebase_uid]);
    res.status(204).end();
  });

  return r;
};
