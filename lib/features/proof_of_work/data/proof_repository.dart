import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/profile.dart';
import '../../../core/models/proof_of_work.dart';
import '../../../core/models/task.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_helpers.dart';

/// Work area D (see ARCHITECTURE.md section 9).
///
/// Submits, withdraws and reviews proofs of work, and reads the proofs of a
/// project. Proofs are never written directly: every change goes through
/// the database functions `submit_proof`, `withdraw_proof` and
/// `review_proof`, which also check who may do what.
class ProofRepository {
  ProofRepository(this._client, this._storage);

  final SupabaseClient _client;
  final StorageService _storage;

  /// Proof columns plus the task title and the submitter's profile.
  /// `proofs_of_work` has two links to `profiles` (user_id and reviewed_by),
  /// so the submitter's link is named explicitly.
  static const _proofWithDetails =
      '*, tasks!inner(title, project_id), '
      'submitter:profiles!proofs_of_work_user_id_fkey(*)';

  Future<Task> fetchTask(String taskId) async {
    final row = await _client.from('tasks').select().eq('id', taskId).single();
    return Task.fromJson(row);
  }

  /// The task's proof that is waiting for review, if any. A task has at
  /// most one pending proof at a time.
  Future<ProofOfWork?> fetchPendingProof(String taskId) async {
    final row = await _client
        .from('proofs_of_work')
        .select()
        .eq('task_id', taskId)
        .eq('status', ProofStatus.pending.dbValue)
        .maybeSingle();
    return row == null ? null : ProofOfWork.fromJson(row);
  }

  /// True if [userId] is a leader (or the owner) of the project.
  Future<bool> isLeader({
    required String projectId,
    required String userId,
  }) async {
    final row = await _client
        .from('project_members')
        .select('role')
        .eq('project_id', projectId)
        .eq('user_id', userId)
        .maybeSingle();
    return row?['role'] == 'leader';
  }

  /// The project's proofs with task titles and submitter names.
  /// Pass [status] to get only, for example, the pending ones.
  /// Oldest first, so leaders review in the order work was submitted.
  Future<List<ProjectProof>> fetchProjectProofs(
    String projectId, {
    ProofStatus? status,
  }) async {
    var query = _client
        .from('proofs_of_work')
        .select(_proofWithDetails)
        .eq('tasks.project_id', projectId);
    if (status != null) query = query.eq('status', status.dbValue);
    final rows = await query.order('created_at', ascending: true);
    return rows.map(ProjectProof.fromJson).toList();
  }

  /// Uploads the photo to the task's folder and returns its path.
  Future<String> uploadPhoto({
    required String projectId,
    required String taskId,
    required String userId,
    required Uint8List bytes,
  }) {
    return _storage.uploadProofImage(
      projectId: projectId,
      taskId: taskId,
      userId: userId,
      bytes: bytes,
    );
  }

  /// Saves a pending proof and moves the task to "Submitted".
  Future<void> submitProof({
    required String taskId,
    required String imagePath,
    required double latitude,
    required double longitude,
    required DateTime capturedAt,
    String? note,
  }) async {
    await _client.rpc('submit_proof', params: {
      'p_task_id': taskId,
      'p_image_path': imagePath,
      'p_latitude': latitude,
      'p_longitude': longitude,
      'p_captured_at': capturedAt.toUtc().toIso8601String(),
      'p_note': emptyToNull(note),
    });
  }

  /// Deletes the user's own pending proof; the task goes back to
  /// "In progress".
  Future<void> withdrawProof(String proofId) async {
    await _client.rpc('withdraw_proof', params: {'p_proof_id': proofId});
  }

  /// Approves (task becomes "Done") or rejects (task goes back to
  /// "In progress"; [note] is required) a pending proof. Leaders only.
  Future<void> reviewProof({
    required String proofId,
    required bool approve,
    String? note,
  }) async {
    await _client.rpc('review_proof', params: {
      'p_proof_id': proofId,
      'p_approve': approve,
      'p_note': emptyToNull(note),
    });
  }

  /// A one-hour link to show a proof photo.
  Future<String> imageUrl(String imagePath) => _storage.signedUrl(imagePath);
}

/// A proof with what the screens show next to it.
class ProjectProof {
  const ProjectProof({
    required this.proof,
    required this.taskTitle,
    required this.submitterName,
  });

  final ProofOfWork proof;
  final String taskTitle;

  /// "Former member" if they left the project (their profile can't be read).
  final String submitterName;

  factory ProjectProof.fromJson(Map<String, dynamic> row) {
    final task = row['tasks'] as Map<String, dynamic>?;
    final submitter = row['submitter'] as Map<String, dynamic>?;
    return ProjectProof(
      proof: ProofOfWork.fromJson(row),
      taskTitle: task?['title'] as String? ?? 'Task',
      submitterName: displayName(
        userId: row['user_id'] as String?,
        profile: submitter == null ? null : Profile.fromJson(submitter),
      ),
    );
  }
}

/// A short message for the user, from any error the proof actions throw.
String proofErrorMessage(Object error) {
  if (error is StorageException) {
    if (error.statusCode == '413') {
      return 'The photo is too large (5 MB at most). Please take it again.';
    }
    if (error.statusCode == '403' || error.statusCode == '401') {
      return "You can't add a photo to this task. It must be assigned to "
          'you and in progress.';
    }
  }
  return friendlyError(error);
}
