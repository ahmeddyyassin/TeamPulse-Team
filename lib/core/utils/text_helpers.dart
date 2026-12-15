import '../models/profile.dart';

/// Shared file: changes need team approval.
///
/// Small text helpers used by several features.

/// Trims [text] and turns an empty result into null, so optional fields
/// are saved as "no value" instead of an empty string.
String? emptyToNull(String? text) {
  final trimmed = text?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

/// The name to show for a person, for example a chat sender or a proof's
/// submitter (ARCHITECTURE.md section 4, "Profiles"):
/// - [userId] is null: the account was deleted.
/// - [profile] is null: they left the project, so their profile can't be read.
String displayName({required String? userId, required Profile? profile}) {
  if (userId == null) return 'Deleted user';
  if (profile == null) return 'Former member';
  return profile.fullName;
}
