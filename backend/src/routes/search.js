const express = require('express');
const { DAYS, toTeacher, toCourse, toSchedule, toExam, normalizeCode } = require('../model');

/**
 * GET /search?q=...  (everyone logged in, own department)
 *
 * - Teacher name  → that teacher's full weekly routine
 * - Course code / title → the course, its routine, and its mid-term / final exams
 */
module.exports = function searchRoutes(db) {
  const r = express.Router();

  r.get('/', (req, res) => {
    const q = String(req.query.q ?? '').trim().toLowerCase();
    const dept = req.user.department_id;
    if (!q) return res.json({ query: '', teachers: [], courses: [] });

    const deptName = db.prepare('SELECT name FROM departments WHERE id = ?').get(dept).name;
    const schedules = db.prepare('SELECT * FROM schedules WHERE department_id = ?').all(dept)
      .sort((a, b) => DAYS.indexOf(a.day) - DAYS.indexOf(b.day) || a.start_minutes - b.start_minutes);
    const exams = db.prepare('SELECT * FROM exams WHERE department_id = ? ORDER BY date, start_minutes').all(dept);
    const codeQ = normalizeCode(q).toLowerCase();

    const teachers = db.prepare('SELECT * FROM teachers WHERE department_id = ? ORDER BY name').all(dept)
      .filter((t) => t.name.toLowerCase().includes(q))
      .map((t) => ({
        teacher: toTeacher(t, deptName),
        classes: schedules.filter((s) => s.teacher_id === t.id).map(toSchedule),
      }));

    const courses = db.prepare('SELECT * FROM courses WHERE department_id = ? ORDER BY semester, code').all(dept)
      .filter((c) => c.code.toLowerCase().includes(codeQ) || c.title.toLowerCase().includes(q))
      .map((c) => {
        const code = c.code.toUpperCase();
        return {
          course: toCourse(c),
          classes: schedules.filter((s) => s.course_code.toUpperCase() === code).map(toSchedule),
          exams: exams.filter((e) => e.course_code.toUpperCase() === code).map(toExam),
        };
      });

    res.json({ query: q, teachers, courses });
  });

  return r;
};
