import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/deadline_badge.dart';
import '../../../core/widgets/status_chip.dart';
import '../data/task_repository.dart';

/// Work area C (see ARCHITECTURE.md section 9).
///
/// One task in "My tasks": title, project, priority, deadline and status.
class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.item, required this.onTap});

  final TaskWithProject item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final task = item.task;
    return Card(
      child: ListTile(
        onTap: onTap,
        title: Text(task.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${item.projectName} · ${task.priority.label} priority'),
            DeadlineBadge(task: task),
          ],
        ),
        trailing: StatusChip(status: task.status),
      ),
    );
  }
}
