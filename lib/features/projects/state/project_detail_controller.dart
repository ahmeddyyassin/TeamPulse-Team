import 'package:material_ui/material_ui.dart';

import '../../../core/models/profile.dart';
import '../../../core/models/project.dart';
import '../../../core/models/project_member.dart';
import '../../../core/models/project_progress.dart';
import '../../../core/models/task.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_helpers.dart';
import '../data/project_repository.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// One project: details, progress, members and tasks, plus what the
/// current user may do with it. Used by the project and members screens.
class ProjectDetailController extends ChangeNotifier {
  ProjectDetailController({
    required this._repository,
    required this.projectId,
    required this.userId,
  });

  final ProjectRepository _repository;
  final String projectId;
  final String? userId;

  bool isLoading = false;
  String? error;
  Project? project;
  ProjectProgress? progress;
  List<ProjectMember> members = [];
  List<Task> tasks = [];

  /// True while an action (edit, add, remove, leave, delete) is running.
  bool isBusy = false;

  bool _disposed = false;

  ProjectMember? get me {
    for (final member in members) {
      if (member.userId == userId) return member;
    }
    return null;
  }

  bool get isOwner => project != null && project!.ownerId == userId;
  bool get isLeader => me?.isLeader ?? false;

  /// The owner can't leave; they delete the project instead.
  bool get canLeave => me != null && !isOwner;

  bool isOwnerMember(ProjectMember member) =>
      member.userId == project?.ownerId;

  /// The same rules as the database: the owner can remove anyone else;
  /// leaders can remove plain members; nobody removes the owner or
  /// themselves (that's "Leave").
  bool canRemove(ProjectMember member) {
    if (member.userId == userId || isOwnerMember(member)) return false;
    if (isOwner) return true;
    return isLeader && member.role == MemberRole.member;
  }

  /// The name of a member, "Former member" if they left, or "Unassigned".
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
      final results = await Future.wait([
        _repository.fetchProject(projectId),
        _repository.fetchProgress(projectId),
        _repository.fetchMembers(projectId),
        _repository.fetchTasks(projectId),
      ]);
      project = results[0] as Project;
      progress = results[1] as ProjectProgress?;
      members = results[2] as List<ProjectMember>;
      tasks = results[3] as List<Task>;
    } catch (e) {
      error = "Couldn't load the project. ${friendlyError(e)}";
    }
    isLoading = false;
    _notify();
  }

  /// Each action returns null on success, or a message to show.

  Future<String?> updateProject({required String name, String? description}) {
    return _run(() => _repository.updateProject(
          projectId: projectId,
          name: name,
          description: description,
        ));
  }

  Future<String?> deleteProject() {
    return _run(() async {
      if (!await _repository.deleteProject(projectId)) {
        throw const _NotAllowed('Only the project owner can delete it.');
      }
    }, reload: false);
  }

  Future<String?> leave() {
    return _run(() async {
      final left =
          await _repository.removeMember(projectId: projectId, userId: userId!);
      if (!left) throw const _NotAllowed("You can't leave this project.");
    }, reload: false);
  }

  Future<String?> removeMember(ProjectMember member) {
    return _run(() async {
      final removed = await _repository.removeMember(
        projectId: projectId,
        userId: member.userId,
      );
      if (!removed) {
        throw const _NotAllowed("You can't remove this member.");
      }
    });
  }

  /// On success, [onAdded] gets the added person's name.
  Future<String?> addMember(String email, {void Function(String)? onAdded}) {
    return _run(() async {
      final name = await _repository.addMemberByEmail(
        projectId: projectId,
        email: email,
      );
      onAdded?.call(name);
    });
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
      if (reload) await load();
    } on _NotAllowed catch (e) {
      problem = e.message;
    } catch (e) {
      problem = friendlyError(e);
    }
    isBusy = false;
    _notify();
    return problem;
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
