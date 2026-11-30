const fs = require('node:fs');
const path = require('node:path');
const { openDb, openTurso, seedDepartments } = require('./db');
const { createApp } = require('./app');
const { createFirebase, parseServiceAccount, DEFAULT_PROJECT } = require('./firebase');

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
 * Firebase Authentication. With FIREBASE_SERVICE_ACCOUNT (the service
 * account JSON, raw or base64) the backend can fully manage logins.
 * Without it the server still runs in "basic" mode (see firebase.js),
 * using FIREBASE_PROJECT_ID / FIREBASE_WEB_API_KEY or the app's defaults.
 */
function loadFirebase() {
  const serviceAccount = parseServiceAccount(process.env.FIREBASE_SERVICE_ACCOUNT);
  const fb = createFirebase({
    serviceAccount,
    projectId: process.env.FIREBASE_PROJECT_ID || DEFAULT_PROJECT.projectId,
    apiKey: process.env.FIREBASE_WEB_API_KEY || DEFAULT_PROJECT.apiKey,
  });
  if (!serviceAccount) {
    console.warn('FIREBASE_SERVICE_ACCOUNT is not set: Firebase basic mode (admins cannot change other users\' passwords).');
  }
  return fb;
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
    firebaseMode: process.env.FIREBASE_SERVICE_ACCOUNT ? 'full' : 'basic',
  };
  const db = openDatabase(dir);
  seedDepartments(db);
  return createApp(db, config);
}

module.exports = { buildApp, loadEnvFile };
