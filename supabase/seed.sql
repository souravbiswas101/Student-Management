-- =============================================================================
-- Development seed. Runs after the migrations on `supabase db reset`.
--   3 departments (CSE, EEE, BBA), 8 semesters each, courses, 10 teachers
--   per department, 2 academic sessions, one login per role, and a little
--   sample routine / notice data so every screen has something to show.
--
-- Logins (DEV ONLY, change or delete before going live):
--   central admin   admin@example.edu         Password: Dev-Pass-2026
--   lab admin (CSE) labadmin.cse@example.edu  Password: Dev-Pass-2026
--   student (CSE)   student.cse@example.edu   Password: Dev-Pass-2026
-- =============================================================================

-- ------------------------------------------------------------ departments --
insert into public.departments (id, name, code, description) values
  ('d0000000-0000-4000-8000-000000000001',
   'Computer Science and Engineering', 'CSE',
   'Software, systems, algorithms and intelligent computing.'),
  ('d0000000-0000-4000-8000-000000000002',
   'Electrical and Electronic Engineering', 'EEE',
   'Power, electronics, communication and control engineering.'),
  ('d0000000-0000-4000-8000-000000000003',
   'Business Administration', 'BBA',
   'Management, accounting, finance and marketing.');

-- -------------------------------------------------------------- semesters --
-- Semesters 1–8 are created by the create_semesters trigger on departments.

