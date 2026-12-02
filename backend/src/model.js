const crypto = require('node:crypto');
const { bad } = require('./errors');

const DAYS = ['saturday', 'sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday'];
const EXAM_TYPES = ['mid', 'final'];

const newId = (prefix) => `${prefix}-${crypto.randomUUID()}`;

/**
 * The current year in Bangladesh (Asia/Dhaka, UTC+6, no daylight saving).
 * The server itself runs in UTC on Vercel, where `new Date().getFullYear()`
 * still says last year for the first six hours of 1 January in Dhaka.
 */
const DHAKA_OFFSET_MS = 6 * 60 * 60 * 1000;
const dhakaYear = (now = new Date()) => new Date(now.getTime() + DHAKA_OFFSET_MS).getUTCFullYear();

// ---------- Row → JSON (same field names the Flutter models use) ----------

const toDepartment = (r) => ({ id: r.id, code: r.code, name: r.name, faculty: r.faculty });

const toUser = (r, dept) => ({
  id: r.id,
  name: r.name,
  email: r.email,
  role: r.role,
  isActive: !!r.is_active,
  isSuper: !!r.is_super,
  isApproved: r.is_approved == null ? true : !!r.is_approved,
  teacherId: r.teacher_id ?? null,
  departmentId: r.department_id,
  ...(dept ? { department: toDepartment(dept) } : {}),
});

const toTeacher = (r, deptName) => ({
  id: r.id,
  name: r.name,
  email: r.email,
  department: deptName,
  designation: r.designation,
  phone: r.phone,
});

const toCourse = (r) => ({
  code: r.code,
  title: r.title,
  credit: r.credit,
  marks: r.marks,
  semester: r.semester,
  description: r.description,
});

const toSchedule = (r) => ({
  id: r.id,
  courseCode: r.course_code,
  teacherId: r.teacher_id,
  day: r.day,
  startMinutes: r.start_minutes,
  endMinutes: r.end_minutes,
  room: r.room,
});

const toExam = (r) => ({
  id: r.id,
  courseCode: r.course_code,
  type: r.type,
  date: r.date,
  startMinutes: r.start_minutes,
  endMinutes: r.end_minutes,
  room: r.room,
  note: r.note,
});

// ---------- Input parsing ----------

const str = (v) => (v == null ? '' : String(v).trim());

/** Course codes are stored like "PSY 102" (one space, upper case). */
function normalizeCode(v) {
  return str(v)
    .toUpperCase()
    .replace(/[\s_-]+/g, ' ')
    .replace(/^([A-Z]+)\s*(\d)/, '$1 $2');
}

const isEmail = (v) => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v);

/** Accepts 570, "9:30", "09:30", "9:30 AM", "1:15pm". Returns minutes or null. */
function parseTime(v) {
  if (typeof v === 'number' && Number.isInteger(v)) return v >= 0 && v < 1440 ? v : null;
  const m = str(v).toLowerCase().match(/^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/);
  if (!m) return null;
  let h = Number(m[1]);
  const min = Number(m[2] ?? 0);
  if (m[3]) {
    if (h < 1 || h > 12) return null;
    if (m[3] === 'pm' && h !== 12) h += 12;
    if (m[3] === 'am' && h === 12) h = 0;
  }
  if (h > 23 || min > 59) return null;
  return h * 60 + min;
}

/** Accepts "saturday", "Sat", "SAT". */
function parseDay(v) {
  const s = str(v).toLowerCase();
  if (s.length < 3) return null;
  return DAYS.find((d) => d === s || (s.length === 3 && d.startsWith(s))) ?? null;
}

function requireFields(obj, fields) {
  for (const [key, label] of fields) {
    if (!str(obj[key])) throw bad(`${label} is required.`);
  }
}

function parseCourse(body, { code } = {}) {
  const course = {
    code: normalizeCode(code ?? body.code),
    title: str(body.title),
    credit: Number(body.credit),
    marks: body.marks == null || body.marks === '' ? 100 : Number(body.marks),
    semester: Number(body.semester),
    description: str(body.description),
  };
  if (!course.code) throw bad('Course code is required.');
  if (!course.title) throw bad('Course title is required.');
  if (!(course.credit > 0)) throw bad('Credit must be greater than 0.');
  if (!Number.isInteger(course.semester) || course.semester < 1) {
    throw bad('Semester must be 1 or more.');
  }
  if (!Number.isInteger(course.marks) || course.marks < 0) throw bad('Marks must be a whole number.');
  return course;
}

function parseSlot(body, label) {
  const start = parseTime(body.startMinutes ?? body.start ?? body.starttime);
  const end = parseTime(body.endMinutes ?? body.end ?? body.endtime);
  if (start == null) throw bad(`${label}: start time is invalid.`);
  if (end == null) throw bad(`${label}: end time is invalid.`);
  if (end <= start) throw bad(`${label}: end time must be after start time.`);
  return { start, end };
}

