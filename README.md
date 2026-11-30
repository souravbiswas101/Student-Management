# EduTrack — Smart Class, Syllabus & Exam Manager

Flutter app + Node.js backend (`backend/`) with JWT login and three roles.
Data lives on the server, so every phone sees the same routine.

| Role | Login | Can do |
|---|---|---|
| **Admin** | email + password | Everything for their department: syllabus (add/edit/delete/CSV upload), teachers + their login access, routine (add/edit/delete, upload CSV, replace or delete the whole routine), mid-term & final exams, accounts |
| **Teacher** | created by admin | View own classes, global search, class alarms. **Cannot** change anything. |
| **Student** | creates own account | View routine, global search, class alarms |

**Global search** (Search tab): type a **teacher's name** → their full
weekly routine; type a **course code** (`PSY 102`, `psy102`, `psy-102`)
or title → who teaches it, when, where, and whether a **mid-term / final
exam** is scheduled.

Rules: one room or one teacher can only have one class at a time
(checked in the app and again on the server).

The Department of Psychology and its 51 syllabus courses are pre-loaded.
More departments are added as JSON files — see `backend/README.md`.

## Run

```bash
# 1. Server (on your computer) — needs DATABASE_URL (Supabase) in backend/.env
cd backend && npm install && npm start

# 2. App — Android emulator reaches the computer at 10.0.2.2
flutter run

#    Real phone on the same Wi-Fi: use the computer's IP
flutter run --dart-define=API_URL=http://192.168.0.105:3000/api
```

First time: open the app → **Set up admin for Department of Psychology** →
add teachers → build or upload the routine → add exams.

## Android release build

- Package name (applicationId): `com.edutrack.app`. It must match the
  Android app in Firebase (`android/app/google-services.json`).
- Signing: copy `android/key.properties.example` to `android/key.properties`
  and fill it in. Without it, release builds are signed with the debug key.
  `key.properties` and `*.jks` are gitignored — never commit them.

```bash
flutter build apk --release --dart-define-from-file=.env
```

## Structure
```
backend/     Express API, Supabase Postgres, Firebase login, seed/departments/*.json, tests
lib/
├── core/        constants (API_URL), api client, theme, routes, utils, widgets
├── data/        models, repositories (REST + offline cache), services
├── providers/   auth (JWT session), data sync, teachers, courses, schedules, exams, search, reminders
└── features/    splash, auth, admin, teacher, student, shared views
```

## Test
```bash
flutter test
cd backend && npm test
```
