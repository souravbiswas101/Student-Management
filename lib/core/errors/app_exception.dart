/// Errors with a user-friendly [message] that the UI can show directly
/// (e.g. in a SnackBar).
class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NotFoundException extends AppException {
  const NotFoundException(super.message);
}

class DuplicateException extends AppException {
  const DuplicateException(super.message);
}

class ValidationException extends AppException {
  const ValidationException(super.message);
}

class ScheduleConflictException extends AppException {
  const ScheduleConflictException(super.message);
}

/// The server could not be reached (no internet, wrong address, server off).
class NetworkException extends AppException {
  const NetworkException([
    super.message =
        'Cannot reach the EduTrack server. Check your internet connection.',
  ]);
}

/// The server rejected the request (wrong role, expired login, …).
class ApiException extends AppException {
  const ApiException(this.statusCode, super.message);

  final int statusCode;
}
