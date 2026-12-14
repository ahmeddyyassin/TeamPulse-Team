/// Shared file: changes need team approval.
///
/// Matches the `project_progress` view (DATABASE_DESIGN.md 7).
/// Read-only: the database calculates it from the project's tasks.
class ProjectProgress {
  const ProjectProgress({
    required this.projectId,
    required this.totalTasks,
    required this.doneTasks,
    required this.overdueTasks,
    this.nextDueDate,
    required this.percentDone,
  });

  final String projectId;
  final int totalTasks;
  final int doneTasks;
  final int overdueTasks;
  final DateTime? nextDueDate; // null when every task is done
  final int percentDone; // 0–100

  factory ProjectProgress.fromJson(Map<String, dynamic> json) {
    final nextDueDate = json['next_due_date'] as String?;
    return ProjectProgress(
      projectId: json['project_id'] as String,
      totalTasks: (json['total_tasks'] as num).toInt(),
      doneTasks: (json['done_tasks'] as num).toInt(),
      overdueTasks: (json['overdue_tasks'] as num).toInt(),
      nextDueDate: nextDueDate == null ? null : DateTime.parse(nextDueDate),
      percentDone: (json['percent_done'] as num).toInt(),
    );
  }
}
