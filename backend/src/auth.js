const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const { HttpError } = require('./errors');

const ROLES = ['admin', 'teacher', 'student'];

function hashPassword(password) {
  return bcrypt.hashSync(password, 10);
}

function checkPassword(password, hash) {
  return bcrypt.compareSync(password, hash);
}

function signToken(user, config) {
  return jwt.sign(
    {
      role: user.role,
      dept: user.department_id,
      ver: user.token_version,
    },
    config.jwtSecret,
    { subject: user.id, expiresIn: config.jwtExpiresIn, algorithm: 'HS256' },
  );
}

/**
 * Reads "Authorization: Bearer <jwt>", verifies it, and loads the user.
 * The user is re-read on every request, so when Admin turns access off
 * (or changes the password) old tokens stop working immediately.
 */
function authenticate(db, config) {
  const findUser = db.prepare('SELECT * FROM users WHERE id = ?');
  const findDept = db.prepare('SELECT id FROM departments WHERE id = ?');
  return (req, _res, next) => {
    const header = req.get('authorization') ?? '';
    const [scheme, token] = header.split(' ');
    if (scheme !== 'Bearer' || !token) {
      return next(new HttpError(401, 'Please log in.'));
    }
    let payload;
    try {
      payload = jwt.verify(token, config.jwtSecret, { algorithms: ['HS256'] });
    } catch {
      return next(new HttpError(401, 'Session expired. Please log in again.'));
    }
    const user = findUser.get(payload.sub);
    if (!user) return next(new HttpError(401, 'Your account was removed.'));
    if (user.token_version !== payload.ver) {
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
  };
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

module.exports = { ROLES, hashPassword, checkPassword, signToken, authenticate, requireRole, requireSuper };
