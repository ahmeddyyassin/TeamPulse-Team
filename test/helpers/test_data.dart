import 'package:teampulse_1/core/models/project.dart';
import 'package:teampulse_1/core/models/project_member.dart';
import 'package:teampulse_1/core/models/task.dart';
import 'package:teampulse_1/core/services/notification_service.dart';

/// Made-up rows for tests. No real accounts or servers.

/// FakeAuth's logged-in user id.
const me = 'test-user';

Project makeProject({String id = 'p1', String ownerId = me}) {
  return Project.fromJson({
    'id': id,
    'name': 'Garden clean-up',
    'description': 'Spring work',
    'owner_id': ownerId,
    'created_at': '2026-12-01T10:00:00+00:00',
    'updated_at': '2026-12-01T10:00:00+00:00',
  });
}

ProjectMember makeMember(
  String userId, {
  String role = 'member',
  String? name,
  String projectId = 'p1',
}) {
  return ProjectMember.fromJson({
    'project_id': projectId,
    'user_id': userId,
    'role': role,
    'joined_at': '2026-12-01T10:00:00+00:00',
    'profiles': {
      'id': userId,
      'full_name': name ?? 'Person $userId',
      'avatar_url': null,
      'created_at': '2026-12-01T10:00:00+00:00',
      'updated_at': '2026-12-01T10:00:00+00:00',
    },
  });
}

Task makeTaskRow({
  String id = 't1',
  String projectId = 'p1',
  String? assigneeId = me,
  TaskStatus status = TaskStatus.todo,
  TaskPriority priority = TaskPriority.medium,
  DateTime? dueDate,
  String title = 'Paint the fence',
}) {
  return Task.fromJson({
    'id': id,
    'project_id': projectId,
    'title': title,
    'description': null,
    'assignee_id': assigneeId,
    'status': status.dbValue,
    'priority': priority.dbValue,
    'due_date': (dueDate ?? DateTime.now().add(const Duration(days: 2)))
        .toUtc()
        .toIso8601String(),
    'created_by': me,
    'created_at': '2026-12-01T10:00:00+00:00',
    'updated_at': '2026-12-01T10:00:00+00:00',
  });
}

/// Records reminder calls instead of talking to the phone.
class FakeNotifications extends NotificationService {
  final List<String> scheduled = [];
  final List<String> cancelled = [];
  List<Task>? rescheduled;

  @override
  Future<void> init() async {}

  @override
  Future<void> scheduleDeadlineReminders(Task task) async =>
      scheduled.add(task.id);

  @override
  Future<void> cancelReminders(String taskId) async => cancelled.add(taskId);

  @override
  Future<void> rescheduleAll(List<Task> myTasks) async => rescheduled = myTasks;
}
