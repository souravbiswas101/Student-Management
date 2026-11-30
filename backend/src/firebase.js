const jwt = require('jsonwebtoken');
const { HttpError } = require('./errors');

/**
 * Firebase Authentication without the firebase-admin package (npm install
 * was blocked here), using Google's public REST endpoints:
 *
 *   verifyIdToken(token)  → checks a Firebase ID token sent by the app
 *   createUser / updateUser / deleteUser / findUidByEmail
 *                         → manage login accounts (Identity Toolkit admin API,
 *                           authorised with the project's service account)
 *
 * Two modes:
 *  - with a service account (FIREBASE_SERVICE_ACCOUNT): full admin — create,
 *    change password / email, disable and delete logins.
 *  - without it ("basic"): only the project ID and the public Web API key
 *    are needed. Logins are created with the public sign-up endpoint;
 *    changing another user's password or email is not possible (the
 *    backend says so), deleting leaves the Firebase login behind. Access
 *    on/off still works, because the backend checks users.is_active.
 */

const CERTS_URL =
  'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';
const TOKEN_URL = 'https://oauth2.googleapis.com/token';
const SCOPE = 'https://www.googleapis.com/auth/identitytoolkit';

/** Firebase error codes → messages a person can act on. */
const MESSAGES = {
  EMAIL_EXISTS: 'This email is already registered.',
  INVALID_EMAIL: 'Enter a valid email.',
  WEAK_PASSWORD: 'Password must be at least 6 characters.',
  CONFIGURATION_NOT_FOUND: 'Firebase Authentication is not set up yet. Firebase console → Authentication → Get started, then enable Email/Password.',
  PASSWORD_LOGIN_DISABLED: 'Email/Password login is turned off in Firebase. Turn it on: Firebase console → Authentication → Sign-in method → Email/Password.',
  OPERATION_NOT_ALLOWED: 'Email/Password login is turned off in Firebase. Turn it on: Firebase console → Authentication → Sign-in method → Email/Password.',
  ADMIN_ONLY_OPERATION: 'Firebase blocks new accounts. Turn on Firebase console → Authentication → Settings → User actions → Enable create (sign-up), or set FIREBASE_SERVICE_ACCOUNT on the server.',
};

function parseServiceAccount(raw) {
  if (!raw) return null;
  const text = raw.trim().startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8');
  const sa = JSON.parse(text);
  if (!sa.project_id || !sa.client_email || !sa.private_key) {
    throw new Error('FIREBASE_SERVICE_ACCOUNT must contain project_id, client_email and private_key.');
  }
  return sa;
}

/**
 * [serviceAccount] may be null (basic mode); then [projectId] and [apiKey]
 * are required.
 */
