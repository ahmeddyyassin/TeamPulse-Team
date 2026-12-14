import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/project_member.dart';
import '../../../core/models/task.dart';

/// Work area F (see ARCHITECTURE.md section 6 and 9).
///
/// Asks the `ai-task-distributor` Edge Function for a task plan or for
/// suggestions, and creates or assigns only what the leader approved. The AI
/// key lives only on the server; the AI never writes to the database.
class AiDistributorRepository {
  AiDistributorRepository(this._client);

  final SupabaseClient _client;

  static const functionName = 'ai-task-distributor';

  Future<List<ProjectMember>> fetchMembers(String projectId) async {
    final rows = await _client
        .from('project_members')
        .select('*, profiles(*)')
        .eq('project_id', projectId)
        .order('joined_at');
    return rows.map(ProjectMember.fromJson).toList();
  }

  /// The suggestions, and a message from the server when there are none.
  Future<(List<AssignmentSuggestion>, String?)> suggest(
    String projectId,
  ) async {
    final response = await _client.functions.invoke(
      functionName,
      body: {'project_id': projectId},
    );
    final data = response.data as Map<String, dynamic>;
    final list = (data['suggestions'] as List? ?? [])
        .map((row) => AssignmentSuggestion.fromJson(row as Map<String, dynamic>))
        .toList();
    return (list, data['message'] as String?);
  }

  /// The AI's plan for the whole project: new tasks, each with a suggested
  /// member, made from the project's title and description. Nothing is saved.
  Future<(List<PlannedTask>, String?)> plan(String projectId) async {
    final response = await _client.functions.invoke(
      functionName,
      body: {'project_id': projectId, 'mode': 'plan'},
    );
    final data = response.data as Map<String, dynamic>;
    final list = (data['tasks'] as List? ?? [])
        .map((row) => PlannedTask.fromJson(row as Map<String, dynamic>))
        .toList();
    return (list, data['message'] as String?);
  }

  /// Creates one approved task with a normal insert, like the New task form.
  /// Row Level Security and the database checks still apply.
  Future<void> createTask({
    required String projectId,
    required PlannedTask task,
    required String assigneeId,
  }) async {
    await _client.from('tasks').insert(Task.insertJson(
      projectId: projectId,
      title: task.title,
      description: task.description,
      assigneeId: assigneeId,
      priority: task.priority,
      dueDate: task.dueDate(),
    ));
  }

  /// Assigns a task with a normal update, like assigning by hand. Only
  /// changes tasks that are still unassigned; false means someone assigned
  /// it in the meantime.
  Future<bool> assign({required String taskId, required String userId}) async {
    final rows = await _client
        .from('tasks')
        .update({'assignee_id': userId})
        .eq('id', taskId)
        .isFilter('assignee_id', null)
        .select('id');
    return rows.isNotEmpty;
  }
}

/// One suggestion from the AI, checked by the server.
class AssignmentSuggestion {
  const AssignmentSuggestion({
    required this.taskId,
    required this.taskTitle,
    required this.priority,
    required this.dueDate,
    required this.userId,
    required this.memberName,
    required this.reason,
  });

  final String taskId;
  final String taskTitle;
  final TaskPriority priority;
  final DateTime dueDate;
  final String userId;
  final String memberName;
  final String reason;

  factory AssignmentSuggestion.fromJson(Map<String, dynamic> json) {
    return AssignmentSuggestion(
      taskId: json['task_id'] as String,
      taskTitle: json['task_title'] as String,
      priority: TaskPriority.fromDb(json['priority'] as String),
      dueDate: DateTime.parse(json['due_date'] as String),
      userId: json['user_id'] as String,
      memberName: json['member_name'] as String,
      reason: json['reason'] as String? ?? '',
    );
  }
}

/// One new task the AI planned, checked by the server. Not saved yet.
class PlannedTask {
  const PlannedTask({
    required this.title,
    required this.description,
    required this.priority,
    required this.daysFromNow,
    required this.userId,
    required this.memberName,
    required this.reason,
  });

  final String title;
  final String description;
  final TaskPriority priority;
  final int daysFromNow;
  final String userId;
  final String memberName;
  final String reason;

  /// The deadline: [daysFromNow] days from today, at 17:00.
  DateTime dueDate({DateTime? now}) {
    final today = now ?? DateTime.now();
    return DateTime(today.year, today.month, today.day + daysFromNow, 17);
  }

  factory PlannedTask.fromJson(Map<String, dynamic> json) {
    return PlannedTask(
      title: json['title'] as String,
      description: json['description'] as String? ?? '',
      priority: TaskPriority.fromDb(json['priority'] as String),
      daysFromNow: (json['days_from_now'] as num).toInt(),
      userId: json['user_id'] as String,
      memberName: json['member_name'] as String,
      reason: json['reason'] as String? ?? '',
    );
  }
}
