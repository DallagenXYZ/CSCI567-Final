class CompletionHistoryEntry {
  const CompletionHistoryEntry({
    required this.id,
    required this.reminderId,
    required this.reminderTitle,
    required this.completedAt,
    required this.scheduledAt,
  });

  final String id;
  final String reminderId;
  final String reminderTitle;
  final DateTime completedAt;
  final DateTime scheduledAt;
}
