# Changes

## 2026-11-30 — database moved from Turso to Supabase

- Turso (and the local SQLite file) removed; the backend now uses Supabase Postgres through `pg` (`DATABASE_URL`, required). Fresh start: data in Turso was not copied.
- `src/postgres.js` keeps the synchronous `prepare().get/all/run` API by running `pg` in a worker thread; `?` placeholders become `$n`. A connection lost inside a transaction now fails the rest of it instead of auto-committing on a new connection.
- Schema in Postgres: `citext` for codes, emails and teacher names (case-insensitive like `COLLATE NOCASE` before); row level security on, no policies, so Supabase's public REST API can't reach the tables.
- Constraint errors are recognised by Postgres SQLSTATE 23xxx (still 409). The seed inserts a department's courses in one statement.
- Tests run on PGlite (in-memory Postgres), so they use the same SQL as production.

## 2026-11-30 — bug fixes and audit

- Android package was `com.example.student_management_app` but Firebase knew `com.studentmanagement.example`; now `com.edutrack.app` everywhere (applicationId, namespace, Kotlin folder). Firebase values can come from `.env` (`FIREBASE_*`, empty = default).
- Release builds were signed with the debug key; they now use `android/key.properties` when present (debug only as fallback), and `key.properties` / `*.jks` are gitignored.
- Uploads: Express took 25 MB ("about 18 MB") but Vercel refuses bodies over 4.5 MB; the limit is now 4.5 MB with a "max about 3 MB" message, and the app refuses files over 3 MB before sending.
- Turso cold start re-ran the whole schema, migrations and seed (many HTTPS round trips); a `meta` table now stores `schema_version` and `seed_hash`, so a known database costs one query each.
- Seeding on every start also re-created a department the main admin had deleted or renamed; the seed now runs only when the seed files change.
- `POST /auth/setup`: two requests at the same time could both create a main admin (the Firebase call sits between the check and the insert); the check is repeated inside the insert transaction and the loser's Firebase login is removed.
- `POST /exams` / `PUT /exams/:id` allowed a second mid or final for the same course (upload already refused it); they now return 409.
- Empty `PORT=` gave port 0 and empty `DB_FILE=` an empty path; empty values now use the defaults. Same for an empty `API_URL=` in the app's `.env`.
- Turso settings are checked at start: the URL must be `libsql://` or `https://` and an empty `TURSO_AUTH_TOKEN` gives a clear error.
- Exam dates without a year used the server's UTC year, so on 1 January before 06:00 Bangladesh time they got last year; they now use the year in Asia/Dhaka.
- Class alarms were scheduled in the phone's time zone, so a phone set to UTC (or an unknown zone) rang 6 hours off; alarms are now always scheduled in Asia/Dhaka, the routine's time zone (`flutter_timezone` removed).
- Reminder `sync()` errors (e.g. alarm permission revoked) were unhandled Future errors from listeners and button taps; they are now caught, logged and shown via `syncError`.
- A slow load that finished after logout or after the main admin opened another department overwrote the new list with the old department's data; loads now carry a ticket and stale answers are dropped (newest load wins).
- Teachers/students kept the offline copy until a manual refresh, so routine changes by the admin (and the alarms built from them) were missed; the app now reloads when it comes back to the foreground (at most once a minute).
- `setState` after `await` without a `mounted` check (login department picker, date/time pickers, debug reset) could throw after the screen closed; guarded.
