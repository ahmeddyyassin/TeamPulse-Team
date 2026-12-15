import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:teampulse_1/core/models/project_member.dart';
import 'package:teampulse_1/core/models/proof_of_work.dart';
import 'package:teampulse_1/core/models/task.dart';
import 'package:teampulse_1/core/services/notification_service.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';
import 'package:teampulse_1/features/tasks/data/task_repository.dart';
import 'package:teampulse_1/features/tasks/screens/task_form_screen.dart';
import 'package:teampulse_1/features/tasks/state/task_detail_controller.dart';
import 'package:teampulse_1/features/tasks/state/task_form_controller.dart';
import 'package:teampulse_1/features/tasks/state/task_list_controller.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/test_data.dart';

class FakeTaskRepository implements TaskRepository {
  Task task = makeTaskRow();
  List<ProjectMember> members = [makeMember(me, role: 'leader')];
  List<TaskWithProject> mine = [];
  final List<String> started = [];
  final List<Map<String, Object?>> created = [];

  @override
  Future<List<TaskWithProject>> fetchMyTasks(String userId) async => mine;

  @override
  Future<TaskWithProject> fetchTask(String taskId) async =>
      TaskWithProject(task: task, projectName: 'Garden clean-up');

  @override
  Future<List<ProjectMember>> fetchMembers(String projectId) async => members;

  @override
  Future<List<ProofOfWork>> fetchProofs(String taskId) async => [];

  @override
  Future<Task> createTask({
    required String projectId,
    required String title,
    String? description,
    String? assigneeId,
    required TaskPriority priority,
    required DateTime dueDate,
  }) async {
    created.add({'title': title, 'assigneeId': assigneeId});
    return makeTaskRow(id: 'new', assigneeId: assigneeId, title: title);
  }

  @override
  Future<Task> updateTask({
    required String taskId,
    required String title,
    String? description,
    String? assigneeId,
    required TaskPriority priority,
    required DateTime dueDate,
  }) async =>
      task;

  @override
  Future<bool> deleteTask(String taskId) async => true;

  @override
  Future<void> startTask(String taskId) async {
    started.add(taskId);
    task = makeTaskRow(status: TaskStatus.inProgress);
  }

  @override
  Future<void> reopenTask(String taskId) async {}
}

void main() {
  late FakeTaskRepository repository;
  late FakeNotifications notifications;

  setUp(() {
    repository = FakeTaskRepository();
    notifications = FakeNotifications();
  });

  test('My tasks: unfinished first, each by deadline', () {
    final now = DateTime.now();
    TaskWithProject item(String id, TaskStatus status, int days) =>
        TaskWithProject(
          task: makeTaskRow(
            id: id,
            status: status,
            dueDate: now.add(Duration(days: days)),
          ),
          projectName: 'P',
        );
    final sorted = TaskListController.sorted([
      item('done-soon', TaskStatus.done, 1),
      item('todo-late', TaskStatus.todo, 5),
      item('todo-soon', TaskStatus.inProgress, 2),
    ]);
    expect(sorted.map((i) => i.task.id), ['todo-soon', 'todo-late', 'done-soon']);
  });

  test('loading My tasks refreshes reminders for unfinished tasks only',
      () async {
    repository.mine = [
      TaskWithProject(task: makeTaskRow(id: 'a'), projectName: 'P'),
      TaskWithProject(
        task: makeTaskRow(id: 'b', status: TaskStatus.done),
        projectName: 'P',
      ),
    ];
    final controller = TaskListController(
      repository: repository,
      notifications: notifications,
      userId: me,
    );
    await controller.load();
    expect(notifications.rescheduled!.map((t) => t.id), ['a']);
  });

  group('TaskDetailController buttons', () {
    TaskDetailController controllerFor(String userId) => TaskDetailController(
          repository: repository,
          notifications: notifications,
          taskId: 't1',
          userId: userId,
        );

    test('the assignee starts a to-do task, then can submit proof', () async {
      repository.members = [makeMember(me)];
      final c = controllerFor(me);
      await c.load();
      expect(c.canStart, isTrue);
      expect(c.canReopen, isFalse);

      expect(await c.start(), isNull);
      expect(repository.started, ['t1']);
      expect(c.canSubmitProof, isTrue);
      expect(notifications.scheduled, ['t1']);
    });

    test('leaders review submitted work and reopen done work', () async {
      repository.members = [makeMember('boss', role: 'leader'), makeMember(me)];
      repository.task = makeTaskRow(status: TaskStatus.submitted);
      final leader = controllerFor('boss');
      await leader.load();
      expect(leader.canReview, isTrue);
      expect(leader.canStart, isFalse);

      repository.task = makeTaskRow(status: TaskStatus.done);
      await leader.load();
      expect(leader.canReopen, isTrue);
    });
  });

  group('Task form', () {
    test('a new or changed deadline must be in the future', () {
      final now = DateTime(2026, 12, 8, 12);
      final past = DateTime(2026, 12, 7);
      expect(TaskFormController.deadlineError(past, now: now),
          'The deadline must be in the future');
      expect(
        TaskFormController.deadlineError(DateTime(2026, 12, 9), now: now),
        isNull,
      );
      // An overdue task can still be edited if the deadline isn't changed.
      expect(
        TaskFormController.deadlineError(past, original: past, now: now),
        isNull,
      );
    });

    Future<void> pumpForm(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('Project screen')),
        GoRoute(
          path: '/form',
          builder: (_, _) =>
              TaskFormScreen(projectId: 'p1', repository: repository),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SupabaseService>.value(
                value: FakeAuth()..logIn()),
            Provider<NotificationService>.value(value: notifications),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      router.push('/form');
      await tester.pumpAndSettle();
    }

    testWidgets('members see "only leaders"', (tester) async {
      repository.members = [makeMember(me)];
      await pumpForm(tester);
      expect(find.text('Only project leaders can create or edit tasks.'),
          findsOneWidget);
    });

    testWidgets('a leader creates a task; the title is required',
        (tester) async {
      await pumpForm(tester);
      await tester.tap(find.text('Create task'));
      await tester.pumpAndSettle();
      expect(find.text('Title is required'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'Buy paint');
      await tester.tap(find.text('Create task'));
      await tester.pumpAndSettle();
      expect(repository.created.single['title'], 'Buy paint');
      // Back on the screen that opened the form.
      expect(find.text('Project screen'), findsOneWidget);
    });
  });
}
