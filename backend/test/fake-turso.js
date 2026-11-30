// A tiny stand-in for Turso's HTTP API (/v2/pipeline), backed by a local
// SQLite file, so the Turso adapter can be tested without an account.
// Run as a child process (the adapter blocks its own thread while waiting).
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { DatabaseSync } = require('node:sqlite');

const file = path.join(os.tmpdir(), `fake-turso-${process.pid}.db`);
const streams = new Map(); // baton → connection

function connect() {
  const db = new DatabaseSync(file, { timeout: 5000 });
  db.exec('PRAGMA journal_mode = WAL;');
  return db;
}

const value = (v) => {
  if (v === null) return { type: 'null' };
  if (typeof v === 'number') return Number.isInteger(v) ? { type: 'integer', value: String(v) } : { type: 'float', value: v };
  if (typeof v === 'bigint') return { type: 'integer', value: v.toString() };
  return { type: 'text', value: String(v) };
};
const arg = (a) => (a.type === 'null' ? null : a.type === 'integer' ? Number(a.value) : a.value);

function execute(db, stmt) {
  const s = db.prepare(stmt.sql);
  const args = (stmt.args ?? []).map(arg);
  const cols = s.columns();
  if (cols.length) {
    s.setReturnArrays(true);
    const rows = s.all(...args);
    return { cols: cols.map((c) => ({ name: c.name })), rows: rows.map((r) => r.map(value)), affected_row_count: 0, last_insert_rowid: null };
  }
  const info = s.run(...args);
  return { cols: [], rows: [], affected_row_count: Number(info.changes), last_insert_rowid: String(info.lastInsertRowid) };
}

http.createServer((req, res) => {
  let body = '';
  req.on('data', (c) => (body += c));
  req.on('end', () => {
    if (req.headers.authorization !== 'Bearer test-token') {
      res.writeHead(401).end('bad token');
      return;
    }
    const { baton, requests } = JSON.parse(body);
    let db = baton ? streams.get(baton) : connect();
    if (baton) streams.delete(baton);
    if (!db) return res.writeHead(400).end('unknown baton');
    const results = requests.map((r) => {
      try {
        if (r.type === 'close') { db.close(); db = null; return { type: 'ok', response: { type: 'close' } }; }
        if (r.type === 'sequence') { db.exec(r.sql); return { type: 'ok', response: { type: 'sequence' } }; }
        return { type: 'ok', response: { type: 'execute', result: execute(db, r.stmt) } };
      } catch (e) {
        return { type: 'error', error: { message: e.message, code: 'SQLITE_ERROR' } };
      }
    });
    let next = null;
    if (db) { next = crypto.randomUUID(); streams.set(next, db); }
    res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify({ baton: next, base_url: null, results }));
  });
}).listen(0, '127.0.0.1', function () {
  console.log(`READY http://127.0.0.1:${this.address().port}`);
});
