import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/media_service.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/markdown_parser.dart';
import '../vault/models.dart';

/// Google Keep-style fast card board backed by plain Markdown files (default
/// `Inbox/` folder) with color labels, pinning, inline checklist toggling,
/// and instant text/checklist/photo capture.
class QuickNotesBoardView extends StatefulWidget {
  const QuickNotesBoardView({
    required this.controller,
    required this.onOpenNote,
    this.folder = 'Inbox',
    this.showVoiceCapture = true,
    this.showCameraCapture = true,
    super.key,
  });

  final WorkspaceController controller;
  final ValueChanged<String> onOpenNote;
  final String folder;
  final bool showVoiceCapture;
  final bool showCameraCapture;

  @override
  State<QuickNotesBoardView> createState() => _QuickNotesBoardViewState();
}

class _QuickNotesBoardViewState extends State<QuickNotesBoardView> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  bool _composerExpanded = false;
  bool _showAllVault = false;
  bool _composerPinned = false;
  String _composerColor = 'default';
  String _query = '';

  static const Map<String, Color> _cardColors = <String, Color>{
    'default': Colors.transparent,
    'amber': Color(0x28F59E0B),
    'teal': Color(0x2814B8A6),
    'rose': Color(0x28F43F5E),
    'indigo': Color(0x286366F1),
    'sage': Color(0x2822C55E),
  };

  static const List<String> _colorKeys = <String>[
    'default',
    'amber',
    'teal',
    'rose',
    'indigo',
    'sage',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  List<NoteDocument> _filteredNotes() {
    final notes = widget.controller.snapshot.notes;
    final folderLower = widget.folder.toLowerCase();
    final q = _query.trim().toLowerCase();

    final inboxNotes = notes.where((n) {
      if (_showAllVault) return true;
      final f = n.folder.toLowerCase();
      return f == folderLower || f.startsWith('$folderLower/');
    }).toList();

    // If Inbox is empty and user hasn't toggled filter, show all notes so the
    // board is immediately useful on existing vaults.
    final source = (!_showAllVault && inboxNotes.isEmpty) ? notes : inboxNotes;

    final filtered = q.isEmpty
        ? List<NoteDocument>.from(source)
        : source.where((n) {
            return n.title.toLowerCase().contains(q) ||
                n.body.toLowerCase().contains(q) ||
                n.tags.any((t) => t.toLowerCase().contains(q));
          }).toList();

    filtered.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return filtered;
  }

  bool _isPinned(NoteDocument note) {
    final raw = note.frontmatter['pinned'];
    if (raw is bool) return raw;
    if (raw is String) return raw.trim().toLowerCase() == 'true';
    return false;
  }

  String _cardColorKey(NoteDocument note) {
    final raw = note.frontmatter['color']?.toString().trim().toLowerCase();
    if (raw != null && _cardColors.containsKey(raw)) return raw;
    return 'default';
  }

  Future<void> _createQuickNote({
    String? titleOverride,
    String? bodyOverride,
  }) async {
    final rawTitle = (titleOverride ?? _titleController.text).trim();
    final rawBody = (bodyOverride ?? _bodyController.text).trim();
    if (rawTitle.isEmpty && rawBody.isEmpty) {
      setState(() => _composerExpanded = false);
      return;
    }

    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final fallbackTitle =
        'Quick ${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final title = rawTitle.isEmpty ? fallbackTitle : rawTitle;

    final fmLines = <String>[];
    if (_composerPinned) fmLines.add('pinned: true');
    if (_composerColor != 'default') fmLines.add('color: $_composerColor');
    final fmBlock = fmLines.isEmpty ? '' : '---\n${fmLines.join('\n')}\n---\n';
    final content = '$fmBlock$rawBody\n';

    await widget.controller.createNote(
      title: title,
      folder: widget.folder,
      initialBody: content,
    );

    if (!mounted) return;
    _titleController.clear();
    _bodyController.clear();
    setState(() {
      _composerExpanded = false;
      _composerPinned = false;
      _composerColor = 'default';
    });
  }

  Future<void> _createChecklistNote() async {
    setState(() {
      _composerExpanded = true;
      if (_bodyController.text.trim().isEmpty) {
        _bodyController.text = '- [ ] ';
      }
    });
  }

  Future<void> _createPhotoNote() async {
    if (widget.controller.snapshot.isSample) return;
    const imageGroup = XTypeGroup(
      label: 'Images',
      extensions: <String>['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'],
    );
    final file = await openFile(acceptedTypeGroups: const [imageGroup]);
    if (file == null || file.path.isEmpty || !mounted) return;
    final rel = await widget.controller.importAttachmentFile(file.path);
    if (rel == null || !mounted) return;
    await _createQuickNote(bodyOverride: '![[$rel]]');
  }

  Future<void> _toggleVoiceNote() async {
    if (widget.controller.snapshot.isSample) return;
    final root = widget.controller.snapshot.rootPath;
    if (MediaService.instance.isRecording) {
      final rel = await MediaService.instance.stopVoiceRecording(root);
      if (rel != null && mounted) {
        await _createQuickNote(bodyOverride: '![[$rel]]');
      }
    } else {
      await MediaService.instance.startVoiceRecording(root);
    }
  }

  Future<void> _captureCameraCard() async {
    if (widget.controller.snapshot.isSample) return;
    final path = await MediaService.instance.captureCameraPhoto();
    if (path == null || path.isEmpty || !mounted) return;
    final rel = await widget.controller.importAttachmentFile(path);
    if (rel == null || !mounted) return;
    await _createQuickNote(bodyOverride: '![[$rel]]');
  }

  Future<void> _updateNoteFrontmatter(
    NoteDocument note,
    Map<String, String?> updates,
  ) async {
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final lines = <String>[];
    final seen = <String>{};

    if (fm.isNotEmpty) {
      final rawLines = fm.split('\n');
      for (final line in rawLines) {
        final trimmed = line.trim();
        if (trimmed == '---' || trimmed.isEmpty) continue;
        final colonIdx = line.indexOf(':');
        if (colonIdx > 0) {
          final key = line.substring(0, colonIdx).trim();
          if (updates.containsKey(key)) {
            seen.add(key);
            final nextVal = updates[key];
            if (nextVal != null && nextVal.isNotEmpty) {
              lines.add('$key: $nextVal');
            }
            continue;
          }
        }
        lines.add(line);
      }
    }
    for (final entry in updates.entries) {
      if (!seen.contains(entry.key) &&
          entry.value != null &&
          entry.value!.isNotEmpty) {
        lines.add('${entry.key}: ${entry.value}');
      }
    }

    final nextDoc = lines.isEmpty
        ? body
        : '---\n${lines.join('\n')}\n---\n$body';
    await widget.controller.saveNoteById(
      note.id,
      nextDoc,
      exitEditMode: false,
    );
  }

  Future<void> _toggleTaskLine(NoteDocument note, int bodyLineIndex) async {
    final (fm, body) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final lines = body.split('\n');
    if (bodyLineIndex < 0 || bodyLineIndex >= lines.length) return;
    final line = lines[bodyLineIndex];
    if (line.contains('- [ ] ')) {
      lines[bodyLineIndex] = line.replaceFirst('- [ ] ', '- [x] ');
    } else if (line.contains('- [x] ')) {
      lines[bodyLineIndex] = line.replaceFirst('- [x] ', '- [ ] ');
    } else if (line.contains('- [X] ')) {
      lines[bodyLineIndex] = line.replaceFirst('- [X] ', '- [ ] ');
    } else {
      return;
    }
    await widget.controller.saveNoteById(
      note.id,
      '$fm${lines.join('\n')}',
      exitEditMode: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final notes = _filteredNotes();
        final pinned = notes.where(_isPinned).toList();
        final others = notes.where((n) => !_isPinned(n)).toList();

        return Container(
          color: AppTokens.canvas,
          child: Column(
            children: [
              // Top search + filter bar
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTokens.space4,
                  AppTokens.space3,
                  AppTokens.space4,
                  AppTokens.space2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _query = v),
                        style: AppTheme.ui(size: AppTokens.textMeta),
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: Icon(
                            LucideIcons.search,
                            size: 15,
                            color: AppTokens.inkMuted,
                          ),
                          hintText: l10n.quickNotesTitle,
                          filled: true,
                          fillColor: AppTokens.surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusFull,
                            ),
                            borderSide: BorderSide(color: AppTokens.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusFull,
                            ),
                            borderSide: BorderSide(color: AppTokens.border),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTokens.space2),
                    FilterChip(
                      label: Text(
                        _showAllVault ? l10n.filesTitle : widget.folder,
                        style: AppTheme.ui(size: AppTokens.textKicker),
                      ),
                      selected: _showAllVault,
                      onSelected: (v) => setState(() => _showAllVault = v),
                    ),
                  ],
                ),
              ),

              // Card grid
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final cols = w < 420
                        ? 1
                        : w < 760
                        ? 2
                        : w < 1120
                        ? 3
                        : 4;
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.space4,
                        AppTokens.space2,
                        AppTokens.space4,
                        AppTokens.space6,
                      ),
                      children: [
                        if (pinned.isNotEmpty) ...[
                          _sectionHeader(l10n.quickNotesPinned),
                          const SizedBox(height: AppTokens.space2),
                          _buildMasonryGrid(pinned, cols),
                          const SizedBox(height: AppTokens.space4),
                        ],
                        if (pinned.isNotEmpty && others.isNotEmpty) ...[
                          _sectionHeader(l10n.quickNotesOthers),
                          const SizedBox(height: AppTokens.space2),
                        ],
                        if (others.isNotEmpty) _buildMasonryGrid(others, cols),
                        if (notes.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Center(
                              child: Text(
                                l10n.quickNotesPlaceholder,
                                style: AppTheme.ui(
                                  size: AppTokens.textBody,
                                  color: AppTokens.inkMuted,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),

              // Bottom Google Keep-style Quick Capture Bar
              _buildComposerBar(l10n),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionHeader(String title) {
    return Text(
      title.toUpperCase(),
      style: AppTheme.ui(
        size: 11,
        weight: FontWeight.w700,
        color: AppTokens.inkMuted,
      ),
    );
  }

  Widget _buildMasonryGrid(List<NoteDocument> items, int cols) {
    final buckets = List<List<NoteDocument>>.generate(
      cols,
      (_) => <NoteDocument>[],
    );
    for (var i = 0; i < items.length; i++) {
      buckets[i % cols].add(items[i]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var c = 0; c < cols; c++) ...[
          if (c > 0) const SizedBox(width: AppTokens.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final note in buckets[c]) ...[
                  _buildNoteCard(note),
                  const SizedBox(height: AppTokens.space3),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNoteCard(NoteDocument note) {
    final pinned = _isPinned(note);
    final colorKey = _cardColorKey(note);
    final tint = _cardColors[colorKey] ?? Colors.transparent;
    final (_, rawBody) = MarkdownNoteParser.splitFrontmatter(note.rawContent);
    final bodyLines = rawBody.split('\n');

    final previewWidgets = <Widget>[];
    var shownLines = 0;
    for (var i = 0; i < bodyLines.length && shownLines < 6; i++) {
      final line = bodyLines[i];
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final isUnchecked = trimmed.startsWith('- [ ] ');
      final isChecked =
          trimmed.startsWith('- [x] ') || trimmed.startsWith('- [X] ');
      if (isUnchecked || isChecked) {
        final text = trimmed.substring(6).trim();
        previewWidgets.add(
          InkWell(
            onTap: () => unawaited(_toggleTaskLine(note, i)),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    isChecked ? LucideIcons.squareCheck : LucideIcons.square,
                    size: 14,
                    color: isChecked
                        ? AppTokens.accentPrimary
                        : AppTokens.inkMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: isChecked
                            ? AppTokens.inkMuted
                            : AppTokens.inkSecondary,
                      ).copyWith(
                        decoration: isChecked
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      } else {
        previewWidgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Text(
              trimmed,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkSecondary,
              ),
            ),
          ),
        );
      }
      shownLines++;
    }

    return Material(
      color: AppTokens.surface,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      child: InkWell(
        onTap: () => widget.onOpenNote(note.relativePath),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(AppTokens.space3),
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(
              color: pinned ? AppTokens.accentPrimary : AppTokens.border,
              width: pinned ? 1.2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(
                        size: AppTokens.textBody,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      final nextIdx =
                          (_colorKeys.indexOf(colorKey) + 1) %
                          _colorKeys.length;
                      final nextColor = _colorKeys[nextIdx];
                      unawaited(
                        _updateNoteFrontmatter(note, <String, String?>{
                          'color': nextColor == 'default' ? null : nextColor,
                        }),
                      );
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        LucideIcons.palette,
                        size: 13,
                        color: AppTokens.inkMuted,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => unawaited(
                      _updateNoteFrontmatter(note, <String, String?>{
                        'pinned': pinned ? null : 'true',
                      }),
                    ),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        pinned ? LucideIcons.pinOff : LucideIcons.pin,
                        size: 13,
                        color: pinned
                            ? AppTokens.accentPrimary
                            : AppTokens.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
              if (previewWidgets.isNotEmpty) ...[
                const SizedBox(height: AppTokens.space2),
                ...previewWidgets,
              ],
              if (note.tags.isNotEmpty) ...[
                const SizedBox(height: AppTokens.space2),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final tag in note.tags.take(3))
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.elevated,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusFull,
                          ),
                        ),
                        child: Text(
                          '#$tag',
                          style: AppTheme.mono(
                            size: 10.5,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposerBar(AppLocalizations l10n) {
    return Container(
      decoration: BoxDecoration(
        color: AppTokens.surface,
        border: Border(top: BorderSide(color: AppTokens.border, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space4,
        vertical: AppTokens.space2,
      ),
      child: _composerExpanded
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _titleController,
                  style: AppTheme.ui(
                    size: AppTokens.textBody,
                    weight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: l10n.newNoteDialogTitle,
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
                TextField(
                  controller: _bodyController,
                  autofocus: true,
                  maxLines: 5,
                  minLines: 2,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: InputDecoration(
                    hintText: l10n.quickNotesPlaceholder,
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
                const SizedBox(height: AppTokens.space2),
                Row(
                  children: [
                    for (final key in _colorKeys)
                      GestureDetector(
                        onTap: () => setState(() => _composerColor = key),
                        child: Container(
                          width: 20,
                          height: 20,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: key == 'default'
                                ? AppTokens.canvas
                                : _cardColors[key]!.withValues(alpha: 0.75),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _composerColor == key
                                  ? AppTokens.accentPrimary
                                  : AppTokens.border,
                              width: _composerColor == key ? 2 : 1,
                            ),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: l10n.quickNotesPinned,
                      iconSize: 16,
                      onPressed: () =>
                          setState(() => _composerPinned = !_composerPinned),
                      icon: Icon(
                        _composerPinned ? LucideIcons.pinOff : LucideIcons.pin,
                        color: _composerPinned
                            ? AppTokens.accentPrimary
                            : AppTokens.inkMuted,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () =>
                          setState(() => _composerExpanded = false),
                      child: Text(l10n.cancel),
                    ),
                    const SizedBox(width: AppTokens.space1),
                    FilledButton(
                      onPressed: () => unawaited(_createQuickNote()),
                      child: Text(l10n.save),
                    ),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _composerExpanded = true),
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2,
                        vertical: AppTokens.space2,
                      ),
                      child: Text(
                        l10n.quickNotesPlaceholder,
                        style: AppTheme.ui(
                          size: AppTokens.textBody,
                          color: AppTokens.inkMuted,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.quickNotesChecklist,
                  iconSize: 19,
                  onPressed: _createChecklistNote,
                  icon: const Icon(LucideIcons.listChecks),
                ),
                if (!widget.controller.snapshot.isSample) ...[
                  if (widget.showVoiceCapture)
                    ListenableBuilder(
                      listenable: MediaService.instance,
                      builder: (context, _) {
                        final rec = MediaService.instance.isRecording;
                        return IconButton(
                          tooltip: rec
                              ? l10n.mediaStopRecording
                              : l10n.mediaRecordVoice,
                          iconSize: 19,
                          onPressed: () => unawaited(_toggleVoiceNote()),
                          icon: Icon(
                            rec ? LucideIcons.square : LucideIcons.mic,
                            color: rec ? AppTokens.signalRec : null,
                          ),
                        );
                      },
                    ),
                  if (widget.showCameraCapture)
                    IconButton(
                      tooltip: l10n.mediaCapturePhoto,
                      iconSize: 19,
                      onPressed: () => unawaited(_captureCameraCard()),
                      icon: const Icon(LucideIcons.camera),
                    ),
                  IconButton(
                    tooltip: l10n.quickNotesPhoto,
                    iconSize: 19,
                    onPressed: () => unawaited(_createPhotoNote()),
                    icon: const Icon(LucideIcons.imagePlus),
                  ),
                ],
              ],
            ),
    );
  }
}
