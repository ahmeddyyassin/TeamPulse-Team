import 'package:material_ui/material_ui.dart';

import '../../../core/utils/error_messages.dart';
import '../data/project_repository.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// Project list screen state.
class ProjectListController extends ChangeNotifier {
  ProjectListController(this._repository);

  final ProjectRepository _repository;

  bool isLoading = false;
  String? error;
  List<ProjectSummary> projects = [];

  bool _disposed = false;

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();
    try {
      projects = await _repository.fetchMyProjects();
    } catch (e) {
      error = "Couldn't load your projects. ${friendlyError(e)}";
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