const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/**
 * Exam dates as people write them → "2026-12-15", or null.
 * 2026-12-15 · 15/12/2026 · 15-12-26 · 15.12.2026 (day first) ·
 * 15 Dec 2026 · 15th December, 2026 · Dec 15, 2026 · Excel day numbers.
 * Without a year, [year] is used.
 */
function parseDate(v, year = dhakaYear()) {
  const s = str(v).toLowerCase().replace(/(\d)(st|nd|rd|th)\b/g, '$1');
  const iso = (y, m, d) => {
    y = Number(y);
    if (y < 100) y += 2000;
    const date = new Date(Date.UTC(y, Number(m) - 1, Number(d)));
    if (date.getUTCMonth() !== Number(m) - 1 || date.getUTCDate() !== Number(d)) return null;
    return date.toISOString().slice(0, 10);
  };
  let m = s.match(/^(\d{5})(?:\.0+)?$/);
  if (m) {
    const n = Number(m[1]);
    if (n > 30000 && n < 80000) return new Date(Date.UTC(1899, 11, 30) + n * 86400000).toISOString().slice(0, 10);
  }
  m = s.match(/\b(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\b/);
  if (m) return iso(m[1], m[2], m[3]);
  m = s.match(/\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{2}|\d{4})\b/);
  if (m) return iso(m[3], m[2], m[1]);
  const mon = (w) => MONTHS.indexOf(w.slice(0, 3)) + 1;
  m = s.match(/\b(\d{1,2})[\s-]*([a-z]{3,9})\.?[\s,-]*(\d{4}|\d{2})?\b/);
  if (m && mon(m[2]) > 0) return iso(m[3] ?? year, mon(m[2]), m[1]);
  m = s.match(/\b([a-z]{3,9})\.?\s*(\d{1,2})(?:\s*,?\s*(\d{4}))?\b/);
  if (m && mon(m[1]) > 0) return iso(m[3] ?? year, mon(m[1]), m[2]);
  return null;
}

/** "mid", "Mid Term", "midterm exam", "final", "Final Examination" → mid / final. */
function parseExamType(v) {
  const s = str(v).toLowerCase();
  if (/mid/.test(s)) return 'mid';
  if (/final|semester\s*end|term\s*end/.test(s)) return 'final';
  return null;
}

function parseExam(body) {
  const type = parseExamType(body.type);
  if (!type) throw bad('Exam type must be "mid" or "final".');
  const date = parseDate(body.date);
  if (!date) throw bad(`Exam date "${str(body.date)}" is not valid — use 2026-12-15 or 15/12/2026.`);
  const { start, end } = parseSlot(body, 'Exam');
  return {
    courseCode: normalizeCode(body.courseCode),
    type,
    date,
    start,
    end,
    room: str(body.room),
    note: str(body.note),
  };
}

// ---------- CSV ----------

/** Small RFC-4180 CSV parser (quotes, commas and newlines inside quotes) → rows of cells. */
function parseCsvRows(text) {
  const rows = [];
  let row = [];
  let field = '';
  let quoted = false;
  const src = String(text).replace(/^﻿/, '');
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (quoted) {
      if (c === '"' && src[i + 1] === '"') { field += '"'; i++; }
      else if (c === '"') quoted = false;
      else field += c;
    } else if (c === '"') quoted = true;
    else if (c === ',') { row.push(field); field = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && src[i + 1] === '\n') i++;
      row.push(field); field = '';
      if (row.some((f) => f.trim() !== '')) rows.push(row);
      row = [];
    } else field += c;
  }
  row.push(field);
  if (row.some((f) => f.trim() !== '')) rows.push(row);
  return rows;
}

/** CSV text → objects keyed by the header row (lower case, letters only). */
function parseCsv(text) {
  const rows = parseCsvRows(text);
  if (rows.length === 0) return [];

  const header = rows[0].map((h) => h.trim().toLowerCase().replace(/[^a-z]/g, ''));
  return rows.slice(1).map((r) => Object.fromEntries(header.map((h, i) => [h, (r[i] ?? '').trim()])));
}

module.exports = {
  DAYS,
  EXAM_TYPES,
  newId,
  dhakaYear,
  toDepartment,
  toUser,
  toTeacher,
  toCourse,
  toSchedule,
  toExam,
  str,
  normalizeCode,
  isEmail,
  parseTime,
  parseDay,
  requireFields,
  parseCourse,
  parseSlot,
  parseExam,
  parseDate,
  parseExamType,
  parseCsv,
  parseCsvRows,
};