-- ---------------------------------------------------------------- courses --
insert into public.courses (semester_id, code, title, credit, type)
select s.id, c.code, c.title, c.credit, c.type::public.course_type
from (values
  -- CSE ---------------------------------------------------------------
  ('CSE', 1, 'CSE 1101', 'Structured Programming Language', 3.0, 'theory'),
  ('CSE', 1, 'CSE 1102', 'Structured Programming Language Lab', 1.5, 'lab'),
  ('CSE', 1, 'MATH 1101', 'Differential and Integral Calculus', 3.0, 'theory'),
  ('CSE', 1, 'PHY 1101', 'Physics I', 3.0, 'theory'),
  ('CSE', 1, 'EEE 1101', 'Basic Electrical Engineering', 3.0, 'theory'),
  ('CSE', 1, 'ENG 1101', 'English Language Skills', 2.0, 'theory'),
  ('CSE', 2, 'CSE 1201', 'Object Oriented Programming', 3.0, 'theory'),
  ('CSE', 2, 'CSE 1202', 'Object Oriented Programming Lab', 1.5, 'lab'),
  ('CSE', 2, 'CSE 1203', 'Discrete Mathematics', 3.0, 'theory'),
  ('CSE', 2, 'MATH 1201', 'Linear Algebra and Coordinate Geometry', 3.0, 'theory'),
  ('CSE', 2, 'EEE 1201', 'Electronic Devices and Circuits', 3.0, 'theory'),
  ('CSE', 2, 'EEE 1202', 'Electronic Devices and Circuits Lab', 1.5, 'lab'),
  ('CSE', 3, 'CSE 2101', 'Data Structures', 3.0, 'theory'),
  ('CSE', 3, 'CSE 2102', 'Data Structures Lab', 1.5, 'lab'),
  ('CSE', 3, 'CSE 2103', 'Digital Logic Design', 3.0, 'theory'),
  ('CSE', 3, 'CSE 2104', 'Digital Logic Design Lab', 1.5, 'lab'),
  ('CSE', 3, 'MATH 2101', 'Differential Equations and Fourier Analysis', 3.0, 'theory'),
  ('CSE', 3, 'STAT 2101', 'Probability and Statistics', 3.0, 'theory'),
  ('CSE', 4, 'CSE 2201', 'Design and Analysis of Algorithms', 3.0, 'theory'),
  ('CSE', 4, 'CSE 2202', 'Algorithms Lab', 1.5, 'lab'),
  ('CSE', 4, 'CSE 2203', 'Computer Architecture and Organization', 3.0, 'theory'),
  ('CSE', 4, 'CSE 2205', 'Database Management Systems', 3.0, 'theory'),
  ('CSE', 4, 'CSE 2206', 'Database Management Systems Lab', 1.5, 'lab'),
  ('CSE', 4, 'MATH 2201', 'Numerical Methods', 3.0, 'theory'),
  ('CSE', 5, 'CSE 3101', 'Operating Systems', 3.0, 'theory'),
  ('CSE', 5, 'CSE 3102', 'Operating Systems Lab', 1.5, 'lab'),
  ('CSE', 5, 'CSE 3103', 'Computer Networks', 3.0, 'theory'),
  ('CSE', 5, 'CSE 3104', 'Computer Networks Lab', 1.5, 'lab'),
  ('CSE', 5, 'CSE 3105', 'Theory of Computation', 3.0, 'theory'),
  ('CSE', 5, 'CSE 3107', 'Microprocessors and Microcontrollers', 3.0, 'theory'),
  ('CSE', 6, 'CSE 3201', 'Software Engineering', 3.0, 'theory'),
  ('CSE', 6, 'CSE 3202', 'Software Engineering Lab', 1.5, 'lab'),
  ('CSE', 6, 'CSE 3203', 'Compiler Design', 3.0, 'theory'),
  ('CSE', 6, 'CSE 3204', 'Compiler Design Lab', 1.5, 'lab'),
  ('CSE', 6, 'CSE 3205', 'Artificial Intelligence', 3.0, 'theory'),
  ('CSE', 6, 'CSE 3206', 'Artificial Intelligence Lab', 1.5, 'lab'),
  ('CSE', 7, 'CSE 4101', 'Machine Learning', 3.0, 'theory'),
  ('CSE', 7, 'CSE 4102', 'Machine Learning Lab', 1.5, 'lab'),
  ('CSE', 7, 'CSE 4103', 'Computer Graphics', 3.0, 'theory'),
  ('CSE', 7, 'CSE 4105', 'Information Security', 3.0, 'theory'),
  ('CSE', 7, 'CSE 4100', 'Project / Thesis I', 2.0, 'lab'),
  ('CSE', 8, 'CSE 4201', 'Distributed Systems', 3.0, 'theory'),
  ('CSE', 8, 'CSE 4203', 'Cloud Computing', 3.0, 'theory'),
  ('CSE', 8, 'CSE 4205', 'Human Computer Interaction', 3.0, 'theory'),
  ('CSE', 8, 'CSE 4207', 'Engineering Ethics and Professional Practice', 2.0, 'theory'),
  ('CSE', 8, 'CSE 4200', 'Project / Thesis II', 4.0, 'lab'),
  -- EEE ---------------------------------------------------------------
  ('EEE', 1, 'EEE 1101', 'Electrical Circuits I', 3.0, 'theory'),
  ('EEE', 1, 'EEE 1102', 'Electrical Circuits I Lab', 1.5, 'lab'),
  ('EEE', 1, 'MATH 1101', 'Differential and Integral Calculus', 3.0, 'theory'),
  ('EEE', 1, 'PHY 1101', 'Physics I', 3.0, 'theory'),
  ('EEE', 1, 'CHEM 1101', 'Engineering Chemistry', 3.0, 'theory'),
  ('EEE', 1, 'CSE 1101', 'Computer Programming', 3.0, 'theory'),
  ('EEE', 1, 'CSE 1102', 'Computer Programming Lab', 1.5, 'lab'),
  ('EEE', 2, 'EEE 1201', 'Electrical Circuits II', 3.0, 'theory'),
  ('EEE', 2, 'EEE 1202', 'Electrical Circuits II Lab', 1.5, 'lab'),
  ('EEE', 2, 'MATH 1201', 'Linear Algebra and Complex Variables', 3.0, 'theory'),
  ('EEE', 2, 'PHY 1201', 'Physics II', 3.0, 'theory'),
  ('EEE', 2, 'ME 1202', 'Engineering Drawing', 1.5, 'lab'),
  ('EEE', 2, 'ENG 1201', 'Technical English', 2.0, 'theory'),
  ('EEE', 3, 'EEE 2101', 'Electronics I', 3.0, 'theory'),
  ('EEE', 3, 'EEE 2102', 'Electronics I Lab', 1.5, 'lab'),
  ('EEE', 3, 'EEE 2103', 'Electrical Machines I', 3.0, 'theory'),
  ('EEE', 3, 'EEE 2104', 'Electrical Machines I Lab', 1.5, 'lab'),
  ('EEE', 3, 'EEE 2105', 'Engineering Electromagnetics', 3.0, 'theory'),
  ('EEE', 3, 'MATH 2101', 'Ordinary and Partial Differential Equations', 3.0, 'theory'),
  ('EEE', 4, 'EEE 2201', 'Electronics II', 3.0, 'theory'),
  ('EEE', 4, 'EEE 2202', 'Electronics II Lab', 1.5, 'lab'),
  ('EEE', 4, 'EEE 2203', 'Electrical Machines II', 3.0, 'theory'),
  ('EEE', 4, 'EEE 2204', 'Electrical Machines II Lab', 1.5, 'lab'),
  ('EEE', 4, 'EEE 2205', 'Signals and Systems', 3.0, 'theory'),
  ('EEE', 4, 'STAT 2201', 'Probability and Random Processes', 3.0, 'theory'),
  ('EEE', 5, 'EEE 3101', 'Digital Electronics', 3.0, 'theory'),
  ('EEE', 5, 'EEE 3102', 'Digital Electronics Lab', 1.5, 'lab'),
  ('EEE', 5, 'EEE 3103', 'Power System Analysis I', 3.0, 'theory'),
  ('EEE', 5, 'EEE 3105', 'Communication Theory', 3.0, 'theory'),
  ('EEE', 5, 'EEE 3107', 'Microprocessors and Interfacing', 3.0, 'theory'),
  ('EEE', 5, 'EEE 3108', 'Microprocessors and Interfacing Lab', 1.5, 'lab'),
  ('EEE', 6, 'EEE 3201', 'Power Electronics', 3.0, 'theory'),
  ('EEE', 6, 'EEE 3202', 'Power Electronics Lab', 1.5, 'lab'),
  ('EEE', 6, 'EEE 3203', 'Control Systems', 3.0, 'theory'),
  ('EEE', 6, 'EEE 3204', 'Control Systems Lab', 1.5, 'lab'),
  ('EEE', 6, 'EEE 3205', 'Power System Analysis II', 3.0, 'theory'),
  ('EEE', 6, 'EEE 3207', 'Digital Signal Processing', 3.0, 'theory'),
  ('EEE', 7, 'EEE 4101', 'Switchgear and Protection', 3.0, 'theory'),
  ('EEE', 7, 'EEE 4103', 'Renewable Energy Systems', 3.0, 'theory'),
  ('EEE', 7, 'EEE 4105', 'VLSI Design', 3.0, 'theory'),
  ('EEE', 7, 'EEE 4106', 'VLSI Design Lab', 1.5, 'lab'),
  ('EEE', 7, 'EEE 4100', 'Project / Thesis I', 2.0, 'lab'),
  ('EEE', 8, 'EEE 4201', 'Power Plant Engineering', 3.0, 'theory'),
  ('EEE', 8, 'EEE 4203', 'Wireless and Mobile Communication', 3.0, 'theory'),
  ('EEE', 8, 'EEE 4205', 'Biomedical Instrumentation', 3.0, 'theory'),
  ('EEE', 8, 'IPE 4201', 'Engineering Economics and Management', 2.0, 'theory'),
  ('EEE', 8, 'EEE 4200', 'Project / Thesis II', 4.0, 'lab'),
  -- BBA ---------------------------------------------------------------
  ('BBA', 1, 'BBA 1101', 'Principles of Management', 3.0, 'theory'),
  ('BBA', 1, 'BBA 1102', 'Principles of Accounting', 3.0, 'theory'),
  ('BBA', 1, 'BBA 1103', 'Microeconomics', 3.0, 'theory'),
  ('BBA', 1, 'BBA 1104', 'Business Mathematics', 3.0, 'theory'),
  ('BBA', 1, 'BBA 1105', 'Business Communication', 3.0, 'theory'),
  ('BBA', 2, 'BBA 1201', 'Principles of Marketing', 3.0, 'theory'),
  ('BBA', 2, 'BBA 1202', 'Macroeconomics', 3.0, 'theory'),
  ('BBA', 2, 'BBA 1203', 'Business Statistics I', 3.0, 'theory'),
  ('BBA', 2, 'BBA 1204', 'Computer Applications in Business', 2.0, 'theory'),
  ('BBA', 2, 'BBA 1205', 'Computer Applications in Business Lab', 1.0, 'lab'),
  ('BBA', 3, 'BBA 2101', 'Financial Accounting', 3.0, 'theory'),
  ('BBA', 3, 'BBA 2102', 'Organizational Behaviour', 3.0, 'theory'),
  ('BBA', 3, 'BBA 2103', 'Business Law', 3.0, 'theory'),
  ('BBA', 3, 'BBA 2104', 'Bangladesh Economy', 3.0, 'theory'),
  ('BBA', 3, 'BBA 2105', 'Business Statistics II', 3.0, 'theory'),
  ('BBA', 4, 'BBA 2201', 'Cost and Management Accounting', 3.0, 'theory'),
  ('BBA', 4, 'BBA 2202', 'Principles of Finance', 3.0, 'theory'),
  ('BBA', 4, 'BBA 2203', 'Human Resource Management', 3.0, 'theory'),
  ('BBA', 4, 'BBA 2204', 'Management Information Systems', 3.0, 'theory'),
  ('BBA', 4, 'BBA 2205', 'Management Information Systems Lab', 1.0, 'lab'),
  ('BBA', 5, 'BBA 3101', 'Financial Management', 3.0, 'theory'),
  ('BBA', 5, 'BBA 3102', 'Marketing Management', 3.0, 'theory'),
  ('BBA', 5, 'BBA 3103', 'Operations Management', 3.0, 'theory'),
  ('BBA', 5, 'BBA 3104', 'Taxation', 3.0, 'theory'),
  ('BBA', 5, 'BBA 3105', 'Business Research Methodology', 3.0, 'theory'),
  ('BBA', 6, 'BBA 3201', 'Corporate Finance', 3.0, 'theory'),
  ('BBA', 6, 'BBA 3202', 'Consumer Behaviour', 3.0, 'theory'),
  ('BBA', 6, 'BBA 3203', 'Entrepreneurship Development', 3.0, 'theory'),
  ('BBA', 6, 'BBA 3204', 'International Business', 3.0, 'theory'),
  ('BBA', 6, 'BBA 3205', 'Business Analytics with Spreadsheets', 1.5, 'lab'),
  ('BBA', 7, 'BBA 4101', 'Strategic Management', 3.0, 'theory'),
  ('BBA', 7, 'BBA 4102', 'Investment Analysis and Portfolio Management', 3.0, 'theory'),
  ('BBA', 7, 'BBA 4103', 'Supply Chain Management', 3.0, 'theory'),
  ('BBA', 7, 'BBA 4104', 'Business Ethics and Corporate Social Responsibility', 3.0, 'theory'),
  ('BBA', 8, 'BBA 4201', 'Project Management', 3.0, 'theory'),
  ('BBA', 8, 'BBA 4202', 'Digital Marketing', 3.0, 'theory'),
  ('BBA', 8, 'BBA 4203', 'Internship Report and Viva Voce', 6.0, 'theory')
) as c (dept, sem, code, title, credit, type)
join public.departments d on d.code = c.dept
join public.semesters s on s.department_id = d.id and s.number = c.sem;