function createFirebase({ serviceAccount = null, projectId, apiKey }, { fetchImpl = fetch } = {}) {
  projectId = serviceAccount?.project_id ?? projectId;
  if (!projectId) throw new Error('Firebase project ID is missing.');
  if (!serviceAccount && !apiKey) throw new Error('Firebase Web API key is missing.');
  const api = `https://identitytoolkit.googleapis.com/v1/projects/${projectId}`;
  const publicApi = 'https://identitytoolkit.googleapis.com/v1';
  const canManage = Boolean(serviceAccount);
  const needsAdmin = (what) =>
    new HttpError(
      400,
      `${what} needs the Firebase service account on the server (FIREBASE_SERVICE_ACCOUNT). `
        + 'Until then, the user can use "Forgot password" in Firebase, or delete and add the account again with a new email.',
    );

  let certs = null; // { keys: {kid: pem}, expires: ms }
  let access = null; // { token, expires: ms }

  async function publicKeys() {
    if (certs && certs.expires > Date.now()) return certs.keys;
    const res = await fetchImpl(CERTS_URL);
    if (!res.ok) throw new Error(`Could not load Firebase public keys (${res.status}).`);
    const maxAge = /max-age=(\d+)/.exec(res.headers.get('cache-control') ?? '');
    certs = { keys: await res.json(), expires: Date.now() + (maxAge ? Number(maxAge[1]) : 3600) * 1000 };
    return certs.keys;
  }

  /** Returns the token's claims ({ uid, email, emailVerified, name, provider, authTime }) or throws 401. */
  async function verifyIdToken(token) {
    const decoded = jwt.decode(token, { complete: true });
    const kid = decoded?.header?.kid;
    if (!kid || decoded.header.alg !== 'RS256') throw new HttpError(401, 'Please log in again.');
    let pem = (await publicKeys())[kid];
    if (!pem) {
      certs = null; // Google rotated its keys; reload once.
      pem = (await publicKeys())[kid];
    }
    if (!pem) throw new HttpError(401, 'Please log in again.');
    let p;
    try {
      p = jwt.verify(token, pem, {
        algorithms: ['RS256'],
        audience: projectId,
        issuer: `https://securetoken.google.com/${projectId}`,
      });
    } catch {
      throw new HttpError(401, 'Session expired. Please log in again.');
    }
    if (!p.sub) throw new HttpError(401, 'Please log in again.');
    return {
      uid: p.sub,
      email: p.email ?? null,
      emailVerified: p.email_verified === true,
      name: p.name ?? null,
      provider: p.firebase?.sign_in_provider ?? null,
      authTime: p.auth_time ?? 0,
    };
  }

  async function accessToken() {
    if (access && access.expires > Date.now()) return access.token;
    const now = Math.floor(Date.now() / 1000);
    const assertion = jwt.sign(
      { iss: serviceAccount.client_email, scope: SCOPE, aud: TOKEN_URL, iat: now, exp: now + 3600 },
      serviceAccount.private_key,
      { algorithm: 'RS256' },
    );
    const res = await fetchImpl(TOKEN_URL, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(`Firebase service account login failed: ${body.error_description ?? res.status}`);
    access = { token: body.access_token, expires: Date.now() + (body.expires_in - 60) * 1000 };
    return access.token;
  }

  async function call(path, payload, { open = false } = {}) {
    const res = open
      ? await fetchImpl(`${publicApi}/${path}?key=${encodeURIComponent(apiKey)}`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload),
        })
      : await fetchImpl(`${api}/${path}`, {
          method: 'POST',
          headers: { Authorization: `Bearer ${await accessToken()}`, 'Content-Type': 'application/json' },
          body: JSON.stringify(payload),
        });
    const body = await res.json().catch(() => ({}));
    if (res.ok) return body;
    const code = String(body.error?.message ?? res.status).split(' ')[0].split(':')[0];
    const err = new HttpError(MESSAGES[code] ? (code === 'CONFIGURATION_NOT_FOUND' ? 503 : 400) : 502, MESSAGES[code] ?? `Firebase error: ${code}`);
    err.firebaseCode = code;
    throw err;
  }

  return {
    projectId,
    canManage,
    verifyIdToken,

    async createUser({ email, password, displayName, disabled = false }) {
      if (!canManage) {
        // Public sign-up (works while "Enable create (sign-up)" is on in
        // Firebase). "disabled" is kept by the backend (users.is_active).
        const r = await call('accounts:signUp', { email, password, returnSecureToken: false }, { open: true });
        return r.localId;
      }
      const r = await call('accounts', { email, password, displayName, disabled });
      return r.localId;
    },

    /**
     * Finds a login by email. Basic mode can only find it by signing in
     * with [password]; returns null when that doesn't work.
     */
    async findUidByEmail(email, password) {
      if (!canManage) {
        if (!password) return null;
        try {
          const r = await call('accounts:signInWithPassword', { email, password, returnSecureToken: false }, { open: true });
          return r.localId ?? null;
        } catch {
          return null;
        }
      }
      const r = await call('accounts:lookup', { email: [email] });
      return r.users?.[0]?.localId ?? null;
    },

    /** { email?, password?, displayName?, disabled?, revoke? } */
    async updateUser(uid, { email, password, displayName, disabled, revoke }) {
      if (!canManage) {
        // Access on/off and ending sessions are done by the backend itself.
        if (password != null) throw needsAdmin('Changing a password');
        if (email != null) throw needsAdmin('Changing a login email');
        return;
      }
      const body = { localId: uid };
      if (email != null) body.email = email;
      if (password != null) body.password = password;
      if (displayName != null) body.displayName = displayName;
      if (disabled != null) body.disableUser = disabled;
      if (revoke) body.validSince = String(Math.floor(Date.now() / 1000));
      await call('accounts:update', body);
    },

    async deleteUser(uid) {
      if (!canManage) return; // the login stays in Firebase; EduTrack refuses it
      try {
        await call('accounts:delete', { localId: uid });
      } catch (e) {
        if (e.firebaseCode !== 'USER_NOT_FOUND') throw e;
      }
    },
  };
}

/** Public values (also inside the app); used when env doesn't set them. */
const DEFAULT_PROJECT = { projectId: 'versity-management-ecad3', apiKey: 'AIzaSyBQxrzCKdO4nXVX-XvQ81IIpXGuZPop2Mw' };

module.exports = { createFirebase, parseServiceAccount, DEFAULT_PROJECT };
