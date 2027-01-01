import '../vault/models.dart';

/// A dated open task parsed from a Markdown note.
class TaskReminder {
  const TaskReminder({
    required this.id,
    required this.noteId,
    required this.noteRelativePath,
    required this.noteTitle,
    required this.text,
    required this.dueAt,
    required this.lineNumber,
    this.hasExplicitTime = false,
  });

  final String id;
  final String noteId;
  final String noteRelativePath;
  final String noteTitle;
  final String text;
  final DateTime dueAt;
  final int lineNumber;
  final bool hasExplicitTime;

  bool isOverdue(DateTime now) => dueAt.isBefore(now);
  bool isDueToday(DateTime now) =>
      dueAt.year == now.year &&
      dueAt.month == now.month &&
      dueAt.day == now.day;

  String get dueLabel {
    String two(int v) => v.toString().padLeft(2, '0');
    final date = '${dueAt.year}-${two(dueAt.month)}-${two(dueAt.day)}';
    if (dueAt.hour == 9 && dueAt.minute == 0) return date;
    return '$date ${two(dueAt.hour)}:${two(dueAt.minute)}';
  }
}

class TaskReminderParser {
  TaskReminderParser._();

  static final RegExp _taskPattern = RegExp(r'^\s*[-*+]\s+\[ \]\s+(.*)$');
  static final RegExp _duePattern = RegExp(
    r'(?:due::|📅)\s*(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?',
    caseSensitive: false,
  );

  static Iterable<TaskReminder> parseNote(NoteDocument note) sync* {
    final lines = note.body.split('\n');
    var inFence = false;
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;
      final taskMatch = _taskPattern.firstMatch(lines[i]);
      if (taskMatch == null) continue;
      final rawText = taskMatch.group(1) ?? '';
      final dueMatch = _duePattern.firstMatch(rawText);
      if (dueMatch == null) continue;
      final year = int.tryParse(dueMatch.group(1) ?? '');
      final month = int.tryParse(dueMatch.group(2) ?? '');
      final day = int.tryParse(dueMatch.group(3) ?? '');
      if (year == null || month == null || day == null) continue;
      final hour = int.tryParse(dueMatch.group(4) ?? '') ?? 9;
      final minute = int.tryParse(dueMatch.group(5) ?? '') ?? 0;
      if (month < 1 || month > 12 || day < 1 || day > 31) continue;
      final dueAt = DateTime(year, month, day, hour, minute);
      if (dueAt.month != month || dueAt.day != day) continue;
      final cleanText = rawText
          .replaceAll(dueMatch.group(0) ?? '', '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final text = cleanText.isEmpty ? rawText.trim() : cleanText;
      yield TaskReminder(
        id: '${note.id}|${i + 1}|${dueAt.toIso8601String()}|$text',
        noteId: note.id,
        noteRelativePath: note.relativePath,
        noteTitle: note.title,
        text: text,
        dueAt: dueAt,
        lineNumber: i + 1,
        hasExplicitTime: dueMatch.group(4) != null,
      );
    }
  }

  static List<TaskReminder> parseAll(List<NoteDocument> notes) {
    final result = <TaskReminder>[];
    for (final note in notes) {
      result.addAll(parseNote(note));
    }
    result.sort((a, b) {
      final byDue = a.dueAt.compareTo(b.dueAt);
      if (byDue != 0) return byDue;
      return a.noteTitle.compareTo(b.noteTitle);
    });
    return result;
  }

  static List<TaskReminder> dueNow(
    List<NoteDocument> notes, {
    required DateTime now,
    required Set<String> alreadyNotified,
  }) {
    return parseAll(notes)
        .where(
          (reminder) =>
              !reminder.dueAt.isAfter(now) &&
              !alreadyNotified.contains(reminder.id),
        )
        .toList(growable: false);
  }

  static List<TaskReminder> upcoming(
    List<NoteDocument> notes, {
    required DateTime now,
    int days = 30,
  }) {
    final limit = now.add(Duration(days: days));
    return parseAll(notes)
        .where((reminder) => !reminder.dueAt.isAfter(limit))
        .toList(growable: false);
  }
}
