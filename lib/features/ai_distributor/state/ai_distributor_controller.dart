import 'package:material_ui/material_ui.dart';

import '../../../core/models/project_member.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_helpers.dart';
import '../data/ai_distributor_repository.dart';

/// Work area F (see ARCHITECTURE.md section 6 and 9).
///
/// AI Task Distributor screen state. Two jobs:
/// - Plan: the AI breaks the whole project into new tasks with a member for
///   each. Only the tasks the leader keeps are created.
/// - Assign: the AI suggests a member for each existing unassigned task.
///   Only kept suggestions are assigned.
/// In both, the leader keeps the AI's member, picks another, or skips it.
class AiDistributorController extends ChangeNotifier {
  AiDistributorController({
    required this._repository,
    required this.projectId,
    required this.userId,
  });

  final AiDistributorRepository _repository;
  final String projectId;
  final String? userId;

  bool isLoading = false;
  String? error;
  List<ProjectMember> members = [];

  bool isSuggesting = false;
  String? suggestError;

  /// Set after a request: the server's note when there are no suggestions.
  String? message;
  List<AssignmentSuggestion> suggestions = [];

  /// The chosen member for each task id; null means "skip".
  final Map<String, String?> choices = {};

  bool isAssigning = false;

  // --- Plan the whole project ---

  bool isPlanning = false;
  String? planError;
  String? planMessage;
  List<PlannedTask> planned = [];

  /// The chosen member for each planned task, in the same order as
  /// [planned]; null means "skip".
  List<String?> planChoices = [];

  bool isCreating = false;

  int get keptPlannedCount => planChoices.where((v) => v != null).length;

  bool _disposed = false;

  bool get isLeader => members.any((m) => m.userId == userId && m.isLeader);

  int get acceptedCount => choices.values.where((v) => v != null).length;

  String nameOf(String memberId) {
    for (final member in members) {
      if (member.userId == memberId) {
        return displayName(userId: memberId, profile: member.profile);
      }
    }
    return 'Former member';
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();
    try {
      members = await _repository.fetchMembers(projectId);
    } catch (e) {
      error = "Couldn't load the project. ${friendlyError(e)}";
    }
    isLoading = false;
    _notify();
  }

  /// One request per press, for this project only.
  Future<void> suggest() async {
    if (isSuggesting) return;
    isSuggesting = true;
    suggestError = null;
    message = null;
    _notify();
    try {
      final (list, note) = await _repository.suggest(projectId);
      suggestions = list;
      message = note;
      choices
        ..clear()
        ..addEntries(list.map((s) => MapEntry(s.taskId, s.userId)));
    } catch (e) {
      suggestions = [];
      choices.clear();
      suggestError = friendlyError(e);
    }
    isSuggesting = false;
    _notify();
  }

  /// [memberId] null skips the task.
  void choose(String taskId, String? memberId) {
    choices[taskId] = memberId;
    _notify();
  }

  /// Assigns every kept suggestion. Returns a summary for the user.
  Future<String> assignAccepted() async {
    isAssigning = true;
    _notify();
    var assigned = 0;
    final failedIds = <String>{};
    final failed = <String>[];
    for (final suggestion in suggestions) {
      final memberId = choices[suggestion.taskId];
      if (memberId == null) continue;
      try {
        final ok = await _repository.assign(
          taskId: suggestion.taskId,
          userId: memberId,
        );
        if (ok) {
          assigned++;
          continue;
        }
      } catch (_) {
        // counted as failed below
      }
      failedIds.add(suggestion.taskId);
      failed.add(suggestion.taskTitle);
    }
    // Done ones leave the list; failed ones stay so the leader can see them.
    suggestions = suggestions
        .where((s) => choices[s.taskId] == null || failedIds.contains(s.taskId))
        .toList();
    choices.removeWhere((id, _) => !suggestions.any((s) => s.taskId == id));
    isAssigning = false;
    _notify();

    final done = '$assigned ${assigned == 1 ? 'task' : 'tasks'} assigned.';
    if (failed.isEmpty) return done;
    return '$done Not assigned (changed meanwhile, or not allowed): '
        '${failed.join(', ')}.';
  }

  /// Asks the AI to break the project into tasks. Nothing is saved yet.
  Future<void> plan() async {
    if (isPlanning) return;
    isPlanning = true;
    planError = null;
    planMessage = null;
    _notify();
    try {
      final (list, note) = await _repository.plan(projectId);
      planned = list;
      planMessage = note;
      planChoices = [for (final task in list) task.userId];
    } catch (e) {
      planned = [];
      planChoices = [];
      planError = friendlyError(e);
    }
    isPlanning = false;
    _notify();
  }

  /// [memberId] null skips the planned task at [index].
  void choosePlanned(int index, String? memberId) {
    planChoices[index] = memberId;
    _notify();
  }

  /// Creates every kept planned task, assigned to its chosen member.
  /// Returns a summary for the user.
  Future<String> createAccepted() async {
    isCreating = true;
    _notify();
    var created = 0;
    final failed = <String>[];
    final leftTasks = <PlannedTask>[];
    final leftChoices = <String?>[];
    for (var i = 0; i < planned.length; i++) {
      final memberId = planChoices[i];
      if (memberId != null) {
        try {
          await _repository.createTask(
            projectId: projectId,
            task: planned[i],
            assigneeId: memberId,
          );
          created++;
          continue;
        } catch (_) {
          failed.add(planned[i].title);
        }
      }
      // Skipped and failed tasks stay on screen.
      leftTasks.add(planned[i]);
      leftChoices.add(memberId);
    }
    planned = leftTasks;
    planChoices = leftChoices;
    isCreating = false;
    _notify();

    final done = '$created ${created == 1 ? 'task' : 'tasks'} created.';
    if (failed.isEmpty) return done;
    return '$done Not created: ${failed.join(', ')}.';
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
