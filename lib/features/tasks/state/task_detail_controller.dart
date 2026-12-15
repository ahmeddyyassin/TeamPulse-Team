import 'package:material_ui/material_ui.dart';

import '../../../core/models/profile.dart';
import '../../../core/models/project_member.dart';
import '../../../core/models/proof_of_work.dart';
import '../../../core/models/task.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_helpers.dart';
import '../data/task_repository.dart';

/// Work area C (see ARCHITECTURE.md section 9).
///
/// Task detail screen state: the task, its people and proof history, and
/// the workflow actions the current user may take.
class TaskDetailController extends ChangeNotifier {
  TaskDetailController({
    required this._repository,
    required this._notifications,
    required this.taskId,
    required this.userId,
  });

  final TaskRepository _repository;
  final NotificationService _notifications;
  final String taskId;
  final String? userId;

  bool isLoading = false;
  String? error;
  Task? task;
  String projectName = '';
  List<ProjectMember> members = [];
  List<ProofOfWork> proofs = [];
  bool isBusy = false;

  bool _disposed = false;

  bool get isAssignee => userId != null && task?.assigneeId == userId;

  bool get isLeader => members.any((m) => m.userId == userId && m.isLeader);

  TaskStatus? get status => task?.status;

  bool get canStart => isAssignee && status == TaskStatus.todo;
  bool get canSubmitProof => isAssignee && status == TaskStatus.inProgress;
  bool get canViewOwnProof => isAssignee && status == TaskStatus.submitted;
  bool get canReview => isLeader && status == TaskStatus.submitted;
  bool get canReopen => isLeader && status == TaskStatus.done;

  /// A member's name, "Former member" if they left, or "Unassigned".
  String nameOf(String? memberId) {
    if (memberId == null) return 'Unassigned';
    Profile? profile;
    for (final member in members) {
      if (member.userId == memberId) profile = member.profile;
    }
    return displayName(userId: memberId, profile: profile);
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();
    try {
      final item = await _repository.fetchTask(taskId);
      task = item.task;
      projectName = item.projectName;
      final results = await Future.wait([
        _repository.fetchMembers(item.task.projectId),
        _repository.fetchProofs(taskId),
      ]);
      members = results[0] as List<ProjectMember>;
      proofs = results[1] as List<ProofOfWork>;
    } catch (e) {
      error = "Couldn't load the task. ${friendlyError(e)}";
    }
    isLoading = false;
    _notify();
  }

  /// Each action returns null on success, or a message to show.

  Future<String?> start() => _run(() => _repository.startTask(taskId));

  Future<String?> reopen() => _run(() => _repository.reopenTask(taskId));

  Future<String?> delete() async {
    final problem = await _run(() async {
      if (!await _repository.deleteTask(taskId)) {
        throw const _NotAllowed('Only project leaders can delete tasks.');
      }
    }, reload: false);
    if (problem == null) await _notifications.cancelReminders(taskId);
    return problem;
  }

  Future<String?> _run(
    Future<void> Function() action, {
    bool reload = true,
  }) async {
    isBusy = true;
    _notify();
    String? problem;
    try {
      await action();
      if (reload) {
        await load();
        await _syncReminders();
      }
    } on _NotAllowed catch (e) {
      problem = e.message;
    } catch (e) {
      problem = friendlyError(e);
    }
    isBusy = false;
    _notify();
    return problem;
  }

  /// Reminders only for the user's own unfinished tasks.
  Future<void> _syncReminders() async {
    final task = this.task;
    if (task == null) return;
    if (isAssignee && task.status != TaskStatus.done) {
      await _notifications.scheduleDeadlineReminders(task);
    } else {
      await _notifications.cancelReminders(task.id);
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

class _NotAllowed implements Exception {
  const _NotAllowed(this.message);
  final String message;
}
