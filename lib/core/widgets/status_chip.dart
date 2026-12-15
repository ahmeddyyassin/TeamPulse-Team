import 'package:material_ui/material_ui.dart';

import '../models/task.dart';

/// Shared file: changes need team approval.
///
/// A small coloured label with a task's status: "To do", "In progress",
/// "Submitted" or "Done". The colours come from the theme, so they work in
/// light and dark mode.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final TaskStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = switch (status) {
      TaskStatus.todo => colors.surfaceContainerHighest,
      TaskStatus.inProgress => colors.secondaryContainer,
      TaskStatus.submitted => colors.tertiaryContainer,
      TaskStatus.done => colors.primaryContainer,
    };
    return Chip(
      label: Text(status.label),
      backgroundColor: background,
      visualDensity: VisualDensity.compact,
    );
  }
}
