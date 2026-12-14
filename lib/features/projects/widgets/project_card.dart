import 'package:material_ui/material_ui.dart';

import '../data/project_repository.dart';
import 'progress_bar.dart';

/// Work area B (see ARCHITECTURE.md section 9).
///
/// One project in the list: name, description and progress.
class ProjectCard extends StatelessWidget {
  const ProjectCard({super.key, required this.summary, required this.onTap});

  final ProjectSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final project = summary.project;
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(project.name, style: theme.textTheme.titleMedium),
              if (project.description != null) ...[
                const SizedBox(height: 4),
                Text(
                  project.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 12),
              ProgressBar(progress: summary.progress),
            ],
          ),
        ),
      ),
    );
  }
}
