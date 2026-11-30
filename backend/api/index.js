// Vercel serverless entry. All /api/* requests are sent here (vercel.json).
const { buildApp } = require('../src/bootstrap');

let app;
let startError;
try {
  app = buildApp();
} catch (err) {
  // Without this, Vercel only shows "500 FUNCTION_INVOCATION_FAILED".
  console.error('EduTrack failed to start:', err);
  startError = err;
}

module.exports = (req, res) => {
  if (app) return app(req, res);
  res.statusCode = 500;
  res.setHeader('Content-Type', 'application/json');
  res.end(JSON.stringify({ error: `Server failed to start: ${startError.message}` }));
};
