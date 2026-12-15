/// Shared file: changes need team approval.
///
/// Matches the `profiles` table (DATABASE_DESIGN.md 6.1).
/// Rows are created by the database when someone registers.
/// The app may only change `full_name`, and only on its own profile.
class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    this.avatarUrl,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id; // same id as the login account
  final String fullName;
  final String? avatarUrl; // not used in v1
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id'] as String,
      fullName: json['full_name'] as String,
      avatarUrl: json['avatar_url'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  /// Data for changing your own name.
  static Map<String, dynamic> updateJson({required String fullName}) {
    return {'full_name': fullName.trim()};
  }
}
