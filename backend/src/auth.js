const bcrypt = require('bcryptjs');
const { HttpError, conflict } = require('./errors');
const { newId } = require('./model');
const { tx } = require('./db');

const ROLES = ['admin', 'teacher', 'student'];

/** Old (pre-Firebase) password check — only used to move old accounts over. */
function checkPassword(password, hash) {
  return Boolean(hash) && bcrypt.compareSync(password, hash);
}

/**
 * Login accounts live in Firebase Authentication; the users table keeps
 * the EduTrack side (role, department, access) and links to Firebase by
 * users.firebase_uid. These helpers keep both in step.
 */
function accounts(db, firebase) {
  const byUid = db.prepare('SELECT id FROM users WHERE firebase_uid = ?');

  /** Makes the Firebase login. Returns { uid, reused }. */
  async function createLogin({ email, password, name, isActive = true }) {
    try {
      const uid = await firebase.createUser({ email, password, displayName: name, disabled: !isActive });
      return { uid, reused: false };
    } catch (e) {
      if (e.firebaseCode !== 'EMAIL_EXISTS') throw e;
      // Callers check the users table first, so this is a leftover Firebase
      // login (deleted account, or someone signed up outside the app):
      // take it over with the password the admin chose.
      const uid = await firebase.findUidByEmail(email, password);
      if (uid && byUid.get(uid)) throw conflict('This email is already registered.');
      if (!uid) {
        throw conflict(
          firebase.canManage
            ? 'This email is already registered.'
            : 'This email already has a Firebase login with a different password. Use that password, or remove the login in Firebase console → Authentication.',
        );
      }
      if (firebase.canManage) {
        await firebase.updateUser(uid, { password, displayName: name, disabled: !isActive, revoke: true });
      }
      return { uid, reused: true };
    }
  }

  /**
   * Creates the Firebase login, then the users row (plus anything [inTx]
   * adds in the same transaction). Returns the new user id.
   */
  async function createAccount(
    { departmentId, name, email, password, role, isActive = true, isSuper = false, teacherId = null },
    inTx = () => {},
  ) {
    const login = await createLogin({ email, password, name, isActive });
    const id = newId('usr');
    try {
      tx(db, () => {
        inTx();
        db.prepare(
          `INSERT INTO users (id, department_id, name, email, password_hash, role, is_active, is_super, teacher_id, firebase_uid)
           VALUES (?, ?, ?, ?, '', ?, ?, ?, ?, ?)`,
        ).run(id, departmentId, name, email, role, isActive ? 1 : 0, isSuper ? 1 : 0, teacherId, login.uid);
      });
    } catch (e) {
      if (!login.reused) await firebase.deleteUser(login.uid).catch(() => {});
      throw e;
    }
    return id;
  }

  /**
   * Updates the Firebase login of [user] ({ email?, password?, name?, isActive? }).
   * A new password or turning access off also ends the user's current
   * sessions. Returns { firebaseUid, validAfter } for the caller to save.
   */
  async function updateLogin(user, { email, password, name, isActive }) {
    const revoke = Boolean(password) || (isActive === false && !!user.is_active);
    const validAfter = revoke ? Math.floor(Date.now() / 1000) : (user.tokens_valid_after ?? 0);
    if (user.firebase_uid) {
      await firebase.updateUser(user.firebase_uid, {
        email: email && email.toLowerCase() !== user.email.toLowerCase() ? email : null,
        password: password || null,
        displayName: name ?? null,
        disabled: isActive == null ? null : !isActive,
        revoke,
      });
      return { firebaseUid: user.firebase_uid, validAfter };
    }
    // Old account not moved to Firebase yet: a new password moves it now.
    if (password) {
      const login = await createLogin({
        email: email ?? user.email,
        password,
        name: name ?? user.name,
        isActive: isActive ?? !!user.is_active,
      });
      return { firebaseUid: login.uid, validAfter };
    }
    return { firebaseUid: null, validAfter };
  }

  /** Removes Firebase logins (best effort — the users rows are already gone). */
  async function deleteLogins(uids) {
    await Promise.all(
      uids.filter(Boolean).map((uid) =>
        firebase.deleteUser(uid).catch((e) => console.error(`Firebase: could not delete ${uid}: ${e.message}`)),
      ),
    );
  }

  return { createLogin, createAccount, updateLogin, deleteLogins };
}

