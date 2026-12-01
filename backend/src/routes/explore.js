const express = require('express');
const { DAYS, toDepartment, toTeacher, toCourse, toSchedule, toExam, normalizeCode } = require('../model');
const { HttpError } = require('../errors');

/**
 * University-wide, read-only (everyone logged in, any department):
 *
 *   GET /explore/search?q=...      departments (name / code / faculty) and
 *                                  courses (code / title) of every department,
 *                                  each course with its classes and exams.
 *                                  Empty q → every department.
 *   GET /explore/departments/:id   everything of one department: courses,
 *                                  teachers, weekly routine and exams.
 */
module.exports = function exploreRoutes(db) {
  const r = express.Router();

  const byDayAndTime = (a, b) =>
    DAYS.indexOf(a.day) - DAYS.indexOf(b.day) || a.start_minutes - b.start_minutes;

  const departmentsWithCounts = () => db
    .prepare(
      `SELECT d.*,
              (SELECT COUNT(*) FROM courses c WHERE c.department_id = d.id) AS courses,
              (SELECT COUNT(*) FROM teachers t WHERE t.department_id = d.id) AS teachers,
              (SELECT COUNT(*) FROM schedules s WHERE s.department_id = d.id) AS classes
         FROM departments d ORDER BY d.faculty, d.name`,
    )
    .all()
    .map((d) => ({
      ...toDepartment(d),
      courses: Number(d.courses),
      teachers: Number(d.teachers),
      classes: Number(d.classes),
    }));

  r.get('/search', (req, res) => {
    const q = String(req.query.q ?? '').trim().toLowerCase();
    const all = departmentsWithCounts();
    if (!q) return res.json({ query: '', departments: all, courses: [] });

    const departments = all.filter((d) =>
      [d.name, d.code, d.faculty].some((v) => String(v).toLowerCase().includes(q)));

    const codeQ = normalizeCode(q).toLowerCase();
    const found = db
      .prepare(
        `SELECT * FROM courses
          WHERE LOWER(code) LIKE ? OR LOWER(title) LIKE ?
          ORDER BY department_id, semester, code LIMIT 60`,
      )
      .all(`%${codeQ}%`, `%${q}%`);

    const deptById = new Map(all.map((d) => [d.id, d]));
    const deptIds = [...new Set(found.map((c) => c.department_id))];
    const perDept = new Map(deptIds.map((id) => [id, {
      schedules: db.prepare('SELECT * FROM schedules WHERE department_id = ?').all(id).sort(byDayAndTime),
      exams: db.prepare('SELECT * FROM exams WHERE department_id = ? ORDER BY date, start_minutes').all(id),
      teachers: db.prepare('SELECT * FROM teachers WHERE department_id = ?').all(id),
    }]));

    const courses = found.map((c) => {
      const data = perDept.get(c.department_id);
      const dept = deptById.get(c.department_id);
      const code = c.code.toUpperCase();
      const classes = data.schedules.filter((s) => s.course_code.toUpperCase() === code);
      const teacherIds = new Set(classes.map((s) => s.teacher_id));
      return {
        department: dept ? { id: dept.id, code: dept.code, name: dept.name, faculty: dept.faculty } : null,
        course: toCourse(c),
        classes: classes.map(toSchedule),
        teachers: data.teachers.filter((t) => teacherIds.has(t.id)).map((t) => toTeacher(t, dept?.name ?? '')),
        exams: data.exams.filter((e) => e.course_code.toUpperCase() === code).map(toExam),
      };
    });

    res.json({ query: q, departments, courses });
  });

  r.get('/departments/:id', (req, res) => {
    const id = Number(req.params.id);
    const d = db.prepare('SELECT * FROM departments WHERE id = ?').get(id);
    if (!d) throw new HttpError(404, 'Department not found.');
    res.json({
      department: toDepartment(d),
      courses: db.prepare('SELECT * FROM courses WHERE department_id = ? ORDER BY semester, code').all(id).map(toCourse),
      teachers: db.prepare('SELECT * FROM teachers WHERE department_id = ? ORDER BY name').all(id)
        .map((t) => toTeacher(t, d.name)),
      schedules: db.prepare('SELECT * FROM schedules WHERE department_id = ?').all(id).sort(byDayAndTime).map(toSchedule),
      exams: db.prepare('SELECT * FROM exams WHERE department_id = ? ORDER BY date, start_minutes').all(id).map(toExam),
    });
  });

  return r;
};
