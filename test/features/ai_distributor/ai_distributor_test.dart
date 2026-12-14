import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teampulse_1/core/models/project_member.dart';
import 'package:teampulse_1/core/models/task.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';
import 'package:teampulse_1/features/ai_distributor/data/ai_distributor_repository.dart';
import 'package:teampulse_1/features/ai_distributor/screens/ai_distributor_screen.dart';
import 'package:teampulse_1/features/ai_distributor/state/ai_distributor_controller.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/test_data.dart';

AssignmentSuggestion suggestion(String taskId, String userId) {
  return AssignmentSuggestion(
    taskId: taskId,
    taskTitle: 'Task $taskId',
    priority: TaskPriority.high,
    dueDate: DateTime(2026, 12, 9),
    userId: userId,
    memberName: 'Person $userId',
    reason: 'Has the fewest open tasks.',
  );
}

PlannedTask planned(String title, String userId, {int days = 3}) {
  return PlannedTask(
    title: title,
    description: 'About $title.',
    priority: TaskPriority.medium,
    daysFromNow: days,
    userId: userId,
    memberName: 'Person $userId',
    reason: 'Has the fewest open tasks.',
  );
}

class FakeAiRepository implements AiDistributorRepository {
  List<PlannedTask> plannedTasks = [];
  Set<String> failToCreate = {};
  final Map<String, String> created = {};

  List<ProjectMember> members = [
    makeMember(me, role: 'leader'),
    makeMember('u2'),
  ];
  List<AssignmentSuggestion> suggestions = [];
  Object? suggestError;
  Set<String> alreadyAssigned = {};
  final Map<String, String> assigned = {};

  @override
  Future<List<ProjectMember>> fetchMembers(String projectId) async => members;

  @override
  Future<(List<AssignmentSuggestion>, String?)> suggest(String projectId) async {
    if (suggestError != null) throw suggestError!;
    return (suggestions, suggestions.isEmpty ? 'No tasks.' : null);
  }

  @override
  Future<(List<PlannedTask>, String?)> plan(String projectId) async {
    return (plannedTasks, plannedTasks.isEmpty ? 'No tasks.' : null);
  }

  @override
  Future<void> createTask({
    required String projectId,
    required PlannedTask task,
    required String assigneeId,
  }) async {
    if (failToCreate.contains(task.title)) throw Exception('not allowed');
    created[task.title] = assigneeId;
  }

  @override
  Future<bool> assign({required String taskId, required String userId}) async {
    if (alreadyAssigned.contains(taskId)) return false;
    assigned[taskId] = userId;
    return true;
  }
}

void main() {
  late FakeAiRepository repository;
  late AiDistributorController controller;

  setUp(() async {
    repository = FakeAiRepository();
    controller = AiDistributorController(
      repository: repository,
      projectId: 'p1',
      userId: me,
    );
    await controller.load();
  });

  test('suggestions start accepted; the leader can change or skip each',
      () async {
    repository.suggestions = [
      suggestion('a', 'u2'),
      suggestion('b', me),
      suggestion('c', 'u2'),
    ];
    await controller.suggest();
    expect(controller.acceptedCount, 3);

    controller.choose('b', 'u2'); // change member
    controller.choose('c', null); // skip
    final summary = await controller.assignAccepted();

    expect(repository.assigned, {'a': 'u2', 'b': 'u2'});
    expect(summary, '2 tasks assigned.');
    // The skipped one stays on screen, still unassigned.
    expect(controller.suggestions.map((s) => s.taskId), ['c']);
  });

  test('a task assigned meanwhile is reported and kept', () async {
    repository.suggestions = [suggestion('a', 'u2'), suggestion('b', 'u2')];
    repository.alreadyAssigned = {'b'};
    await controller.suggest();
    final summary = await controller.assignAccepted();
    expect(summary, contains('1 task assigned.'));
    expect(summary, contains('Task b'));
    expect(controller.suggestions.map((s) => s.taskId), ['b']);
  });

  test('when the AI is unavailable, the server message is shown', () async {
    repository.suggestError = const FunctionException(
      status: 502,
      details: {
        'error': 'The AI is unavailable right now. Try again, or assign '
            'tasks by hand.',
      },
    );
    await controller.suggest();
    expect(controller.suggestError, startsWith('The AI is unavailable'));
    expect(controller.suggestions, isEmpty);
  });

  test('when the function is not deployed, says it is not set up', () async {
    repository.suggestError = const FunctionException(status: 404);
    await controller.suggest();
    expect(controller.suggestError, contains("isn't set up"));
  });

  test('a plan starts with the AI\'s members; only kept tasks are created',
      () async {
    repository.plannedTasks = [
      planned('Design', 'u2'),
      planned('Build', me),
      planned('Test', 'u2'),
    ];
    await controller.plan();
    expect(controller.keptPlannedCount, 3);

    controller.choosePlanned(1, 'u2'); // change member
    controller.choosePlanned(2, null); // skip
    final summary = await controller.createAccepted();

    expect(repository.created, {'Design': 'u2', 'Build': 'u2'});
    expect(summary, '2 tasks created.');
    // The skipped one stays on screen and isn't created.
    expect(controller.planned.map((t) => t.title), ['Test']);
  });

  test('a planned task that fails to save is reported and kept', () async {
    repository.plannedTasks = [planned('Design', 'u2'), planned('Build', me)];
    repository.failToCreate = {'Build'};
    await controller.plan();
    final summary = await controller.createAccepted();
    expect(summary, '1 task created. Not created: Build.');
    expect(controller.planned.map((t) => t.title), ['Build']);
  });

  test('a planned deadline is that many days from today, at 17:00', () {
    final task = planned('Design', 'u2', days: 5);
    expect(task.dueDate(now: DateTime(2026, 12, 29, 9)),
        DateTime(2027, 1, 3, 17));
  });

  testWidgets('members see "only leaders"', (tester) async {
    repository.members = [makeMember(me), makeMember('boss', role: 'leader')];
    await tester.pumpWidget(
      ChangeNotifierProvider<SupabaseService>.value(
        value: FakeAuth()..logIn(),
        child: MaterialApp(
          home: AiDistributorScreen(projectId: 'p1', repository: repository),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Only project leaders'), findsOneWidget);
    expect(find.text('Suggest assignments'), findsNothing);
  });
}
