import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/models/task.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/deadline_badge.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../core/widgets/status_chip.dart';
import '../data/project_repository.dart';
import '../state/project_detail_controller.dart';
import '../widgets/progress_bar.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// One project: its progress and tasks, with buttons to open members, chat,
/// new task, proof review, the proof map and (leaders) the AI Task Distributor.
class ProjectDetailScreen extends StatelessWidget {
  const ProjectDetailScreen({
    super.key,
    required this.projectId,
    this.repository,
  });

  final String projectId;

  /// Tests pass a fake; the app uses the real repository.
  final ProjectRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return ProjectDetailController(
          repository: repository ?? ProjectRepository(supabase.client),
          projectId: projectId,
          userId: supabase.currentUserId,
        )..load();
      },
      child: const _ProjectDetailView(),
    );
  }
}

enum _MenuAction { edit, leave, delete }

class _ProjectDetailView extends StatelessWidget {
  const _ProjectDetailView();

  /// Opens another screen, then reloads: tasks or members may have changed.
  Future<void> _open(BuildContext context, String location) async {
    final controller = context.read<ProjectDetailController>();
    await context.push(location);
    controller.load();
  }

  void _show(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
  }) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return answer == true;
  }

  Future<void> _onMenu(BuildContext context, _MenuAction action) async {
    final controller = context.read<ProjectDetailController>();
    final router = GoRouter.of(context);
    switch (action) {
      case _MenuAction.edit:
        final result = await showDialog<(String, String)>(
          context: context,
          builder: (_) => _EditProjectDialog(
            name: controller.project!.name,
            description: controller.project!.description ?? '',
          ),
        );
        if (result == null) return;
        final problem = await controller.updateProject(
          name: result.$1,
          description: result.$2,
        );
        if (problem != null && context.mounted) _show(context, problem);
      case _MenuAction.leave:
        if (!await _confirm(
          context,
          title: 'Leave project?',
          message: 'You will no longer see this project. Your unfinished '
              'tasks become unassigned.',
          action: 'Leave',
        )) {
          return;
        }
        final problem = await controller.leave();
        if (!context.mounted) return;
        if (problem != null) return _show(context, problem);
        router.go(AppRoutes.projects);
      case _MenuAction.delete:
        if (!context.mounted) return;
        if (!await _confirm(
          context,
          title: 'Delete project?',
          message: 'This deletes the project with all its tasks, proofs and '
              'chat messages for everyone. It cannot be undone.',
          action: 'Delete',
        )) {
          return;
        }
        final problem = await controller.deleteProject();
        if (!context.mounted) return;
        if (problem != null) return _show(context, problem);
        router.go(AppRoutes.projects);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ProjectDetailController>();
    final project = controller.project;
    return Scaffold(
      appBar: AppBar(
        title: Text(project?.name ?? 'Project'),
        actions: [
          if (project != null &&
              (controller.isLeader || controller.canLeave || controller.isOwner))
            PopupMenuButton<_MenuAction>(
              enabled: !controller.isBusy,
              onSelected: (action) => _onMenu(context, action),
              itemBuilder: (_) => [
                if (controller.isLeader)
                  const PopupMenuItem(
                    value: _MenuAction.edit,
                    child: Text('Edit name and description'),
                  ),
                if (controller.canLeave)
                  const PopupMenuItem(
                    value: _MenuAction.leave,
                    child: Text('Leave project'),
                  ),
                if (controller.isOwner)
                  const PopupMenuItem(
                    value: _MenuAction.delete,
                    child: Text('Delete project'),
                  ),
              ],
            ),
        ],
      ),
      floatingActionButton: controller.isLeader
          ? FloatingActionButton.extended(
              onPressed: () =>
                  _open(context, AppRoutes.newTask(controller.projectId)),
              icon: const Icon(Icons.add_task),
              label: const Text('New task'),
            )
          : null,
      body: _body(context, controller),
    );
  }

  Widget _body(BuildContext context, ProjectDetailController controller) {
    if (controller.isLoading && controller.project == null) {
      return const LoadingView();
    }
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    final project = controller.project;
    if (project == null) return const LoadingView();
    final id = controller.projectId;
    final theme = Theme.of(context);

    Widget shortcut(IconData icon, String label, String location) {
      return ActionChip(
        avatar: Icon(icon, size: 18),
        label: Text(label),
        onPressed: () => _open(context, location),
      );
    }

    return RefreshIndicator(
      onRefresh: controller.load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (project.description != null) ...[
                    Text(project.description!),
                    const SizedBox(height: 12),
                  ],
                  ProgressBar(progress: controller.progress),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      shortcut(Icons.group, 'Members (${controller.members.length})',
                          AppRoutes.members(id)),
                      shortcut(Icons.chat_bubble_outline, 'Group chat',
                          AppRoutes.chat(id)),
                      shortcut(Icons.map_outlined, 'Proof map',
                          AppRoutes.proofMap(id)),
                      if (controller.isLeader) ...[
                        shortcut(Icons.fact_check_outlined, 'Review proofs',
                            AppRoutes.reviewProofs(id)),
                        shortcut(Icons.auto_awesome, 'AI Task Distributor',
                            AppRoutes.aiDistributor(id)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text('Tasks', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (controller.tasks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          controller.isLeader
                              ? 'No tasks yet. Tap "New task" to add one.'
                              : 'No tasks yet.',
                        ),
                      ),
                    ),
                  for (final task in controller.tasks)
                    _TaskRow(
                      task: task,
                      assignee: controller.nameOf(task.assigneeId),
                      onTap: () => _open(context, AppRoutes.taskDetail(task.id)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.task,
    required this.assignee,
    required this.onTap,
  });

  final Task task;
  final String assignee;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        title: Text(task.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$assignee · ${task.priority.label} priority'),
            DeadlineBadge(task: task),
          ],
        ),
        trailing: StatusChip(status: task.status),
      ),
    );
  }
}

/// Edits the name and description. Returns (name, description), or null.
class _EditProjectDialog extends StatefulWidget {
  const _EditProjectDialog({required this.name, required this.description});

  final String name;
  final String description;

  @override
  State<_EditProjectDialog> createState() => _EditProjectDialogState();
}

class _EditProjectDialogState extends State<_EditProjectDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late final _description = TextEditingController(text: widget.description);

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit project'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Project name'),
              validator: Validators.projectName,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              decoration: const InputDecoration(labelText: 'Description'),
              validator: Validators.projectDescription,
              maxLines: 3,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, (_name.text, _description.text));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
