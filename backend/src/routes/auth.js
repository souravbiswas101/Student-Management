const express = require('express');
const { hashPassword, checkPassword, signToken, authenticate, ROLES } = require('../auth');
const { bad, conflict, HttpError } = require('../errors');
const { newId, toUser, toDepartment, str, isEmail, requireFields } = require('../model');

/**
 * Public:  GET /status, GET /departments, POST /setup (main admin, once), POST /login, POST /register
 * Logged in: GET /me, POST /change-password
 */
module.exports = function authRoutes(db, config) {
  const r = express.Router();
  const getDept = db.prepare('SELECT * FROM departments WHERE id = ?');
  const byEmail = db.prepare('SELECT * FROM users WHERE email = ?');

  const session = (user) => ({
    token: signToken(user, config),
    user: toUser(user, getDept.get(user.department_id)),
  });

  function validateAccount(body) {
    requireFields(body, [['name', 'Name'], ['email', 'Email'], ['password', 'Password']]);
    if (!isEmail(str(body.email))) throw bad('Enter a valid email.');
    if (String(body.password).length < 6) throw bad('Password must be at least 6 characters.');
  }

  function findDepartment(body) {
    const dept = body.departmentId
      ? getDept.get(Number(body.departmentId))
      : db.prepare('SELECT * FROM departments WHERE code = ? COLLATE NOCASE').get(str(body.departmentCode));
    if (!dept) throw bad('Choose a valid department.');
    return dept;
  }

  const anyAdmin = () => !!db.prepare("SELECT 1 FROM users WHERE role = 'admin'").get();

  // Departments for the login screen (+ whether the app needs first-time setup).
  r.get('/status', (_req, res) => {
    const depts = db
      .prepare(
        `SELECT d.*, (SELECT COUNT(*) FROM users u
                       WHERE u.department_id = d.id AND u.role = 'admin') AS admins
           FROM departments d ORDER BY d.faculty, d.name`,
      )
      .all();
    res.json({
      needsSetup: !anyAdmin(),
      departments: depts.map((d) => ({ ...toDepartment(d), hasAdmin: d.admins > 0 })),
    });
  });

  r.get('/departments', (_req, res) => {
    res.json(db.prepare('SELECT * FROM departments ORDER BY faculty, name').all().map(toDepartment));
  });

  // First-time setup: the university's main admin (only while no admin exists).
  // Department admins are added later by the main admin.
  r.post('/setup', (req, res) => {
    validateAccount(req.body);
    if (anyAdmin()) throw conflict('EduTrack is already set up. Please log in.');
    const dept = findDepartment(req.body);
    if (byEmail.get(str(req.body.email))) throw conflict('This email is already registered.');
    const id = newId('usr');
    db.prepare(
      `INSERT INTO users (id, department_id, name, email, password_hash, role, is_super)
       VALUES (?, ?, ?, ?, ?, 'admin', 1)`,
    ).run(id, dept.id, str(req.body.name), str(req.body.email), hashPassword(req.body.password));
    res.status(201).json(session(db.prepare('SELECT * FROM users WHERE id = ?').get(id)));
  });

  // Students create their own account; Admin can turn it off later.
  r.post('/register', (req, res) => {
    validateAccount(req.body);
    const dept = findDepartment(req.body);
    if (byEmail.get(str(req.body.email))) throw conflict('This email is already registered.');
    const id = newId('usr');
    db.prepare(
      `INSERT INTO users (id, department_id, name, email, password_hash, role)
       VALUES (?, ?, ?, ?, ?, 'student')`,
    ).run(id, dept.id, str(req.body.name), str(req.body.email), hashPassword(req.body.password));
    res.status(201).json(session(db.prepare('SELECT * FROM users WHERE id = ?').get(id)));
  });

  r.post('/login', (req, res) => {
    const email = str(req.body.email);
    const password = String(req.body.password ?? '');
    const role = str(req.body.role);
    const user = email ? byEmail.get(email) : null;
    if (!user || !checkPassword(password, user.password_hash)) {
      throw new HttpError(401, 'Wrong email or password.');
    }
    if (role && ROLES.includes(role) && user.role !== role) {
      const label = role[0].toUpperCase() + role.slice(1);
      throw new HttpError(403, `This is not a ${label} account.`);
    }
    if (!user.is_active) {
      throw new HttpError(403, 'Your access is disabled. Please contact the admin.');
    }
    // Logging in "from" a department: the account must belong to it
    // (the main admin may log in from any department).
    const deptId = Number(req.body.departmentId);
    if (deptId && !user.is_super && user.department_id !== deptId) {
      const home = getDept.get(user.department_id);
      throw new HttpError(403, `This account belongs to ${home ? home.name : 'another department'}. Choose that department and try again.`);
    }
    res.json(session(user));
  });

  r.get('/me', authenticate(db, config), (req, res) => {
    res.json(toUser(req.user, getDept.get(req.user.department_id)));
  });

  r.post('/change-password', authenticate(db, config), (req, res) => {
    const { currentPassword, newPassword } = req.body;
    if (!checkPassword(String(currentPassword ?? ''), req.user.password_hash)) {
      throw bad('Current password is wrong.');
    }
    if (String(newPassword ?? '').length < 6) throw bad('Password must be at least 6 characters.');
    db.prepare(
      'UPDATE users SET password_hash = ?, token_version = token_version + 1 WHERE id = ?',
    ).run(hashPassword(newPassword), req.user.id);
    res.json(session(db.prepare('SELECT * FROM users WHERE id = ?').get(req.user.id)));
  });

  return r;
};
