import 'package:flutter/foundation.dart';

/// Local user feedback stored in SQLite `accuracy_flags` when a user taps
/// "Wrong ingredient?" on the Results Dashboard. Helps improve future models.
@immutable
class AccuracyFlag {
  const AccuracyFlag({
    this.id,
    this.scanId,
    required this.ingredientName,
    required this.reportedIssue,
    this.note = '',
    required this.timestamp,
  });

  final int? id;
  final int? scanId;
  final String ingredientName;
  final String reportedIssue;
  final String note;
  final DateTime timestamp;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'scan_id': scanId,
        'ingredient_name': ingredientName,
        'reported_issue': reportedIssue,
        'note': note,
        'timestamp': timestamp.millisecondsSinceEpoch,
      };
}
