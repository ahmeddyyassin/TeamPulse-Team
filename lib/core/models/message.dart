/// Shared file: changes need team approval.
///
/// Matches the `messages` table (DATABASE_DESIGN.md 6.6).
/// The app may only write `project_id` and `content`. The database sets
/// `sender_id` to the current user. Messages can't be edited or deleted in v1.
class Message {
  const Message({
    required this.id,
    required this.projectId,
    this.senderId,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String? senderId; // null if the sender's account was deleted
  final String content;
  final DateTime createdAt;

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as String,
      projectId: json['project_id'] as String,
      senderId: json['sender_id'] as String?,
      content: json['content'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  /// Data for sending a message.
  static Map<String, dynamic> insertJson({
    required String projectId,
    required String content,
  }) {
    return {'project_id': projectId, 'content': content.trim()};
  }
}
