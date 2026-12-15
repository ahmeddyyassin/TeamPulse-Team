import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../data/task_repository.dart';
import '../state/task_list_controller.dart';
import '../widgets/task_tile.dart';

/// Work area C (see ARCHITECTURE.md section 9).
///
/// The My Tasks tab: tasks assigned to the current user in every project,
/// unfinished first, by deadline.
class MyTasksScreen extends StatelessWidget {
  const MyTasksScreen({super.key, this.repository});

  /// Tests pass a fake; the app uses the real repository.
  final TaskRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return TaskListController(
          repository: repository ?? TaskRepository(supabase.client),
          notifications: context.read<NotificationService>(),
          userId: supabase.currentUserId,
        )..load();
      },
      child: const _MyTasksView(),
    );
  }
}

class _MyTasksView extends StatelessWidget {
  const _MyTasksView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TaskListController>();
    return Scaffold(
      appBar: AppBar(title: const Text('My tasks')),
      body: _body(context, controller),
    );
  }

  Widget _body(BuildContext context, TaskListController controller) {
    if (controller.isLoading && controller.tasks.isEmpty) {
      return const LoadingView();
    }
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    return RefreshIndicator(
      onRefresh: controller.load,
      child: controller.tasks.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 120),
                EmptyView(
                  message: 'No tasks assigned to you yet.',
                  icon: Icons.checklist,
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final item in controller.tasks)
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 700),
                      child: TaskTile(
                        item: item,
                        onTap: () async {
                          await context.push(AppRoutes.taskDetail(item.task.id));
                          controller.load();
                        },
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
