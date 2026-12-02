const express = require('express');
const { requireSuper } = require('../auth');
const { bad, notFound } = require('../errors');
const { toUser } = require('../model');

/**
 * Main admin: every account of the university (except the main admin).
 *  - GET    /accounts?status=pending|approved   list (pending first, newest first)
 *  - POST   /accounts/:id/approve               accept a self-registered account
 *  - DELETE /accounts/:id                       reject a waiting account
 * Making someone a department admin is POST /departments/:id/admins.
 */
module.exports = function accountsRoutes(db, acc) {
  const r = express.Router();
  r.use(requireSuper);

  const byId = db.prepare('SELECT * FROM users WHERE id = ? AND is_super = 0');
  const getDept = db.prepare('SELECT * FROM departments WHERE id = ?');

  const out = (u) => ({
    ...toUser(u, u.department_id == null ? null : getDept.get(u.department_id)),
    createdAt: Number(u.created_at ?? 0),
  });

  function find(id) {
    const u = byId.get(String(id));
    if (!u) throw notFound('Account not found.');
    return u;
  }

  r.get('/', (req, res) => {
    const status = String(req.query.status ?? '');
    const where = {
      pending: 'AND is_approved = 0',
      approved: 'AND is_approved = 1',
    }[status] ?? '';
    const rows = db
      .prepare(
        `SELECT * FROM users WHERE is_super = 0 ${where}
          ORDER BY is_approved, created_at DESC, name`,
      )
      .all();
    res.json(rows.map(out));
  });

  r.post('/:id/approve', (req, res) => {
    const u = find(req.params.id);
    db.prepare('UPDATE users SET is_approved = 1 WHERE id = ?').run(u.id);
    res.json(out(byId.get(u.id)));
  });

  // Reject: the waiting account and its login are removed (the person can
  // register again). Approved accounts are not deleted here.
  r.delete('/:id', async (req, res) => {
    const u = find(req.params.id);
    if (u.is_approved) throw bad('Only accounts that are still waiting can be rejected.');
    if (u.firebase_uid) await acc.deleteLogins([u.firebase_uid]);
    db.prepare('DELETE FROM users WHERE id = ?').run(u.id);
    res.status(204).end();
  });

  return r;
};
