/// Date/time helpers for OpenDur.
/// Named AppDateUtils to avoid conflict with Flutter's own DateUtils.
abstract final class AppDateUtils {
  /// "Today", "Yesterday", or "N days ago"
  static String relativeDay(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    final diff = today.difference(d).inDays;

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 0) return 'In ${(-diff)} days';
    return '$diff days ago';
  }

  /// "Due in 4 days", "Due today", "Overdue by 2 days"
  static String dueLabel(DateTime dueDate) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final diff = d.difference(today).inDays;

    if (diff < 0) return 'Overdue by ${(-diff)} day${(-diff) == 1 ? '' : 's'}';
    if (diff == 0) return 'Due today';
    if (diff == 1) return 'Due tomorrow';
    return 'Due in $diff days';
  }

  /// "4 days" / "84 days" / "Matured"
  static String maturityLabel(DateTime? maturityDate) {
    if (maturityDate == null) return '—';
    final days = maturityDate.difference(DateTime.now()).inDays;
    if (days <= 0) return 'Matured';
    if (days == 1) return '1 day';
    return '$days days';
  }

  /// "Jan 2025", "15 Mar 2025"
  static String shortDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  /// "15 Mar"
  static String dayMonth(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }

  /// Greeting based on time of day
  static String greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  /// Month name: "May 2025"
  static String monthYear(DateTime date) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }
}
