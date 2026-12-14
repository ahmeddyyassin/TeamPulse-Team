import 'package:flutter_test/flutter_test.dart';
import 'package:teampulse_1/core/models/message.dart';
import 'package:teampulse_1/core/models/profile.dart';
import 'package:teampulse_1/core/models/project.dart';
import 'package:teampulse_1/core/models/project_member.dart';
import 'package:teampulse_1/core/models/project_progress.dart';
import 'package:teampulse_1/core/models/proof_of_work.dart';
import 'package:teampulse_1/core/models/task.dart';

// Rows shaped like the JSON Supabase returns (times as ISO strings with +00:00).
const _time = '2026-12-01T10:00:00+00:00';

final _profileJson = {
  'id': 'u1',
  'full_name': 'Sara Ali',
  'avatar_url': null,
  'created_at': _time,
  'updated_at': _time,
};

final _taskJson = {
  'id': 't1',
  'project_id': 'p1',
  'title': 'Write report',
  'description': null,
  'assignee_id': 'u1',
  'status': 'in_progress',
  'priority': 'high',
  'due_date': '2026-12-03T14:00:00+00:00',
  'created_by': 'u2',
  'created_at': _time,
  'updated_at': _time,
};

// Columns the database lets the app write (DATABASE_DESIGN.md section 12,
// checked against the deployed project on 1 December 2026).
const _writable = {
  'profiles_update': {'full_name'},
  'projects': {'name', 'description'},
  'tasks_insert': {
    'project_id', 'title', 'description', 'assignee_id', 'priority', 'due_date',
  },
  'tasks_update': {'title', 'description', 'assignee_id', 'priority', 'due_date'},
  'messages_insert': {'project_id', 'content'},
};

