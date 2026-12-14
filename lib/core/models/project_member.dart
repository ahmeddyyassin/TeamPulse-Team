import 'profile.dart';

/// Shared file: changes need team approval.
///
/// Matches the `project_members` table (DATABASE_DESIGN.md 6.3).
/// The app never inserts or updates these rows directly:
/// - add a member with the `add_member_by_email` function,
/// - change a role with `set_member_role` (owner only),
/// - remove a member, or leave, by deleting the row.
class ProjectMember {
  const ProjectMember({
    required this.projectId,
    required this.userId,
    required this.role,
    required this.joinedAt,
    this.profile,
  });

  final String projectId;
  final String userId;
  final MemberRole role;
  final DateTime joinedAt;

  /// The member's profile, when the query asked for it with
  /// `.select('*, profiles(*)')`. Otherwise null.
  final Profile? profile;

  bool get isLeader => role == MemberRole.leader;

  factory ProjectMember.fromJson(Map<String, dynamic> json) {
    final profileJson = json['profiles'] as Map<String, dynamic>?;
    return ProjectMember(
      projectId: json['project_id'] as String,
      userId: json['user_id'] as String,
      role: MemberRole.fromDb(json['role'] as String),
      joinedAt: DateTime.parse(json['joined_at'] as String),
      profile: profileJson == null ? null : Profile.fromJson(profileJson),
    );
  }
}

/// The `member_role` enum.
enum MemberRole {
  leader('leader', 'Leader'),
  member('member', 'Member');

  const MemberRole(this.dbValue, this.label);

  /// The value stored in the database.
  final String dbValue;

  /// The text shown in the app.
  final String label;

  static MemberRole fromDb(String value) {
    return values.firstWhere(
      (role) => role.dbValue == value,
      orElse: () => throw ArgumentError('Unknown member role: $value'),
    );
  }
}
