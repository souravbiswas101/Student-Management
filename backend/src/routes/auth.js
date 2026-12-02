const express = require('express');
const { checkPassword, authenticate, verifyLogin, linkByEmail, accounts, ROLES, NO_ACCOUNT } = require('../auth');
const { tx } = require('../db');
const { newId } = require('../model');
const { bad, conflict, HttpError } = require('../errors');
const { toUser, toDepartment, str, isEmail, requireFields } = require('../model');

/**
 * Logging in happens in the app with Firebase Authentication; the app then
 * sends the Firebase ID token as "Authorization: Bearer <token>".
 *
 * Public:  GET /status, GET /departments,
 *          POST /setup (main admin, once), POST /register (student),
 *          POST /migrate (moves a pre-Firebase account to Firebase)
 * Logged in: POST /session (checks role + department after login), GET /me,
 *            POST /google (student sign-up with a Google login)
 */
module.exports = function authRoutes(db, config) {
  const r = express.Router();
  const acc = accounts(db, config.firebase);
  const getDept = db.prepare('SELECT * FROM departments WHERE id = ?');
  const byEmail = db.prepare('SELECT * FROM users WHERE email = ?');
  const byId = db.prepare('SELECT * FROM users WHERE id = ?');

  const userOut = (user) => ({ user: toUser(user, getDept.get(user.department_id)) });

  function validateAccount(body) {
    requireFields(body, [['name', 'Name'], ['email', 'Email'], ['password', 'Password']]);
    if (!isEmail(str(body.email))) throw bad('Enter a valid email.');
    if (String(body.password).length < 6) throw bad('Password must be at least 6 characters.');
  }

  function findDepartment(body) {
    const dept = body.departmentId
      ? getDept.get(Number(body.departmentId))
      : db.prepare('SELECT * FROM departments WHERE code = ?').get(str(body.departmentCode));
    if (!dept) throw bad('Choose a valid department.');
    return dept;
  }

  const hasDepartment = (body) => !!(body.departmentId || str(body.departmentCode));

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
  // Department admins are added later by the main admin. The app signs in
  // with Firebase afterwards.
  r.post('/setup', async (req, res) => {
    validateAccount(req.body);
    if (anyAdmin()) throw conflict('EduTrack is already set up. Please log in.');
    const email = str(req.body.email);
    if (byEmail.get(email)) throw conflict('This email is already registered.');
    // The Firebase call above takes a while, so a second setup request can
    // pass the first check meanwhile. Check again inside the transaction
    // that saves the account (createAccount then removes the new login).
    const id = await acc.createAccount(
      {
        // The main admin belongs to no department: it creates departments
        // and manages accounts, and never works inside a department.
        departmentId: null,
        name: str(req.body.name),
        email,
        password: String(req.body.password),
        role: 'admin',
        isSuper: true,
      },
      () => {
        if (anyAdmin()) throw conflict('EduTrack is already set up. Please log in.');
      },
    );
    res.status(201).json(userOut(byId.get(id)));
  });

  // Students create their own account; Admin can turn it off later.
  // The department is optional: without one the student can still log in
  // and search every department (GET /explore).
  r.post('/register', async (req, res) => {
    validateAccount(req.body);
    const dept = hasDepartment(req.body) ? findDepartment(req.body) : null;
    const email = str(req.body.email);
    if (byEmail.get(email)) throw conflict('This email is already registered.');
    const id = await acc.createAccount({
      departmentId: dept?.id ?? null,
      name: str(req.body.name),
      email,
      password: String(req.body.password),
      role: 'student',
      // The main admin checks new accounts first (Accounts → Waiting).
      isApproved: false,
    });
    res.status(201).json(userOut(byId.get(id)));
  });

  // Accounts made before Firebase: when Firebase says "no such login", the
  // app sends the email + password here once. If they match the old
  // password, a Firebase login with the same password is created.
  r.post('/migrate', async (req, res) => {
    const user = byEmail.get(str(req.body.email));
    const password = String(req.body.password ?? '');
    if (!user || user.firebase_uid || !checkPassword(password, user.password_hash)) {
      throw new HttpError(401, 'Wrong email or password.');
    }
    const login = await acc.createLogin({
      email: user.email,
      password,
      name: user.name,
      isActive: !!user.is_active,
    });
    db.prepare("UPDATE users SET firebase_uid = ?, password_hash = '' WHERE id = ?").run(login.uid, user.id);
    res.json({ ok: true });
  });

  // Called right after a Firebase login: is this the right role and
  // department? (The main admin may log in from any department.)
  r.post('/session', authenticate(db, config.firebase), (req, res) => {
    const user = req.user;
    const role = str(req.body.role);
    if (role && ROLES.includes(role) && user.role !== role) {
      const label = role[0].toUpperCase() + role.slice(1);
      throw new HttpError(403, `This is not a ${label} account.`);
    }
    const deptId = Number(req.body.departmentId);
    if (deptId && !user.is_super && user.department_id !== deptId) {
      const home = getDept.get(user.department_id);
      throw new HttpError(403, `This account belongs to ${home ? home.name : 'another department'}. Choose that department and try again.`);
    }
    res.json(userOut(user));
  });

  // "Continue with Google": the app has already signed in to Firebase with
  // Google. Body: { role: 'student' | 'admin', departmentId }.
  // If this Google login has no EduTrack account yet:
  //  - student → a student account in the chosen department;
  //  - admin   → only while EduTrack has no admin at all (first-time
  //              setup, like POST /setup): the university's main admin.
  // Teachers and later admins are never made here (the admin adds them).
  r.post('/google', verifyLogin(config.firebase), (req, res) => {
    const claims = req.claims;
    const linked = db.prepare('SELECT * FROM users WHERE firebase_uid = ?').get(claims.uid)
      ?? linkByEmail(db, claims);
    if (linked) return res.json(userOut(linked));
    const role = str(req.body.role) || 'student';
    if (role !== 'student' && role !== 'admin') throw new HttpError(401, NO_ACCOUNT);
    if (role === 'admin' && anyAdmin()) throw new HttpError(401, NO_ACCOUNT);
    if (!claims.email) throw bad('This Google account has no email address.');
    if (byEmail.get(claims.email)) {
      throw conflict('This email is already registered. Log in with your email and password.');
    }
    // A student may sign up without a department; the main admin has none.
    const dept = role === 'student' && hasDepartment(req.body) ? findDepartment(req.body) : null;
    const id = newId('usr');
    const name = str(req.body.name) || str(claims.name) || claims.email.split('@')[0];
    tx(db, () => {
      // Checked again inside the transaction: two first-time setups at once.
      if (role === 'admin' && anyAdmin()) throw new HttpError(401, NO_ACCOUNT);
      db.prepare(
        `INSERT INTO users (id, department_id, name, email, password_hash, role, is_active, is_super,
                            firebase_uid, is_approved, created_at)
         VALUES (?, ?, ?, ?, '', ?, 1, ?, ?, ?, ?)`,
      ).run(id, dept?.id ?? null, name, claims.email, role, role === 'admin' ? 1 : 0, claims.uid,
        role === 'admin' ? 1 : 0, Date.now());
    });
    res.status(201).json(userOut(byId.get(id)));
  });

  r.get('/me', authenticate(db, config.firebase), (req, res) => {
    res.json(toUser(req.user, getDept.get(req.user.department_id)));
  });

  return r;
};