void main() {
  group('fromJson reads every column', () {
    test('Profile', () {
      final profile = Profile.fromJson(_profileJson);
      expect(profile.id, 'u1');
      expect(profile.fullName, 'Sara Ali');
      expect(profile.avatarUrl, isNull);
      expect(profile.createdAt, DateTime.utc(2026, 12, 1, 10));
    });

    test('Project', () {
      final project = Project.fromJson({
        'id': 'p1',
        'name': 'Thesis',
        'description': 'Final year',
        'owner_id': 'u1',
        'created_at': _time,
        'updated_at': _time,
      });
      expect(project.name, 'Thesis');
      expect(project.description, 'Final year');
      expect(project.ownerId, 'u1');
    });

    test('ProjectMember, with and without the embedded profile', () {
      final plain = ProjectMember.fromJson({
        'project_id': 'p1',
        'user_id': 'u1',
        'role': 'leader',
        'joined_at': _time,
      });
      expect(plain.role, MemberRole.leader);
      expect(plain.isLeader, isTrue);
      expect(plain.profile, isNull);

      final withProfile = ProjectMember.fromJson({
        'project_id': 'p1',
        'user_id': 'u1',
        'role': 'member',
        'joined_at': _time,
        'profiles': _profileJson,
      });
      expect(withProfile.isLeader, isFalse);
      expect(withProfile.profile?.fullName, 'Sara Ali');
    });

    test('Task', () {
      final task = Task.fromJson(_taskJson);
      expect(task.status, TaskStatus.inProgress);
      expect(task.priority, TaskPriority.high);
      expect(task.dueDate, DateTime.utc(2026, 12, 3, 14));
      expect(task.assigneeId, 'u1');
      expect(task.description, isNull);
      expect(task.createdBy, 'u2');
    });

    test('ProofOfWork, pending and reviewed', () {
      final pending = ProofOfWork.fromJson({
        'id': 'pr1',
        'task_id': 't1',
        'user_id': 'u1',
        'image_path': 'p1/t1/u1/1.jpg',
        'latitude': 51.5,
        'longitude': 0, // a whole number arrives as an int
        'note': null,
        'captured_at': _time,
        'status': 'pending',
        'reviewed_by': null,
        'reviewed_at': null,
        'review_note': null,
        'created_at': _time,
      });
      expect(pending.status, ProofStatus.pending);
      expect(pending.longitude, 0.0);
      expect(pending.reviewedAt, isNull);

      final rejected = ProofOfWork.fromJson({
        'id': 'pr2',
        'task_id': 't1',
        'user_id': 'u1',
        'image_path': 'p1/t1/u1/2.jpg',
        'latitude': -33.9,
        'longitude': 18.4,
        'note': 'Done',
        'captured_at': _time,
        'status': 'rejected',
        'reviewed_by': 'u2',
        'reviewed_at': _time,
        'review_note': 'Photo is blurry',
        'created_at': _time,
      });
      expect(rejected.status, ProofStatus.rejected);
      expect(rejected.reviewedBy, 'u2');
      expect(rejected.reviewNote, 'Photo is blurry');
    });

    test('Message from a deleted account', () {
      final message = Message.fromJson({
        'id': 'm1',
        'project_id': 'p1',
        'sender_id': null,
        'content': 'Hello',
        'created_at': _time,
      });
      expect(message.senderId, isNull);
      expect(message.content, 'Hello');
    });

    test('ProjectProgress, with no tasks left to do', () {
      final progress = ProjectProgress.fromJson({
        'project_id': 'p1',
        'total_tasks': 4,
        'done_tasks': 4,
        'overdue_tasks': 0,
        'next_due_date': null,
        'percent_done': 100,
      });
      expect(progress.totalTasks, 4);
      expect(progress.percentDone, 100);
      expect(progress.nextDueDate, isNull);
    });
  });

  group('write data only holds columns the app may write', () {
    test('Profile.updateJson', () {
      final json = Profile.updateJson(fullName: '  Sara  ');
      expect(json.keys.toSet(), _writable['profiles_update']);
      expect(json['full_name'], 'Sara');
    });

    test('Project insert and update', () {
      final json = Project.insertJson(name: ' Thesis ', description: '  ');
      expect(json.keys.toSet(), _writable['projects']);
      expect(json['name'], 'Thesis');
      expect(json['description'], isNull, reason: 'blank becomes null');
      expect(
        Project.updateJson(name: 'X').keys.toSet(),
        _writable['projects'],
      );
    });

    test('Task insert never sends status, id or created_by', () {
      final json = Task.insertJson(
        projectId: 'p1',
        title: ' Write report ',
        dueDate: DateTime.utc(2026, 12, 3, 14),
      );
      expect(json.keys.toSet(), _writable['tasks_insert']);
      expect(json['title'], 'Write report');
      expect(json['priority'], 'medium');
      expect(json['assignee_id'], isNull);
      expect(json['due_date'], '2026-12-03T14:00:00.000Z');
    });

    test('Task update sends local deadlines as UTC', () {
      final json = Task.updateJson(
        title: 'T',
        assigneeId: 'u1',
        priority: TaskPriority.low,
        dueDate: DateTime(2026, 12, 3, 14), // phone's local time
      );
      expect(json.keys.toSet(), _writable['tasks_update']);
      expect(json['priority'], 'low');
      final sent = DateTime.parse(json['due_date'] as String);
      expect(sent.isAtSameMomentAs(DateTime(2026, 12, 3, 14)), isTrue);
      expect((json['due_date'] as String).endsWith('Z'), isTrue);
    });

    test('Message.insertJson', () {
      final json = Message.insertJson(projectId: 'p1', content: ' Hi ');
      expect(json.keys.toSet(), _writable['messages_insert']);
      expect(json['content'], 'Hi');
    });
  });

  group('enums match the database values', () {
    test('every value converts both ways', () {
      for (final s in TaskStatus.values) {
        expect(TaskStatus.fromDb(s.dbValue), s);
      }
      for (final p in TaskPriority.values) {
        expect(TaskPriority.fromDb(p.dbValue), p);
      }
      for (final p in ProofStatus.values) {
        expect(ProofStatus.fromDb(p.dbValue), p);
      }
      for (final r in MemberRole.values) {
        expect(MemberRole.fromDb(r.dbValue), r);
      }
    });

    test('values are exactly the deployed enum labels', () {
      expect(TaskStatus.values.map((e) => e.dbValue),
          ['todo', 'in_progress', 'submitted', 'done']);
      expect(TaskPriority.values.map((e) => e.dbValue),
          ['low', 'medium', 'high']);
      expect(ProofStatus.values.map((e) => e.dbValue),
          ['pending', 'approved', 'rejected']);
      expect(MemberRole.values.map((e) => e.dbValue), ['leader', 'member']);
    });

    test('an unknown value is an error', () {
      expect(() => TaskStatus.fromDb('archived'), throwsArgumentError);
    });
  });

  group('Task.isOverdue', () {
    Task taskWith({required String status, required DateTime due}) {
      return Task.fromJson({
        ..._taskJson,
        'status': status,
        'due_date': due.toUtc().toIso8601String(),
      });
    }

    final past = DateTime.now().subtract(const Duration(days: 1));
    final future = DateTime.now().add(const Duration(days: 1));

    test('past deadline and not done', () {
      expect(taskWith(status: 'todo', due: past).isOverdue, isTrue);
    });
    test('past deadline but done', () {
      expect(taskWith(status: 'done', due: past).isOverdue, isFalse);
    });
    test('future deadline', () {
      expect(taskWith(status: 'todo', due: future).isOverdue, isFalse);
    });
  });
}
