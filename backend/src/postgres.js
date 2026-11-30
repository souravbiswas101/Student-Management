const path = require('node:path');
const { Worker, MessageChannel, receiveMessageOnPort } = require('node:worker_threads');

/**
 * The database is Postgres on Supabase. Routes use a small synchronous
 * API, so they stay simple:
 *
 *   db.exec(sql)                 db.prepare(sql).get(...args)
 *   db.prepare(sql).all(...)     db.prepare(sql).run(...) → { changes }
 *
 * SQL is written with `?` placeholders; they become $1, $2 … here.
 * The connection lives in a worker thread (pg-worker.js) and this thread
 * waits for each answer, so every call stays synchronous. With Vercel and
 * Supabase in the same region (Mumbai) a query takes a few ms.
 *
 * BEGIN … COMMIT/ROLLBACK run on the same single connection, so
 * transactions work as expected.
 */

// pg is used inside pg-worker.js. Requiring it here too makes Vercel's
// bundler see the dependency (it doesn't follow `new Worker(file)`).
require('pg');

const TIMEOUT_MS = 20000;

/** `?` → `$1`, `$2` … (skipping quoted strings and identifiers). */
function toPgParams(sql) {
  let n = 0;
  let out = '';
  let quote = null;
  for (const c of sql) {
    if (quote) {
      if (c === quote) quote = null;
    } else if (c === "'" || c === '"') {
      quote = c;
    } else if (c === '?') {
      out += `$${++n}`;
      continue;
    }
    out += c;
  }
  return out;
}

/** JS value → query parameter (booleans are stored as 0 / 1). */
function encodeArg(v) {
  if (v === undefined) return null;
  if (typeof v === 'boolean') return v ? 1 : 0;
  if (typeof v === 'bigint') return v.toString();
  return v;
}

/** A database error with Postgres's SQLSTATE in `code` (23xxx = constraint). */
function dbError(message, code) {
  const e = new Error(message ?? 'Database error');
  e.code = code ?? 'DB_ERROR';
  e.isDbError = true;
  return e;
}

class PostgresDatabase {
  /**
   * { url } — a Postgres connection string (Supabase), or
   * { pglite: true } — an in-memory Postgres for tests.
   */
  constructor({ url, pglite = false, ca = null } = {}) {
    if (!pglite && !url) throw new Error('DATABASE_URL is not set.');
    const { port1, port2 } = new MessageChannel();
    this.port = port1;
    this.flag = new Int32Array(new SharedArrayBuffer(4));
    this.worker = new Worker(path.join(__dirname, 'pg-worker.js'), {
      workerData: { port: port2, flag: this.flag, kind: pglite ? 'pglite' : 'pg', url: url ?? null, ca },
      transferList: [port2],
    });
    this.worker.unref();
    this.port.unref();
  }

  _call(msg) {
    Atomics.store(this.flag, 0, 0);
    this.port.postMessage(msg);
    const waited = Atomics.wait(this.flag, 0, 0, TIMEOUT_MS);
    const reply = receiveMessageOnPort(this.port)?.message;
    if (waited === 'timed-out' || !reply) throw dbError('The database did not answer in time.', 'DB_TIMEOUT');
    if (!reply.ok) throw dbError(reply.message, reply.code);
    return reply;
  }

  /** One or more statements without parameters (schema, BEGIN, COMMIT …). */
  exec(sql) {
    this._call({ sql, multi: true });
  }

  prepare(sql) {
    const text = toPgParams(sql);
    const query = (args) => this._call({ sql: text, params: args.map(encodeArg) });
    return {
      all: (...args) => query(args).rows,
      get: (...args) => query(args).rows[0],
      run: (...args) => ({ changes: query(args).changes }),
    };
  }

  close() {
    return this.worker.terminate();
  }
}

module.exports = { PostgresDatabase, toPgParams };
