import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:teampulse_1/core/models/project.dart';
import 'package:teampulse_1/core/models/project_member.dart';
import 'package:teampulse_1/core/models/project_progress.dart';
import 'package:teampulse_1/core/models/task.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';
import 'package:teampulse_1/features/projects/data/project_repository.dart';
import 'package:teampulse_1/features/projects/screens/project_list_screen.dart';
import 'package:teampulse_1/features/projects/state/project_detail_controller.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/test_data.dart';

class FakeProjectRepository implements ProjectRepository {
  Project project = makeProject();
  List<ProjectMember> members = [makeMember(me, role: 'leader')];
  List<ProjectSummary> summaries = [];
  bool allowRemove = true;
  final List<String> removed = [];

  @override
  Future<List<ProjectSummary>> fetchMyProjects() async => summaries;

  @override
  Future<Project> fetchProject(String projectId) async => project;

  @override
  Future<ProjectProgress?> fetchProgress(String projectId) async => null;

  @override
  Future<List<ProjectMember>> fetchMembers(String projectId) async => members;

  @override
  Future<List<Task>> fetchTasks(String projectId) async => [];

  @override
  Future<Project> createProject({
    required String name,
    String? description,
  }) async =>
      project;

  @override
  Future<void> updateProject({
    required String projectId,
    required String name,
    String? description,
  }) async {}

  @override
  Future<bool> deleteProject(String projectId) async => true;

  @override
  Future<String> addMemberByEmail({
    required String projectId,
    required String email,
  }) async =>
      'Sara Ali';

  @override
  Future<bool> removeMember({
    required String projectId,
    required String userId,
  }) async {
    if (!allowRemove) return false;
    removed.add(userId);
    return true;
  }
}

void main() {
  late FakeProjectRepository repository;

  ProjectDetailController controllerFor(String userId) => ProjectDetailController(
        repository: repository,
        projectId: 'p1',
        userId: userId,
      );

  setUp(() {
    repository = FakeProjectRepository()
      ..project = makeProject(ownerId: 'owner')
      ..members = [
        makeMember('owner', role: 'leader', name: 'Olivia Owner'),
        makeMember('leader2', role: 'leader'),
        makeMember('member1'),
      ];
  });

  group('ProjectDetailController permissions (same rules as the database)',
      () {
    test('the owner can remove anyone but themselves, and cannot leave',
        () async {
      final owner = controllerFor('owner');
      await owner.load();
      expect(owner.isOwner, isTrue);
      expect(owner.canLeave, isFalse);
      expect(owner.canRemove(repository.members[0]), isFalse); // self
      expect(owner.canRemove(repository.members[1]), isTrue); // leader
      expect(owner.canRemove(repository.members[2]), isTrue); // member
    });

    test('a leader removes plain members only, and can leave', () async {
      final leader = controllerFor('leader2');
      await leader.load();
      expect(leader.isLeader, isTrue);
      expect(leader.canLeave, isTrue);
      expect(leader.canRemove(repository.members[0]), isFalse); // owner
      expect(leader.canRemove(repository.members[2]), isTrue);
    });

    test('a member removes nobody', () async {
      final member = controllerFor('member1');
      await member.load();
      expect(member.isLeader, isFalse);
      expect(member.canRemove(repository.members[1]), isFalse);
    });

    test('names: members, people who left, and unassigned', () async {
      final c = controllerFor('owner');
      await c.load();
      expect(c.nameOf('owner'), 'Olivia Owner');
      expect(c.nameOf('someone-who-left'), 'Former member');
      expect(c.nameOf(null), 'Unassigned');
    });

    test('a refused removal returns a message', () async {
      repository.allowRemove = false;
      final c = controllerFor('leader2');
      await c.load();
      expect(await c.leave(), "You can't leave this project.");
    });

    test('adding a member reports their name', () async {
      final c = controllerFor('owner');
      await c.load();
      String? added;
      expect(await c.addMember('sara@example.com', onAdded: (n) => added = n),
          isNull);
      expect(added, 'Sara Ali');
    });
  });

  group('ProjectListScreen', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<SupabaseService>.value(
          value: FakeAuth()..logIn(),
          child: MaterialApp(home: ProjectListScreen(repository: repository)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('no projects: explains what to do', (tester) async {
      await pump(tester);
      expect(find.textContaining('No projects yet'), findsOneWidget);
    });

    testWidgets('shows each project with its progress', (tester) async {
      repository.summaries = [
        ProjectSummary(
          project: makeProject(),
          progress: ProjectProgress.fromJson({
            'project_id': 'p1',
            'total_tasks': 4,
            'done_tasks': 1,
            'overdue_tasks': 1,
            'next_due_date': null,
            'percent_done': 25,
          }),
        ),
      ];
      await pump(tester);
      expect(find.text('Garden clean-up'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('1 of 4 tasks done · 1 overdue'), findsOneWidget);
    });
  });
}
