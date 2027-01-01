import '../../vault/models.dart';
import '../../vault/note_editor_ops.dart';
import 'calendar_models.dart';

/// Safe Markdown edits for calendar-originated events (reschedule, complete,
/// quick-add). Every method returns the full updated note content so callers
/// can save through [WorkspaceController.saveNoteById].
class CalendarEventWriter {
  CalendarEventWriter._();

  static final RegExp _taskDatePattern = RegExp(
    r'((?:due::|📅)\s*)(\d{4})-(\d{2})-(\d{2})([ T](\d{2}):(\d{2}))?',
    caseSensitive: false,
  );

  static final RegExp _openTaskPattern = RegExp(r'^(\s*[-*+]\s+\[) (\]\s+.*)$');

  /// Moves a task or frontmatter-dated record to [newDate].
  /// Returns null for read-only/external events or if the source line vanished.
  static String? reschedule(
    NoteDocument note,
    CalendarEvent event,
    DateTime newDate,
  ) {
    final key = calendarDateKey(newDate);
    if (event.sourceType == CalendarSourceType.task) {
      final lineIndex = (event.lineNumber ?? 0) - 1;
      if (lineIndex < 0) return null;
      final lines = note.rawContent.split('\n');
      if (lineIndex >= lines.length) return null;
      final line = lines[lineIndex];
      if (!_taskDatePattern.hasMatch(line)) return null;
      final updated = line.replaceFirstMapped(_taskDatePattern, (match) {
        final prefix = match.group(1) ?? '';
        final timeSuffix = match.group(5) ?? '';
        return '$prefix$key$timeSuffix';
      });
      if (updated == line) return null;
      lines[lineIndex] = updated;
      return lines.join('\n');
    }
    if (event.sourceType == CalendarSourceType.frontmatter) {
      final property = event.propertyKey;
      if (property == null || property.trim().isEmpty) return null;
      final hasTime = !event.allDay;
      final value = hasTime ? '$key ${calendarTimeKey(event.start)}' : key;
      return NoteEditorOps.setFrontmatterProperty(
        rawContent: note.rawContent,
        key: property,
        value: value,
      );
    }
    return null;
  }

  /// Marks an open task reminder as completed (`[ ]` -> `[x]`).
  static String? completeTask(NoteDocument note, CalendarEvent event) {
    if (event.sourceType != CalendarSourceType.task) return null;
    final lineIndex = (event.lineNumber ?? 0) - 1;
    if (lineIndex < 0) return null;
    final lines = note.rawContent.split('\n');
    if (lineIndex >= lines.length) return null;
    final line = lines[lineIndex];
    if (!_openTaskPattern.hasMatch(line)) return null;
    lines[lineIndex] = line.replaceFirstMapped(
      _openTaskPattern,
      (match) => '${match.group(1)}x${match.group(2)}',
    );
    return lines.join('\n');
  }

  /// Appends a dated task line to a daily note (creating clean spacing).
  static String appendTaskLine(
    String rawContent, {
    required String title,
    required DateTime date,
    int? hour,
    int? minute,
  }) {
    final cleanTitle = title.trim().replaceAll(RegExp(r'\s+'), ' ');
    final key = calendarDateKey(date);
    final hasTime = hour != null && minute != null;
    final due = hasTime
        ? 'due:: $key ${_two(hour)}:${_two(minute)}'
        : '📅 $key';
    final line = '- [ ] $cleanTitle $due';
    final trimmed = rawContent.trimRight();
    return trimmed.isEmpty ? '$line\n' : '$trimmed\n$line\n';
  }

  /// Builds a context note with frontmatter date/time/type for the calendar.
  static String buildContextNote({
    required String title,
    required DateTime date,
    String type = 'note',
    int? hour,
    int? minute,
    String body = '',
  }) {
    final cleanTitle = title.trim().replaceAll(RegExp(r'\s+'), ' ');
    final buffer = StringBuffer()
      ..writeln('---')
      ..writeln('title: $cleanTitle')
      ..writeln('date: ${calendarDateKey(date)}');
    if (hour != null && minute != null) {
      buffer.writeln('time: ${_two(hour)}:${_two(minute)}');
    }
    buffer
      ..writeln('type: $type')
      ..writeln('---')
      ..writeln('# $cleanTitle')
      ..writeln();
    if (body.trim().isNotEmpty) {
      buffer
        ..writeln(body.trim())
        ..writeln();
    }
    return buffer.toString();
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}
