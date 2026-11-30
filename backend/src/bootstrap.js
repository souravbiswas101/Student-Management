const fs = require('node:fs');
const path = require('node:path');
const { openDb, seedDepartments } = require('./db');
const { createApp } = require('./app');
const { createFirebase, parseServiceAccount, DEFAULT_PROJECT } = require('./firebase');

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
 * Reads and checks DATABASE_URL (Supabase → Project Settings → Database →
 * Connection string → "Transaction pooler", port 6543). Throws a clear
 * message when it is missing or not a Postgres URL.
 */
function databaseConfig(env) {
  const url = (env.DATABASE_URL ?? '').trim();
  if (!url) {
    throw new Error('DATABASE_URL is not set. Copy the Supabase connection string (Project Settings → Database → Connection string → Transaction pooler) into backend/.env, and on Vercel into Settings → Environment Variables.');
  }
  if (!/^postgres(ql)?:\/\/[^/\s]+/i.test(url)) {
    throw new Error(`DATABASE_URL must start with postgresql:// (got "${url.slice(0, 20)}…").`);
  }
  if (/\[YOUR-PASSWORD\]/i.test(url)) {
    throw new Error('DATABASE_URL still contains [YOUR-PASSWORD] — put the database password in its place.');
  }
  const ca = (env.DATABASE_CA_CERT ?? '').trim().replace(/\\n/g, '\n') || null;
  return { url, ca };
}

/** Opens the database, seeds departments and returns the Express app. */
function buildApp() {
  loadEnvFile();
  const { url, ca } = databaseConfig(process.env);
  const config = {
    firebase: loadFirebase(),
    apiKey: process.env.API_KEY || null,
    storage: 'supabase',
    firebaseMode: process.env.FIREBASE_SERVICE_ACCOUNT ? 'full' : 'basic',
  };
  const db = openDb(url, { ca });
  seedDepartments(db);
  return createApp(db, config);
}

module.exports = { buildApp, loadEnvFile, databaseConfig };
