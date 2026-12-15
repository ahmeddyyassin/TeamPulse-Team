/// Shared file: changes need team approval.
///
/// Matches the `proofs_of_work` table (DATABASE_DESIGN.md 6.5).
///
/// Read-only in the app: proofs are only created and changed through the
/// database functions `submit_proof`, `withdraw_proof` and `review_proof`.
class ProofOfWork {
  const ProofOfWork({
    required this.id,
    required this.taskId,
    required this.userId,
    required this.imagePath,
    required this.latitude,
    required this.longitude,
    this.note,
    required this.capturedAt,
    required this.status,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote,
    required this.createdAt,
  });

  final String id;
  final String taskId;
  final String userId; // who submitted it
  final String imagePath; // path in the private `proof-images` bucket
  final double latitude;
  final double longitude;
  final String? note;
  final DateTime capturedAt; // when the photo was taken
  final ProofStatus status;
  final String? reviewedBy; // null while pending, or if that account was deleted
  final DateTime? reviewedAt;
  final String? reviewNote; // always set when rejected
  final DateTime createdAt; // when it was submitted

  factory ProofOfWork.fromJson(Map<String, dynamic> json) {
    final reviewedAt = json['reviewed_at'] as String?;
    return ProofOfWork(
      id: json['id'] as String,
      taskId: json['task_id'] as String,
      userId: json['user_id'] as String,
      imagePath: json['image_path'] as String,
      // JSON may send a whole number such as 0 as an int.
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      note: json['note'] as String?,
      capturedAt: DateTime.parse(json['captured_at'] as String),
      status: ProofStatus.fromDb(json['status'] as String),
      reviewedBy: json['reviewed_by'] as String?,
      reviewedAt: reviewedAt == null ? null : DateTime.parse(reviewedAt),
      reviewNote: json['review_note'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

/// The `proof_status` enum.
enum ProofStatus {
  pending('pending', 'Waiting for review'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Rejected');

  const ProofStatus(this.dbValue, this.label);

  /// The value stored in the database.
  final String dbValue;

  /// The text shown in the app.
  final String label;

  static ProofStatus fromDb(String value) {
    return values.firstWhere(
      (status) => status.dbValue == value,
      orElse: () => throw ArgumentError('Unknown proof status: $value'),
    );
  }
}
