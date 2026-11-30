const fs = require('node:fs');
const path = require('node:path');
const { DatabaseSync } = require('node:sqlite');

/**
 * Every row of teachers / courses / schedules / exams belongs to one
 * department, so adding the other departments later is just more data:
 * drop a JSON file in seed/departments/ (see psy.json) and restart.
 */
const SCHEMA = `
CREATE TABLE IF NOT EXISTS departments (
  id        INTEGER PRIMARY KEY AUTOINCREMENT,
  code      TEXT NOT NULL UNIQUE,
  name      TEXT NOT NULL,
  faculty   TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS teachers (
  id            TEXT PRIMARY KEY,
  department_id INTEGER NOT NULL REFERENCES departments(id),
  name          TEXT NOT NULL,
  email         TEXT NOT NULL,
  designation   TEXT NOT NULL DEFAULT 'Lecturer',
  phone         TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS users (
  id            TEXT PRIMARY KEY,
  department_id INTEGER NOT NULL REFERENCES departments(id),
  name          TEXT NOT NULL,
  email         TEXT NOT NULL UNIQUE COLLATE NOCASE,
  password_hash TEXT NOT NULL,
  role          TEXT NOT NULL CHECK (role IN ('admin', 'teacher', 'student')),
  is_active     INTEGER NOT NULL DEFAULT 1,
  teacher_id    TEXT REFERENCES teachers(id) ON DELETE CASCADE,
  token_version INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS courses (
  department_id INTEGER NOT NULL REFERENCES departments(id),
  code          TEXT NOT NULL COLLATE NOCASE,
  title         TEXT NOT NULL,
  credit        REAL NOT NULL,
  marks         INTEGER NOT NULL DEFAULT 100,
  semester      INTEGER NOT NULL,
  description   TEXT NOT NULL DEFAULT '',
  PRIMARY KEY (department_id, code)
);

CREATE TABLE IF NOT EXISTS schedules (
  id            TEXT PRIMARY KEY,
  department_id INTEGER NOT NULL REFERENCES departments(id),
  course_code   TEXT NOT NULL COLLATE NOCASE,
  teacher_id    TEXT NOT NULL REFERENCES teachers(id) ON DELETE CASCADE,
  day           TEXT NOT NULL,
  start_minutes INTEGER NOT NULL,
  end_minutes   INTEGER NOT NULL,
  room          TEXT NOT NULL,
  FOREIGN KEY (department_id, course_code)
    REFERENCES courses(department_id, code) ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS exams (
  id            TEXT PRIMARY KEY,
  department_id INTEGER NOT NULL REFERENCES departments(id),
  course_code   TEXT NOT NULL COLLATE NOCASE,
  type          TEXT NOT NULL CHECK (type IN ('mid', 'final')),
  date          TEXT NOT NULL,
  start_minutes INTEGER NOT NULL,
  end_minutes   INTEGER NOT NULL,
  room          TEXT NOT NULL DEFAULT '',
  note          TEXT NOT NULL DEFAULT '',
  FOREIGN KEY (department_id, course_code)
    REFERENCES courses(department_id, code) ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_schedules_dept ON schedules(department_id);
CREATE INDEX IF NOT EXISTS idx_exams_dept ON exams(department_id);
CREATE INDEX IF NOT EXISTS idx_teachers_dept ON teachers(department_id);
`;

/** A local SQLite file (or ':memory:'). */
function openDb(file) {
  if (file !== ':memory:') fs.mkdirSync(path.dirname(file), { recursive: true });
  const db = new DatabaseSync(file);
  db.exec('PRAGMA foreign_keys = ON;');
  db.exec('PRAGMA journal_mode = WAL;');
  return initDb(db);
}

/** The permanent hosted database on Turso (see turso.js). */
function openTurso(url, authToken) {
  const { TursoDatabase } = require('./turso');
  return initDb(new TursoDatabase(url, authToken));
}

/** Creates missing tables and upgrades old ones. Safe to run every start. */
function initDb(db) {
  db.exec(SCHEMA);
  migrate(db);
  return db;
}

/**
 * Upgrades older databases in place.
 * - users.is_super: the university-wide "main admin" who adds departments
 *   and their admins. If none exists yet, the first admin ever created
 *   becomes the main admin.
 * - users.firebase_uid / tokens_valid_after: login moved to Firebase Auth.
 */
function migrate(db) {
  const cols = db.prepare('PRAGMA table_info(users)').all().map((c) => c.name);
  if (!cols.includes('is_super')) {
    db.exec('ALTER TABLE users ADD COLUMN is_super INTEGER NOT NULL DEFAULT 0');
  }
  // Firebase Authentication: the linked Firebase login, and the time
  // before which sessions no longer count (password changed / access off).
  if (!cols.includes('firebase_uid')) {
    db.exec('ALTER TABLE users ADD COLUMN firebase_uid TEXT');
  }
  if (!cols.includes('tokens_valid_after')) {
    db.exec('ALTER TABLE users ADD COLUMN tokens_valid_after INTEGER NOT NULL DEFAULT 0');
  }
  db.exec('CREATE UNIQUE INDEX IF NOT EXISTS users_firebase_uid ON users(firebase_uid)');
  const hasSuper = db.prepare('SELECT 1 FROM users WHERE is_super = 1').get();
  if (!hasSuper) {
    db.prepare(
      `UPDATE users SET is_super = 1 WHERE rowid =
         (SELECT rowid FROM users WHERE role = 'admin' ORDER BY rowid LIMIT 1)`,
    ).run();
  }
}

/** Runs [fn] inside a transaction; rolls back if it throws. */
function tx(db, fn) {
  db.exec('BEGIN');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (e) {
    db.exec('ROLLBACK');
    throw e;
  }
}

/**
 * Loads every seed/departments/*.json file. A department is created once;
 * its syllabus courses are added only if missing (admin edits are kept).
 */
function seedDepartments(db, dir = path.join(__dirname, '..', 'seed', 'departments')) {
  if (!fs.existsSync(dir)) return;
  const files = fs.readdirSync(dir).filter((f) => f.endsWith('.json')).sort();
  for (const file of files) {
    const data = JSON.parse(fs.readFileSync(path.join(dir, file), 'utf8'));
    tx(db, () => {
      db.prepare(
        'INSERT OR IGNORE INTO departments (code, name, faculty) VALUES (?, ?, ?)',
      ).run(data.code, data.name, data.faculty ?? '');
      const { id } = db.prepare('SELECT id FROM departments WHERE code = ?').get(data.code);
      // Only add the courses that are missing (one query instead of one per
      // course — matters on Turso, where each query is a network call).
      const have = new Set(
        db.prepare('SELECT code FROM courses WHERE department_id = ?').all(id)
          .map((r) => r.code.toUpperCase()),
      );
      const insert = db.prepare(
        `INSERT OR IGNORE INTO courses
           (department_id, code, title, credit, marks, semester, description)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
      );
      for (const c of data.courses ?? []) {
        if (have.has(String(c.code).toUpperCase())) continue;
        insert.run(id, c.code, c.title, c.credit, c.marks ?? 100, c.semester, c.description ?? '');
      }
    });
  }
}

module.exports = { openDb, openTurso, initDb, tx, seedDepartments };
