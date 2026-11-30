const { buildApp } = require('./bootstrap');

// Local / VPS: a normal long-running server. (Vercel uses api/index.js.)
const app = buildApp();
// `||` so an empty PORT= / HOST= in .env still gives the defaults (not port 0).
const port = Number(process.env.PORT) || 3000;
const host = process.env.HOST || '0.0.0.0';
app.listen(port, host, () => {
  console.log(`EduTrack API running on http://${host}:${port}/api`);
  if (!process.env.API_KEY) console.log('API_KEY is not set — the API key check is off.');
});
