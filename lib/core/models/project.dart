import '../utils/text_helpers.dart';

/// Shared file: changes need team approval.
///
/// Matches the `projects` table (DATABASE_DESIGN.md 6.2).
/// The app may only write `name` and `description`. The database fills in
/// `id`, `owner_id` (the current user) and the times.
class Project {
  const Project({
    required this.id,
    required this.name,
    this.description,
    required this.ownerId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;
  final String ownerId; // the creator; never changes
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Project.fromJson(Map<String, dynamic> json) {
    return Project(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      ownerId: json['owner_id'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  /// Data for creating a project. The creator becomes its owner and leader.
  static Map<String, dynamic> insertJson({
    required String name,
    String? description,
  }) {
    return {'name': name.trim(), 'description': emptyToNull(description)};
  }

  /// Data for editing a project (owner and leaders).
  static Map<String, dynamic> updateJson({
    required String name,
    String? description,
  }) {
    return insertJson(name: name, description: description);
  }
}
