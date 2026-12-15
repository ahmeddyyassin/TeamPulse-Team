/// Shared file: changes need team approval.
///
/// Form field validators. Each one returns an error message, or null when the
/// value is fine, so it can be passed straight to `TextFormField(validator:)`.
///
/// The limits match the database (DATABASE_DESIGN.md section 6). The database
/// checks them again, so these only give the user a friendly message early.
class Validators {
  Validators._(); // only static helpers

  static String? fullName(String? value) => _text(value, 'Name', max: 100);
  static String? projectName(String? value) =>
      _text(value, 'Project name', max: 100);
  static String? projectDescription(String? value) =>
      _text(value, 'Description', max: 1000, required: false);
  static String? taskTitle(String? value) => _text(value, 'Title', max: 200);
  static String? taskDescription(String? value) =>
      _text(value, 'Description', max: 2000, required: false);
  static String? message(String? value) => _text(value, 'Message', max: 2000);
  static String? proofNote(String? value) =>
      _text(value, 'Note', max: 500, required: false);

  /// A rejected proof must say why.
  static String? reviewNote(String? value) =>
      _text(value, 'Reason', max: 500);

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Email is required';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  /// Supabase's minimum password length is 6.
  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    if (value.length < 6) return 'Password must be at least 6 characters';
    return null;
  }

  static String? _text(
    String? value,
    String field, {
    required int max,
    bool required = true,
  }) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return required ? '$field is required' : null;
    if (text.length > max) return '$field must be at most $max characters';
    return null;
  }
}
