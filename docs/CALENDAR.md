# Locus Calendar

Locus Calendar turns the vault's time-related notes into one calm workspace
without copying data into a separate database. It is a note-first calendar:
not a Google Calendar replacement.

## Sources

The calendar aggregates four read-only sources into one timeline:

1. **Daily notes** under the configured daily-notes folder (`YYYY-MM-DD.md`).
2. **Open dated tasks** using the same syntax as reminders:
   - `- [ ] Task due:: 2027-01-15`
   - `- [ ] Task 📅 2027-01-15 14:30`
3. **Frontmatter date fields** on any note: `date`, `due`, `due_date`,
   `deadline`, `exam_date`, `teslim`, `start_date`, `end_date`, `sinav`,
   `sinav_tarihi`. Values may be `YYYY-MM-DD` or `YYYY-MM-DD HH:MM`.
4. **External `.ics` subscriptions** (read-only), cached locally.

Daily notes and dated tasks/frontmatter entries are always live from the vault.
Repository implementation:

- `lib/core/calendar/calendar_models.dart` — unified `CalendarEvent`,
  recurrence and date helpers.
- `lib/core/calendar/calendar_aggregator.dart` — source aggregation and range
  expansion.
- `lib/core/calendar/calendar_writer.dart` — safe Markdown rewrites for
  rescheduling/completing tasks and creating context notes.
- `lib/core/calendar/calendar_ics.dart` — dependency-free iCalendar parser and
  exporter (VEVENT, all-day/timed dates, simple RRULEs).
- `lib/core/calendar/calendar_store.dart` and `calendar_service.dart` — `.ics`
  subscription cache and conditional HTTP fetching.
- `lib/ui/calendar_view.dart` — full-screen Month / Week / Agenda view.

## Views

Open Calendar from the ribbon, command palette, mobile module strip, or by
tapping a day in the Home mini calendar.

- **Month:** six-week grid with source icons and drag-to-reschedule; desktop
  keeps a selected-day panel on the right, phones open it as a bottom sheet.
- **Week:** all-day row plus a 24-hour timeline (opens around 07:00) with
  draggable timed tasks.
- **Agenda:** chronological list from the selected day forward.

Each day panel lists its entries and always offers **Open daily note**.
Tapping an entry opens the matching note (and line for tasks) or an external
event dialog. Tasks have a complete button (`[ ]` → `[x]`).

## Quick add

- **Task:** appends `- [ ] Title 📅 YYYY-MM-DD` (or
  `due:: YYYY-MM-DD HH:MM` when a time is given) to that day's daily note,
  creating the daily note if needed.
- **Note:** creates a context note with `title`, `date`, optional `time` and
  `type` (`note`, `lecture`, `meeting`, `exam`) frontmatter.

## Rescheduling and edits

Dragging a task or frontmatter entry to another day rewrites only its date in
place:

- tasks keep their optional time suffix;
- frontmatter dates are updated through Obsidian-safe
  `NoteEditorOps.setFrontmatterProperty`;
- daily-note and external `.ics` events are read-only.

## External `.ics` subscriptions

Subscriptions are configured from the Calendar sources dialog. They are
stored under `<vault>/.locus/calendar/`:

- `subscriptions.json` — name, URL, enabled flag, ETag/Last-Modified and last
  error state (the URL is treated as a secret and never written into notes);
- `events/<id>.json` — parsed cache events;
- `exports/Locus-*.ics` — local calendar exports.

Fetching is conditional (`If-None-Match` / `If-Modified-Since`), sequential
and error-isolated; a failing subscription does not clear other feeds.
External events never generate Markdown files. Only **Create note** on an
external event dialog writes a normal note with date/time frontmatter.

### Supported ICS subset

`VCALENDAR` / `VEVENT`, `UID`, `SUMMARY`, `DESCRIPTION`, `LOCATION`,
`DTSTART`, `DTEND`, `VALUE=DATE` all-day events, UTC (`Z`) and local floating
datetimes, folded lines and escaped text. `RRULE` supports `DAILY`, `WEEKLY`,
`MONTHLY`, `YEARLY` with `INTERVAL`, `COUNT`, `UNTIL` and `BYDAY` for weekly
rules. Attendee/RSVP, alarms (`VALARM`) and timezone database resolution are
intentionally out of scope. Export skips daily-note markers and writes local
tasks/frontmatter entries as `VEVENT`s.

## Testing

- `test/calendar_test.dart` — aggregation, writers, ICS/HTTP cache, full-shell
  Month/Agenda/Week/phone flows, quick add, task completion, Home hand-off,
  drag reschedule.
- `test/calendar_golden_test.dart` + `test/goldens/calendar_*.png` — Calm Paper
  light/dark visual gate for desktop month, week and phone month.
