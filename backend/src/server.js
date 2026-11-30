const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { openDb, seedDepartments } = require('./db');
const { createApp } = require('./app');

const dataDir = process.env.DATA_DIR ?? path.join(__dirname, '..', 'data');

/** Uses JWT_SECRET if set, otherwise creates one and keeps it in data/. */
function loadSecret() {
  if (process.env.JWT_SECRET) return process.env.JWT_SECRET;
  const file = path.join(dataDir, '.jwt_secret');
  if (fs.existsSync(file)) return fs.readFileSync(file, 'utf8').trim();
  fs.mkdirSync(dataDir, { recursive: true });
  const secret = crypto.randomBytes(48).toString('hex');
  fs.writeFileSync(file, secret, { mode: 0o600 });
  return secret;
}

const db = openDb(process.env.DB_FILE ?? path.join(dataDir, 'edutrack.db'));
seedDepartments(db);

const config = {
  jwtSecret: loadSecret(),
  jwtExpiresIn: process.env.JWT_EXPIRES_IN ?? '7d',
};

const port = Number(process.env.PORT ?? 3000);
const host = process.env.HOST ?? '0.0.0.0';
createApp(db, config).listen(port, host, () => {
  console.log(`EduTrack API running on http://${host}:${port}/api`);
});