-- --------------------------------------------------------------- teachers --
insert into public.teachers (department_id, name, designation, email, phone)
select d.id, t.name, t.designation,
       lower(t.dept) || '.' || t.handle || '@example.edu',
       t.phone
from (values
  ('CSE', 'Dr. Mohammad Abdur Rahim', 'rahim', 'Professor', '+8801710000101'),
  ('CSE', 'Dr. Farhana Sultana', 'farhana', 'Professor', '+8801710000102'),
  ('CSE', 'Dr. Tanvir Ahmed', 'tanvir', 'Associate Professor', '+8801710000103'),
  ('CSE', 'Dr. Nusrat Jahan Chowdhury', 'nusrat', 'Associate Professor', '+8801710000104'),
  ('CSE', 'Md. Rakibul Hasan', 'rakibul', 'Assistant Professor', '+8801710000105'),
  ('CSE', 'Sharmin Akter', 'sharmin', 'Assistant Professor', '+8801710000106'),
  ('CSE', 'Ashikur Rahman', 'ashikur', 'Assistant Professor', '+8801710000107'),
  ('CSE', 'Tahmina Islam', 'tahmina', 'Lecturer', '+8801710000108'),
  ('CSE', 'Mahmudul Hasan Rony', 'mahmudul', 'Lecturer', '+8801710000109'),
  ('CSE', 'Sadia Afrin', 'sadia', 'Lecturer', '+8801710000110'),
  ('EEE', 'Dr. Abdul Karim', 'karim', 'Professor', '+8801710000201'),
  ('EEE', 'Dr. Shahida Rafique', 'shahida', 'Professor', '+8801710000202'),
  ('EEE', 'Dr. Mizanur Rahman', 'mizanur', 'Associate Professor', '+8801710000203'),
  ('EEE', 'Dr. Rumana Haque', 'rumana', 'Associate Professor', '+8801710000204'),
  ('EEE', 'Kamrul Islam', 'kamrul', 'Assistant Professor', '+8801710000205'),
  ('EEE', 'Nazmun Nahar', 'nazmun', 'Assistant Professor', '+8801710000206'),
  ('EEE', 'Sabbir Hossain', 'sabbir', 'Assistant Professor', '+8801710000207'),
  ('EEE', 'Fahmida Yasmin', 'fahmida', 'Lecturer', '+8801710000208'),
  ('EEE', 'Imran Kabir', 'imran', 'Lecturer', '+8801710000209'),
  ('EEE', 'Jannatul Ferdous', 'jannatul', 'Lecturer', '+8801710000210'),
  ('BBA', 'Dr. Salma Begum', 'salma', 'Professor', '+8801710000301'),
  ('BBA', 'Dr. Anisur Rahman', 'anisur', 'Professor', '+8801710000302'),
  ('BBA', 'Dr. Rezaul Karim', 'rezaul', 'Associate Professor', '+8801710000303'),
  ('BBA', 'Dr. Laila Arjumand', 'laila', 'Associate Professor', '+8801710000304'),
  ('BBA', 'Mostafa Kamal', 'mostafa', 'Assistant Professor', '+8801710000305'),
  ('BBA', 'Tasnim Ara', 'tasnim', 'Assistant Professor', '+8801710000306'),
  ('BBA', 'Habibur Rahman', 'habibur', 'Assistant Professor', '+8801710000307'),
  ('BBA', 'Nafisa Anjum', 'nafisa', 'Lecturer', '+8801710000308'),
  ('BBA', 'Shakil Ahmed', 'shakil', 'Lecturer', '+8801710000309'),
  ('BBA', 'Umme Kulsum', 'kulsum', 'Lecturer', '+8801710000310')
) as t (dept, name, handle, designation, phone)
join public.departments d on d.code = t.dept;

