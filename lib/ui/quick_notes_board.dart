import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/media_service.dart';
import '../l10n/app_localizations.dart';
import '../state/workspace_controller.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../vault/markdown_parser.dart';
import '../vault/models.dart';
import '../vault/note_editor_ops.dart';
import 'locus_ui.dart';
import 'responsive_utils.dart';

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

    final source = notes.where((n) {
      if (_showAllVault) return true;
      final f = n.folder.toLowerCase();
      return f == folderLower || f.startsWith('$folderLower/');
    }).toList();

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
    if (raw != null && _colorKeys.contains(raw)) return raw;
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
      openDrawer: false,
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
    var nextDoc = note.rawContent;
    for (final entry in updates.entries) {
      final val = entry.value;
      if (val == null || val.isEmpty) {
        nextDoc = NoteEditorOps.removeFrontmatterProperty(
          rawContent: nextDoc,
          key: entry.key,
        );
      } else {
        nextDoc = NoteEditorOps.setFrontmatterProperty(
          rawContent: nextDoc,
          key: entry.key,
          value: val,
        );
      }
    }
    await widget.controller.saveNoteById(
      note.id,
      nextDoc,
      exitEditMode: false,
    );
  }

  Future<void>? _activeToggle;

  Future<void> _toggleTaskLine(NoteDocument note, int bodyLineIndex) {
    Future<void> run() async {
      final latest = widget.controller.snapshot.notes
          .where((n) => n.id == note.id)
          .firstOrNull;
      final raw = latest?.rawContent ?? note.rawContent;
      final (fm, body) = MarkdownNoteParser.splitFrontmatter(raw);
      final lines = body.split('\n');
      if (bodyLineIndex < 0 || bodyLineIndex >= lines.length) return;
      final line = lines[bodyLineIndex];
      final match = RegExp(r'^(\s*[-*+]\s+\[)([ xX])(\]\s+.*)$').firstMatch(
        line,
      );
      if (match == null) return;
      final nextMark = match.group(2) == ' ' ? 'x' : ' ';
      lines[bodyLineIndex] = '${match.group(1)}$nextMark${match.group(3)}';
      await widget.controller.saveNoteById(
        note.id,
        '$fm${lines.join('\n')}',
        exitEditMode: false,
      );
    }

    final prev = _activeToggle;
    final next = prev == null ? run() : prev.then((_) => run());
    _activeToggle = next.whenComplete(() {
      if (identical(_activeToggle, next)) _activeToggle = null;
    });
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final touch = isTouchLayout(context);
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
              // Unified top search + filter bar
              Container(
                height: touch
                    ? AppTokens.mobileTopBarHeight
                    : AppTokens.topBarHeight,
                padding: EdgeInsets.symmetric(
                  horizontal: touch ? AppTokens.space3 : AppTokens.space4,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.surface,
                  border: Border(
                    bottom: BorderSide(
                      color: AppTokens.borderSubtle,
                      width: 0.75,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: touch ? 36 : 30,
                        child: TextField(
                          controller: _searchController,
                          onChanged: (v) => setState(() => _query = v),
                          style: AppTheme.ui(size: AppTokens.textMeta),
                          decoration: InputDecoration(
                            isDense: true,
                            prefixIcon: Icon(
                              LucideIcons.search,
                              size: AppTokens.iconXs,
                              color: AppTokens.inkMuted,
                            ),
                            hintText: l10n.quickNotesTitle,
                            filled: true,
                            fillColor: AppTokens.canvas,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space3,
                              vertical: 6,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                              borderSide: BorderSide(
                                color: AppTokens.borderSubtle,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppTokens.radiusSm,
                              ),
                              borderSide: BorderSide(
                                color: AppTokens.borderSubtle,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTokens.space2),
                    LocusPillChip(
                      label: _showAllVault ? l10n.filesTitle : widget.folder,
                      selected: _showAllVault,
                      onTap: () =>
                          setState(() => _showAllVault = !_showAllVault),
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
                        AppTokens.space4,
                        AppTokens.space4,
                        AppTokens.space4,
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
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    !_showAllVault && _query.trim().isEmpty
                                        ? l10n.quickNotesEmptyInbox
                                        : l10n.quickNotesPlaceholder,
                                    textAlign: TextAlign.center,
                                    style: AppTheme.ui(
                                      size: AppTokens.textBody,
                                      color: AppTokens.inkMuted,
                                    ),
                                  ),
                                  if (!_showAllVault &&
                                      widget
                                          .controller
                                          .snapshot
                                          .notes
                                          .isNotEmpty) ...[
                                    const SizedBox(height: AppTokens.space3),
                                    OutlinedButton(
                                      onPressed: () =>
                                          setState(() => _showAllVault = true),
                                      child: Text(l10n.quickNotesAllVault),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),

              // Bottom Google Keep-style Quick Capture Bar
              SafeArea(top: false, child: _buildComposerBar(l10n)),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionHeader(String title) {
    return Text(
      title,
      style: AppTheme.ui(
        size: AppTokens.textMeta,
        weight: FontWeight.w600,
        color: AppTokens.inkSecondary,
      ),
    );
  }

  Widget _buildMasonryGrid(List<NoteDocument> items, int cols) {
    final buckets = List<List<NoteDocument>>.generate(
      cols,
      (_) => <NoteDocument>[],
    );
    final heights = List<double>.filled(cols, 0);
    for (final item in items) {
      var shortest = 0;
      for (var c = 1; c < cols; c++) {
        if (heights[c] < heights[shortest]) shortest = c;
      }
      buckets[shortest].add(item);
      final lineEstimate = item.body.split('\n').take(6).length;
      heights[shortest] += 64.0 + lineEstimate * 20.0;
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
    final tint = AppTokens.cardTint(colorKey);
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
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            hoverColor: AppTokens.hoverBg,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    isChecked ? LucideIcons.squareCheck : LucideIcons.square,
                    size: AppTokens.iconXs,
                    color: isChecked
                        ? AppTokens.accentPrimary
                        : AppTokens.inkMuted,
                  ),
                  const SizedBox(width: AppTokens.space2),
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
                height: 1.4,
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
        hoverColor: AppTokens.hoverBg,
        child: Container(
          padding: const EdgeInsets.all(AppTokens.space4),
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(
              color: pinned
                  ? AppTokens.accentPrimary.withValues(alpha: 0.65)
                  : AppTokens.borderSubtle,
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
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    hoverColor: AppTokens.hoverBg,
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        LucideIcons.palette,
                        size: AppTokens.iconXs,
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
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    hoverColor: AppTokens.hoverBg,
                    child: Padding(
                      padding: const EdgeInsets.all(AppTokens.space1),
                      child: Icon(
                        pinned ? LucideIcons.pinOff : LucideIcons.pin,
                        size: AppTokens.iconXs,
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
                  spacing: AppTokens.space1,
                  runSpacing: AppTokens.space1,
                  children: [
                    for (final tag in note.tags.take(3))
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2,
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
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space4,
        AppTokens.space2,
        AppTokens.space4,
        AppTokens.space3,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: AppTokens.borderSubtle),
          boxShadow: AppTheme.floatingShadow(),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        child: _composerExpanded
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CallbackShortcuts(
                    bindings: <ShortcutActivator, VoidCallback>{
                      const SingleActivator(
                        LogicalKeyboardKey.enter,
                        control: true,
                      ): () => unawaited(_createQuickNote()),
                      const SingleActivator(
                        LogicalKeyboardKey.enter,
                        meta: true,
                      ): () => unawaited(_createQuickNote()),
                    },
                    child: Column(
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
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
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
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                      ],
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
                                  : AppTokens.cardTint(key).withValues(
                                      alpha: 0.75,
                                    ),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _composerColor == key
                                    ? AppTokens.accentPrimary
                                    : AppTokens.borderSubtle,
                                width: _composerColor == key ? 2 : 1,
                              ),
                            ),
                          ),
                        ),
                      LocusIconButton(
                        tooltip: l10n.quickNotesPinned,
                        icon: _composerPinned
                            ? LucideIcons.pinOff
                            : LucideIcons.pin,
                        active: _composerPinned,
                        onPressed: () =>
                            setState(() => _composerPinned = !_composerPinned),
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
                      hoverColor: AppTokens.hoverBg,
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
                  LocusIconButton(
                    tooltip: l10n.quickNotesChecklist,
                    icon: LucideIcons.listChecks,
                    onPressed: _createChecklistNote,
                  ),
                  if (!widget.controller.snapshot.isSample) ...[
                    if (widget.showVoiceCapture)
                      ListenableBuilder(
                        listenable: MediaService.instance,
                        builder: (context, _) {
                          final rec = MediaService.instance.isRecording;
                          return LocusIconButton(
                            tooltip: rec
                                ? l10n.mediaStopRecording
                                : l10n.mediaRecordVoice,
                            icon: rec ? LucideIcons.square : LucideIcons.mic,
                            destructive: rec,
                            onPressed: () => unawaited(_toggleVoiceNote()),
                          );
                        },
                      ),
                    if (widget.showCameraCapture)
                      LocusIconButton(
                        tooltip: l10n.mediaCapturePhoto,
                        icon: LucideIcons.camera,
                        onPressed: () => unawaited(_captureCameraCard()),
                      ),
                    LocusIconButton(
                      tooltip: l10n.quickNotesPhoto,
                      icon: LucideIcons.imagePlus,
                      onPressed: () => unawaited(_createPhotoNote()),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
