import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teampulse_1/core/models/task.dart';
import 'package:teampulse_1/core/theme/app_theme.dart';
import 'package:teampulse_1/core/widgets/app_button.dart';
import 'package:teampulse_1/core/widgets/app_text_field.dart';
import 'package:teampulse_1/core/widgets/deadline_badge.dart';
import 'package:teampulse_1/core/widgets/empty_view.dart';
import 'package:teampulse_1/core/widgets/error_view.dart';
import 'package:teampulse_1/core/widgets/loading_view.dart';
import 'package:teampulse_1/core/widgets/responsive_scaffold.dart';
import 'package:teampulse_1/core/widgets/status_chip.dart';
import 'package:teampulse_1/core/widgets/user_avatar.dart';

/// Shows [child] inside the app's theme, like a real screen.
Future<void> _show(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(theme: AppTheme.light, home: Scaffold(body: child)),
  );
}

Task _task({required String status, required DateTime dueDate}) {
  return Task.fromJson({
    'id': 't1',
    'project_id': 'p1',
    'title': 'Report',
    'description': null,
    'assignee_id': 'u1',
    'status': status,
    'priority': 'medium',
    'due_date': dueDate.toUtc().toIso8601String(),
    'created_by': 'u2',
    'created_at': '2026-12-01T10:00:00+00:00',
    'updated_at': '2026-12-01T10:00:00+00:00',
  });
}

void main() {
  testWidgets('LoadingView shows a spinner', (tester) async {
    await _show(tester, const LoadingView());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('ErrorView shows the message and retries', (tester) async {
    var retried = false;
    await _show(
      tester,
      ErrorView(message: 'Could not load', onRetry: () => retried = true),
    );
    expect(find.text('Could not load'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retried, isTrue);
  });

  testWidgets('ErrorView without onRetry has no button', (tester) async {
    await _show(tester, const ErrorView(message: 'Oops'));
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('EmptyView shows the message', (tester) async {
    await _show(tester, const EmptyView(message: 'No tasks yet'));
    expect(find.text('No tasks yet'), findsOneWidget);
  });

  testWidgets('AppButton can be pressed, but not while loading',
      (tester) async {
    var presses = 0;
    await _show(tester, AppButton(label: 'Save', onPressed: () => presses++));
    await tester.tap(find.text('Save'));
    expect(presses, 1);

    await _show(
      tester,
      AppButton(label: 'Save', onPressed: () => presses++, isLoading: true),
    );
    expect(find.text('Save'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    expect(presses, 1);
  });

  testWidgets('AppTextField shows its label and validator message',
      (tester) async {
    final formKey = GlobalKey<FormState>();
    await _show(
      tester,
      Form(
        key: formKey,
        child: AppTextField(
          controller: TextEditingController(),
          label: 'Title',
          validator: (value) => (value ?? '').isEmpty ? 'Title is required' : null,
        ),
      ),
    );
    expect(find.text('Title'), findsOneWidget);
    expect(formKey.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Title is required'), findsOneWidget);
  });

  group('UserAvatar', () {
    test('initials', () {
      expect(UserAvatar.initials('Sara Ali'), 'SA');
      expect(UserAvatar.initials('sara'), 'S');
      expect(UserAvatar.initials('Sara Mona Ali'), 'SM');
      expect(UserAvatar.initials('  '), '?');
    });

    testWidgets('shows the initials', (tester) async {
      await _show(tester, const UserAvatar(name: 'Former member'));
      expect(find.text('FM'), findsOneWidget);
    });
  });

  testWidgets('StatusChip shows the status text', (tester) async {
    await _show(tester, const StatusChip(status: TaskStatus.inProgress));
    expect(find.text('In progress'), findsOneWidget);
  });

  group('DeadlineBadge', () {
    testWidgets('overdue task is shown in the error colour', (tester) async {
      final task = _task(
        status: 'todo',
        dueDate: DateTime.now().subtract(const Duration(hours: 2)),
      );
      await _show(tester, DeadlineBadge(task: task));
      final text = tester.widget<Text>(find.text('Overdue'));
      expect(text.style?.color, AppTheme.light.colorScheme.error);
    });

    testWidgets('future deadline shows the time left', (tester) async {
      final task = _task(
        status: 'todo',
        dueDate: DateTime.now().add(const Duration(days: 3, hours: 1)),
      );
      await _show(tester, DeadlineBadge(task: task));
      expect(find.text('Due in 3 days'), findsOneWidget);
    });

    testWidgets('done task shows nothing', (tester) async {
      final task = _task(
        status: 'done',
        dueDate: DateTime.now().subtract(const Duration(days: 1)),
      );
      await _show(tester, DeadlineBadge(task: task));
      expect(find.text('Overdue'), findsNothing);
    });
  });

  group('ResponsiveScaffold', () {
    Future<void> showAtWidth(
      WidgetTester tester,
      double width,
      ValueChanged<int> onTabSelected,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ResponsiveScaffold(
            selectedIndex: 0,
            onTabSelected: onTabSelected,
            body: const Text('Body'),
          ),
        ),
      );
    }

    testWidgets('phone: bottom bar with three tabs', (tester) async {
      int? tapped;
      await showAtWidth(tester, 400, (index) => tapped = index);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(NavigationDestination), findsNWidgets(3));
      expect(find.text('Body'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      expect(tapped, 2);
    });

    testWidgets('tablet: side rail', (tester) async {
      int? tapped;
      await showAtWidth(tester, 900, (index) => tapped = index);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.text('My Tasks'));
      expect(tapped, 1);
    });
  });
}
