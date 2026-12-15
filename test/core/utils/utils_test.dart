import 'package:flutter_test/flutter_test.dart';
import 'package:teampulse_1/core/models/profile.dart';
import 'package:teampulse_1/core/utils/date_formatter.dart';
import 'package:teampulse_1/core/utils/text_helpers.dart';
import 'package:teampulse_1/core/utils/validators.dart';

void main() {
  group('DateFormatter', () {
    final now = DateTime(2026, 12, 1, 12);

    test('dueLabel', () {
      expect(DateFormatter.dueLabel(DateTime(2026, 12, 1, 11), now: now),
          'Overdue');
      expect(DateFormatter.dueLabel(DateTime(2026, 12, 1, 12, 45), now: now),
          'Due in 45 min');
      expect(DateFormatter.dueLabel(DateTime(2026, 12, 1, 17), now: now),
          'Due in 5 h');
      expect(DateFormatter.dueLabel(DateTime(2026, 12, 2, 13), now: now),
          'Due in 1 day');
      expect(DateFormatter.dueLabel(DateTime(2026, 12, 4, 12), now: now),
          'Due in 3 days');
    });

    test('formats in local time', () {
      final local = DateTime(2026, 12, 3, 14, 5);
      expect(DateFormatter.dateTime(local), '3 Dec 2026, 14:05');
      expect(DateFormatter.date(local), '3 Dec 2026');
      expect(DateFormatter.time(local), '14:05');
      // A UTC time is shown in local time.
      expect(DateFormatter.time(local.toUtc()), '14:05');
    });
  });

  group('Validators', () {
    test('required text', () {
      expect(Validators.taskTitle(''), 'Title is required');
      expect(Validators.taskTitle('   '), 'Title is required');
      expect(Validators.taskTitle('Report'), isNull);
    });

    test('length limits match the database', () {
      expect(Validators.projectName('a' * 100), isNull);
      expect(Validators.projectName('a' * 101),
          'Project name must be at most 100 characters');
      expect(Validators.taskTitle('a' * 201), isNotNull);
      expect(Validators.message('a' * 2001), isNotNull);
      expect(Validators.reviewNote('a' * 501), isNotNull);
    });

    test('optional text', () {
      expect(Validators.taskDescription(null), isNull);
      expect(Validators.taskDescription(''), isNull);
      expect(Validators.proofNote('a' * 501), isNotNull);
    });

    test('a rejection needs a reason', () {
      expect(Validators.reviewNote(''), 'Reason is required');
    });

    test('email', () {
      expect(Validators.email(''), 'Email is required');
      expect(Validators.email('sara'), 'Enter a valid email address');
      expect(Validators.email(' sara@uni.ac.uk '), isNull);
    });

    test('password', () {
      expect(Validators.password(''), 'Password is required');
      expect(Validators.password('12345'), isNotNull);
      expect(Validators.password('123456'), isNull);
    });
  });

  group('text helpers', () {
    test('emptyToNull', () {
      expect(emptyToNull(null), isNull);
      expect(emptyToNull('  '), isNull);
      expect(emptyToNull(' hi '), 'hi');
    });

    test('displayName', () {
      final profile = Profile(
        id: 'u1',
        fullName: 'Sara Ali',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      expect(displayName(userId: 'u1', profile: profile), 'Sara Ali');
      expect(displayName(userId: 'u1', profile: null), 'Former member');
      expect(displayName(userId: null, profile: null), 'Deleted user');
    });
  });
}
