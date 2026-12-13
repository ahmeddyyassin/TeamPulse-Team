import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampulse_1/core/models/message.dart';
import 'package:teampulse_1/core/models/profile.dart';
import 'package:teampulse_1/core/services/notification_service.dart';
import 'package:teampulse_1/features/chat/data/chat_repository.dart';
import 'package:teampulse_1/features/chat/state/chat_controller.dart';

import '../../helpers/test_data.dart';

class FakeChatRepository implements ChatRepository {
  final stream = StreamController<List<Message>>.broadcast();
  Map<String, Profile> profiles = {
    me: makeMember(me, name: 'Me Myself').profile!,
  };
  int profileLoads = 0;
  final List<String> sent = [];
  bool failSend = false;

  @override
  Stream<List<Message>> watchMessages(String projectId) => stream.stream;

  @override
  Future<Map<String, Profile>> fetchMemberProfiles(String projectId) async {
    profileLoads++;
    return profiles;
  }

  @override
  Future<void> sendMessage({
    required String projectId,
    required String content,
  }) async {
    if (failSend) throw Exception('offline');
    sent.add(content);
  }
}

Message message(String id, String? senderId) => Message.fromJson({
      'id': id,
      'project_id': 'p1',
      'sender_id': senderId,
      'content': 'Hello $id',
      'created_at': '2026-12-08T10:00:00+00:00',
    });

void main() {
  group('ChatController', () {
    late FakeChatRepository repository;
    late ChatController controller;

    setUp(() async {
      repository = FakeChatRepository();
      controller = ChatController(
        repository: repository,
        projectId: 'p1',
        userId: me,
      );
      await controller.start();
    });

    tearDown(() => controller.dispose());

    test('shows live messages with names', () async {
      repository.stream.add([message('1', me), message('2', null)]);
      await Future<void>.delayed(Duration.zero);
      expect(controller.isLoading, isFalse);
      expect(controller.messages, hasLength(2));
      expect(controller.isMine(controller.messages[0]), isTrue);
      expect(controller.senderName(controller.messages[0]), 'Me Myself');
      expect(controller.senderName(controller.messages[1]), 'Deleted user');
    });

    test('a new sender makes it reload names once', () async {
      repository.profiles = {
        ...repository.profiles,
        'new': makeMember('new', name: 'New Person').profile!,
      };
      repository.stream.add([message('1', 'new')]);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(repository.profileLoads, 2);
      expect(controller.senderName(controller.messages[0]), 'New Person');
    });

    test('sending: success, and failure keeps an error', () async {
      expect(await controller.send('Hi team'), isTrue);
      expect(repository.sent, ['Hi team']);
      expect(await controller.send('   '), isFalse);

      repository.failSend = true;
      expect(await controller.send('Again'), isFalse);
      expect(controller.sendError, startsWith('Message not sent.'));
    });
  });

  group('NotificationService helpers', () {
    test('notification ids are stable, positive and differ per slot', () {
      const taskId = '6f1c2d4e-1111-4a2b-9c3d-123456789abc';
      final a = NotificationService.notificationId(taskId, 0);
      final b = NotificationService.notificationId(taskId, 1);
      expect(NotificationService.notificationId(taskId, 0), a);
      expect(a, isNot(b));
      expect(a, greaterThanOrEqualTo(0));
      expect(b, lessThan(1 << 31));
      expect(
        NotificationService.notificationId('another-task', 0),
        isNot(a),
      );
    });

    test('reminder times already past are skipped', () {
      final now = DateTime(2026, 12, 8, 12);
      expect(
        NotificationService.reminderTimes(DateTime(2026, 12, 10, 12), now: now),
        [DateTime(2026, 12, 9, 12), DateTime(2026, 12, 10, 11)],
      );
      // Due in 5 hours: only the 1-hour reminder is left.
      expect(
        NotificationService.reminderTimes(DateTime(2026, 12, 8, 17), now: now),
        [DateTime(2026, 12, 8, 16)],
      );
    });
  });
}
