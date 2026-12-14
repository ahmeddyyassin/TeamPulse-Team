import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/services/supabase_service.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_view.dart';
import '../data/ai_distributor_repository.dart';
import '../state/ai_distributor_controller.dart';

/// Work area F (see ARCHITECTURE.md section 9).
///
/// AI Task Distributor (leaders only). Two jobs:
/// - Plan project: the AI turns the project's title and description into
///   tasks with a suggested member each; only kept tasks are created.
/// - Assign tasks: the AI suggests members for the unassigned tasks; only
///   accepted suggestions are assigned.
/// See ARCHITECTURE.md section 6.
class AiDistributorScreen extends StatelessWidget {
  const AiDistributorScreen({
    super.key,
    required this.projectId,
    this.repository,
  });

  final String projectId;

  /// Tests pass a fake; the app uses the real repository.
  final AiDistributorRepository? repository;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final supabase = context.read<SupabaseService>();
        return AiDistributorController(
          repository: repository ?? AiDistributorRepository(supabase.client),
          projectId: projectId,
          userId: supabase.currentUserId,
        )..load();
      },
      child: const _AiDistributorView(),
    );
  }
}

class _AiDistributorView extends StatefulWidget {
  const _AiDistributorView();

  @override
  State<_AiDistributorView> createState() => _AiDistributorViewState();
}

class _AiDistributorViewState extends State<_AiDistributorView> {
  /// true: plan the whole project; false: assign existing unassigned tasks.
  bool _planMode = true;

  void _showSummary(String summary) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(summary)));
  }

  Future<void> _assign() async {
    final summary =
        await context.read<AiDistributorController>().assignAccepted();
    _showSummary(summary);
  }

  Future<void> _create() async {
    final summary =
        await context.read<AiDistributorController>().createAccepted();
    _showSummary(summary);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AiDistributorController>();
    return Scaffold(
      appBar: AppBar(title: const Text('AI Task Distributor')),
      body: _body(context, controller),
    );
  }

  Widget _body(BuildContext context, AiDistributorController controller) {
    if (controller.isLoading) return const LoadingView();
    if (controller.error != null) {
      return ErrorView(message: controller.error!, onRetry: controller.load);
    }
    if (!controller.isLeader) {
      return const EmptyView(
        message: 'Only project leaders can use the AI Task Distributor.',
        icon: Icons.lock_outline,
      );
    }
    final busy = controller.isSuggesting ||
        controller.isAssigning ||
        controller.isPlanning ||
        controller.isCreating;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      label: Text('Plan project'),
                      icon: Icon(Icons.auto_awesome),
                    ),
                    ButtonSegment(
                      value: false,
                      label: Text('Assign tasks'),
                      icon: Icon(Icons.person_add_alt),
                    ),
                  ],
                  selected: {_planMode},
                  onSelectionChanged: busy
                      ? null
                      : (selection) =>
                          setState(() => _planMode = selection.first),
                ),
                const SizedBox(height: 16),
                if (_planMode)
                  ..._planSection(context, controller, busy)
                else
                  ..._assignSection(context, controller, busy),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Plan: the AI turns the project's title and description into tasks.
  List<Widget> _planSection(
    BuildContext context,
    AiDistributorController controller,
    bool busy,
  ) {
    final theme = Theme.of(context);
    return [
      const Text(
        "The AI reads the project's title and description, breaks the "
        'project into tasks, and suggests a member for each one based on '
        "everyone's workload. Nothing is created until you approve it. "
        "Members' names are never sent to the AI.",
      ),
      const SizedBox(height: 16),
      AppButton(
        label: controller.planned.isEmpty ? 'Plan the project' : 'Plan again',
        isLoading: controller.isPlanning,
        onPressed: busy ? null : controller.plan,
      ),
      if (controller.isPlanning) ...[
        const SizedBox(height: 8),
        const Text('This can take up to a minute.', textAlign: TextAlign.center),
      ],
      if (controller.planError != null) ...[
        const SizedBox(height: 12),
        Text(
          controller.planError!,
          style: TextStyle(color: theme.colorScheme.error),
        ),
        const Text('You can still add tasks by hand with "New task".'),
      ],
      if (controller.planMessage != null) ...[
        const SizedBox(height: 12),
        Text(controller.planMessage!),
      ],
      for (var i = 0; i < controller.planned.length; i++)
        _PlannedTaskCard(
          key: ValueKey('plan-$i-${controller.planned[i].title}'),
          index: i,
          controller: controller,
          enabled: !busy,
        ),
      if (controller.planned.isNotEmpty) ...[
        const SizedBox(height: 16),
        AppButton(
          label: 'Create ${controller.keptPlannedCount} tasks',
          isLoading: controller.isCreating,
          onPressed: busy || controller.keptPlannedCount == 0 ? null : _create,
        ),
      ],
    ];
  }

  /// Assign: the AI suggests members for the existing unassigned tasks.
  List<Widget> _assignSection(
    BuildContext context,
    AiDistributorController controller,
    bool busy,
  ) {
    final theme = Theme.of(context);
    return [
      const Text(
        'The AI suggests who should do each unassigned task, based '
        "on everyone's current workload and each task's priority "
        'and deadline. Nothing is assigned until you approve it. '
        "Members' names are never sent to the AI.",
      ),
      const SizedBox(height: 16),
      AppButton(
        label: controller.suggestions.isEmpty
            ? 'Suggest assignments'
            : 'Ask again',
        isLoading: controller.isSuggesting,
        onPressed: busy ? null : controller.suggest,
      ),
      if (controller.suggestError != null) ...[
        const SizedBox(height: 12),
        Text(
          controller.suggestError!,
          style: TextStyle(color: theme.colorScheme.error),
        ),
        const Text('You can still assign tasks by hand from each '
            "task's Edit screen."),
      ],
      if (controller.message != null) ...[
        const SizedBox(height: 12),
        Text(controller.message!),
      ],
      for (final suggestion in controller.suggestions)
        _SuggestionCard(
          key: ValueKey(suggestion.taskId),
          suggestion: suggestion,
          controller: controller,
          enabled: !busy,
        ),
      if (controller.suggestions.isNotEmpty) ...[
        const SizedBox(height: 16),
        AppButton(
          label: 'Assign ${controller.acceptedCount} accepted',
          isLoading: controller.isAssigning,
          onPressed: busy || controller.acceptedCount == 0 ? null : _assign,
        ),
      ],
    ];
  }
}

