const crypto = require('node:crypto');
const { HttpError } = require('../src/errors');

/**
 * In-memory stand-in for src/firebase.js. signIn() plays the app's part
 * (FirebaseAuth.signInWithEmailAndPassword) and returns an ID token.
 */
function fakeFirebase() {
  const users = new Map(); // uid → { email, password, disabled, validSince }
  const tokens = new Map(); // token → { uid, authTime }
  let clock = 0; // seconds; never repeats, so auth_time ordering is clear

  const fail = (code, status = 400) => Object.assign(new HttpError(status, code), { firebaseCode: code });
  const byEmail = (email) =>
    [...users.entries()].find(([, u]) => u.email.toLowerCase() === String(email).toLowerCase());
  const now = () => (clock = Math.max(clock + 1, Math.floor(Date.now() / 1000)));

  return {
    users,
    canManage: true,

    async verifyIdToken(token) {
      const t = tokens.get(token);
      const u = t && users.get(t.uid);
      if (!t || !u || u.disabled || t.authTime < u.validSince) {
        throw new HttpError(401, 'Session expired. Please log in again.');
      }
      return { uid: t.uid, email: u.email, emailVerified: !!u.google, name: u.name ?? null, provider: t.provider ?? 'password', authTime: t.authTime };
    },

    async createUser({ email, password, disabled = false }) {
      if (byEmail(email)) throw fail('EMAIL_EXISTS');
      if (String(password).length < 6) throw fail('WEAK_PASSWORD');
      const uid = `fb_${crypto.randomUUID()}`;
      users.set(uid, { email, password, disabled, validSince: 0 });
      return uid;
    },

    async findUidByEmail(email) {
      return byEmail(email)?.[0] ?? null;
    },

    async updateUser(uid, { email, password, disabled, revoke }) {
      const u = users.get(uid);
      if (!u) throw fail('USER_NOT_FOUND');
      if (email != null) u.email = email;
      if (password != null) u.password = password;
      if (disabled != null) u.disabled = disabled;
      if (revoke) u.validSince = now();
    },

    async deleteUser(uid) {
      users.delete(uid);
    },

    /**
     * The app's "Continue with Google". Like Firebase (one account per
     * email), an existing login with the same email is reused.
     */
    signInWithGoogle(email, name) {
      let found = byEmail(email);
      if (!found) {
        const uid = `fb_${crypto.randomUUID()}`;
        users.set(uid, { email, password: null, disabled: false, validSince: 0 });
        found = [uid, users.get(uid)];
      }
      const [uid, u] = found;
      u.google = true;
      u.name = name;
      if (u.disabled) return { error: 'user-disabled' };
      const token = `fake-${crypto.randomUUID()}`;
      tokens.set(token, { uid, authTime: now(), provider: 'google.com' });
      return { token };
    },

    /** The app's sign-in. Returns { token } or { error: 'user-not-found' | ... }. */
    signIn(email, password) {
      const found = byEmail(email);
      if (!found) return { error: 'user-not-found' };
      const [uid, u] = found;
      if (u.password !== password) return { error: 'wrong-password' };
      if (u.disabled) return { error: 'user-disabled' };
      const token = `fake-${crypto.randomUUID()}`;
      tokens.set(token, { uid, authTime: now() });
      return { token };
    },
  };
}

module.exports = { fakeFirebase };
