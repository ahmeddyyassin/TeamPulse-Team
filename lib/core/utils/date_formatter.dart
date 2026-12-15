import 'package:intl/intl.dart';

/// Shared file: changes need team approval.
///
/// Formats dates for display. The database stores times in UTC; these
/// helpers always show them in the phone's local time.
class DateFormatter {
  DateFormatter._(); // only static helpers

  /// "3 Dec 2026, 14:00"
  static String dateTime(DateTime value) {
    return DateFormat('d MMM y, HH:mm').format(value.toLocal());
  }

  /// "3 Dec 2026"
  static String date(DateTime value) {
    return DateFormat('d MMM y').format(value.toLocal());
  }

  /// "14:00", for chat messages.
  static String time(DateTime value) {
    return DateFormat('HH:mm').format(value.toLocal());
  }

  /// A short deadline label: "Overdue", "Due in 45 min", "Due in 5 h" or
  /// "Due in 3 days". [now] can be passed in tests; it defaults to now.
  static String dueLabel(DateTime dueDate, {DateTime? now}) {
    final left = dueDate.difference(now ?? DateTime.now());
    if (left.isNegative) return 'Overdue';
    if (left.inHours < 1) return 'Due in ${left.inMinutes} min';
    if (left.inDays < 1) return 'Due in ${left.inHours} h';
    if (left.inDays == 1) return 'Due in 1 day';
    return 'Due in ${left.inDays} days';
  }
}
