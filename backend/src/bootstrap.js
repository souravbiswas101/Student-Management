const fs = require('node:fs');
const path = require('node:path');
const { openDb, openTurso, seedDepartments } = require('./db');
const { createApp } = require('./app');
const { createFirebase, parseServiceAccount } = require('./firebase');

/** True when running as a Vercel serverless function. */
const onVercel = Boolean(process.env.VERCEL);

/**
 * Loads backend/.env (if present) into process.env. Values already set in
 * the real environment (e.g. Vercel → Settings → Environment Variables) win.
 */
function loadEnvFile() {
  const file = path.join(__dirname, '..', '.env');
  if (fs.existsSync(file) && typeof process.loadEnvFile === 'function') {
    process.loadEnvFile(file);
  }
}

/**
 * On Vercel the project folder is read-only — only /tmp can be written.
 * NOTE: /tmp is wiped whenever Vercel starts a fresh instance, so SQLite
 * data there is NOT permanent.
 */
function dataDir() {
  if (process.env.DATA_DIR) return process.env.DATA_DIR;
  return onVercel ? '/tmp/edutrack' : path.join(__dirname, '..', 'data');
}

/**
 * Firebase Authentication. FIREBASE_SERVICE_ACCOUNT holds the service
 * account JSON (Firebase console → Project settings → Service accounts →
 * Generate new private key), raw or base64-encoded.
 */
function loadFirebase() {
  const sa = parseServiceAccount(process.env.FIREBASE_SERVICE_ACCOUNT);
  if (!sa) {
    throw new Error(
      'FIREBASE_SERVICE_ACCOUNT is not set. Put the Firebase service account JSON in backend/.env '
        + '(or Vercel → Settings → Environment Variables) — see backend/README.md.',
    );
  }
  return createFirebase(sa);
}

/**
 * Turso (permanent) when TURSO_DATABASE_URL is set, otherwise a local
 * SQLite file. On Vercel a local file lives in /tmp and is wiped often,
 * so Turso is required there.
 */
function openDatabase(dir) {
  const url = process.env.TURSO_DATABASE_URL;
  if (url) return openTurso(url, process.env.TURSO_AUTH_TOKEN);
  if (onVercel) {
    throw new Error('TURSO_DATABASE_URL is not set. Add TURSO_DATABASE_URL and TURSO_AUTH_TOKEN in Vercel → Settings → Environment Variables, then redeploy.');
  }
  return openDb(process.env.DB_FILE ?? path.join(dir, 'edutrack.db'));
}

/** Opens the database, seeds departments and returns the Express app. */
function buildApp() {
  loadEnvFile();
  const dir = dataDir();
  fs.mkdirSync(dir, { recursive: true });
  const config = {
    firebase: loadFirebase(),
    apiKey: process.env.API_KEY || null,
    storage: process.env.TURSO_DATABASE_URL ? 'turso' : 'local',
  };
  const db = openDatabase(dir);
  seedDepartments(db);
  return createApp(db, config);
}

module.exports = { buildApp, loadEnvFile };