/// One task from the AI's plan: what it is, when it's due, who should do it.
class _PlannedTaskCard extends StatelessWidget {
  const _PlannedTaskCard({
    super.key,
    required this.index,
    required this.controller,
    required this.enabled,
  });

  final int index;
  final AiDistributorController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = controller.planned[index];
    final chosen = controller.planChoices[index];

    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(task.title, style: theme.textTheme.titleMedium),
            Text(
              '${task.priority.label} priority · due '
              '${DateFormatter.dateTime(task.dueDate())}',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (task.description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(task.description),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.auto_awesome,
                    size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Suggested: ${task.memberName}. ${task.reason}'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              key: ValueKey('plan-$index-$chosen'),
              initialValue: chosen,
              decoration: const InputDecoration(labelText: 'Assign to'),
              items: [
                const DropdownMenuItem(
                    value: null, child: Text("Skip: don't create")),
                for (final member in controller.members)
                  DropdownMenuItem(
                    value: member.userId,
                    child: Text(controller.nameOf(member.userId)),
                  ),
              ],
              onChanged: enabled
                  ? (value) => controller.choosePlanned(index, value)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    super.key,
    required this.suggestion,
    required this.controller,
    required this.enabled,
  });

  final AssignmentSuggestion suggestion;
  final AiDistributorController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chosen = controller.choices[suggestion.taskId];
    final skipped = chosen == null;

    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(suggestion.taskTitle, style: theme.textTheme.titleMedium),
            Text(
              '${suggestion.priority.label} priority · due '
              '${DateFormatter.dateTime(suggestion.dueDate)}',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.auto_awesome, size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Suggested: ${suggestion.memberName}. ${suggestion.reason}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              key: ValueKey('${suggestion.taskId}-$chosen'),
              initialValue: chosen,
              decoration: const InputDecoration(labelText: 'Assign to'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Skip this task')),
                for (final member in controller.members)
                  DropdownMenuItem(
                    value: member.userId,
                    child: Text(controller.nameOf(member.userId)),
                  ),
              ],
              onChanged: enabled
                  ? (value) => controller.choose(suggestion.taskId, value)
                  : null,
            ),
            if (skipped)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Skipped: this task stays unassigned.',
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
