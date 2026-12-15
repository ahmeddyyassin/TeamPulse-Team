import 'package:material_ui/material_ui.dart';

import '../data/proof_repository.dart';

/// Work area D (see ARCHITECTURE.md section 9).
///
/// Proof map screen state: every proof of one project, with where it was
/// taken.
class ProofMapController extends ChangeNotifier {
  ProofMapController({
    required this._repository,
    required this.projectId,
  });

  final ProofRepository _repository;
  final String projectId;

  bool isLoading = false;
  String? error;
  List<ProjectProof> proofs = [];

  bool _disposed = false;

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();
    try {
      proofs = await _repository.fetchProjectProofs(projectId);
    } catch (e) {
      error = "Couldn't load the proofs. ${proofErrorMessage(e)}";
    }
    isLoading = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
