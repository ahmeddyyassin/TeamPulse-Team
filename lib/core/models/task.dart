import '../utils/text_helpers.dart';

/// Shared file: changes need team approval.
///
/// Matches the `tasks` table (DATABASE_DESIGN.md 6.4).
///
/// `status` is never written by the app. It only changes through the
/// workflow functions: `start_task`, `submit_proof`, `withdraw_proof`,
/// `review_proof` and `reopen_task`.
class Task {
  const Task({
    required this.id,
    required this.projectId,
    required this.title,
    this.description,
    this.assigneeId,
    required this.status,
    required this.priority,
    required this.dueDate,
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String projectId;
  final String title;
  final String? description;
  final String? assigneeId; // null = not assigned
  final TaskStatus status;
  final TaskPriority priority;
  final DateTime dueDate; // every task has a deadline
  final String? createdBy; // null if that account was deleted
  final DateTime createdAt;
  final DateTime updatedAt;

  /// The deadline has passed and the task isn't done.
  bool get isOverdue =>
      status != TaskStatus.done && dueDate.isBefore(DateTime.now());

  factory Task.fromJson(Map<String, dynamic> json) {
    return Task(
      id: json['id'] as String,
      projectId: json['project_id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      assigneeId: json['assignee_id'] as String?,
      status: TaskStatus.fromDb(json['status'] as String),
      priority: TaskPriority.fromDb(json['priority'] as String),
      dueDate: DateTime.parse(json['due_date'] as String),
      createdBy: json['created_by'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  /// Data for creating a task (owner and leaders).
  /// The deadline must be in the future. New tasks always start as "To do".
  static Map<String, dynamic> insertJson({
    required String projectId,
    required String title,
    String? description,
    String? assigneeId,
    TaskPriority priority = TaskPriority.medium,
    required DateTime dueDate,
  }) {
    return {
      'project_id': projectId,
      ...updateJson(
        title: title,
        description: description,
        assigneeId: assigneeId,
        priority: priority,
        dueDate: dueDate,
      ),
    };
  }

  /// Data for editing a task (owner and leaders).
  /// Values that didn't change are accepted by the database, so the edit
  /// form can always send every field.
  static Map<String, dynamic> updateJson({
    required String title,
    String? description,
    String? assigneeId,
    required TaskPriority priority,
    required DateTime dueDate,
  }) {
    return {
      'title': title.trim(),
      'description': emptyToNull(description),
      'assignee_id': assigneeId,
      'priority': priority.dbValue,
      'due_date': dueDate.toUtc().toIso8601String(),
    };
  }
}

/// The `task_status` enum.
enum TaskStatus {
  todo('todo', 'To do'),
  inProgress('in_progress', 'In progress'),
  submitted('submitted', 'Submitted'),
  done('done', 'Done');

  const TaskStatus(this.dbValue, this.label);

  /// The value stored in the database.
  final String dbValue;

  /// The text shown in the app.
  final String label;

  static TaskStatus fromDb(String value) {
    return values.firstWhere(
      (status) => status.dbValue == value,
      orElse: () => throw ArgumentError('Unknown task status: $value'),
    );
  }
}

/// The `task_priority` enum.
enum TaskPriority {
  low('low', 'Low'),
  medium('medium', 'Medium'),
  high('high', 'High');

  const TaskPriority(this.dbValue, this.label);

  /// The value stored in the database.
  final String dbValue;

  /// The text shown in the app.
  final String label;

  static TaskPriority fromDb(String value) {
    return values.firstWhere(
      (priority) => priority.dbValue == value,
      orElse: () => throw ArgumentError('Unknown task priority: $value'),
    );
  }
}
