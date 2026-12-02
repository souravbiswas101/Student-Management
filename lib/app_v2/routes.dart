import '../data/supabase/models/enums.dart';
import 'features/auth/auth_controller.dart';

/// Every path in the app. Each role owns one area; the guard below keeps a
/// signed-in user inside their own area.
class Routes {
  Routes._();

  static const root = '/';
  static const splash = '/splash';
  static const login = '/login';
  static const forgotPassword = '/forgot-password';
  static const resetPassword = '/reset-password';

  // Central admin
  static const centralArea = '/central';
  static const centralDashboard = '/central/dashboard';
  static const centralDepartments = '/central/departments';
  static String centralDepartmentDetail(String id) =>
      '/central/departments/$id';
  static const centralUsers = '/central/users';
  static const centralProfile = '/central/profile';

  // Lab admin (the "More" tab holds the less frequent screens)
  static const labArea = '/lab';
  static const labDashboard = '/lab/dashboard';
  static const labCourses = '/lab/courses';
  static String labCourse(String id) => '$labCourses/$id';
  static String labCoursePdf(String id) => '${labCourse(id)}/pdf';
  static const labRoutines = '/lab/routines';
  static const labNotices = '/lab/notices';
  static const labMore = '/lab/more';
  static const labTeachers = '/lab/more/teachers';
  static const labCourseAssignment = '/lab/more/course-assignment';
  static const labExamDuty = '/lab/more/exam-duty';
  static const labSession = '/lab/more/session';
  static const labProfile = '/lab/more/profile';

  // Student
  static const studentArea = '/student';
  static const studentOverview = '/student/overview';
  static const studentSearch = '/student/search';
  static const studentDepartment = '/student/department';
  static String studentOverviewNotice(String id) =>
      '$studentOverview/notice/$id';

  /// Own department, opened on a tab: semesters | routines | notices | teachers.
  static String studentDepartmentTab(String tab) =>
      '$studentDepartment?tab=$tab';
  static String studentSemester(int n) => '$studentDepartment/semester/$n';
  static const studentAllDepartments = '$studentDepartment/all';
  static String studentSearchTeacher(String id) => '$studentSearch/teacher/$id';
  static String studentSearchDepartment(String id) =>
      '$studentSearch/department/$id';

  /// A course page opened under [base] (search, a teacher, ...). Department
  /// and semester ride along for the app bar subtitle.
  static String courseIn(
    String base, {
    required String courseId,
    required String departmentId,
    required int semester,
  }) => Uri(
    path: '$base/course/$courseId',
    queryParameters: {'dept': departmentId, 'sem': '$semester'},
  ).toString();
  static String studentOtherDepartment(String id) =>
      '$studentAllDepartments/$id';
  static const studentProfile = '/student/profile';

  static const signedOutPages = {login, forgotPassword};

  static String areaOf(ProfileRole role) => switch (role) {
    ProfileRole.centralAdmin => centralArea,
    ProfileRole.labAdmin => labArea,
    ProfileRole.student => studentArea,
  };

  static String homeOf(ProfileRole role) => switch (role) {
    ProfileRole.centralAdmin => centralDashboard,
    ProfileRole.labAdmin => labDashboard,
    ProfileRole.student => studentOverview,
  };
}

bool _inside(String location, String area) =>
    location == area || location.startsWith('$area/');

/// The route guard. Returns where to go instead, or null to allow.
String? authRedirect(AuthState auth, String location) => switch (auth) {
  AuthChecking() => location == Routes.splash ? null : Routes.splash,
  PasswordRecovery() =>
    location == Routes.resetPassword ? null : Routes.resetPassword,
  SignedOut() => Routes.signedOutPages.contains(location) ? null : Routes.login,
  // The bare area ("/lab") is not a page; send it home too.
  SignedIn(:final profile) =>
    _inside(location, Routes.areaOf(profile.role)) &&
            location != Routes.areaOf(profile.role)
        ? null
        : Routes.homeOf(profile.role),
};
