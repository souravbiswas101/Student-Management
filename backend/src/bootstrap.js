const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { openDb, seedDepartments } = require('./db');
const { createApp } = require('./app');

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

/** Uses JWT_SECRET if set, otherwise creates one and keeps it in data/. */
function loadSecret(dir) {
  if (process.env.JWT_SECRET) return process.env.JWT_SECRET;
  if (onVercel) {
    // Each serverless instance would make its own secret and log people out.
    throw new Error('JWT_SECRET is not set. Add it in Vercel → Project → Settings → Environment Variables, then redeploy.');
  }
  const file = path.join(dir, '.jwt_secret');
  if (fs.existsSync(file)) return fs.readFileSync(file, 'utf8').trim();
  const secret = crypto.randomBytes(48).toString('hex');
  fs.writeFileSync(file, secret, { mode: 0o600 });
  return secret;
}

/** Opens the database, seeds departments and returns the Express app. */
function buildApp() {
  loadEnvFile();
  const dir = dataDir();
  fs.mkdirSync(dir, { recursive: true });
  const config = {
    jwtSecret: loadSecret(dir),
    jwtExpiresIn: process.env.JWT_EXPIRES_IN ?? '7d',
    apiKey: process.env.API_KEY || null,
  };
  const db = openDb(process.env.DB_FILE ?? path.join(dir, 'edutrack.db'));
  seedDepartments(db);
  return createApp(db, config);
}

module.exports = { buildApp, loadEnvFile };
