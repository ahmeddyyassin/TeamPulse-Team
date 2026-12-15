import 'dart:typed_data';

import 'package:geolocator/geolocator.dart';
import 'package:teampulse_1/core/models/proof_of_work.dart';
import 'package:teampulse_1/core/models/task.dart';
import 'package:teampulse_1/core/services/location_service.dart';
import 'package:teampulse_1/features/proof_of_work/data/proof_repository.dart';

/// Test data and fakes for the proof of work feature. Nothing here talks to
/// a server or uses real accounts.

Task makeTask({
  String id = 't1',
  String? assigneeId = 'test-user',
  TaskStatus status = TaskStatus.inProgress,
}) {
  return Task.fromJson({
    'id': id,
    'project_id': 'p1',
    'title': 'Paint the wall',
    'description': null,
    'assignee_id': assigneeId,
    'status': status.dbValue,
    'priority': 'medium',
    'due_date': DateTime.now().add(const Duration(days: 2)).toIso8601String(),
    'created_by': 'leader-1',
    'created_at': '2026-12-01T10:00:00+00:00',
    'updated_at': '2026-12-01T10:00:00+00:00',
  });
}

ProofOfWork makeProof({
  String id = 'proof-1',
  String userId = 'test-user',
  ProofStatus status = ProofStatus.pending,
  double latitude = 30.0444,
  double longitude = 31.2357,
}) {
  return ProofOfWork.fromJson({
    'id': id,
    'task_id': 't1',
    'user_id': userId,
    'image_path': 'p1/t1/$userId/1.jpg',
    'latitude': latitude,
    'longitude': longitude,
    'note': null,
    'captured_at': '2026-12-08T10:00:00+00:00',
    'status': status.dbValue,
    'reviewed_by': null,
    'reviewed_at': null,
    'review_note': null,
    'created_at': '2026-12-08T10:01:00+00:00',
  });
}

ProjectProof makeProjectProof({String id = 'proof-1', double latitude = 30}) {
  return ProjectProof(
    proof: makeProof(id: id, latitude: latitude),
    taskTitle: 'Paint the wall',
    submitterName: 'Sara Ali',
  );
}

class FakeProofRepository implements ProofRepository {
  Task task = makeTask();
  ProofOfWork? pendingProof;
  bool leader = true;
  List<ProjectProof> projectProofs = [];

  /// Set to make the next call of that kind fail.
  Object? submitError;
  Object? reviewError;

  int uploads = 0;
  final List<Map<String, Object?>> submitted = [];
  final List<String> withdrawn = [];
  final List<Map<String, Object?>> reviews = [];

  @override
  Future<Task> fetchTask(String taskId) async => task;

  @override
  Future<ProofOfWork?> fetchPendingProof(String taskId) async => pendingProof;

  @override
  Future<bool> isLeader({
    required String projectId,
    required String userId,
  }) async =>
      leader;

  @override
  Future<List<ProjectProof>> fetchProjectProofs(
    String projectId, {
    ProofStatus? status,
  }) async =>
      projectProofs;

  @override
  Future<String> uploadPhoto({
    required String projectId,
    required String taskId,
    required String userId,
    required Uint8List bytes,
  }) async {
    uploads++;
    return '$projectId/$taskId/$userId/$uploads.jpg';
  }

  @override
  Future<void> submitProof({
    required String taskId,
    required String imagePath,
    required double latitude,
    required double longitude,
    required DateTime capturedAt,
    String? note,
  }) async {
    final error = submitError;
    if (error != null) {
      submitError = null;
      throw error;
    }
    submitted.add({
      'taskId': taskId,
      'imagePath': imagePath,
      'latitude': latitude,
      'longitude': longitude,
      'note': note,
    });
  }

  @override
  Future<void> withdrawProof(String proofId) async {
    withdrawn.add(proofId);
    pendingProof = null;
    task = makeTask(status: TaskStatus.inProgress);
  }

  @override
  Future<void> reviewProof({
    required String proofId,
    required bool approve,
    String? note,
  }) async {
    final error = reviewError;
    if (error != null) throw error;
    reviews.add({'proofId': proofId, 'approve': approve, 'note': note});
  }

  @override
  Future<String> imageUrl(String imagePath) async {
    // No network in tests: the card shows its "couldn't load" state.
    throw Exception('no images in tests');
  }
}

/// A GPS that returns a fixed place, or nothing when [available] is false.
class FakeLocationService extends LocationService {
  FakeLocationService({this.available = true});

  bool available;

  @override
  Future<Position?> currentPosition() async {
    if (!available) return null;
    return Position(
      latitude: 30.0444,
      longitude: 31.2357,
      timestamp: DateTime(2026, 12, 8),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}
