import 'package:material_ui/material_ui.dart';

import '../../../core/models/task.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/error_messages.dart';
import '../data/task_repository.dart';

/// Work area C (see ARCHITECTURE.md section 9).
///
/// My Tasks screen state: the tasks assigned to the current user, in every
/// project. Loading them also refreshes the deadline reminders.
class TaskListController extends ChangeNotifier {
  TaskListController({
    required this._repository,
    required this._notifications,
    required this.userId,
  });

  final TaskRepository _repository;
  final NotificationService _notifications;
  final String? userId;

  bool isLoading = false;
  String? error;
  List<TaskWithProject> tasks = [];

  bool _disposed = false;

  /// Unfinished tasks first, each group by deadline.
  static List<TaskWithProject> sorted(List<TaskWithProject> tasks) {
    return [...tasks]..sort((a, b) {
        final aDone = a.task.status == TaskStatus.done ? 1 : 0;
        final bDone = b.task.status == TaskStatus.done ? 1 : 0;
        if (aDone != bDone) return aDone - bDone;
        return a.task.dueDate.compareTo(b.task.dueDate);
      });
  }

  Future<void> load() async {
    if (userId == null) return;
    isLoading = true;
    error = null;
    _notify();
    try {
      tasks = sorted(await _repository.fetchMyTasks(userId!));
      // Reassigned, deleted or changed tasks are handled by starting fresh.
      await _notifications.rescheduleAll([
        for (final item in tasks)
          if (item.task.status != TaskStatus.done) item.task,
      ]);
    } catch (e) {
      error = "Couldn't load your tasks. ${friendlyError(e)}";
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
