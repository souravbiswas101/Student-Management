/// Form validators that return an error message or null.
class Validators {
  Validators._();

  static String? required(String? v, [String field = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$field is required' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Email is required';
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim());
    return ok ? null : 'Enter a valid email';
  }

  static String? password(String? v, {bool optional = false}) {
    if (v == null || v.isEmpty) return optional ? null : 'Password is required';
    return v.length < 6 ? 'At least 6 characters' : null;
  }
}