-- ------------------------------------------------------ academic sessions --
insert into public.academic_sessions (id, name, is_current) values
  ('5e000000-0000-4000-8000-000000000001', 'Spring 2026', false),
  ('5e000000-0000-4000-8000-000000000002', 'Fall 2026', true);

-- ------------------------------------------------------------------ users --
-- Auth users; the on_auth_user_created trigger makes a student profile for
-- each, then the roles are set below.
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
)
select
  '00000000-0000-0000-0000-000000000000', u.id, 'authenticated',
  'authenticated', u.email,
  extensions.crypt('Dev-Pass-2026', extensions.gen_salt('bf')), now(),
  '{"provider": "email", "providers": ["email"]}'::jsonb,
  jsonb_build_object('name', u.name), now(), now(), '', '', '', ''
from (values
  ('a0000000-0000-4000-8000-000000000001'::uuid, 'admin@example.edu', 'Central Admin'),
  ('a0000000-0000-4000-8000-000000000002'::uuid, 'labadmin.cse@example.edu', 'CSE Lab Admin'),
  ('a0000000-0000-4000-8000-000000000003'::uuid, 'student.cse@example.edu', 'Arif Hossain')
) as u (id, email, name);

insert into auth.identities (
  id, user_id, provider_id, identity_data, provider,
  last_sign_in_at, created_at, updated_at
)
select gen_random_uuid(), u.id, u.id::text,
       jsonb_build_object('sub', u.id::text, 'email', u.email,
                          'email_verified', true),
       'email', now(), now(), now()
