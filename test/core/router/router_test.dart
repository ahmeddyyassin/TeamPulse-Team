import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampulse_1/core/router/app_router.dart';
import 'package:teampulse_1/core/router/app_routes.dart';
import 'package:teampulse_1/core/services/location_service.dart';
import 'package:teampulse_1/core/services/notification_service.dart';
import 'package:teampulse_1/core/services/preferences_service.dart';
import 'package:teampulse_1/core/services/storage_service.dart';
import 'package:teampulse_1/core/services/supabase_service.dart';
import 'package:teampulse_1/core/theme/theme_controller.dart';
import 'package:teampulse_1/core/widgets/responsive_scaffold.dart';
import 'package:teampulse_1/features/auth/screens/login_screen.dart';
import 'package:teampulse_1/features/projects/screens/create_project_screen.dart';
import 'package:teampulse_1/features/projects/screens/project_list_screen.dart';
import 'package:teampulse_1/features/tasks/screens/my_tasks_screen.dart';
import 'package:teampulse_1/features/tasks/screens/task_detail_screen.dart';

import '../../helpers/fake_auth.dart';

void main() {
  group('login guard (AppRouter.redirect)', () {
    test('logged out: everything goes to /login, except login and register',
        () {
      expect(AppRouter.redirect(isLoggedIn: false, location: '/projects'),
          AppRoutes.login);
      expect(AppRouter.redirect(isLoggedIn: false, location: '/tasks/t1'),
          AppRoutes.login);
      expect(AppRouter.redirect(isLoggedIn: false, location: '/login'), isNull);
      expect(
          AppRouter.redirect(isLoggedIn: false, location: '/register'), isNull);
    });

    test('logged in: login and register go to /projects', () {
      expect(AppRouter.redirect(isLoggedIn: true, location: '/login'),
          AppRoutes.projects);
      expect(AppRouter.redirect(isLoggedIn: true, location: '/register'),
          AppRoutes.projects);
      expect(
          AppRouter.redirect(isLoggedIn: true, location: '/tasks/t1'), isNull);
    });
  });

  test('route addresses', () {
    expect(AppRoutes.projectDetail('p1'), '/projects/p1');
    expect(AppRoutes.newTask('p1'), '/projects/p1/tasks/new');
    expect(AppRoutes.aiDistributor('p1'), '/projects/p1/ai-distributor');
    expect(AppRoutes.taskDetail('t1'), '/tasks/t1');
    expect(AppRoutes.submitProof('t1'), '/tasks/t1/proof');
  });

  test('tab highlighted for each address', () {
    expect(AppRouter.tabIndex('/projects/p1/chat'), 0);
    expect(AppRouter.tabIndex('/tasks/t1/edit'), 1);
    expect(AppRouter.tabIndex('/settings/notifications'), 2);
  });

  group('the router with a fake login', () {
    late FakeAuth auth;
    late GoRouter router;

    Future<void> startApp(WidgetTester tester) async {
      auth = FakeAuth();
      router = AppRouter.create(auth);
      addTearDown(router.dispose);
      SharedPreferences.setMockInitialValues({});
      final themeController = ThemeController(await PreferencesService.load());
      // Screens read the shared services from Provider, as in app.dart.
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SupabaseService>.value(value: auth),
            ChangeNotifierProvider.value(value: themeController),
            Provider.value(value: StorageService(auth.client)),
            Provider.value(value: LocationService()),
            Provider.value(value: NotificationService()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('logged out: shows the login screen', (tester) async {
      await startApp(tester);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(ResponsiveScaffold), findsNothing);

      // A logged-out user can't open a task directly.
      router.go(AppRoutes.taskDetail('t1'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('logging in opens Projects; logging out returns to login',
        (tester) async {
      await startApp(tester);

      auth.logIn();
      await tester.pumpAndSettle();
      expect(find.byType(ProjectListScreen), findsOneWidget);
      expect(find.byType(ResponsiveScaffold), findsOneWidget);

      auth.logOut();
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('tabs and screens with ids', (tester) async {
      await startApp(tester);
      auth.logIn();
      await tester.pumpAndSettle();

      await tester.tap(find.text('My Tasks'));
      await tester.pumpAndSettle();
      expect(find.byType(MyTasksScreen), findsOneWidget);

      router.go(AppRoutes.taskDetail('t1'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskDetailScreen), findsOneWidget);

      router.go(AppRoutes.editTask('t1'));
      await tester.pumpAndSettle();
      expect(find.text('Edit task'), findsOneWidget);

      router.go(AppRoutes.newProject);
      await tester.pumpAndSettle();
      expect(find.byType(CreateProjectScreen), findsOneWidget);

      router.go(AppRoutes.aiDistributor('p1'));
      await tester.pumpAndSettle();
      expect(find.text('AI Task Distributor'), findsOneWidget);

      router.go(AppRoutes.notificationSettings);
      await tester.pumpAndSettle();
      expect(find.textContaining('24 h and 1 h'), findsOneWidget);
    });

    testWidgets('every route opens a screen (no "page not found")',
        (tester) async {
      await startApp(tester);
      auth.logIn();
      await tester.pumpAndSettle();

      final addresses = [
        AppRoutes.projects,
        AppRoutes.newProject,
        AppRoutes.projectDetail('p1'),
        AppRoutes.members('p1'),
        AppRoutes.chat('p1'),
        AppRoutes.newTask('p1'),
        AppRoutes.reviewProofs('p1'),
        AppRoutes.proofMap('p1'),
        AppRoutes.aiDistributor('p1'),
        AppRoutes.myTasks,
        AppRoutes.taskDetail('t1'),
        AppRoutes.editTask('t1'),
        AppRoutes.submitProof('t1'),
        AppRoutes.settings,
        AppRoutes.notificationSettings,
      ];
      for (final address in addresses) {
        router.go(address);
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.toString(),
          address,
          reason: address,
        );
        expect(find.textContaining('Page Not Found'), findsNothing,
            reason: address);
      }
    });
  });
}
