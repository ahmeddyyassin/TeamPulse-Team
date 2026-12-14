import 'package:material_ui/material_ui.dart';

import '../../../core/models/project_progress.dart';
import '../../../core/utils/date_formatter.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// A project's progress: a bar with the percentage done, and the task
/// counts underneath.
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.progress});

  /// Null when the figures couldn't be read; shows 0%.
  final ProjectProgress? progress;

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    final colors = Theme.of(context).colorScheme;
    final percent = progress?.percentDone ?? 0;
    final total = progress?.totalTasks ?? 0;

    final details = <String>[
      total == 0 ? 'No tasks yet' : '${progress!.doneTasks} of $total tasks done',
      if ((progress?.overdueTasks ?? 0) > 0) '${progress!.overdueTasks} overdue',
      if (progress?.nextDueDate != null)
        'Next deadline ${DateFormatter.date(progress!.nextDueDate!)}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: percent / 100,
                  minHeight: 8,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('$percent%'),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          details.join(' · '),
          style: TextStyle(
            color: (progress?.overdueTasks ?? 0) > 0
                ? colors.error
                : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
