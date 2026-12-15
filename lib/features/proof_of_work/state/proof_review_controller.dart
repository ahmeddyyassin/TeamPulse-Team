import 'package:material_ui/material_ui.dart';

import '../../../core/models/proof_of_work.dart';
import '../data/proof_repository.dart';

/// Work area D (see ARCHITECTURE.md section 9).
///
/// Proof review screen state: the project's proofs waiting for review, and
/// approving or rejecting them (leaders only).
class ProofReviewController extends ChangeNotifier {
  ProofReviewController({
    required this._repository,
    required this.projectId,
    required this.userId,
  });

  final ProofRepository _repository;
  final String projectId;
  final String? userId;

  bool isLoading = false;
  String? error;
  bool isLeader = false;
  List<ProjectProof> proofs = [];

  /// Proofs whose approve or reject request is running.
  final Set<String> busyIds = {};

  bool _disposed = false;

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();
    try {
      isLeader = userId != null &&
          await _repository.isLeader(projectId: projectId, userId: userId!);
      proofs = isLeader
          ? await _repository.fetchProjectProofs(
              projectId,
              status: ProofStatus.pending,
            )
          : [];
    } catch (e) {
      error = "Couldn't load the proofs. ${proofErrorMessage(e)}";
    }
    isLoading = false;
    _notify();
  }

  /// Returns null on success, or a message to show.
  Future<String?> approve(ProjectProof item) {
    return _review(item, approve: true);
  }

  /// [note] says why; it is required. Returns null on success, or a message.
  Future<String?> reject(ProjectProof item, String note) {
    return _review(item, approve: false, note: note);
  }

  Future<String?> _review(
    ProjectProof item, {
    required bool approve,
    String? note,
  }) async {
    final id = item.proof.id;
    if (busyIds.contains(id)) return null;
    busyIds.add(id);
    _notify();
    try {
      await _repository.reviewProof(proofId: id, approve: approve, note: note);
      proofs = proofs.where((p) => p.proof.id != id).toList();
      return null;
    } catch (e) {
      return proofErrorMessage(e);
    } finally {
      busyIds.remove(id);
      _notify();
    }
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
