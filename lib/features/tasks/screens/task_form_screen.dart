import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/models/task.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/text_helpers.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../data/task_repository.dart';
import '../state/task_form_controller.dart';

/// Work area C (see ARCHITECTURE.md section 9).
///
/// Create or edit a task (leaders): title, description, assignee, priority
/// and deadline.
/// - New task: opened with [projectId].
/// - Edit task: opened with [taskId].
class TaskFormScreen extends StatelessWidget {
  const TaskFormScreen({
    super.key,
    this.projectId,
    this.taskId,
    this.repository,
  });

  final String? projectId;
  final String? taskId;

  /// Tests pass a fake; the app uses the real repository.
  final TaskRepository? repository;

  bool get isEditing => taskId != null;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return TaskFormController(
          repository: repository ?? TaskRepository(supabase.client),
          notifications: context.read<NotificationService>(),
          userId: supabase.currentUserId,
          projectId: projectId,
          taskId: taskId,
        )..load();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(isEditing ? 'Edit task' : 'New task')),
        body: const _TaskFormBody(),
      ),
    );
  }
}

class _TaskFormBody extends StatelessWidget {
  const _TaskFormBody();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TaskFormController>();
    if (controller.isLoading) return const LoadingView();
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    if (!controller.isLeader) {
      return const EmptyView(
        message: 'Only project leaders can create or edit tasks.',
        icon: Icons.lock_outline,
      );
    }
    // Rebuilt with the loaded task's values once loading is done.
    return _TaskForm(key: ValueKey(controller.existing?.id));
  }
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({super.key});

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  late TaskPriority _priority;
  late DateTime _dueDate;
  String? _assigneeId;

  @override
  void initState() {
    super.initState();
    final existing = context.read<TaskFormController>().existing;
    _title = TextEditingController(text: existing?.title ?? '');
    _description = TextEditingController(text: existing?.description ?? '');
    _priority = existing?.priority ?? TaskPriority.medium;
    _assigneeId = existing?.assigneeId;
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _dueDate = existing?.dueDate.toLocal() ??
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 17);
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _dueDate.isBefore(now) ? now : _dueDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365 * 2)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dueDate),
    );
    if (time == null) return;
    setState(() {
      _dueDate =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final controller = context.read<TaskFormController>();
    final task = await controller.save(
      title: _title.text,
      description: _description.text,
      assigneeId: _assigneeId,
      priority: _priority,
      dueDate: _dueDate,
    );
    if (task == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(controller.isEditing ? 'Task saved.' : 'Task created.'),
    ));
    if (context.canPop()) {
      context.pop(true);
    } else {
      context.go(AppRoutes.taskDetail(task.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TaskFormController>();
    final colors = Theme.of(context).colorScheme;
    final deadlineProblem = TaskFormController.deadlineError(
      _dueDate,
      original: controller.existing?.dueDate,
    );

    // A former member can still be the assignee of a finished task.
    final assigneeKnown = _assigneeId == null ||
        controller.members.any((m) => m.userId == _assigneeId);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  controller: _title,
                  label: 'Title',
                  validator: Validators.taskTitle,
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: _description,
                  label: 'Description (optional)',
                  validator: Validators.taskDescription,
                  maxLines: 4,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  initialValue: assigneeKnown ? _assigneeId : null,
                  decoration: const InputDecoration(labelText: 'Assigned to'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Unassigned')),
                    for (final member in controller.members)
                      DropdownMenuItem(
                        value: member.userId,
                        child: Text(displayName(
                          userId: member.userId,
                          profile: member.profile,
                        )),
                      ),
                  ],
                  onChanged: (value) => setState(() => _assigneeId = value),
                ),
                const SizedBox(height: 16),
                Text('Priority', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<TaskPriority>(
                  segments: [
                    for (final priority in TaskPriority.values)
                      ButtonSegment(value: priority, label: Text(priority.label)),
                  ],
                  selected: {_priority},
                  onSelectionChanged: (selection) =>
                      setState(() => _priority = selection.first),
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: const Text('Deadline'),
                  subtitle: Text(
                    deadlineProblem ?? DateFormatter.dateTime(_dueDate),
                    style: deadlineProblem == null
                        ? null
                        : TextStyle(color: colors.error),
                  ),
                  trailing: TextButton(
                    onPressed: _pickDeadline,
                    child: const Text('Change'),
                  ),
                ),
                if (controller.saveError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    controller.saveError!,
                    style: TextStyle(color: colors.error),
                  ),
                ],
                const SizedBox(height: 24),
                AppButton(
                  label: controller.isEditing ? 'Save task' : 'Create task',
                  isLoading: controller.isSaving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
