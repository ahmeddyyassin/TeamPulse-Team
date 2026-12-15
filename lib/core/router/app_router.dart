import 'package:go_router/go_router.dart';

import '../../features/ai_distributor/screens/ai_distributor_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/chat/screens/chat_screen.dart';
import '../../features/notifications/screens/notification_settings_screen.dart';
import '../../features/projects/screens/create_project_screen.dart';
import '../../features/projects/screens/members_screen.dart';
import '../../features/projects/screens/project_detail_screen.dart';
import '../../features/projects/screens/project_list_screen.dart';
import '../../features/proof_of_work/screens/proof_map_screen.dart';
import '../../features/proof_of_work/screens/review_proofs_screen.dart';
import '../../features/proof_of_work/screens/submit_proof_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/tasks/screens/my_tasks_screen.dart';
import '../../features/tasks/screens/task_detail_screen.dart';
import '../../features/tasks/screens/task_form_screen.dart';
import '../services/supabase_service.dart';
import '../widgets/responsive_scaffold.dart';
import 'app_routes.dart';

/// Shared file: changes need team approval.
///
/// Connects every address in [AppRoutes] to its screen.
///
/// This is the only file in `core/` that imports feature code, and it only
/// imports screens (never a feature's state or data), so it can connect them.
class AppRouter {
  AppRouter._(); // only static members

  /// Creates the router. It listens to [auth], so it re-checks [redirect]
  /// whenever someone logs in or out.
  static GoRouter create(SupabaseService auth) {
    return GoRouter(
      initialLocation: AppRoutes.projects,
      refreshListenable: auth,
      redirect: (context, state) => redirect(
        isLoggedIn: auth.isLoggedIn,
        location: state.matchedLocation,
      ),
      routes: [
        GoRoute(
          path: AppRoutes.login,
          builder: (context, state) => const LoginScreen(),
        ),
        GoRoute(
          path: AppRoutes.register,
          builder: (context, state) => const RegisterScreen(),
        ),
        // Every screen for logged-in users sits inside the tab frame.
        ShellRoute(
          builder: (context, state, child) => ResponsiveScaffold(
            selectedIndex: tabIndex(state.matchedLocation),
            onTabSelected: (index) => context.go(_tabs[index]),
            body: child,
          ),
          routes: [_projectRoutes, _taskRoutes, _settingsRoutes],
        ),
      ],
    );
  }

  /// The login guard. Returns where to send the user, or null to let them
  /// through:
  /// - logged out: only /login and /register are allowed;
  /// - logged in: /login and /register send them to their projects.
  static String? redirect({
    required bool isLoggedIn,
    required String location,
  }) {
    final onAuthScreen =
        location == AppRoutes.login || location == AppRoutes.register;
    if (!isLoggedIn) return onAuthScreen ? null : AppRoutes.login;
    if (onAuthScreen) return AppRoutes.projects;
    return null;
  }

  /// The tab addresses, in the same order as the tabs in ResponsiveScaffold.
  static const _tabs = [
    AppRoutes.projects,
    AppRoutes.myTasks,
    AppRoutes.settings,
  ];

  /// Which tab to highlight for [location]: 0 Projects, 1 My Tasks, 2 Settings.
  static int tabIndex(String location) {
    if (location.startsWith(AppRoutes.myTasks)) return 1;
    if (location.startsWith(AppRoutes.settings)) return 2;
    return 0;
  }

  static final _projectRoutes = GoRoute(
    path: AppRoutes.projects,
    builder: (context, state) => const ProjectListScreen(),
    routes: [
      // 'new' must come before ':projectId', or it would be read as an id.
      GoRoute(
        path: 'new',
        builder: (context, state) => const CreateProjectScreen(),
      ),
      GoRoute(
        path: ':projectId',
        builder: (context, state) =>
            ProjectDetailScreen(projectId: _id(state, 'projectId')),
        routes: [
          GoRoute(
            path: 'members',
            builder: (context, state) =>
                MembersScreen(projectId: _id(state, 'projectId')),
          ),
          GoRoute(
            path: 'chat',
            builder: (context, state) =>
                ChatScreen(projectId: _id(state, 'projectId')),
          ),
          GoRoute(
            path: 'tasks/new',
            builder: (context, state) =>
                TaskFormScreen(projectId: _id(state, 'projectId')),
          ),
          GoRoute(
            path: 'proofs/review',
            builder: (context, state) =>
                ReviewProofsScreen(projectId: _id(state, 'projectId')),
          ),
          GoRoute(
            path: 'proof-map',
            builder: (context, state) =>
                ProofMapScreen(projectId: _id(state, 'projectId')),
          ),
          GoRoute(
            path: 'ai-distributor',
            builder: (context, state) =>
                AiDistributorScreen(projectId: _id(state, 'projectId')),
          ),
        ],
      ),
    ],
  );

  static final _taskRoutes = GoRoute(
    path: AppRoutes.myTasks,
    builder: (context, state) => const MyTasksScreen(),
    routes: [
      GoRoute(
        path: ':taskId',
        builder: (context, state) =>
            TaskDetailScreen(taskId: _id(state, 'taskId')),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (context, state) =>
                TaskFormScreen(taskId: _id(state, 'taskId')),
          ),
          GoRoute(
            path: 'proof',
            builder: (context, state) =>
                SubmitProofScreen(taskId: _id(state, 'taskId')),
          ),
        ],
      ),
    ],
  );

  static final _settingsRoutes = GoRoute(
    path: AppRoutes.settings,
    builder: (context, state) => const SettingsScreen(),
    routes: [
      GoRoute(
        path: 'notifications',
        builder: (context, state) => const NotificationSettingsScreen(),
      ),
    ],
  );

  /// Reads an id from the address, for example the `t1` in `/tasks/t1`.
  static String _id(GoRouterState state, String name) =>
      state.pathParameters[name]!;
}
