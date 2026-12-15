import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teampulse_1/core/models/proof_of_work.dart';
import 'package:teampulse_1/core/models/task.dart';
import 'package:teampulse_1/features/proof_of_work/data/proof_repository.dart';
import 'package:teampulse_1/features/proof_of_work/state/proof_controller.dart';
import 'package:teampulse_1/features/proof_of_work/state/proof_review_controller.dart';

import 'fakes.dart';

void main() {
  group('ProofController (submit proof)', () {
    late FakeProofRepository repository;
    late FakeLocationService location;

    ProofController controllerFor({String? userId = 'test-user'}) {
      return ProofController(
        repository: repository,
        location: location,
        taskId: 't1',
        userId: userId,
      );
    }

    setUp(() {
      repository = FakeProofRepository();
      location = FakeLocationService();
    });

    test('the assignee of an in-progress task can submit', () async {
      final controller = controllerFor();
      await controller.load();
      expect(controller.canSubmit, isTrue);
      expect(controller.blockedReason, isNull);
      // Nothing to send until there's a photo and a position.
      expect(controller.readyToSend, isFalse);
    });

    test('a photo adds the GPS position; submit uploads, then sends the proof',
        () async {
      final controller = controllerFor();
      await controller.load();
      await controller.setPhoto(Uint8List.fromList([1, 2, 3]));
      expect(controller.hasLocation, isTrue);
      expect(controller.readyToSend, isTrue);

      expect(await controller.submit(note: 'Done'), isTrue);
      expect(repository.uploads, 1);
      expect(repository.submitted.single, {
        'taskId': 't1',
        'imagePath': 'p1/t1/test-user/1.jpg',
        'latitude': 30.0444,
        'longitude': 31.2357,
        'note': 'Done',
      });
    });

    test("a retry after a failed submit doesn't upload the photo again",
        () async {
      final controller = controllerFor();
      await controller.load();
      await controller.setPhoto(Uint8List.fromList([1]));
      repository.submitError = const PostgrestException(
        message: 'The photo is missing, too old, or does not belong to this '
            'task. Please take it again.',
        code: '23514',
      );

      expect(await controller.submit(), isFalse);
      expect(controller.sendError, startsWith('The photo is missing'));

      expect(await controller.submit(), isTrue);
      expect(repository.uploads, 1);
    });

    test('no GPS position: explains and blocks sending', () async {
      location.available = false;
      final controller = controllerFor();
      await controller.load();
      await controller.setPhoto(Uint8List.fromList([1]));
      expect(controller.locationFailed, isTrue);
      expect(controller.readyToSend, isFalse);

      location.available = true;
      await controller.readLocation();
      expect(controller.readyToSend, isTrue);
    });

    test('a photo over 5 MB is refused', () async {
      final controller = controllerFor();
      await controller.load();
      await controller.setPhoto(Uint8List(ProofController.maxPhotoBytes + 1));
      expect(controller.photo, isNull);
      expect(controller.sendError, contains('too large'));
    });

    test('other people and unstarted tasks get a reason instead of the form',
        () async {
      repository.task = makeTask(assigneeId: 'someone-else');
      final notMine = controllerFor();
      await notMine.load();
      expect(notMine.canSubmit, isFalse);
      expect(notMine.blockedReason, contains('assigned to'));

      repository.task = makeTask(status: TaskStatus.todo);
      final notStarted = controllerFor();
      await notStarted.load();
      expect(notStarted.blockedReason, contains('Start the task first'));
    });

    test('the submitter can withdraw their pending proof', () async {
      repository.task = makeTask(status: TaskStatus.submitted);
      repository.pendingProof = makeProof();
      final controller = controllerFor();
      await controller.load();
      expect(controller.canWithdraw, isTrue);

      expect(await controller.withdraw(), isTrue);
      expect(repository.withdrawn, ['proof-1']);
      // Reloaded: the task is back in progress, ready for a new photo.
      expect(controller.canWithdraw, isFalse);
      expect(controller.canSubmit, isTrue);
    });
  });

  group('ProofReviewController', () {
    late FakeProofRepository repository;

    ProofReviewController controllerFor() {
      return ProofReviewController(
        repository: repository,
        projectId: 'p1',
        userId: 'test-user',
      );
    }

    setUp(() {
      repository = FakeProofRepository()
        ..projectProofs = [
          makeProjectProof(id: 'a'),
          makeProjectProof(id: 'b'),
        ];
    });

    test('members are not leaders and see no proofs', () async {
      repository.leader = false;
      final controller = controllerFor();
      await controller.load();
      expect(controller.isLeader, isFalse);
      expect(controller.proofs, isEmpty);
    });

    test('approving and rejecting remove the proof from the list', () async {
      final controller = controllerFor();
      await controller.load();
      expect(controller.proofs, hasLength(2));

      expect(await controller.approve(controller.proofs.first), isNull);
      expect(await controller.reject(controller.proofs.first, 'Blurry'),
          isNull);
      expect(controller.proofs, isEmpty);
      expect(repository.reviews, [
        {'proofId': 'a', 'approve': true, 'note': null},
        {'proofId': 'b', 'approve': false, 'note': 'Blurry'},
      ]);
    });

    test('a failed review keeps the proof and returns a message', () async {
      repository.reviewError = const PostgrestException(
        message: 'This proof has already been reviewed',
        code: '23514',
      );
      final controller = controllerFor();
      await controller.load();
      final message = await controller.approve(controller.proofs.first);
      expect(message, 'This proof has already been reviewed');
      expect(controller.proofs, hasLength(2));
      expect(controller.busyIds, isEmpty);
    });
  });

  group('proofErrorMessage', () {
    test("shows the database functions' own messages", () {
      const error = PostgrestException(
        message: 'Please explain why the proof was rejected',
        code: '23514',
      );
      expect(proofErrorMessage(error),
          'Please explain why the proof was rejected');
    });

    test('hides raw permission errors', () {
      const error = PostgrestException(
        message: 'permission denied for table proofs_of_work',
        code: '42501',
      );
      expect(proofErrorMessage(error), "You don't have permission to do that.");
    });

    test('explains refused and oversized uploads', () {
      expect(proofErrorMessage(StorageException('denied', statusCode: '403')),
          contains('assigned to you and in progress'));
      expect(proofErrorMessage(StorageException('big', statusCode: '413')),
          contains('too large'));
    });

    test('anything else gets a general message', () {
      expect(proofErrorMessage(Exception('x')),
          'Something went wrong. Please try again.');
    });
  });

  test('proof status labels', () {
    expect(ProofStatus.pending.label, 'Waiting for review');
  });
}
