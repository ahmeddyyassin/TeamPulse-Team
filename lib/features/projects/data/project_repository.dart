import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/project.dart';
import '../../../core/models/project_member.dart';
import '../../../core/models/project_progress.dart';
import '../../../core/models/task.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// Reads and writes projects and their members. Row Level Security means
/// every read only returns projects the user belongs to.
class ProjectRepository {
  ProjectRepository(this._client);

  final SupabaseClient _client;

  /// The user's projects, newest first, each with its progress figures.
  Future<List<ProjectSummary>> fetchMyProjects() async {
    final rows = await _client
        .from('projects')
        .select()
        .order('created_at', ascending: false);
    final projects = rows.map(Project.fromJson).toList();
    if (projects.isEmpty) return [];

    final progressRows = await _client
        .from('project_progress')
        .select()
        .inFilter('project_id', projects.map((p) => p.id).toList());
    final progressById = {
      for (final row in progressRows)
        row['project_id'] as String: ProjectProgress.fromJson(row),
    };
    return [
      for (final project in projects)
        ProjectSummary(project: project, progress: progressById[project.id]),
    ];
  }

  Future<Project> createProject({
    required String name,
    String? description,
  }) async {
    final row = await _client
        .from('projects')
        .insert(Project.insertJson(name: name, description: description))
        .select()
        .single();
    return Project.fromJson(row);
  }

  Future<Project> fetchProject(String projectId) async {
    final row =
        await _client.from('projects').select().eq('id', projectId).single();
    return Project.fromJson(row);
  }

  Future<ProjectProgress?> fetchProgress(String projectId) async {
    final row = await _client
        .from('project_progress')
        .select()
        .eq('project_id', projectId)
        .maybeSingle();
    return row == null ? null : ProjectProgress.fromJson(row);
  }

  /// Members with their profiles, in the order they joined.
  Future<List<ProjectMember>> fetchMembers(String projectId) async {
    final rows = await _client
        .from('project_members')
        .select('*, profiles(*)')
        .eq('project_id', projectId)
        .order('joined_at');
    return rows.map(ProjectMember.fromJson).toList();
  }

  /// The project's tasks, by deadline.
  Future<List<Task>> fetchTasks(String projectId) async {
    final rows = await _client
        .from('tasks')
        .select()
        .eq('project_id', projectId)
        .order('due_date');
    return rows.map(Task.fromJson).toList();
  }

  Future<void> updateProject({
    required String projectId,
    required String name,
    String? description,
  }) async {
    await _client
        .from('projects')
        .update(Project.updateJson(name: name, description: description))
        .eq('id', projectId);
  }

  /// Owner only. Deletes its members, tasks, proofs and messages too.
  Future<bool> deleteProject(String projectId) async {
    final rows =
        await _client.from('projects').delete().eq('id', projectId).select();
    return rows.isNotEmpty;
  }

  /// Leaders only. Returns the added person's name, so the leader can check
  /// it's the right account.
  Future<String> addMemberByEmail({
    required String projectId,
    required String email,
  }) async {
    final rows = await _client.rpc('add_member_by_email', params: {
      'p_project_id': projectId,
      'p_email': email.trim(),
    });
    final list = rows as List;
    if (list.isEmpty) return 'the new member';
    return (list.first as Map)['added_full_name'] as String? ??
        'the new member';
  }

  /// Removes a member, or leaves when [userId] is the current user.
  /// The database only deletes rows the user may delete, so false means
  /// "not allowed".
  Future<bool> removeMember({
    required String projectId,
    required String userId,
  }) async {
    final rows = await _client
        .from('project_members')
        .delete()
        .eq('project_id', projectId)
        .eq('user_id', userId)
        .select();
    return rows.isNotEmpty;
  }
}

/// A project with its progress (null if it couldn't be read).
class ProjectSummary {
  const ProjectSummary({required this.project, this.progress});

  final Project project;
  final ProjectProgress? progress;
}
