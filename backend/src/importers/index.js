const path = require('node:path');
const { readXlsx, readDocx } = require('./office');
const { readPdf } = require('./pdf');
const {
  parseCsvRows, normalizeCode, parseDay, parseTime, parseDate, parseExamType, DAYS,
} = require('../model');
const { bad } = require('../errors');

/**
 * Turns any file the admin picks (CSV, Excel, Word, PDF, text, JSON …)
 * into the CSV the upload screen understands, for one of three kinds:
 *
 *   routine     → course,teacher,day,start,end,room
 *   syllabus    → code,title,credit,semester,marks,description
 *   departments → code,name,faculty
 *
 * Tables with a header row are mapped by column name. Files without
 * one (plain text, PDFs, class-routine grids) are read line by line.
 */

const COLUMNS = {
  routine: ['course', 'teacher', 'day', 'start', 'end', 'room'],
  syllabus: ['code', 'title', 'credit', 'semester', 'marks', 'description'],
  departments: ['code', 'name', 'faculty'],
  exams: ['course', 'type', 'date', 'start', 'end', 'room', 'note'],
};

// Header names people use → our column. Compared without spaces/symbols.
const ALIASES = {
  routine: {
    course: ['course', 'coursecode', 'courseno', 'coursenumber', 'subjectcode', 'subject', 'code'],
    teacher: ['teacher', 'teachername', 'teacheremail', 'courseteacher', 'instructor', 'lecturer', 'facultymember', 'taughtby', 'email', 'faculty', 'teacherid'],
    day: ['day', 'weekday', 'days'],
    start: ['start', 'starttime', 'from', 'begin', 'timefrom', 'startat'],
    end: ['end', 'endtime', 'to', 'till', 'timeto', 'finish', 'endat'],
    time: ['time', 'timeslot', 'slot', 'period', 'classtime', 'schedule'],
    room: ['room', 'roomno', 'roomnumber', 'venue', 'classroom', 'location', 'hall', 'rm'],
  },
  syllabus: {
    code: ['code', 'coursecode', 'courseno', 'coursenumber', 'subjectcode', 'course'],
    title: ['title', 'coursetitle', 'coursename', 'name', 'subjectname', 'subject'],
    credit: ['credit', 'credits', 'credithour', 'credithours', 'ch', 'cr'],
    semester: ['semester', 'sem', 'term', 'yearsemester', 'level', 'yearsem'],
    marks: ['marks', 'mark', 'fullmarks', 'totalmarks'],
    description: ['description', 'details', 'content', 'contents', 'details'],
  },
  exams: {
    course: ['course', 'coursecode', 'courseno', 'coursenumber', 'subjectcode', 'subject', 'code', 'paper', 'papercode'],
    type: ['type', 'examtype', 'exam', 'examination', 'term'],
    date: ['date', 'examdate', 'dateofexam', 'dateday', 'dayanddate', 'datedays'],
    start: ['start', 'starttime', 'from', 'begin', 'timefrom'],
    end: ['end', 'endtime', 'to', 'till', 'timeto', 'finish'],
    time: ['time', 'examtime', 'timeslot', 'slot', 'shift', 'session'],
    room: ['room', 'roomno', 'roomnumber', 'venue', 'hall', 'examhall', 'centre', 'center', 'location'],
    note: ['note', 'notes', 'remarks', 'remark', 'comment', 'comments', 'coursetitle', 'title'],
  },
  departments: {
    code: ['code', 'deptcode', 'departmentcode', 'shortname', 'short', 'abbreviation', 'abbr'],
    name: ['name', 'department', 'departmentname', 'dept', 'deptname'],
    faculty: ['faculty', 'facultyname', 'school'],
  },
};

const norm = (h) => String(h).toLowerCase().replace(/[^a-z]/g, '');
const clean = (s) => String(s ?? '').replace(/\s+/g, ' ').trim();

// Course codes such as "PSY 102", "CSE-1101", "ENG164", "STA 262A".
const CODE_RE = /\b([A-Z]{2,5})\s*[-_]?\s*(\d{3,4}[A-Z]?)\b/;
const CODE_RE_G = new RegExp(CODE_RE.source, 'g');

