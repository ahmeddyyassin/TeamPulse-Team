import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/project_member.dart';
import '../../../core/models/proof_of_work.dart';
import '../../../core/models/task.dart';

/// Work area C (see ARCHITECTURE.md section 9).
///
/// Reads and writes tasks. A task's status is never written here: it only
/// changes through `start_task`, `reopen_task` and the proof functions.
class TaskRepository {
  TaskRepository(this._client);

  final SupabaseClient _client;

  /// Task columns plus the project's name.
  static const _withProject = '*, projects(name)';

  /// Tasks assigned to [userId], in every project, by deadline.
  Future<List<TaskWithProject>> fetchMyTasks(String userId) async {
    final rows = await _client
        .from('tasks')
        .select(_withProject)
        .eq('assignee_id', userId)
        .order('due_date');
    return rows.map(TaskWithProject.fromJson).toList();
  }

  Future<TaskWithProject> fetchTask(String taskId) async {
    final row = await _client
        .from('tasks')
        .select(_withProject)
        .eq('id', taskId)
        .single();
    return TaskWithProject.fromJson(row);
  }

  /// The project's members with profiles, for names and the assignee picker.
  Future<List<ProjectMember>> fetchMembers(String projectId) async {
    final rows = await _client
        .from('project_members')
        .select('*, profiles(*)')
        .eq('project_id', projectId)
        .order('joined_at');
    return rows.map(ProjectMember.fromJson).toList();
  }

  /// The task's proofs, newest first (read-only history).
  Future<List<ProofOfWork>> fetchProofs(String taskId) async {
    final rows = await _client
        .from('proofs_of_work')
        .select()
        .eq('task_id', taskId)
        .order('created_at', ascending: false);
    return rows.map(ProofOfWork.fromJson).toList();
  }

  Future<Task> createTask({
    required String projectId,
    required String title,
    String? description,
    String? assigneeId,
    required TaskPriority priority,
    required DateTime dueDate,
  }) async {
    final row = await _client
        .from('tasks')
        .insert(Task.insertJson(
          projectId: projectId,
          title: title,
          description: description,
          assigneeId: assigneeId,
          priority: priority,
          dueDate: dueDate,
        ))
        .select()
        .single();
    return Task.fromJson(row);
  }

  Future<Task> updateTask({
    required String taskId,
    required String title,
    String? description,
    String? assigneeId,
    required TaskPriority priority,
    required DateTime dueDate,
  }) async {
    final row = await _client
        .from('tasks')
        .update(Task.updateJson(
          title: title,
          description: description,
          assigneeId: assigneeId,
          priority: priority,
          dueDate: dueDate,
        ))
        .eq('id', taskId)
        .select()
        .single();
    return Task.fromJson(row);
  }

  /// Leaders only; false means it wasn't deleted (not allowed).
  Future<bool> deleteTask(String taskId) async {
    final rows =
        await _client.from('tasks').delete().eq('id', taskId).select();
    return rows.isNotEmpty;
  }

  /// The assignee starts a to-do task.
  Future<void> startTask(String taskId) async {
    await _client.rpc('start_task', params: {'p_task_id': taskId});
  }

  /// A leader reopens a done task.
  Future<void> reopenTask(String taskId) async {
    await _client.rpc('reopen_task', params: {'p_task_id': taskId});
  }
}

/// A task with the name of its project.
class TaskWithProject {
  const TaskWithProject({required this.task, required this.projectName});

  final Task task;
  final String projectName;

  factory TaskWithProject.fromJson(Map<String, dynamic> row) {
    final project = row['projects'] as Map<String, dynamic>?;
    return TaskWithProject(
      task: Task.fromJson(row),
      projectName: project?['name'] as String? ?? 'Project',
    );
  }
}
