import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/models/proof_of_work.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/deadline_badge.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../../../core/widgets/status_chip.dart';
import '../data/task_repository.dart';
import '../state/task_detail_controller.dart';

/// Work area C (see ARCHITECTURE.md section 9).
///
/// One task: details, status, proof history and the workflow buttons:
/// start (assignee), submit or withdraw proof (assignee), review proofs and
/// reopen (leaders), edit and delete (leaders).
class TaskDetailScreen extends StatelessWidget {
  const TaskDetailScreen({super.key, required this.taskId, this.repository});

  final String taskId;

  /// Tests pass a fake; the app uses the real repository.
  final TaskRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return TaskDetailController(
          repository: repository ?? TaskRepository(supabase.client),
          notifications: context.read<NotificationService>(),
          taskId: taskId,
          userId: supabase.currentUserId,
        )..load();
      },
      child: const _TaskDetailView(),
    );
  }
}

class _TaskDetailView extends StatelessWidget {
  const _TaskDetailView();

  void _show(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Opens another screen (proof, review, edit), then reloads the task.
  Future<void> _open(BuildContext context, String location) async {
    final controller = context.read<TaskDetailController>();
    await context.push(location);
    controller.load();
  }

  Future<void> _act(
    BuildContext context,
    Future<String?> Function() action,
    String doneText,
  ) async {
    final problem = await action();
    if (context.mounted) _show(context, problem ?? doneText);
  }

  Future<void> _delete(BuildContext context) async {
    final controller = context.read<TaskDetailController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task?'),
        content: const Text('The task and its proofs are deleted for '
            'everyone. This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final problem = await controller.delete();
    if (!context.mounted) return;
    if (problem != null) return _show(context, problem);
    _show(context, 'Task deleted.');
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.myTasks);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TaskDetailController>();
    final task = controller.task;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Task'),
        actions: [
          if (task != null && controller.isLeader) ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: controller.isBusy
                  ? null
                  : () => _open(context, AppRoutes.editTask(task.id)),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: controller.isBusy ? null : () => _delete(context),
            ),
          ],
        ],
      ),
      body: _body(context, controller),
    );
  }

  Widget _body(BuildContext context, TaskDetailController controller) {
    if (controller.isLoading && controller.task == null) {
      return const LoadingView();
    }
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    final task = controller.task;
    if (task == null) return const LoadingView();
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: controller.load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(task.title, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusChip(status: task.status),
                      DeadlineBadge(task: task),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _info(Icons.folder_outlined, 'Project', controller.projectName),
                  _info(Icons.person_outline, 'Assigned to',
                      controller.nameOf(task.assigneeId)),
                  _info(Icons.flag_outlined, 'Priority', task.priority.label),
                  _info(Icons.event, 'Deadline',
                      DateFormatter.dateTime(task.dueDate)),
                  if (task.description != null) ...[
                    const SizedBox(height: 8),
                    Text(task.description!),
                  ],
                  const SizedBox(height: 20),
                  ..._actions(context, controller),
                  const SizedBox(height: 24),
                  Text('Proof history', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  if (controller.proofs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('No proof submitted yet.'),
                    ),
                  for (final proof in controller.proofs)
                    _ProofRow(
                      proof: proof,
                      submitter: controller.nameOf(proof.userId),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _info(IconData icon, String label, String value) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
      trailing: Text(value),
    );
  }

  List<Widget> _actions(BuildContext context, TaskDetailController c) {
    final id = c.taskId;
    final busy = c.isBusy;
    final buttons = <Widget>[
      if (c.canStart)
        AppButton(
          label: 'Start task',
          isLoading: busy,
          onPressed: () => _act(context, c.start, 'Task started.'),
        ),
      if (c.canSubmitProof)
        AppButton(
          label: 'Submit proof',
          onPressed: busy ? null : () => _open(context, AppRoutes.submitProof(id)),
        ),
      if (c.canViewOwnProof)
        OutlinedButton(
          onPressed: busy ? null : () => _open(context, AppRoutes.submitProof(id)),
          child: const Text('View or withdraw your proof'),
        ),
      if (c.canReview)
        AppButton(
          label: 'Review proof',
          onPressed: busy
              ? null
              : () => _open(context, AppRoutes.reviewProofs(c.task!.projectId)),
        ),
      if (c.canReopen)
        OutlinedButton(
          onPressed: busy
              ? null
              : () => _act(context, c.reopen, 'Task reopened.'),
          child: const Text('Reopen task'),
        ),
    ];
    return [
      for (final button in buttons)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: button),
    ];
  }
}

class _ProofRow extends StatelessWidget {
  const _ProofRow({required this.proof, required this.submitter});

  final ProofOfWork proof;
  final String submitter;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (icon, color) = switch (proof.status) {
      ProofStatus.pending => (Icons.hourglass_top, colors.tertiary),
      ProofStatus.approved => (Icons.check_circle, colors.primary),
      ProofStatus.rejected => (Icons.cancel, colors.error),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text('${proof.status.label} · $submitter'),
      subtitle: Text([
        DateFormatter.dateTime(proof.createdAt),
        if (proof.reviewNote != null) 'Review: ${proof.reviewNote}',
      ].join('\n')),
    );
  }
}