// ---------------- Reading files ----------------

function decodeText(buf) {
  if (buf[0] === 0xff && buf[1] === 0xfe) return buf.subarray(2).toString('utf16le');
  if (buf[0] === 0xfe && buf[1] === 0xff) {
    const b = Buffer.from(buf.subarray(2));
    b.swap16();
    return b.toString('utf16le');
  }
  return buf.toString('utf8').replace(/^﻿/, '');
}

const looksBinary = (buf) => {
  const n = Math.min(buf.length, 4000);
  let bad = 0;
  for (let i = 0; i < n; i++) if (buf[i] === 0) bad++;
  return bad > 0;
};

/**
 * Reads a file into { table?: string[][], lines?: string[], source }.
 */
function readFile(fileName, buf) {
  const ext = path.extname(String(fileName ?? '')).toLowerCase().replace('.', '');
  const head = buf.subarray(0, 8).toString('latin1');
  try {
    if (head.startsWith('%PDF') || ext === 'pdf') {
      const lines = readPdf(buf);
      if (!lines.some((l) => l.trim())) {
        throw bad('This PDF has no text in it (it looks like a scanned picture). Use a PDF with real text, or an Excel/Word/CSV file.');
      }
      return { lines, source: 'PDF' };
    }
    if (head.startsWith('PK')) {
      if (ext === 'docx' || ext === 'docm' || ext === 'dotx') return { lines: readDocx(buf), source: 'Word' };
      if (ext === 'xlsx' || ext === 'xlsm' || ext === 'xltx') return { table: readXlsx(buf), source: 'Excel' };
      try {
        return { table: readXlsx(buf), source: 'Excel' };
      } catch {
        return { lines: readDocx(buf), source: 'Word' };
      }
    }
  } catch (e) {
    if (e.status) throw e;
    throw bad(`Could not read "${fileName}": ${e.message}.`);
  }
  if (head.startsWith('\xD0\xCF\x11\xE0')) {
    throw bad(`"${fileName}" is an old Office file (.xls / .doc). Open it and "Save as" .xlsx, .docx or .csv, then upload again.`);
  }
  if (/^(png|jpe?g|gif|webp|heic|bmp|tiff?)$/.test(ext)) {
    throw bad(`"${fileName}" is a picture. Pictures can't be read — use a PDF, Excel, Word, CSV or text file.`);
  }
  if (looksBinary(buf) && !(buf[0] === 0xff || buf[0] === 0xfe)) {
    throw bad(`"${fileName}" can't be read. Use a CSV, Excel (.xlsx), Word (.docx), PDF or text file.`);
  }

  const text = decodeText(buf);
  if (ext === 'json' || /^\s*[[{]/.test(text)) {
    try {
      let data = JSON.parse(text);
      if (!Array.isArray(data)) data = data.rows ?? data.courses ?? data.departments ?? data.classes ?? data.routine ?? [];
      if (Array.isArray(data) && data.length && typeof data[0] === 'object') {
        const keys = [...new Set(data.flatMap((o) => Object.keys(o)))];
        return { table: [keys, ...data.map((o) => keys.map((k) => clean(o[k])))], source: 'JSON' };
      }
    } catch {
      /* not JSON, read as text */
    }
  }
  const lines = text.split(/\r\n|\r|\n/);
  return { lines, source: ext === 'csv' ? 'CSV' : 'text' };
}

/** Splits text lines into cells when they look like a table. */
function linesToTable(lines, source) {
  const nonEmpty = lines.filter((l) => l.trim());
  if (nonEmpty.length === 0) return [];
  const share = (re) => nonEmpty.filter((l) => re.test(l)).length / nonEmpty.length;
  const count = (ch) => nonEmpty.slice(0, 20).reduce((n, l) => n + l.split(ch).length - 1, 0);
  const commas = count(',');
  if ((source === 'CSV' && commas >= Math.max(count(';'), count('\t'))) || (share(/,/) > 0.6 && !share(/\t/) && commas >= count(';'))) {
    return parseCsvRows(lines.join('\n'));
  }
  if (share(/\t/) > 0.3) return lines.map((l) => l.split('\t').map(clean));
  if (share(/;/) > 0.6) return lines.map((l) => l.split(';').map(clean));
  if (share(/\|/) > 0.5) return lines.map((l) => l.split('|').map(clean).filter((c, i, a) => c || (i > 0 && i < a.length - 1)));
  // Columns lined up with spaces (text exports, PDFs).
  if (share(/\S {2,}\S/) > 0.4) return lines.map((l) => l.trim().split(/ {2,}/).map(clean));
  return lines.map((l) => [clean(l)]);
}

// ---------------- Header mapping ----------------

function findHeader(table, kind) {
  const aliases = ALIASES[kind];
  for (let r = 0; r < Math.min(table.length, 25); r++) {
    const cells = table[r].map(norm);
    const map = {};
    const used = new Set();
    for (const [field, names] of Object.entries(aliases)) {
      // Best (earliest) alias wins, so "course title" beats "course".
      let best = -1;
      let bestRank = Infinity;
      cells.forEach((c, i) => {
        if (used.has(i) || !c) return;
        const rank = names.indexOf(c);
        if (rank >= 0 && rank < bestRank) { best = i; bestRank = rank; }
      });
      if (best >= 0) { map[field] = best; used.add(best); }
    }
    const hits = Object.keys(map).length;
    const enough = kind === 'exams' ? (map.course != null && map.date != null) : kind === 'routine' ? hits >= 3 : kind === 'syllabus' ? (map.code != null && hits >= 2) : map.name != null;
    if (enough) return { row: r, map };
  }
  return null;
}

// ---------------- Values ----------------

const ORDINALS = { first: '1st', second: '2nd', third: '3rd', fourth: '4th', fifth: '5th' };

/** "1st Year 2nd Semester", "1-2", "Y1S2", "L2T1", "Semester 3", "3" → 1..8. */
function parseSemester(v, { loose = true } = {}) {
  let s = String(v ?? '').toLowerCase();
  s = s.replace(/\b(first|second|third|fourth|fifth)\b/g, (w) => ORDINALS[w]);
  let m = s.match(/(\d)\s*(?:st|nd|rd|th)?\s*year\D{0,15}?(\d)\s*(?:st|nd|rd|th)?\s*(?:sem|term)/);
  if (m) return (Number(m[1]) - 1) * 2 + Number(m[2]);
  m = s.match(/(\d)\s*(?:st|nd|rd|th)?\s*(?:sem|term)\w*\D{0,15}?(\d)\s*(?:st|nd|rd|th)?\s*year/);
  if (m) return (Number(m[2]) - 1) * 2 + Number(m[1]);
  m = s.match(/\b[yl]\s*(\d)\s*[st]\s*(\d)\b/);
  if (m) return (Number(m[1]) - 1) * 2 + Number(m[2]);
  if (loose) {
    m = s.trim().match(/^(\d)\s*[-/.]\s*(\d)$/);
    if (m) return (Number(m[1]) - 1) * 2 + Number(m[2]);
  }
  m = s.match(/(?:sem|semester|term)\s*[-:#]?\s*(\d{1,2})\b/) ?? s.match(/\b(\d{1,2})\s*(?:st|nd|rd|th)?\s*(?:sem|term)/);
  if (m) return Number(m[1]);
  if (loose && /^\s*\d{1,2}\s*$/.test(s)) return Number(s);
  return null;
}

/** Excel stores times as fractions of a day (0.375 = 9:00). */
function fixTime(v) {
  const s = clean(v);
  if (/^0?\.\d+$/.test(s)) {
    const m = Math.round(Number(s) * 1440);
    return `${Math.floor(m / 60)}:${String(m % 60).padStart(2, '0')}`;
  }
  return s.replace(/(\d)\.(\d{2})/, '$1:$2').replace(/\s*([ap])\.?\s*m\.?$/i, ' $1m').toUpperCase();
}

const TIME_TOKEN = String.raw`\d{1,2}(?:[:.]\d{2})?\s*(?:[ap]\.?\s*m\.?)?`;
const RANGE_RE = new RegExp(`(${TIME_TOKEN})\\s*(?:-|–|—|to|till)\\s*(${TIME_TOKEN})`, 'i');

/** "9:00-10:30", "9.00 AM – 10.30 AM" → [start, end]. Fills AM/PM from the other side. */
function splitRange(v) {
  const m = String(v ?? '').match(RANGE_RE);
  if (!m) return null;
  let a = fixTime(m[1]);
  let b = fixTime(m[2]);
  const ap = (x) => x.match(/[AP]M$/)?.[0];
  if (ap(b) && !ap(a)) {
    // "11:00-12:30 PM": start is AM if it is bigger than end on the clock.
    const ha = parseInt(a, 10);
    const hb = parseInt(b, 10);
    a = `${a} ${ap(b) === 'PM' && ha !== 12 && hb !== 12 && ha > hb ? 'AM' : ap(b)}`;
  }
  if (ap(a) && !ap(b)) b = `${b} ${ap(a)}`;
  if (parseTime(a) == null || parseTime(b) == null) return null;
  // Campus hours without AM/PM: "1:00-2:30" is afternoon.
  const fix = (x) => {
    if (ap(x)) return x;
    const h = parseInt(x, 10);
    return h >= 1 && h <= 6 ? `${x} PM` : x;
  };
  return [fix(a), fix(b)];
}

const DAY_RE = /\b(sat(?:urday)?|sun(?:day)?|mon(?:day)?|tue(?:s|sday)?|wed(?:nesday)?|thu(?:r|rs|rsday)?|fri(?:day)?)\b/i;
const dayOf = (v) => {
  const m = String(v ?? '').match(DAY_RE);
  return m ? parseDay(m[1].slice(0, 3)) : null;
};
const dayLabel = (d) => d[0].toUpperCase() + d.slice(1, 3);

// ---------------- Teachers ----------------

const TITLES = /^(md|mohammad|mohammed|muhammad|mst|mrs|mr|ms|dr|prof|professor|sk|sheikh)\.?$/i;

function teacherMatcher(teachers) {
  const keys = [];
  for (const t of teachers) {
    const words = t.name.split(/\s+/).filter(Boolean);
    const core = words.filter((w) => !TITLES.test(w));
    const initials = new Set([
      words.map((w) => w[0]).join(''),
      core.map((w) => w[0]).join(''),
    ].filter((x) => x.length >= 2).map((x) => x.toUpperCase()));
    keys.push({ t, email: t.email.toLowerCase(), name: t.name.toLowerCase(), core: core.join(' ').toLowerCase(), initials });
  }
  return (text) => {
    const low = String(text).toLowerCase();
    for (const k of keys) if (k.email && low.includes(k.email)) return k.t;
    let best = null;
    for (const k of keys) {
      if (low.includes(k.name) || (k.core.length > 4 && low.includes(k.core))) {
        if (!best || k.name.length > best.name.length) best = k;
      }
    }
    if (best) return best.t;
    const tokens = String(text).match(/\b[A-Z]{2,5}\b/g) ?? [];
    for (const tok of tokens) {
      const hit = keys.filter((k) => k.initials.has(tok));
      if (hit.length === 1) return hit[0].t;
    }
    return null;
  };
}

// ---------------- Kind: routine ----------------

const ROOM_RE = /\b(?:room|rm|r|class\s*room|gallery|lab|hall)\s*[-.:#]?\s*(?:no\.?\s*)?([A-Z]?\d{1,4}[A-Z]?|[A-Z]-?\d+)\b/i;

/** "R-301", "Rm 301", "Room no. 301", "Lab 2", or a bare "301" left over. */
function roomOf(text) {
  const m = text.match(ROOM_RE);
  if (m) return /^(r|rm|room)\b/i.test(m[0]) || /^r\s*[-.:#]/i.test(m[0]) ? `Room ${m[1]}` : clean(m[0]);
  const rest = text.replace(CODE_RE_G, ' ').replace(RANGE_RE, ' ');
  const bare = rest.match(/\b(\d{3,4}[A-Z]?)\b/);
  return bare ? `Room ${bare[1]}` : '';
}

function routineFromLine(text, ctx) {
  const code = text.match(CODE_RE);
  if (!code) return null;
  const range = splitRange(text);
  const day = dayOf(text) ?? ctx.day;
  if (!range || !day) return null;
  const teacher = ctx.matchTeacher(text);
  let teacherText = teacher ? teacher.email : '';
  if (!teacherText) {
    // Whatever text is left is probably the teacher.
    const rest = text
      .replace(CODE_RE, ' ').replace(RANGE_RE, ' ').replace(DAY_RE, ' ').replace(ROOM_RE, ' ')
      .replace(/[|,;()[\]\t]+/g, ' ').replace(/\s+/g, ' ').trim();
    teacherText = rest;
  }
  return {
    course: normalizeCode(`${code[1]} ${code[2]}`),
    teacher: teacherText,
    day: dayLabel(day),
    start: range[0],
    end: range[1],
    room: roomOf(text),
  };
}

/** Grid routine: days down the side, time slots across the top. */
function routineFromGrid(table, ctx) {
  for (let h = 0; h < Math.min(table.length, 15); h++) {
    const slots = table[h].map((c) => splitRange(c));
    if (slots.filter(Boolean).length < 2) continue;
    const out = [];
    let day = null;
    for (const row of table.slice(h + 1)) {
      day = dayOf(row[0]) ?? (row[0] ? null : day);
      if (!day) continue;
      row.forEach((cell, i) => {
        if (i === 0 || !slots[i] || !cell) return;
        // A cell can hold more than one class (combined/parallel groups).
        for (const part of String(cell).split(/\n|\/(?=\s*[A-Z]{2,5}\s*-?\s*\d)|;/)) {
          const r = routineFromLine(`${part} ${dayLabel(day)} ${slots[i][0]}-${slots[i][1]}`, ctx);
          if (r) out.push(r);
        }
      });
    }
    if (out.length) return out;
  }
  return null;
}

function routineRow(obj, ctx) {
  let start = obj.start != null ? fixTime(obj.start) : '';
  let end = obj.end != null ? fixTime(obj.end) : '';
  if ((!start || !end) && obj.time) {
    const r = splitRange(obj.time);
    if (r) [start, end] = r;
  }
  if (!end && start) {
    const r = splitRange(start);
    if (r) [start, end] = r;
  }
  const teacherRaw = clean(obj.teacher);
  const t = teacherRaw ? ctx.matchTeacher(teacherRaw) : null;
  const day = dayOf(obj.day) ?? ctx.day;
  const codeMatch = clean(obj.course).toUpperCase().match(CODE_RE);
  return {
    course: codeMatch ? normalizeCode(`${codeMatch[1]} ${codeMatch[2]}`) : clean(obj.course),
    teacher: t ? t.email : teacherRaw,
    day: day ? dayLabel(day) : clean(obj.day),
    start,
    end,
    room: clean(obj.room),
  };
}

// ---------------- Kind: syllabus ----------------

function syllabusFromLines(lines) {
  const out = [];
  const seen = new Set();
  let semester = null;
  for (let i = 0; i < lines.length; i++) {
    const line = clean(lines[i].replace(/\t/g, '  '));
    if (!line) continue;
    const code = line.match(CODE_RE);
    const sem = parseSemester(line, { loose: false });
    if (!code || code.index > 12) {
      if (sem && sem <= 12 && /year|sem|term/i.test(line) && line.length < 80) semester = sem;
      continue;
    }
    // A course row may wrap onto the next line(s) — join until the next code.
    let text = line;
    for (let j = 1; j <= 2 && i + j < lines.length; j++) {
      if (/credit|\b\d+(?:\.\d+)?\s*$/i.test(text) && /\d/.test(text.slice(code.index + code[0].length))) break;
      const nxt = clean(lines[i + j]);
      if (!nxt || CODE_RE.test(nxt) || /year|semester/i.test(nxt)) break;
      text += ` ${nxt}`;
    }
    const courseCode = normalizeCode(`${code[1]} ${code[2]}`);
    let rest = text.slice(code.index + code[0].length).replace(/\t/g, ' ');
    rest = rest.replace(/\bbook\s*p(?:age)?\.?\s*\d+/gi, ' ').replace(/\bp\.\s*\d+/gi, ' ');

    let credit = null;
    let marks = null;
    let m = rest.match(/credits?\s*(?:hours?)?\s*[:=-]?\s*(\d+(?:\.\d+)?)/i) ?? rest.match(/(\d+(?:\.\d+)?)\s*credits?\b/i);
    if (m) credit = Number(m[1]);
    m = rest.match(/marks?\s*[:=-]?\s*(\d{2,3})/i) ?? rest.match(/(\d{2,3})\s*marks?\b/i);
    if (m) marks = Number(m[1]);

    let title = rest
      .replace(/credits?\s*(?:hours?)?\s*[:=-]?\s*\d+(?:\.\d+)?/gi, ' ')
      .replace(/\d+(?:\.\d+)?\s*credits?\b/gi, ' ')
      .replace(/marks?\s*[:=-]?\s*\d{2,3}/gi, ' ')
      .replace(/\d{2,3}\s*marks?\b/gi, ' ');
    // Trailing numbers: "… Psychology I 100 3" → marks 100, credit 3.
    const nums = [];
    title = title.replace(/(?:[\s|:,;-]+(\d+(?:\.\d+)?))+[\s|]*$/, (all) => {
      nums.push(...(all.match(/\d+(?:\.\d+)?/g) ?? []).map(Number));
      return ' ';
    });
    for (const n of nums.reverse()) {
      if (credit == null && n > 0 && n <= 12) credit = n;
      else if (marks == null && n >= 25 && n <= 300 && Number.isInteger(n)) marks = n;
    }
    title = clean(title.replace(/^[^A-Za-z0-9(]+|[^A-Za-z0-9)]+$/g, ''));
    if (!credit || !/[A-Za-z]{3,}/.test(title)) continue;
    if (seen.has(courseCode)) continue;
    seen.add(courseCode);
    out.push({
      code: courseCode,
      title,
      credit: String(credit),
      semester: semester ? String(semester) : '',
      marks: String(marks ?? 100),
      description: '',
    });
  }
  return out;
}

function syllabusRow(obj, semesterFromHeading) {
  const code = clean(obj.code).toUpperCase().match(CODE_RE);
  const sem = parseSemester(obj.semester) ?? semesterFromHeading;
  const credit = clean(obj.credit).match(/\d+(?:\.\d+)?/)?.[0] ?? '';
  const marks = clean(obj.marks).match(/\d+/)?.[0] ?? '';
  return {
    code: code ? normalizeCode(`${code[1]} ${code[2]}`) : clean(obj.code),
    title: clean(obj.title),
    credit,
    semester: sem ? String(sem) : '',
    marks: marks || '100',
    description: clean(obj.description),
  };
}

// ---------------- Kind: exams ----------------

/** Exam routine row from a table row ({course,type,date,…}). */
function examRow(obj, ctx) {
  let start = obj.start != null ? fixTime(obj.start) : '';
  let end = obj.end != null ? fixTime(obj.end) : '';
  const range = splitRange(obj.time) ?? splitRange(obj.start) ?? (!start && !end ? ctx.time : null);
  if (range && (!start || !end || splitRange(start))) [start, end] = range;
  const code = clean(obj.course).toUpperCase().match(CODE_RE);
  return {
    course: code ? normalizeCode(`${code[1]} ${code[2]}`) : clean(obj.course),
    type: parseExamType(obj.type) ?? ctx.type ?? '',
    date: parseDate(obj.date, ctx.year) ?? ctx.date ?? clean(obj.date),
    start,
    end,
    room: clean(obj.room),
    note: clean(obj.note),
  };
}

/** Exam routine from text / PDF lines: "15/12/2026  PSY 102  10:00-1:00  Room 301". */
function examsFromLines(lines, ctx) {
  const out = [];
  for (const raw of lines) {
    const line = clean(raw.replace(/\t/g, '  '));
    if (!line) continue;
    const type = parseExamType(line);
    const code = line.match(CODE_RE);
    const date = parseDate(line, ctx.year);
    const range = splitRange(line);
    if (!code) {
      // Headings: "Mid Term Examination", "Date: 15/12/2026", "Time: 10:00 AM - 1:00 PM".
      if (type && line.length < 90) ctx.type = type;
      if (date) ctx.date = date;
      if (range) ctx.time = range;
      continue;
    }
    if (date) ctx.date = date;
    const when = range ?? ctx.time;
    if (!ctx.date || !when) continue;
    for (const c of line.matchAll(CODE_RE_G)) {
      out.push({
        course: normalizeCode(`${c[1]} ${c[2]}`),
        type: type ?? ctx.type ?? '',
        date: ctx.date,
        start: when[0],
        end: when[1],
        room: roomOf(line.replace(CODE_RE_G, ' ').replace(/\b\d{1,4}[-/.]\d{1,2}[-/.]\d{2,4}\b/g, ' ')),
        note: '',
      });
    }
  }
  return out;
}

// ---------------- Kind: departments ----------------

const STOP = new Set(['department', 'dept', 'of', 'and', 'the', 'for', '&', 'in']);
const makeCode = (name) => {
  const words = name.replace(/[^A-Za-z\s&]/g, ' ').split(/\s+/).filter((w) => w && !STOP.has(w.toLowerCase()));
  if (words.length === 1) return words[0].slice(0, 3).toUpperCase();
  return words.map((w) => w[0]).join('').toUpperCase().slice(0, 6);
};

function departmentsFromLines(lines) {
  const out = [];
  let faculty = '';
  for (const raw of lines) {
    let line = clean(raw.replace(/\t/g, ' ')).replace(/^\s*(\d+[.)]|[-•*])\s*/, '');
    if (!line) continue;
    if (/^faculty\s+of\b/i.test(line) && !/department/i.test(line)) {
      faculty = line.replace(/[:\-–]+$/, '').trim();
      continue;
    }
    let code = '';
    let m = line.match(/\(([A-Z]{2,6})\)/);
    if (m) { code = m[1]; line = clean(line.replace(m[0], ' ')); }
    m = line.match(/^([A-Z]{2,6})\s*[-:–,]\s*(.+)$/);
    if (m) { code = m[1]; line = m[2]; }
    m = line.match(/^(.+?)\s*[-:–,]\s*([A-Z]{2,6})$/);
    if (!code && m) { code = m[2]; line = m[1]; }
    if (line.replace(/[^A-Za-z]/g, '').length < 3 || /^(sl|serial|name|department|code)\b/i.test(line) && line.length < 25) continue;
    const name = /department|institute|school/i.test(line) ? line : `Department of ${line}`;
    out.push({ code: code || makeCode(line), name, faculty });
  }
  return out;
}

// ---------------- Main ----------------

const csvCell = (v) => {
  const s = String(v ?? '');
  return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
};

function toCsv(kind, rows) {
  const cols = COLUMNS[kind];
  return [cols.join(','), ...rows.map((r) => cols.map((c) => csvCell(r[c])).join(','))].join('\n') + '\n';
}

/**
 * @param kind      'routine' | 'syllabus' | 'departments'
 * @param fileName  original name (used for the type)
 * @param buf       file bytes
 * @param teachers  the department's teachers (to recognise names / initials)
 * @returns {{ csv: string, rows: number, source: string }}
 */
function convertFile(kind, fileName, buf, { teachers = [] } = {}) {
  if (!COLUMNS[kind]) throw bad('Unknown upload type.');
  if (!buf || buf.length === 0) throw bad(`"${fileName}" is empty.`);
  const file = readFile(fileName, buf);
  const table = file.table ?? linesToTable(file.lines, file.source);
  const lines = file.lines ?? table.map((r) => r.join('\t'));
  const ctx = { matchTeacher: teacherMatcher(teachers), day: null };
  if (kind === 'exams') {
    // Headings above the table: "Mid Term Examination 2026", a common exam time.
    ctx.year = Number(lines.join(' ').match(/\b(20\d{2})\b/)?.[1]) || new Date().getFullYear();
    for (const l of lines.slice(0, 15)) {
      if (!CODE_RE.test(l)) {
        ctx.type = ctx.type ?? parseExamType(l);
        ctx.time = ctx.time ?? splitRange(l);
      }
    }
  }

  let rows = [];
  const header = findHeader(table, kind);
  if (header) {
    let semester = null;
    for (const cells of table.slice(header.row + 1)) {
      const obj = {};
      for (const [field, i] of Object.entries(header.map)) obj[field] = cells[i] ?? '';
      const filled = cells.filter((c) => clean(c)).length;
      if (kind === 'syllabus') {
        // Section headings like "1st Year 2nd Semester" between rows.
        if (filled <= 2 && !CODE_RE.test(cells.join(' '))) {
          const s = parseSemester(cells.join(' '), { loose: false });
          if (s) semester = s;
          continue;
        }
        if (!CODE_RE.test(clean(obj.code).toUpperCase())) continue;
        rows.push(syllabusRow(obj, semester));
      } else if (kind === 'exams') {
        if (filled <= 2 && !CODE_RE.test(cells.join(' ').toUpperCase())) {
          const line = cells.join(' ');
          ctx.type = parseExamType(line) ?? ctx.type;
          ctx.date = parseDate(line, ctx.year) ?? ctx.date;
          continue;
        }
        if (!CODE_RE.test(clean(obj.course).toUpperCase())) continue;
        // Merged "Date" cells in Excel/Word: an empty date means "same as above".
        const e = examRow(obj, ctx);
        if (parseDate(e.date)) ctx.date = e.date;
        rows.push(e);
      } else if (kind === 'routine') {
        if (filled <= 1) {
          const d = dayOf(cells.join(' '));
          if (d) ctx.day = d;
          continue;
        }
        if (!clean(obj.course) || norm(obj.course) === norm(table[header.row][header.map.course])) continue;
        rows.push(routineRow(obj, ctx));
      } else {
        if (!clean(obj.name)) continue;
        const name = clean(obj.name);
        rows.push({
          code: clean(obj.code).toUpperCase() || makeCode(name),
          name: /department|institute|school/i.test(name) ? name : `Department of ${name}`,
          faculty: clean(obj.faculty),
        });
      }
    }
  } else if (kind === 'routine') {
    rows = routineFromGrid(table, ctx) ?? [];
    if (rows.length === 0) {
      for (const l of lines) {
        const line = clean(l.replace(/\t/g, ' '));
        if (!line) continue;
        const r = routineFromLine(line, ctx);
        if (r) rows.push(r);
        else if (dayOf(line) && !CODE_RE.test(line) && line.length < 20) ctx.day = dayOf(line);
      }
    }
  } else if (kind === 'syllabus') {
    rows = syllabusFromLines(lines);
  } else if (kind === 'exams') {
    rows = examsFromLines(lines, ctx);
  } else {
    rows = departmentsFromLines(lines);
  }

  if (rows.length === 0) {
    const what = { routine: 'classes', syllabus: 'courses', departments: 'departments', exams: 'exams' }[kind];
    throw bad(
      `No ${what} were found in "${fileName}". Make sure it has the columns ${COLUMNS[kind].join(', ')} ` +
        '(any order, a header row helps), or use "Use template".',
    );
  }
  return { csv: toCsv(kind, rows), rows: rows.length, source: file.source };
}

module.exports = { convertFile, parseSemester, splitRange, COLUMNS, toCsv, DAYS };
