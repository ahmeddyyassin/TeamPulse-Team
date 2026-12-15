import 'package:material_ui/material_ui.dart';

import '../../../core/models/project_member.dart';
import '../../../core/models/task.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/error_messages.dart';
import '../data/task_repository.dart';

/// Work area C (see ARCHITECTURE.md section 9).
///
/// Task form state (leaders): new task when [projectId] is given, edit when
/// [taskId] is given.
class TaskFormController extends ChangeNotifier {
  TaskFormController({
    required this._repository,
    required this._notifications,
    required this.userId,
    this.projectId,
    this.taskId,
  }) : assert(projectId != null || taskId != null);

  final TaskRepository _repository;
  final NotificationService _notifications;
  final String? userId;
  final String? taskId;
  String? projectId;

  bool get isEditing => taskId != null;

  bool isLoading = false;
  String? error;
  Task? existing;
  List<ProjectMember> members = [];

  bool isSaving = false;
  String? saveError;

  bool _disposed = false;

  bool get isLeader => members.any((m) => m.userId == userId && m.isLeader);

  /// A new or changed deadline must be in the future (the database checks
  /// it too). An overdue task can still be edited if its deadline stays.
  static String? deadlineError(
    DateTime? dueDate, {
    DateTime? original,
    DateTime? now,
  }) {
    if (dueDate == null) return 'Choose a deadline';
    if (original != null && dueDate.isAtSameMomentAs(original)) return null;
    if (!dueDate.isAfter(now ?? DateTime.now())) {
      return 'The deadline must be in the future';
    }
    return null;
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();
    try {
      if (isEditing) {
        existing = (await _repository.fetchTask(taskId!)).task;
        projectId = existing!.projectId;
      }
      members = await _repository.fetchMembers(projectId!);
    } catch (e) {
      error = "Couldn't load the form. ${friendlyError(e)}";
    }
    isLoading = false;
    _notify();
  }

  /// Saves the task and returns it, or null (see [saveError]).
  Future<Task?> save({
    required String title,
    String? description,
    String? assigneeId,
    required TaskPriority priority,
    required DateTime dueDate,
  }) async {
    final deadlineProblem = deadlineError(dueDate, original: existing?.dueDate);
    if (deadlineProblem != null) {
      saveError = deadlineProblem;
      _notify();
      return null;
    }
    isSaving = true;
    saveError = null;
    _notify();
    try {
      final task = isEditing
          ? await _repository.updateTask(
              taskId: taskId!,
              title: title,
              description: description,
              assigneeId: assigneeId,
              priority: priority,
              dueDate: dueDate,
            )
          : await _repository.createTask(
              projectId: projectId!,
              title: title,
              description: description,
              assigneeId: assigneeId,
              priority: priority,
              dueDate: dueDate,
            );
      // Keep this phone's reminders right for the user's own tasks.
      if (task.assigneeId == userId && task.status != TaskStatus.done) {
        await _notifications.scheduleDeadlineReminders(task);
      } else {
        await _notifications.cancelReminders(task.id);
      }
      isSaving = false;
      _notify();
      return task;
    } catch (e) {
      saveError = friendlyError(e);
      isSaving = false;
      _notify();
      return null;
    }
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
