# EduTrack API

Node.js + Express + SQLite (`node:sqlite`, built in). Login is
**Firebase Authentication** (email/password); the API checks the Firebase
ID token and keeps role / department / access in its own `users` table
(linked by `users.firebase_uid`).
Every teacher, course, class and exam belongs to a **department**; a user
only ever sees their own department's data.

| Role | How they get an account | Can do |
|---|---|---|
| **admin** | First admin of a department via `POST /api/auth/setup`, more admins from the app | Full CRUD: syllabus, teachers (+ their login), routine (add / edit / delete / CSV upload / replace), exams, accounts |
| **teacher** | Created by admin | Read only |
| **student** | Self sign-up (`POST /api/auth/register`) | Read only |

Access is checked on every request (the user row is re-read), so when the
admin turns an account off or resets its password, the old session stops
working immediately. Admin-made accounts (teachers, admins) and sign-ups
are created in Firebase by the backend (service account), so passwords
set by the admin work in Firebase straight away.

Accounts made before the switch to Firebase move over on their first
login: Firebase says "no such login", the app sends email + password to
`POST /auth/migrate`, and if it matches the old password a Firebase login
with the same password is created.

### Firebase setup

1. Firebase console → **Authentication → Sign-in method → Email/Password → Enable**.
2. Optional but recommended: Authentication → Settings → User actions →
   turn off **Enable create (sign-up)**, so accounts are only made through
   EduTrack (the backend uses the admin API, which still works).
3. Project settings → **Service accounts → Generate new private key**.
   Put the JSON in `FIREBASE_SERVICE_ACCOUNT` (one line, or base64:
   `base64 -i key.json | tr -d '\n'`). Never commit the key file.

## Run

```bash
cd backend
npm install
npm start          # http://0.0.0.0:3000/api
npm test           # API tests
```

Data is stored in `backend/data/edutrack.db`. Set `FIREBASE_SERVICE_ACCOUNT`
(in `backend/.env`) for full Firebase account management.

| Env | Default |
|---|---|
| `PORT` | `3000` |
| `FIREBASE_SERVICE_ACCOUNT` | optional — service account JSON (raw or base64). Without it: **basic mode** (`/api/health` shows `"firebase": "basic"`): login, sign-up, adding teachers/admins and access on/off work; an admin can't change another user's password or login email, and deleted accounts stay in Firebase |
| `FIREBASE_PROJECT_ID` / `FIREBASE_WEB_API_KEY` | default: this app's Firebase project |
| `DATA_DIR` / `DB_FILE` | `backend/data` / `data/edutrack.db` |
| `TURSO_DATABASE_URL` / `TURSO_AUTH_TOKEN` | unset → local file. Set → permanent Turso database (required on Vercel) |
| `API_KEY` | unset → off. Set → every request except `/health` needs `X-API-Key` |

### Deploying on Vercel (permanent data on Turso)

Vercel can only write to `/tmp`, which is wiped often, so data lives on
[Turso](https://turso.tech) (hosted SQLite, free tier). Create a database
in the **AWS Mumbai (ap-south-1)** region (same as Vercel `bom1`), create a
token, then in Vercel → Settings → Environment Variables set
`TURSO_DATABASE_URL` (`libsql://…turso.io`), `TURSO_AUTH_TOKEN`,
`FIREBASE_SERVICE_ACCOUNT` and `API_KEY`, and redeploy. Tables and the seed are created on
first start. `GET /api/health` shows `"storage": "turso"`.

`src/turso.js` talks to Turso over HTTPS with no npm packages and keeps the
same synchronous API as `node:sqlite`, so routes are unchanged.
Tests use an in-memory fake Firebase (`test/fake-firebase.js`).
`npm test` runs every test twice: on local SQLite and through the Turso
adapter (against `test/fake-turso.js`).

## Adding more departments (up to all 34)

Each file in `seed/departments/*.json` is one department plus its
syllabus (see `psy.json`, generated from the Psychology syllabus). Add a
file like:

```json
{ "code": "CSE", "name": "Department of CSE", "faculty": "Faculty of Engineering",
  "courses": [ { "code": "CSE 101", "title": "…", "credit": 3, "semester": 1, "marks": 100 } ] }
```

and restart. Existing courses are never overwritten by the seed. Then
open the app → "Set up admin for …" to create that department's admin.
The syllabus can also be uploaded later from the app as CSV.

## Endpoints (all under `/api`)

Public: `GET /health`, `GET /auth/status`, `GET /auth/departments`,
`POST /auth/setup`, `POST /auth/register` (create the account; the app then
signs in with Firebase), `POST /auth/migrate`

Logged in (`Authorization: Bearer <Firebase ID token>`):

| | GET (everyone) | Write (admin) |
|---|---|---|
| `/courses` | list, `/:code` | POST, PUT `/:code`, DELETE `/:code`, POST `/upload` (CSV) |
| `/teachers` | list | POST, PUT `/:id`, DELETE `/:id` |
| `/schedules` | list (`?day=&teacherId=&courseCode=`) | POST, PUT `/:id`, DELETE `/:id`, POST `/upload` (CSV, `mode: append \| replace`), DELETE `/` (whole routine) |
| `/exams` | list (`?courseCode=`) | POST, PUT `/:id`, DELETE `/:id` |
| `/search?q=` | teacher name → full routine; course code/title → classes + mid/final exams | — |
| `/users` | admin only | POST (new admin), PATCH `/:id` (`isActive`, `password`), DELETE `/:id` |

Also `POST /auth/session` (`{ role, departmentId }` — checked right after
login), `GET /auth/me`, `POST /admin/erase`. Users change their own
password in the app through Firebase.

Uploads are all-or-nothing: every row is checked (course exists, teacher
exists, valid day/time, no room/teacher clash) and nothing is saved if
any row fails. Templates: `samples/routine_template.csv`,
`samples/psychology_syllabus.csv`.
