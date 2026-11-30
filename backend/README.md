# EduTrack API

Node.js + Express + SQLite (`node:sqlite`, built in) with JWT login.
Every teacher, course, class and exam belongs to a **department**; a user
only ever sees their own department's data.

| Role | How they get an account | Can do |
|---|---|---|
| **admin** | First admin of a department via `POST /api/auth/setup`, more admins from the app | Full CRUD: syllabus, teachers (+ their login), routine (add / edit / delete / CSV upload / replace), exams, accounts |
| **teacher** | Created by admin | Read only |
| **student** | Self sign-up (`POST /api/auth/register`) | Read only |

Access is checked on every request (the user row is re-read), so when the
admin turns an account off or resets its password, its old JWT stops
working immediately.

## Run

```bash
cd backend
npm install
npm start          # http://0.0.0.0:3000/api
npm test           # API tests
```

Data is stored in `backend/data/edutrack.db`. A JWT secret is generated
once into `backend/data/.jwt_secret` — set `JWT_SECRET` in production.

| Env | Default |
|---|---|
| `PORT` | `3000` |
| `JWT_SECRET` | auto-generated file |
| `JWT_EXPIRES_IN` | `7d` |
| `DATA_DIR` / `DB_FILE` | `backend/data` / `data/edutrack.db` |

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
`POST /auth/setup`, `POST /auth/register`, `POST /auth/login`

Logged in (`Authorization: Bearer <jwt>`):

| | GET (everyone) | Write (admin) |
|---|---|---|
| `/courses` | list, `/:code` | POST, PUT `/:code`, DELETE `/:code`, POST `/upload` (CSV) |
| `/teachers` | list | POST, PUT `/:id`, DELETE `/:id` |
| `/schedules` | list (`?day=&teacherId=&courseCode=`) | POST, PUT `/:id`, DELETE `/:id`, POST `/upload` (CSV, `mode: append \| replace`), DELETE `/` (whole routine) |
| `/exams` | list (`?courseCode=`) | POST, PUT `/:id`, DELETE `/:id` |
| `/search?q=` | teacher name → full routine; course code/title → classes + mid/final exams | — |
| `/users` | admin only | POST (new admin), PATCH `/:id` (`isActive`, `password`), DELETE `/:id` |

Also `GET /auth/me`, `POST /auth/change-password`, `POST /admin/erase`.

Uploads are all-or-nothing: every row is checked (course exists, teacher
exists, valid day/time, no room/teacher clash) and nothing is saved if
any row fails. Templates: `samples/routine_template.csv`,
`samples/psychology_syllabus.csv`.
