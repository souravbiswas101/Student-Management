// Runs in a worker thread (see postgres.js). Holds the one database
// connection and answers one query at a time; the main thread waits on
// `flag` until the answer is posted back.
const { workerData } = require('node:worker_threads');

const { port, flag, kind, url, ca } = workerData;

let client = null;
let inTx = false;
// The connection was lost inside a transaction: its earlier statements are
// gone, so everything until the ROLLBACK must fail (not auto-commit on a
// new connection).
let broken = false;

function lost() {
  client = null;
  if (inTx) broken = true;
  inTx = false;
}

/** Supabase needs TLS; a local Postgres usually doesn't. */
function sslFor(connectionString) {
  const host = new URL(connectionString).hostname;
  if (['localhost', '127.0.0.1', '::1'].includes(host)) return false;
  // With DATABASE_CA_CERT (Supabase → Project Settings → Database → SSL
  // certificate) the server certificate is verified.
  return ca ? { ca, rejectUnauthorized: true } : { rejectUnauthorized: false };
}

async function connect() {
  if (kind === 'pglite') {
    // Tests: a real Postgres inside this process (no server needed).
    const { PGlite } = require('@electric-sql/pglite');
    const { citext } = require('@electric-sql/pglite/contrib/citext');
    return PGlite.create({ extensions: { citext }, parsers: { 20: Number, 1700: Number } });
  }
  const pg = require('pg');
  // COUNT(*) and bigint columns come back as numbers, like before.
  pg.types.setTypeParser(20, Number);
  pg.types.setTypeParser(1700, Number);
  const u = new URL(url);
  u.searchParams.delete('sslmode'); // TLS is set below
  const c = new pg.Client({
    connectionString: u.toString(),
    ssl: sslFor(url),
    connectionTimeoutMillis: 10000,
    application_name: 'edutrack',
  });
  c.on('error', () => {
    // Connection dropped (e.g. idle timeout): reconnect on the next query.
    if (client === c) lost();
  });
  await c.connect();
  return c;
}

async function run({ sql, params, multi }) {
  const head = sql.trim().toUpperCase();
  const begins = /^BEGIN\b/.test(head);
  const ends = /^(COMMIT|ROLLBACK|END)\b/.test(head);
  if (broken) {
    if (/^ROLLBACK\b/.test(head)) {
      broken = false;
      return { rows: [], changes: 0 };
    }
    throw new Error('The database connection was lost during the transaction. Nothing was saved.');
  }
  if (!client) client = await connect();
  if (multi) {
    await (kind === 'pglite' ? client.exec(sql) : client.query(sql));
    if (begins) inTx = true;
    if (ends) inTx = false;
    return { rows: [], changes: 0 };
  }
  const r = await client.query(sql, params);
  return { rows: r.rows, changes: r.rowCount ?? r.affectedRows ?? 0 };
}

port.on('message', async (msg) => {
  let out;
  try {
    out = { ok: true, ...(await run(msg)) };
  } catch (e) {
    out = { ok: false, message: e?.message ?? String(e), code: e?.code ?? null };
    // Not a Postgres error (SQLSTATE is 5 characters): the connection
    // itself failed. Start a new one next time.
    if (kind === 'pg' && client && !/^[0-9A-Z]{5}$/.test(String(e?.code))) {
      client.end().catch(() => {});
      lost();
    }
  }
  port.postMessage(out);
  Atomics.store(flag, 0, 1);
  Atomics.notify(flag, 0);
});