from auth.users u
where u.id in ('a0000000-0000-4000-8000-000000000001',
               'a0000000-0000-4000-8000-000000000002',
               'a0000000-0000-4000-8000-000000000003');

update public.profiles set role = 'central_admin', department_id = null
where id = 'a0000000-0000-4000-8000-000000000001';

update public.profiles
set role = 'lab_admin', department_id = 'd0000000-0000-4000-8000-000000000001'
where id = 'a0000000-0000-4000-8000-000000000002';

update public.profiles
set department_id = 'd0000000-0000-4000-8000-000000000001',
    student_id = 'CSE-2023-0142', current_semester = 5
where id = 'a0000000-0000-4000-8000-000000000003';

-- ------------------------------------------- sample teaching data (CSE S5) --
-- Who teaches the CSE 5th semester courses in Fall 2026.
insert into public.course_assignments (course_id, teacher_id, session_id)
select c.id, t.id, '5e000000-0000-4000-8000-000000000002'
from (values
  ('CSE 3101', 'cse.tanvir@example.edu'),
  ('CSE 3102', 'cse.tahmina@example.edu'),
  ('CSE 3103', 'cse.rakibul@example.edu'),
  ('CSE 3104', 'cse.sadia@example.edu'),
  ('CSE 3105', 'cse.rahim@example.edu'),
  ('CSE 3107', 'cse.ashikur@example.edu')
) as a (code, teacher_email)
join public.semesters s
  on s.department_id = 'd0000000-0000-4000-8000-000000000001' and s.number = 5
