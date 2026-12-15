import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../utils/date_formatter.dart';

/// Shared file: changes need team approval.
///
/// A task's deadline as short text: "Due in 2 days", or "Overdue" in red.
/// Shows nothing for a task that's done.
class DeadlineBadge extends StatelessWidget {
  const DeadlineBadge({super.key, required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    if (task.status == TaskStatus.done) return const SizedBox.shrink();

    final color = task.isOverdue
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule, size: 16, color: color),
        const SizedBox(width: 4),
        Text(DateFormatter.dueLabel(task.dueDate), style: TextStyle(color: color)),
      ],
    );
  }
}
