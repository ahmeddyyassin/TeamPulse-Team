/// Shared file: changes need team approval.
///
/// Every screen's address in one place. Open a screen with these, never with
/// a typed path, for example:
///
///   context.go(AppRoutes.projects);            // switch to a tab
///   context.push(AppRoutes.taskDetail(id));    // open a screen on top
class AppRoutes {
  AppRoutes._(); // only static members

  // Logged out
  static const login = '/login';
  static const register = '/register';

  // The three tabs
  static const projects = '/projects';
  static const myTasks = '/tasks';
  static const settings = '/settings';

  // Projects (work area B)
  static const newProject = '/projects/new';
  static String projectDetail(String projectId) => '/projects/$projectId';
  static String members(String projectId) => '/projects/$projectId/members';

  // Group chat (work area E)
  static String chat(String projectId) => '/projects/$projectId/chat';

  // Tasks (work area C)
  static String newTask(String projectId) => '/projects/$projectId/tasks/new';
  static String taskDetail(String taskId) => '/tasks/$taskId';
  static String editTask(String taskId) => '/tasks/$taskId/edit';

  // Proof of work (work area D)
  static String submitProof(String taskId) => '/tasks/$taskId/proof';
  static String reviewProofs(String projectId) =>
      '/projects/$projectId/proofs/review';
  static String proofMap(String projectId) => '/projects/$projectId/proof-map';

  // AI Task Distributor (work area F, leaders only)
  static String aiDistributor(String projectId) =>
      '/projects/$projectId/ai-distributor';

  // Settings (work areas A and F)
  static const notificationSettings = '/settings/notifications';
}