/**
 * Reads "Authorization: Bearer <Firebase ID token>", verifies it with
 * Firebase, and loads the EduTrack user linked to that login.
 * The user is re-read on every request, so when Admin turns access off
 * (or changes the password) the app is logged out immediately.
 */
/**
 * Only checks the Firebase ID token and puts its claims in req.claims
 * (no EduTrack account needed) — for Google sign-up.
 */
function verifyLogin(firebase) {
  return async (req, _res, next) => {
    const header = req.get('authorization') ?? '';
    const [scheme, token] = header.split(' ');
    if (scheme !== 'Bearer' || !token) {
      return next(new HttpError(401, 'Please log in.'));
    }
    try {
      req.claims = await firebase.verifyIdToken(token);
      next();
    } catch (e) {
      if (e instanceof HttpError) return next(e);
      console.error(e);
      next(new HttpError(503, 'Could not check the login right now. Please try again.'));
    }
  };
}

function authenticate(db, firebase) {
  const findUser = db.prepare('SELECT * FROM users WHERE firebase_uid = ?');
  const findDept = db.prepare('SELECT id FROM departments WHERE id = ?');
  const verify = verifyLogin(firebase);
  return (req, res, next) => verify(req, res, (err) => {
    if (err) return next(err);
    const claims = req.claims;
    const user = findUser.get(claims.uid) ?? linkByEmail(db, claims);
    if (!user) return next(new HttpError(401, NO_ACCOUNT));
    if (claims.authTime < (user.tokens_valid_after ?? 0)) {
      return next(new HttpError(401, 'Session expired. Please log in again.'));
    }
    if (!user.is_active) {
      return next(new HttpError(401, 'Your access is disabled. Please contact the admin.'));
    }
    // The main admin can work inside any department by sending
    // "X-Department-Id"; everyone else always sees their own department.
    const asDept = Number(req.get('x-department-id'));
    if (user.is_super && asDept && asDept !== user.department_id) {
      if (!findDept.get(asDept)) return next(new HttpError(404, 'Department not found.'));
      req.user = { ...user, home_department_id: user.department_id, department_id: asDept };
    } else {
      req.user = user;
    }
    next();
  });
}

const NO_ACCOUNT = 'This login has no EduTrack account. Please contact the admin.';

/**
 * A Google login (verified email) for an account that has no Firebase
 * login linked yet (made before Firebase): link it now. Returns the user
 * or undefined.
 */
function linkByEmail(db, claims) {
  if (!claims.email || !claims.emailVerified) return undefined;
  const user = db.prepare('SELECT * FROM users WHERE email = ? AND firebase_uid IS NULL').get(claims.email);
  if (!user) return undefined;
  db.prepare("UPDATE users SET firebase_uid = ?, password_hash = '' WHERE id = ?").run(claims.uid, user.id);
  return { ...user, firebase_uid: claims.uid, password_hash: '' };
}

/** Only the university-wide main admin. */
function requireSuper(req, _res, next) {
  if (!req.user || !req.user.is_super) {
    return next(new HttpError(403, 'Only the main admin can do this.'));
  }
  next();
}

/** Allows only the given roles, e.g. requireRole('admin'). */
function requireRole(...roles) {
  return (req, _res, next) => {
    if (!req.user || !roles.includes(req.user.role)) {
      return next(new HttpError(403, 'You do not have permission to do this.'));
    }
    next();
  };
}

module.exports = { ROLES, NO_ACCOUNT, checkPassword, accounts, authenticate, verifyLogin, linkByEmail, requireRole, requireSuper };