join public.courses c on c.semester_id = s.id and c.code = a.code
join public.teachers t on t.email = a.teacher_email;

-- Published class routine, CSE 5th semester, Fall 2026.
insert into public.routines (id, department_id, semester_id, session_id, type, is_published)
select 'f0000000-0000-4000-8000-000000000001',
       s.department_id, s.id, '5e000000-0000-4000-8000-000000000002', 'class', true
from public.semesters s
where s.department_id = 'd0000000-0000-4000-8000-000000000001' and s.number = 5;

insert into public.routine_entries
  (routine_id, course_id, day_of_week, start_time, end_time, room)
select 'f0000000-0000-4000-8000-000000000001', c.id, e.day, e.start_t::time,
       e.end_t::time, e.room
from (values
  -- ISO day: 7 = Sunday, 1 = Monday, ... 4 = Thursday
  ('CSE 3101', 7, '09:00', '10:30', 'Room 301'),
  ('CSE 3103', 7, '10:45', '12:15', 'Room 301'),
  ('CSE 3105', 1, '09:00', '10:30', 'Room 302'),
  ('CSE 3107', 1, '10:45', '12:15', 'Room 302'),
  ('CSE 3102', 2, '14:00', '17:00', 'Systems Lab'),
  ('CSE 3101', 3, '09:00', '10:30', 'Room 301'),
  ('CSE 3104', 3, '14:00', '17:00', 'Networks Lab'),
  ('CSE 3103', 4, '09:00', '10:30', 'Room 301')
) as e (code, day, start_t, end_t, room)
join public.courses c
  on c.code = e.code
 and c.semester_id = (select semester_id from public.routines
                      where id = 'f0000000-0000-4000-8000-000000000001');

