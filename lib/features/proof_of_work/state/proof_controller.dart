import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/models/proof_of_work.dart';
import '../../../core/models/task.dart';
import '../../../core/services/location_service.dart';
import '../data/proof_repository.dart';

/// Work area D (see ARCHITECTURE.md section 9).
///
/// Submit proof screen state: the task, the photo, the GPS position, and
/// the user's pending proof (which they can withdraw).
class ProofController extends ChangeNotifier {
  ProofController({
    required this._repository,
    required this._location,
    required this.taskId,
    required this.userId,
  });

  final ProofRepository _repository;
  final LocationService _location;
  final String taskId;
  final String? userId;

  /// The storage bucket refuses photos over 5 MB.
  static const maxPhotoBytes = 5 * 1024 * 1024;

  // Loading the task
  bool isLoading = false;
  String? error;
  Task? task;
  ProofOfWork? pendingProof;

  // The new proof
  Uint8List? photo;
  DateTime? capturedAt;
  double? latitude;
  double? longitude;
  bool isLocating = false;
  bool locationFailed = false;

  // Sending or withdrawing
  bool isSending = false;
  String? sendError;

  /// The path of the current photo once uploaded, so a retry after a failed
  /// `submit_proof` doesn't upload the same photo twice.
  String? _uploadedPath;

  bool _disposed = false;

  bool get isAssignee => userId != null && task?.assigneeId == userId;
  bool get canSubmit => isAssignee && task?.status == TaskStatus.inProgress;
  bool get canWithdraw => pendingProof != null && pendingProof!.userId == userId;
  bool get hasLocation => latitude != null && longitude != null;
  bool get readyToSend =>
      canSubmit && photo != null && hasLocation && !isSending && !isLocating;

  /// Why this user can't submit proof for the task now, or null if they can
  /// (or can withdraw their pending proof instead).
  String? get blockedReason {
    final task = this.task;
    if (task == null || canSubmit || canWithdraw) return null;
    if (!isAssignee) {
      return 'Only the person this task is assigned to can submit proof.';
    }
    return switch (task.status) {
      TaskStatus.todo => 'Start the task first, then come back to submit proof.',
      TaskStatus.submitted => 'Proof was submitted and is waiting for review.',
      TaskStatus.done => 'This task is done: its proof was approved.',
      TaskStatus.inProgress => null,
    };
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();
    try {
      task = await _repository.fetchTask(taskId);
      pendingProof = task!.status == TaskStatus.submitted
          ? await _repository.fetchPendingProof(taskId)
          : null;
    } catch (e) {
      error = "Couldn't load the task. ${proofErrorMessage(e)}";
    }
    isLoading = false;
    _notify();
  }

  /// Keeps a newly taken photo and reads the GPS position for it.
  Future<void> setPhoto(Uint8List bytes, {DateTime? takenAt}) async {
    sendError = null;
    if (bytes.length > maxPhotoBytes) {
      sendError = 'The photo is too large (5 MB at most). Please take it again.';
      _notify();
      return;
    }
    photo = bytes;
    capturedAt = takenAt ?? DateTime.now();
    _uploadedPath = null;
    _notify();
    await readLocation();
  }

  Future<void> readLocation() async {
    isLocating = true;
    locationFailed = false;
    _notify();
    final position = await _location.currentPosition();
    latitude = position?.latitude;
    longitude = position?.longitude;
    locationFailed = position == null;
    isLocating = false;
    _notify();
  }

  /// Uploads the photo and submits the proof. Returns true on success.
  Future<bool> submit({String? note}) async {
    final task = this.task;
    final photo = this.photo;
    if (!readyToSend || task == null || photo == null || userId == null) {
      return false;
    }
    isSending = true;
    sendError = null;
    _notify();
    try {
      _uploadedPath ??= await _repository.uploadPhoto(
        projectId: task.projectId,
        taskId: task.id,
        userId: userId!,
        bytes: photo,
      );
      await _repository.submitProof(
        taskId: task.id,
        imagePath: _uploadedPath!,
        latitude: latitude!,
        longitude: longitude!,
        capturedAt: capturedAt ?? DateTime.now(),
        note: note,
      );
      isSending = false;
      _notify();
      return true;
    } catch (e) {
      sendError = proofErrorMessage(e);
      isSending = false;
      _notify();
      return false;
    }
  }

  /// Withdraws the user's pending proof, then reloads the task (it is back
  /// in progress, so a new photo can be taken). Returns true on success.
  Future<bool> withdraw() async {
    final proof = pendingProof;
    if (proof == null || !canWithdraw) return false;
    isSending = true;
    sendError = null;
    _notify();
    try {
      await _repository.withdrawProof(proof.id);
    } catch (e) {
      sendError = proofErrorMessage(e);
      isSending = false;
      _notify();
      return false;
    }
    isSending = false;
    photo = null;
    _uploadedPath = null;
    await load();
    return true;
  }

  Future<String> imageUrl(String imagePath) => _repository.imageUrl(imagePath);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
