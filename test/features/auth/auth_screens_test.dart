import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:teampulse_1/core/router/app_routes.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';
import 'package:teampulse_1/features/auth/screens/login_screen.dart';
import 'package:teampulse_1/features/auth/screens/register_screen.dart';

import '../../helpers/fake_auth.dart';

/// Shows the two auth screens with a fake login state. Nothing reaches
/// Supabase: these tests only press "submit" with invalid input, which the
/// form stops before any request.
Future<void> _show(WidgetTester tester, String start) async {
  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
    ],
  );
  await tester.pumpWidget(
    ChangeNotifierProvider<SupabaseService>.value(
      value: FakeAuth(),
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('login shows errors for an empty form', (tester) async {
    await _show(tester, AppRoutes.login);
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
  });

  testWidgets('login rejects a bad email and a short password',
      (tester) async {
    await _show(tester, AppRoutes.login);
    await tester.enterText(find.byType(TextFormField).at(0), 'not-an-email');
    await tester.enterText(find.byType(TextFormField).at(1), '123');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pump();

    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Password must be at least 6 characters'), findsOneWidget);
  });

  testWidgets('register checks that the passwords match', (tester) async {
    await _show(tester, AppRoutes.register);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Sara');
    await tester.enterText(fields.at(1), 'sara@example.com');
    await tester.enterText(fields.at(2), 'secret1');
    await tester.enterText(fields.at(3), 'secret2');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('register requires a name', (tester) async {
    await _show(tester, AppRoutes.register);
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();

    expect(find.text('Name is required'), findsOneWidget);
  });

  testWidgets('links switch between log in and register', (tester) async {
    await _show(tester, AppRoutes.login);
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOneWidget);

    await tester.tap(find.text('I already have an account'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });
}