-- Draft mid-term routine with invigilation duties (visible to admins only).
insert into public.routines (id, department_id, semester_id, session_id, type, is_published)
select 'f0000000-0000-4000-8000-000000000002',
       s.department_id, s.id, '5e000000-0000-4000-8000-000000000002', 'mid_term', false
from public.semesters s
where s.department_id = 'd0000000-0000-4000-8000-000000000001' and s.number = 5;

insert into public.routine_entries
  (id, routine_id, course_id, exam_date, start_time, end_time, room)
select e.id::uuid, 'f0000000-0000-4000-8000-000000000002', c.id,
       e.exam_date::date, '10:00', '11:30', e.room
from (values
  ('e0000000-0000-4000-8000-000000000001', 'CSE 3101', '2026-12-13', 'Room 401'),
  ('e0000000-0000-4000-8000-000000000002', 'CSE 3103', '2026-12-15', 'Room 401'),
  ('e0000000-0000-4000-8000-000000000003', 'CSE 3105', '2026-12-17', 'Room 402')
) as e (id, code, exam_date, room)
join public.courses c
  on c.code = e.code
 and c.semester_id = (select semester_id from public.routines
                      where id = 'f0000000-0000-4000-8000-000000000002');

insert into public.exam_duties (teacher_id, routine_entry_id, room, note)
select t.id, d.entry::uuid, d.room, d.note
from (values
  ('cse.sharmin@example.edu', 'e0000000-0000-4000-8000-000000000001', 'Room 401', 'Chief invigilator'),
  ('cse.mahmudul@example.edu', 'e0000000-0000-4000-8000-000000000001', 'Room 401', null),
  ('cse.nusrat@example.edu', 'e0000000-0000-4000-8000-000000000002', 'Room 401', 'Chief invigilator'),
  ('cse.farhana@example.edu', 'e0000000-0000-4000-8000-000000000003', 'Room 402', 'Chief invigilator')
) as d (teacher_email, entry, room, note)
join public.teachers t on t.email = d.teacher_email;

insert into public.syllabus (course_id, content)
select c.id,
       'Process management, threads, CPU scheduling, synchronization, '
       'deadlocks, memory management, virtual memory, file systems, I/O.'
from public.courses c
join public.semesters s on s.id = c.semester_id
where s.department_id = 'd0000000-0000-4000-8000-000000000001'
  and c.code = 'CSE 3101';

-- ---------------------------------------------------------------- notices --
insert into public.notices
  (department_id, title, body, category, is_pinned, published_at, created_by)
values
  (null, 'Fall 2026 classes begin',
   'Classes for all departments begin on Sunday, 6 September 2026.',
   'academic', true, now() - interval '30 days',
   'a0000000-0000-4000-8000-000000000001'),
  ('d0000000-0000-4000-8000-000000000001', '5th semester class routine published',
   'The Fall 2026 class routine for the 5th semester is now available in the app.',
   'class', false, now() - interval '2 days',
   'a0000000-0000-4000-8000-000000000002'),
  ('d0000000-0000-4000-8000-000000000001', 'Mid-term exam schedule (draft)',
   'Draft schedule for review by course teachers. Not yet published.',
   'exam', false, null,
   'a0000000-0000-4000-8000-000000000002'),
  ('d0000000-0000-4000-8000-000000000002', 'Power Electronics lab moved',
   'EEE 3202 lab sessions move to Lab 2 from next week.',
   'class', false, now() - interval '1 day',
   'a0000000-0000-4000-8000-000000000001'),
  ('d0000000-0000-4000-8000-000000000003', 'Internship placement briefing',
   '8th semester students: briefing on internship placements in the seminar room.',
   'event', true, now() - interval '3 days',
   'a0000000-0000-4000-8000-000000000001');
