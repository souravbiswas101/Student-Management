const express = require('express');
const cors = require('cors');
const { authenticate, requireRole, accounts } = require('./auth');
const { convertFile } = require('./importers');
const { bad } = require('./errors');
const { HttpError } = require('./errors');
const { tx } = require('./db');

/** Request body limit — matches Vercel's 4.5 MB function payload limit. */
const MAX_BODY = '4.5mb';
const TOO_BIG = 'The file is too big (max about 3 MB). Split it or remove extra pages, then try again.';

/**
 * Builds the API. Every route below /api (except /api/auth/*) needs a
 * Firebase ID token, and only sees data of the logged-in user's department.
 * config.firebase verifies tokens and manages logins (see firebase.js).
 *
 *   admin   → full CRUD on syllabus, teachers, routine, exams, accounts
 *   teacher → read only
 *   student → read only
 */
const PENDING = 'Your account is waiting for approval by the main admin.';
const SUPER_ONLY = 'The main admin manages departments and accounts only.';
const SUPER_PATHS = ['/departments', '/accounts', '/import/convert'];

function createApp(db, config) {
  const app = express();
  app.use(cors());
  // Print every request (who, what, result) so phone problems show up in
  // the terminal too. Off in tests.
  if (config.logRequests ?? process.env.NODE_ENV !== 'test') {
    app.use((req, res, next) => {
      const start = Date.now();
      res.on('finish', () => {
        const time = new Date().toLocaleTimeString();
        const ip = (req.ip || '').replace('::ffff:', '');
        console.log(
          `${time}  ${ip}  ${req.method} ${req.originalUrl} → ${res.statusCode} (${Date.now() - start}ms)`,
        );
      });
      next();
    });
  }
  // Files come in as base64 (+33%). Vercel refuses request bodies over
  // 4.5 MB before they reach us, so a file can be about 3 MB at most; the
  // app checks that too (csv_upload_screen.dart → maxUploadBytes).
  app.use(express.json({ limit: MAX_BODY }));

  app.get('/api/health', (_req, res) => res.json({ ok: true, storage: config.storage ?? 'local', firebase: config.firebaseMode ?? 'full' }));

  // When API_KEY is set, every other request must send it as "X-API-Key".
  if (config.apiKey) {
    app.use('/api', (req, _res, next) => {
      if (req.method === 'OPTIONS' || req.get('x-api-key') === config.apiKey) return next();
      next(new HttpError(401, 'Invalid or missing API key.'));
    });
  }
  app.use('/api/auth', require('./routes/auth')(db, config));

  const api = express.Router();
  const acc = accounts(db, config.firebase);
  api.use(authenticate(db, config.firebase));
  api.use((req, _res, next) => {
    const user = req.user;
    // Self-registered accounts wait for the main admin first.
    if (!user.is_approved) return next(new HttpError(403, PENDING));
    // The main admin only creates departments and manages accounts; it never
    // works inside a department (courses, routine, teachers, ...).
    if (user.is_super) {
      const allowed = SUPER_PATHS.some((p) => req.path === p || req.path.startsWith(`${p}/`));
      if (!allowed) return next(new HttpError(403, SUPER_ONLY));
      return next();
    }
    // Without a department (a student who skipped it): search only.
    if (user.department_id == null && !req.path.startsWith('/explore')) {
      return next(bad('Your account has no department yet. Ask the main admin to set one.'));
    }
    next();
  });
  api.use('/accounts', require('./routes/accounts')(db, acc));
  api.use('/users', require('./routes/users')(db, acc));
  api.use('/teachers', require('./routes/teachers')(db, acc));
  api.use('/courses', require('./routes/courses')(db));
  api.use('/schedules', require('./routes/routine')(db));
  api.use('/exams', require('./routes/exams')(db));
  api.use('/search', require('./routes/search')(db));
  api.use('/departments', require('./routes/departments')(db, acc));
  api.use('/explore', require('./routes/explore')(db));

  /**
   * Admin: read any file (CSV, Excel, Word, PDF, text, JSON) and turn it
   * into upload CSV. Body: { kind: 'routine'|'syllabus'|'departments',
   * fileName, data: <base64> }. Nothing is saved here — the app shows the
   * result so the admin can check it before uploading.
   */
  api.post('/import/convert', requireRole('admin'), (req, res) => {
    const { kind, fileName } = req.body;
    if (req.user.is_super && kind !== 'departments') throw new HttpError(403, SUPER_ONLY);
    if (typeof req.body.data !== 'string' || !req.body.data) throw bad('No file was sent.');
    const buf = Buffer.from(req.body.data, 'base64');
    const teachers = db
      .prepare('SELECT name, email FROM teachers WHERE department_id = ?')
      .all(req.user.department_id);
    res.json(convertFile(String(kind), String(fileName ?? 'file'), buf, { teachers }));
  });

  // Admin: wipe the department's teachers, routine and exams (syllabus stays).
  api.post('/admin/erase', requireRole('admin'), async (req, res) => {
    const dept = req.user.department_id;
    const logins = db
      .prepare("SELECT firebase_uid FROM users WHERE department_id = ? AND role = 'teacher'")
      .all(dept)
      .map((u) => u.firebase_uid);
    tx(db, () => {
      db.prepare('DELETE FROM exams WHERE department_id = ?').run(dept);
      db.prepare('DELETE FROM schedules WHERE department_id = ?').run(dept);
      db.prepare('DELETE FROM teachers WHERE department_id = ?').run(dept);
    });
    await acc.deleteLogins(logins);
    res.json({ ok: true });
  });

  app.use('/api', api);

  app.use((_req, _res, next) => next(new HttpError(404, 'Not found.')));

  // eslint-disable-next-line no-unused-vars
  app.use((err, _req, res, _next) => {
    if (err.type === 'entity.too.large') {
      return res.status(413).json({ error: TOO_BIG });
    }
    if (err.type === 'entity.parse.failed') {
      return res.status(400).json({ error: 'Invalid JSON body.' });
    }
    if (err instanceof HttpError) {
      return res.status(err.status).json({ error: err.message, details: err.details });
    }
    // Postgres SQLSTATE class 23 = a unique / foreign key / check rule.
    if (err.isDbError && String(err.code).startsWith('23')) {
      return res.status(409).json({ error: 'This conflicts with existing data.' });
    }
    console.error(err);
    res.status(500).json({ error: 'Server error. Please try again.' });
  });

  return app;
}

module.exports = { createApp, TOO_BIG };
