const { Worker } = require('node:worker_threads');
const { MessageChannel, receiveMessageOnPort } = require('node:worker_threads');

/**
 * A permanent database on Turso (hosted SQLite), with the same API the
 * routes already use from `node:sqlite`'s DatabaseSync:
 *
 *   db.exec(sql)                 db.prepare(sql).get(...args)
 *   db.prepare(sql).all(...)     db.prepare(sql).run(...) → { changes, lastInsertRowid }
 *
 * Turso is reached over HTTPS (its "Hrana" /v2/pipeline API). The HTTP call
 * runs in a small worker thread and this thread waits for the answer, so
 * every call stays synchronous and no route code had to change. With the
 * database in the same region as Vercel (Mumbai) a call takes a few ms.
 *
 * BEGIN … COMMIT/ROLLBACK keep one Turso connection open (via its "baton")
 * so transactions work like they do locally.
 */

const WORKER_CODE = `
const { workerData } = require('node:worker_threads');
const { port, flag } = workerData;
port.on('message', async ({ url, token, body, timeoutMs }) => {
  let out;
  try {
    const res = await fetch(url, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: 'Bearer ' + token },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(timeoutMs),
    });
    const text = await res.text();
    out = res.ok ? { ok: true, text } : { ok: false, error: 'Turso HTTP ' + res.status + ': ' + text.slice(0, 300) };
  } catch (e) {
    out = { ok: false, error: 'Cannot reach Turso: ' + (e && e.message) };
  }
  port.postMessage(out);
  Atomics.store(flag, 0, 1);
  Atomics.notify(flag, 0);
});
`;

const TIMEOUT_MS = 20000;

function toHttpUrl(url) {
  // libsql://name-org.turso.io → https://name-org.turso.io
  return url.replace(/^libsql:\/\//, 'https://').replace(/\/+$/, '');
}

/** JS value → Hrana argument. */
function encodeArg(v) {
  if (v === null || v === undefined) return { type: 'null' };
  if (typeof v === 'boolean') return { type: 'integer', value: v ? '1' : '0' };
  if (typeof v === 'bigint') return { type: 'integer', value: v.toString() };
  if (typeof v === 'number') {
    return Number.isInteger(v) ? { type: 'integer', value: String(v) } : { type: 'float', value: v };
  }
  if (Buffer.isBuffer(v) || v instanceof Uint8Array) {
    return { type: 'blob', base64: Buffer.from(v).toString('base64') };
  }
  return { type: 'text', value: String(v) };
}

/** Hrana value → JS value (same types node:sqlite gives back). */
function decodeValue(v) {
  switch (v.type) {
    case 'null': return null;
    case 'integer': return Number(v.value);
    case 'float': return Number(v.value);
    case 'text': return v.value;
    case 'blob': return Buffer.from(v.base64 ?? '', 'base64');
    default: return v.value ?? null;
  }
}

/** Turso errors look like node:sqlite ones, so app.js handles them the same. */
function sqliteError(err) {
  const e = new Error(err?.message ?? 'Database error');
  e.code = 'ERR_SQLITE_ERROR';
  e.sqliteCode = err?.code;
  return e;
}

class TursoDatabase {
  constructor(url, authToken) {
    if (!url || !authToken) throw new Error('TURSO_DATABASE_URL and TURSO_AUTH_TOKEN must both be set.');
    this.endpoint = `${toHttpUrl(url)}/v2/pipeline`;
    this.token = authToken;
    this.baton = null; // set while a transaction is open
    this.inTx = false;
    this.baseUrl = null; // Turso may ask to send the rest of a transaction elsewhere

    const { port1, port2 } = new MessageChannel();
    this.port = port1;
    this.flag = new Int32Array(new SharedArrayBuffer(4));
    this.worker = new Worker(WORKER_CODE, {
      eval: true,
      workerData: { port: port2, flag: this.flag },
      transferList: [port2],
    });
    this.worker.unref();
    this.port.unref();
  }

  /** Sends requests to Turso and waits (blocking) for the reply. */
  _pipeline(requests) {
    const body = { baton: this.baton, requests };
    Atomics.store(this.flag, 0, 0);
    const url = this.baton && this.baseUrl ? `${toHttpUrl(this.baseUrl)}/v2/pipeline` : this.endpoint;
    this.port.postMessage({ url, token: this.token, body, timeoutMs: TIMEOUT_MS });
    const waited = Atomics.wait(this.flag, 0, 0, TIMEOUT_MS + 2000);
    const msg = receiveMessageOnPort(this.port)?.message;
    if (waited === 'timed-out' || !msg) throw new Error('Turso did not answer in time.');
    if (!msg.ok) {
      this.baton = null;
      this.inTx = false;
      throw new Error(msg.error);
    }
    const reply = JSON.parse(msg.text);
    this.baton = reply.baton ?? null;
    this.baseUrl = this.baton ? (reply.base_url ?? this.baseUrl) : null;
    return reply.results;
  }

  /**
   * Runs one statement. Outside a transaction each call is its own short
   * connection (with foreign keys on); inside, the connection is kept.
   */
  _run(request) {
    const sql = (request.stmt?.sql ?? request.sql ?? '').trim().toUpperCase();
    const starts = /^BEGIN\b/.test(sql);
    const ends = /^(COMMIT|ROLLBACK|END)\b/.test(sql);

    const reqs = [];
    if (!this.inTx) reqs.push({ type: 'execute', stmt: { sql: 'PRAGMA foreign_keys = ON' } });
    reqs.push(request);
    const keepOpen = (this.inTx || starts) && !ends;
    if (!keepOpen) reqs.push({ type: 'close' });

    const results = this._pipeline(reqs);
    const r = results[this.inTx ? 0 : 1];
    if (starts && r?.type === 'ok') this.inTx = true;
    if (ends) {
      this.inTx = false;
      this.baton = null;
    }
    if (!r || r.type !== 'ok') {
      throw sqliteError(r?.error);
    }
    return r.response;
  }

  exec(sql) {
    const trimmed = sql.trim();
    // The connection was already lost (and with it the transaction).
    if (/^ROLLBACK\b/i.test(trimmed) && !this.inTx) return;
    // Pragmas that only matter for a local file.
    if (/^PRAGMA\s+(journal_mode|foreign_keys)\b/i.test(trimmed)) return;
    // Several statements at once (the schema) go as one "sequence".
    const multi = trimmed.replace(/;\s*$/, '').includes(';');
    this._run(multi ? { type: 'sequence', sql: trimmed } : { type: 'execute', stmt: { sql: trimmed } });
  }

  _execute(sql, args, wantRows = true) {
    const res = this._run({
      type: 'execute',
      stmt: { sql, args: args.map(encodeArg), want_rows: wantRows },
    }).result;
    return res;
  }

  prepare(sql) {
    return {
      all: (...args) => {
        const res = this._execute(sql, args);
        const names = res.cols.map((c) => c.name);
        return res.rows.map((row) => {
          const obj = {};
          names.forEach((n, i) => {
            obj[n] = decodeValue(row[i]);
          });
          return obj;
        });
      },
      get: (...args) => this.prepare(sql).all(...args)[0],
      run: (...args) => {
        const res = this._execute(sql, args, false);
        return {
          changes: res.affected_row_count ?? 0,
          lastInsertRowid: res.last_insert_rowid == null ? 0 : Number(res.last_insert_rowid),
        };
      },
    };
  }

  close() {
    this.worker.terminate();
  }
}

module.exports = { TursoDatabase };
