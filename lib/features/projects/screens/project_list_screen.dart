import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../data/project_repository.dart';
import '../state/project_list_controller.dart';
import '../widgets/project_card.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// The Projects tab: every project the user belongs to, with its progress.
class ProjectListScreen extends StatelessWidget {
  const ProjectListScreen({super.key, this.repository});

  /// Tests pass a fake; the app uses the real repository.
  final ProjectRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ProjectListController(
        repository ??
            ProjectRepository(context.read<SupabaseService>().client),
      )..load(),
      child: const _ProjectListView(),
    );
  }
}

class _ProjectListView extends StatelessWidget {
  const _ProjectListView();

  Future<void> _open(BuildContext context, String location) async {
    final controller = context.read<ProjectListController>();
    await context.push(location);
    // Names, progress or membership may have changed on the other screen.
    controller.load();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ProjectListController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Projects')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(context, AppRoutes.newProject),
        icon: const Icon(Icons.add),
        label: const Text('New project'),
      ),
      body: _body(context, controller),
    );
  }

  Widget _body(BuildContext context, ProjectListController controller) {
    if (controller.isLoading && controller.projects.isEmpty) {
      return const LoadingView();
    }
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    return RefreshIndicator(
      onRefresh: controller.load,
      child: controller.projects.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 120),
                EmptyView(
                  message: 'No projects yet.\nCreate one, or ask a leader to '
                      'add you to theirs.',
                  icon: Icons.folder_open,
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: controller.projects.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final summary = controller.projects[index];
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 700),
                    child: ProjectCard(
                      summary: summary,
                      onTap: () => _open(
                        context,
                        AppRoutes.projectDetail(summary.project.id),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
