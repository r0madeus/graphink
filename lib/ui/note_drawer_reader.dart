part of 'note_drawer.dart';

extension _NoteDrawerReader on NoteDrawerState {
  Widget _buildReader(GraphNode node, WorkspaceController controller) {
    final l10n = AppLocalizations.of(context)!;
    final outgoing = controller.graph.outgoing[node.id] ?? const <GraphEdge>[];
    final incoming = controller.graph.incoming[node.id] ?? const <GraphEdge>[];
    final totalConnections = outgoing.length + incoming.length;

    final showConnections =
        _connectionsExpanded ?? controller.snapshot.isSample;

    final horizontalPad = _paperHorizontalPadding(context);
    final isFullTab = !widget.isBottomSheet && widget.width == double.infinity;
    final isPhone = widget.hideChromeHeader;
    final showTitleBlock =
        isFullTab && !(isPhone && _documentBodyStartsWithH1(node.note));
    return ListView(
      controller: _readerScrollController,
      cacheExtent: 600,
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        isPhone ? AppTokens.space2 : AppTokens.space1,
        horizontalPad,
        isPhone ? 112 : AppTokens.space6,
      ),
      children: [
        // Obsidian-style inline title: only when the document does not already
        // start with its own H1 (avoids duplicate titles).
        if (showTitleBlock)
          Padding(
            key: const ValueKey('note-reader-title'),
            padding: EdgeInsets.only(
              top: isPhone ? AppTokens.space2 : AppTokens.space3,
              bottom: isPhone ? AppTokens.space3 : AppTokens.space2,
            ),
            child: _buildDocumentTitleBlock(
              node,
              controller,
              showTags: !isPhone,
            ),
          ),
        // Obsidian-style structured properties at the top of the note; hidden
        // on phones where they crowd the page (still available in the right
        // sidebar Properties panel).
        if (!node.isGhost && !isPhone)
          NotePropertiesPanel(controller: controller, node: node),
        // 1. Note body FIRST — calm, readable, immediate.
        if (node.isGhost)
          _buildGhostCard(node, controller, l10n)
        else
          _buildMarkdownContent(node, controller, l10n),

        // Tap the empty tail space below a note to jump straight into editing.
        if (!node.isGhost && node.note != null)
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => _enterEditMode(node),
            child: const SizedBox(height: 16),
          ),

        // 2. Quiet collapsible Connections & Local Graph footer.
        Container(
          padding: const EdgeInsets.only(top: AppTokens.space2),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: AppTokens.borderSubtle, width: 1),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _updateState(
                    () => _connectionsExpanded = !showConnections,
                  ),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  hoverColor: AppTokens.hoverBg,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space1,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          showConnections
                              ? LucideIcons.chevronDown
                              : LucideIcons.chevronRight,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkMuted,
                        ),
                        const SizedBox(width: AppTokens.space1 + 2),
                        Expanded(
                          child: Text(
                            l10n.connectionsTitle(totalConnections),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.ui(
                              size: AppTokens.textMeta,
                              weight: FontWeight.w600,
                              color: AppTokens.inkSecondary,
                              tabular: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              if (!node.isGhost)
                InkWell(
                  onTap: () => _updateState(() {
                    _isAddingRelation = !_isAddingRelation;
                    if (_isAddingRelation) _connectionsExpanded = true;
                  }),
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  hoverColor: AppTokens.hoverBg,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space2,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isAddingRelation ? LucideIcons.x : LucideIcons.plus,
                          size: AppTokens.iconXs,
                          color: AppTokens.inkSecondary,
                        ),
                        const SizedBox(width: AppTokens.space1),
                        Text(
                          _isAddingRelation ? l10n.close : l10n.addLink,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            weight: FontWeight.w500,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (showConnections) ...[
          const SizedBox(height: AppTokens.space2),
          if (_isAddingRelation && !node.isGhost) ...[
            _buildQuickRelationForm(node, l10n),
            const SizedBox(height: AppTokens.space3),
          ],
          if (!node.isGhost && totalConnections > 0) ...[
            LocalMiniGraph(controller: controller, focusNodeId: node.id),
            const SizedBox(height: AppTokens.space3),
          ],
          if (totalConnections == 0)
            Text(
              l10n.noConnectionsYet,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                color: AppTokens.inkMuted,
              ),
            )
          else
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppTokens.surface,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(color: AppTokens.borderSubtle, width: 1),
              ),
              child: Column(
                children: [
                  for (final edge in outgoing)
                    _RelationRow(
                      directionIcon: LucideIcons.arrowUpRight,
                      relationLabel: controller.isEdgeLabelHidden(edge.id)
                          ? '[ ??? ]'
                          : (edge.rawType != null
                                ? localizedRelationLabel(l10n, edge.rawType!)
                                : edge.displayLabel),
                      targetLabel: controller.isNodeLabelHidden(edge.targetId)
                          ? '••••••'
                          : (controller.graph.nodes[edge.targetId]?.label ??
                                edge.targetId),
                      qualificationNote: controller.isEdgeLabelHidden(edge.id)
                          ? null
                          : edge.note,
                      isSignal: edge.category.isSignal,
                      onTap: () => controller.selectNode(edge.targetId),
                      onRetype: (newType) =>
                          controller.retypeRelation(edge, newType),
                      onRemove: () => controller.removeRelation(edge),
                    ),
                  for (final edge in incoming)
                    _RelationRow(
                      directionIcon: LucideIcons.arrowDownLeft,
                      relationLabel: controller.isEdgeLabelHidden(edge.id)
                          ? '[ ??? ]'
                          : (edge.rawType != null
                                ? localizedRelationLabel(l10n, edge.rawType!)
                                : edge.inverseDisplayLabel),
                      targetLabel: controller.isNodeLabelHidden(edge.sourceId)
                          ? '••••••'
                          : (controller.graph.nodes[edge.sourceId]?.label ??
                                edge.sourceId),
                      qualificationNote: controller.isEdgeLabelHidden(edge.id)
                          ? null
                          : edge.note,
                      isSignal: edge.category.isSignal,
                      onTap: () => controller.selectNode(edge.sourceId),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildQuickRelationForm(GraphNode node, AppLocalizations l10n) {
    final targetSuggestions = _matchingConcepts(
      _relationTargetController.text,
      limit: 5,
    );

    return Container(
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppTokens.space1,
            runSpacing: AppTokens.space1,
            children: NoteDrawerState._presetRelationTypes
                .map((preset) {
                  final selected =
                      _relationTypeController.text.trim() == preset;
                  return InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () {
                      _updateState(() => _relationTypeController.text = preset);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space2 + 2,
                        vertical: AppTokens.space1 + 1,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTokens.activeBg
                            : AppTokens.elevated.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      ),
                      child: Text(
                        localizedRelationLabel(l10n, preset),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected
                              ? AppTokens.accentPrimary
                              : AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: AppTokens.space2),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _relationTargetController,
                  style: AppTheme.ui(size: AppTokens.textMeta),
                  decoration: InputDecoration(hintText: l10n.targetNoteHint),
                  onSubmitted: (_) => _submitQuickRelation(node),
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              OutlinedButton(
                onPressed: () => _submitQuickRelation(node),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space2,
                    vertical: AppTokens.space2,
                  ),
                  minimumSize: const Size(36, 34),
                ),
                child: const Icon(LucideIcons.check, size: AppTokens.iconXs),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space2),
          TextField(
            controller: _relationNoteController,
            style: AppTheme.ui(size: AppTokens.textKicker),
            decoration: InputDecoration(hintText: l10n.optionalConditionHint),
            onSubmitted: (_) => _submitQuickRelation(node),
          ),
          if (targetSuggestions.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space1,
              runSpacing: AppTokens.space1,
              children: targetSuggestions
                  .map(
                    (candidate) => InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      hoverColor: AppTokens.hoverBg,
                      onTap: () {
                        _relationTargetController.text = candidate.label;
                        _submitQuickRelation(node);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space2 + 2,
                          vertical: AppTokens.space1 + 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppTokens.elevated.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusSm,
                          ),
                        ),
                        child: Text(
                          candidate.label,
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkSecondary,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGhostCard(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
      padding: const EdgeInsets.all(AppTokens.space4),
      decoration: BoxDecoration(
        color: AppTokens.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.borderSubtle, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.missingNoteBanner,
            style: AppTheme.ui(
              size: AppTokens.textMeta,
              color: AppTokens.inkSecondary,
              height: 1.45,
            ),
          ),
          if (!controller.snapshot.isSample) ...[
            const SizedBox(height: AppTokens.space3),
            FilledButton.icon(
              onPressed: () => controller.createNoteForGhost(node.id),
              icon: const Icon(LucideIcons.filePlus, size: AppTokens.iconXs),
              label: Text(l10n.createNoteButton),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMarkdownContent(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
  ) {
    final body = node.note?.body ?? '';
    if (body.trim().isEmpty) {
      return Text(
        l10n.emptyNoteBody,
        style: AppTheme.ui(
          size: AppTokens.textMeta,
          color: AppTokens.inkMuted,
          height: 1.5,
        ),
      );
    }
    final parsedFootnotes = _extractFootnotes(body);
    final blocks = _buildFoldableSections(
      node,
      controller,
      l10n,
      parsedFootnotes.body,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...blocks,
        if (parsedFootnotes.footnotes.isNotEmpty)
          _FootnotesSection(footnotes: parsedFootnotes.footnotes),
        if (controller.inlineBacklinks)
          _InlineBacklinksSection(node: node, controller: controller, l10n: l10n),
      ],
    );
  }

  ({String body, List<({String id, String text})> footnotes}) _extractFootnotes(
    String rawBody,
  ) {
    final defRe = RegExp(r'^\[\^([^\]]+)\]:\s*(.+)$');
    final inlineRe = RegExp(r'\[\^([^\]]+)\]');
    final footnotes = <({String id, String text})>[];
    final kept = <String>[];
    var inFence = false;
    for (final line in rawBody.split('\n')) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        kept.add(line);
        continue;
      }
      if (!inFence) {
        final m = defRe.firstMatch(line);
        if (m != null) {
          footnotes.add((id: m.group(1)!.trim(), text: m.group(2)!.trim()));
          continue;
        }
        // Replace inline [^id] references with clean superscript-style markers.
        kept.add(
          line.replaceAllMapped(inlineRe, (match) => ' `[${match.group(1)}]` '),
        );
      } else {
        kept.add(line);
      }
    }
    return (body: kept.join('\n'), footnotes: footnotes);
  }

  /// Splits top-level Markdown by headings outside fenced code blocks so each
  /// heading can fold/unfold its section, matching Obsidian's reader behavior.
  List<Widget> _buildFoldableSections(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
    String body,
  ) {
    final lines = body.split('\n');
    final headingRe = RegExp(r'^(#{1,6})\s+(.+?)\s*#*$');
    final widgets = <Widget>[];
    final buffer = <String>[];
    var bufferStartLine = 0;
    var inFence = false;
    int? hiddenAtOrBelow;

    void flushBuffer() {
      if (buffer.isEmpty) return;
      final chunk = buffer.join('\n');
      final startLine = bufferStartLine;
      buffer.clear();
      if (chunk.trim().isEmpty) return;
      widgets.addAll(
        _buildReadingBlocks(
          node,
          controller,
          l10n,
          chunk,
          depth: 0,
          lineOffset: startLine,
        ),
      );
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('```') || trimmed.startsWith('~~~')) {
        inFence = !inFence;
        if (hiddenAtOrBelow == null) {
          if (buffer.isEmpty) bufferStartLine = i;
          buffer.add(line);
        }
        continue;
      }
      if (!inFence) {
        final match = headingRe.firstMatch(line);
        if (match != null) {
          final level = match.group(1)!.length;
          final title = match.group(2)!.trim();
          if (hiddenAtOrBelow != null && level <= hiddenAtOrBelow) {
            hiddenAtOrBelow = null;
          }
          if (hiddenAtOrBelow != null) {
            continue;
          }
          flushBuffer();
          final foldKey = '${node.id}:$i:$level';
          final folded = _foldedHeadings.contains(foldKey);
          widgets.add(
            _buildFoldableHeading(
              title: title,
              level: level,
              folded: folded,
              reducedMotion: controller.reducedMotion,
              onToggle: () => _updateState(() {
                if (folded) {
                  _foldedHeadings.remove(foldKey);
                } else {
                  _foldedHeadings.add(foldKey);
                }
              }),
            ),
          );
          if (folded) {
            hiddenAtOrBelow = level;
          }
          continue;
        }
      }
      if (hiddenAtOrBelow == null) {
        if (buffer.isEmpty) bufferStartLine = i;
        buffer.add(line);
      }
    }
    flushBuffer();
    return widgets;
  }

  Widget _buildFoldableHeading({
    required String title,
    required int level,
    required bool folded,
    required bool reducedMotion,
    required VoidCallback onToggle,
  }) {
    final isPhone = widget.hideChromeHeader;
    final fontSize = switch (level) {
      1 => isPhone ? 26.0 : 22.0,
      2 => isPhone ? 20.0 : 18.0,
      3 => isPhone ? 17.0 : 15.5,
      _ => 15.0,
    };
    final topPad = switch (level) {
      1 => isPhone ? 12.0 : 18.0,
      2 => isPhone ? 18.0 : 14.0,
      _ => isPhone ? 12.0 : 10.0,
    };
    return Padding(
      padding: EdgeInsets.only(top: topPad, bottom: 4),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        hoverColor: AppTokens.hoverBg,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (!isPhone) ...[
                AnimatedRotation(
                  turns: folded ? -0.25 : 0.0,
                  duration: AppTokens.duration(
                    AppTokens.motionMicro,
                    reducedMotion: reducedMotion,
                  ),
                  curve: AppTokens.curveStandard,
                  child: Icon(
                    LucideIcons.chevronDown,
                    size: AppTokens.iconXs,
                    color: AppTokens.inkMuted,
                  ),
                ),
                const SizedBox(width: AppTokens.space1 + 2),
              ],
              Expanded(
                child: Text(
                  title,
                  style: AppTheme.heading(
                    size: fontSize,
                    color: AppTokens.inkPrimary,
                  ),
                ),
              ),
              if (folded)
                Text(
                  '···',
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    color: AppTokens.inkMuted,
                    tabular: true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildReadingBlocks(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
    String body, {
    required int depth,
    int lineOffset = 0,
  }) {
    final lines = body.split('\n');
    final widgets = <Widget>[];
    final buffer = <String>[];
    var inFence = false;

    void flush() {
      if (buffer.isEmpty) return;
      final chunk = buffer.join('\n');
      buffer.clear();
      if (chunk.trim().isEmpty) return;
      widgets.add(
        _buildPreparedMarkdownBody(
          node,
          controller,
          l10n,
          _prepareMarkdownForReading(chunk, controller.snapshot.rootPath),
        ),
      );
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trimLeft();
      if (!inFence && trimmed.startsWith(r'$$')) {
        flush();
        final afterOpen = trimmed.substring(2).trim();
        if (afterOpen.endsWith(r'$$') && afterOpen.length >= 2) {
          final expr = afterOpen.substring(0, afterOpen.length - 2).trim();
          widgets.add(_MathBlockCard(expression: expr));
          i += 1;
          continue;
        }
        final mathLines = <String>[if (afterOpen.isNotEmpty) afterOpen];
        i += 1;
        while (i < lines.length && !lines[i].trim().endsWith(r'$$')) {
          mathLines.add(lines[i]);
          i += 1;
        }
        if (i < lines.length) {
          final closing = lines[i].trim();
          final beforeClose = closing.substring(0, closing.length - 2).trim();
          if (beforeClose.isNotEmpty) mathLines.add(beforeClose);
          i += 1;
        }
        widgets.add(_MathBlockCard(expression: mathLines.join('\n').trim()));
        continue;
      }
      if (!inFence &&
          (trimmed.startsWith('```') || trimmed.startsWith('~~~'))) {
        flush();
        final fence = trimmed.startsWith('```') ? '```' : '~~~';
        final language = trimmed.substring(3).trim();
        final codeLines = <String>[];
        i += 1;
        while (i < lines.length && !lines[i].trimLeft().startsWith(fence)) {
          codeLines.add(lines[i]);
          i += 1;
        }
        if (i < lines.length) i += 1;
        if (language.toLowerCase() == 'mermaid') {
          widgets.add(
            MermaidDiagramCard(
              source: codeLines.join('\n'),
              l10n: l10n,
              onExport: _exportMermaidBytes,
              onExportToSketch: _exportMermaidToSketch,
            ),
          );
        } else if (language.toLowerCase() == 'query') {
          widgets.add(
            _ReadingQueryEmbed(
              controller: controller,
              query: codeLines.join('\n').trim(),
              l10n: l10n,
              onOpen: (path) =>
                  controller.openNoteByPath(path, openDrawer: true),
            ),
          );
        } else if (language.isNotEmpty &&
            controller.hasPluginCodeBlock(language)) {
          widgets.add(
            _ReadingPluginCodeBlock(
              controller: controller,
              language: language,
              code: codeLines.join('\n'),
              notePath: controller.selectedNode?.note?.relativePath ?? '',
              copyLabel: l10n.copyCode,
            ),
          );
        } else {
          widgets.add(
            _ReadingCodeBlock(
              code: codeLines.join('\n'),
              language: language,
              copyLabel: l10n.copyCode,
            ),
          );
        }
        continue;
      }
      if (!inFence) {
        final calloutMatch = RegExp(
          r'^>\s*\[!([A-Za-z0-9_-]+)\]([+-]?)\s*(.*)$',
        ).firstMatch(trimmed);
        if (calloutMatch != null) {
          flush();
          final type = calloutMatch.group(1)!.toLowerCase();
          final titleRaw = calloutMatch.group(3)!.trim();
          final foldKey = '${node.id}:${lineOffset + i}:$type';
          final foldMarker = calloutMatch.group(2) ?? '';
          final collapsed =
              _foldedCallouts[foldKey] ?? (foldMarker == '-');
          final calloutLines = <String>[];
          i += 1;
          while (i < lines.length && lines[i].trimLeft().startsWith('>')) {
            final quoted = lines[i].trimLeft().substring(1);
            calloutLines.add(
              quoted.startsWith(' ') ? quoted.substring(1) : quoted,
            );
            i += 1;
          }
          final calloutBody = calloutLines.join('\n');
          widgets.add(
            _ReadingCallout(
              type: type,
              foldable: foldMarker.isNotEmpty,
              collapsed: collapsed,
              onToggle: () => _updateState(() {
                _foldedCallouts[foldKey] = !collapsed;
              }),
              title: titleRaw.isEmpty
                  ? type[0].toUpperCase() + type.substring(1)
                  : titleRaw,
              child: calloutBody.trim().isEmpty
                  ? const SizedBox.shrink()
                  : _buildPreparedMarkdownBody(
                      node,
                      controller,
                      l10n,
                      _prepareMarkdownForReading(
                        calloutBody,
                        controller.snapshot.rootPath,
                      ),
                    ),
            ),
          );
          continue;
        }

        final embedMatch = RegExp(r'^!\[\[([^\]]+)\]\]$').firstMatch(trimmed);
        if (embedMatch != null && depth < 1) {
          flush();
          final inner = embedMatch.group(1)!.trim();
          final target = inner.split('|').first.split('#').first.trim();
          final isImage = RegExp(
            r'\.(png|jpe?g|webp|gif|bmp|svg|heic|heif)$',
            caseSensitive: false,
          ).hasMatch(target);
          final inlineReg = FileViewerRegistry.instance.inlineViewerForPath(
            target,
          );
          if (isImage && inlineReg == null) {
            widgets.add(
              _buildPreparedMarkdownBody(
                node,
                controller,
                l10n,
                _prepareMarkdownForReading(
                  '![]($target)',
                  controller.snapshot.rootPath,
                ),
              ),
            );
          } else if (inlineReg != null) {
            final abs = p.isAbsolute(target)
                ? target
                : p.join(controller.snapshot.rootPath, target);
            widgets.add(
              inlineReg.inlineBuilder!(context, controller, target, abs),
            );
          } else {
            final embedded = _findEmbeddedNote(controller, target);
            if (embedded != null) {
              widgets.add(
                Container(
                  margin: const EdgeInsets.symmetric(
                    vertical: AppTokens.space3,
                  ),
                  padding: const EdgeInsets.all(AppTokens.space4),
                  decoration: BoxDecoration(
                    color: AppTokens.surface,
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    border: Border.all(color: AppTokens.borderSubtle, width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        embedded.title,
                        style: AppTheme.ui(
                          size: AppTokens.textMeta,
                          weight: FontWeight.w600,
                          color: AppTokens.inkSecondary,
                        ),
                      ),
                      const SizedBox(height: AppTokens.space2),
                      ..._buildReadingBlocks(
                        node,
                        controller,
                        l10n,
                        embedded.body,
                        depth: depth + 1,
                      ),
                    ],
                  ),
                ),
              );
            } else {
              widgets.add(
                Container(
                  margin: const EdgeInsets.symmetric(
                    vertical: AppTokens.space3,
                  ),
                  padding: const EdgeInsets.all(AppTokens.space3),
                  decoration: BoxDecoration(
                    color: AppTokens.surface,
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    border: Border.all(color: AppTokens.borderSubtle, width: 1),
                  ),
                  child: Text(
                    '![[${embedMatch.group(1)}]]',
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
              );
            }
          }
          i += 1;
          continue;
        }

        final taskMatch = RegExp(r'^(\s*)[-*+]\s+\[([ xX])\]\s+(.*)$')
            .firstMatch(line);
        if (taskMatch != null) {
          flush();
          final indent = taskMatch.group(1)!.length;
          final checked = taskMatch.group(2)!.toLowerCase() == 'x';
          final taskText = taskMatch.group(3)!;
          final lineIndex = lineOffset + i;
          widgets.add(
            _ReadingTaskRow(
              checkboxKey: ValueKey<String>('reading-task-$lineIndex'),
              checked: checked,
              indent: indent,
              text: taskText,
              child: _buildPreparedMarkdownBody(
                node,
                controller,
                l10n,
                _prepareMarkdownForReading(
                  taskText,
                  controller.snapshot.rootPath,
                ),
              ),
              onToggle: () async {
                final current = controller.selectedNode?.note;
                if (current == null) return;
                final (fm, body) = MarkdownNoteParser.splitFrontmatter(
                  current.rawContent,
                );
                final bodyLines = body.split('\n');
                if (lineIndex < 0 || lineIndex >= bodyLines.length) {
                  return;
                }
                final targetLine = bodyLines[lineIndex];
                final updatedLine = targetLine.replaceFirstMapped(
                  RegExp(r'\[([ xX])\]'),
                  (match) =>
                      match.group(1)!.toLowerCase() == 'x' ? '[ ]' : '[x]',
                );
                if (updatedLine == targetLine) return;
                bodyLines[lineIndex] = updatedLine;
                try {
                  await controller.saveSelectedNote(
                    '$fm${bodyLines.join('\n')}',
                    exitEditMode: false,
                  );
                } catch (err) {
                  if (mounted) {
                    _updateState(() => _saveError = '$err');
                  }
                }
              },
            ),
          );
          i += 1;
          continue;
        }
      }
      buffer.add(line);
      i += 1;
    }
    flush();
    return widgets;
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return;
    }
    try {
      if (Platform.isLinux) {
        await Process.start('xdg-open', [uri.toString()]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [uri.toString()]);
      } else if (Platform.isWindows) {
        await Process.start('cmd', ['/c', 'start', '', uri.toString()]);
      }
    } catch (_) {
      // Ignore launch failures in headless environments.
    }
  }

  NoteDocument? _findEmbeddedNote(
    WorkspaceController controller,
    String target,
  ) {
    final query = target.toLowerCase();
    for (final note in controller.snapshot.notes) {
      if (note.relativePath.toLowerCase() == query ||
          note.relativePath.toLowerCase() == '$query.md' ||
          note.title.toLowerCase() == query ||
          note.aliases.any((alias) => alias.toLowerCase() == query)) {
        return note;
      }
    }
    return null;
  }

  Widget _buildPreparedMarkdownBody(
    GraphNode node,
    WorkspaceController controller,
    AppLocalizations l10n,
    String prepared,
  ) {
    final note = node.note;
    return MarkdownBody(
      data: prepared,
      selectable: true,
      contextMenuBuilder: (context, editable) =>
          _buildSelectionContextMenu(context, editable, editing: false),
      inlineSyntaxes: [LatexInlineSyntax()],
      builders: <String, MarkdownElementBuilder>{
        'locus-math': LatexElementBuilder(),
      },
      onTapLink: (text, href, title) {
        if (href == null || href.isEmpty) return;
        String? timestampText;
        for (final prefix in const [
          'locus://timestamp/',
          'graphink://timestamp/',
        ]) {
          if (href.startsWith(prefix)) {
            timestampText = href.substring(prefix.length);
            break;
          }
        }
        String? noteTarget;
        if (timestampText == null) {
          for (final prefix in const ['locus://note/', 'graphink://note/']) {
            if (href.startsWith(prefix)) {
              noteTarget = Uri.decodeComponent(href.substring(prefix.length));
              break;
            }
          }
        }
        if (timestampText != null) {
          final sec = int.tryParse(timestampText);
          if (sec != null) {
            unawaited(MediaService.instance.seek(Duration(seconds: sec)));
          }
        } else if (noteTarget != null) {
          final rawTarget = noteTarget;
          final baseTarget = rawTarget.split('#').first.trim();
          if (FileViewerRegistry.instance.canOpen(baseTarget) ||
              rawTarget.contains('#')) {
            unawaited(controller.openNoteByPath(rawTarget));
          } else {
            controller.navigateToWikilink(baseTarget);
          }
        } else if (href.startsWith('http://') || href.startsWith('https://')) {
          unawaited(_openExternalUrl(href));
        }
      },
      imageBuilder: (uri, title, alt) {
        final rawUri = uri.toString();
        if (rawUri.startsWith('http://') || rawUri.startsWith('https://')) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
            decoration: BoxDecoration(
              border: Border.all(color: AppTokens.borderSubtle, width: 1),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              child: Image.network(
                rawUri,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Padding(
                  padding: const EdgeInsets.all(AppTokens.space3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.imageOff,
                        size: AppTokens.iconXs,
                        color: AppTokens.inkMuted,
                      ),
                      const SizedBox(width: AppTokens.space2),
                      Flexible(
                        child: Text(
                          rawUri,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.mono(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        final file = _resolveLocalImage(
          rawUri,
          controller.snapshot.rootPath,
          note?.absolutePath ?? '',
        );
        if (file == null) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
            padding: const EdgeInsets.all(AppTokens.space3),
            decoration: BoxDecoration(
              color: AppTokens.surface,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(color: AppTokens.borderSubtle, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.imageOff,
                  size: AppTokens.iconXs,
                  color: AppTokens.inkMuted,
                ),
                const SizedBox(width: AppTokens.space2),
                Flexible(
                  child: Text(
                    rawUri,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        final ext = LocusFileFormats.extensionOf(file.path);
        if (ext == '.svg') {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
            decoration: BoxDecoration(
              border: Border.all(color: AppTokens.borderSubtle, width: 1),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            ),
            padding: const EdgeInsets.all(AppTokens.space3),
            child: SvgPicture.file(file, fit: BoxFit.contain),
          );
        }
        if (ext == '.heic' || ext == '.heif') {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
            decoration: BoxDecoration(
              border: Border.all(color: AppTokens.borderSubtle, width: 1),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            ),
            padding: const EdgeInsets.all(AppTokens.space3),
            child: HeicImage(absolutePath: file.path),
          );
        }
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final logicalMax = (widget.width ?? 420.0).clamp(280.0, 720.0);
        final targetCacheWidth = (logicalMax * dpr).round().clamp(320, 1600);
        return Container(
          margin: const EdgeInsets.symmetric(vertical: AppTokens.space3),
          decoration: BoxDecoration(
            border: Border.all(color: AppTokens.borderSubtle, width: 1),
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            child: Image.file(
              file,
              fit: BoxFit.contain,
              cacheWidth: targetCacheWidth,
              filterQuality: FilterQuality.medium,
            ),
          ),
        );
      },
      styleSheet: MarkdownStyleSheet(
        h1: AppTheme.heading(size: 26).copyWith(height: 1.25),
        h2: AppTheme.heading(size: 21).copyWith(height: 1.3),
        h3: AppTheme.heading(size: 17.5),
        h4: AppTheme.ui(
          size: 15.5,
          weight: FontWeight.w700,
          color: AppTokens.inkPrimary,
        ),
        p: AppTheme.ui(
          size: widget.hideChromeHeader
              ? AppTokens.textEditorMobile
              : AppTokens.textEditorDesktop,
          color: AppTokens.inkPrimary,
          height: widget.hideChromeHeader ? 1.62 : AppTokens.editorLineHeight,
        ),
        a:
            AppTheme.ui(
              size: widget.hideChromeHeader
                  ? AppTokens.textEditorMobile
                  : AppTokens.textEditorDesktop,
              weight: FontWeight.w500,
              color: AppTokens.accentPrimary,
            ).copyWith(
              decoration: TextDecoration.underline,
              decorationColor: AppTokens.accentPrimary.withValues(alpha: 0.45),
            ),
        code: AppTheme.mono(
          size: AppTokens.textMeta + 1,
          color: AppTokens.inkPrimary,
        ).copyWith(backgroundColor: AppTokens.codeBg),
        codeblockDecoration: BoxDecoration(
          color: AppTokens.codeBg,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: AppTokens.borderSubtle, width: 1),
        ),
        blockquoteDecoration: BoxDecoration(
          color: AppTokens.surface.withValues(alpha: 0.55),
          border: Border(
            left: BorderSide(
              color: AppTokens.accentPrimary.withValues(alpha: 0.6),
              width: 3,
            ),
          ),
        ),
        blockquotePadding: const EdgeInsets.fromLTRB(
          AppTokens.space4,
          AppTokens.space2,
          AppTokens.space3,
          AppTokens.space2,
        ),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: AppTokens.borderSubtle, width: 1),
          ),
        ),
        tableHead: AppTheme.ui(
          size: AppTokens.textMeta,
          weight: FontWeight.w600,
          color: AppTokens.inkPrimary,
        ),
        tableBody: AppTheme.ui(
          size: AppTokens.textMeta,
          color: AppTokens.inkPrimary,
        ),
        tableBorder: TableBorder.all(
          color: AppTokens.borderSubtle,
          width: 1,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space3,
          vertical: AppTokens.space2,
        ),
        listBullet: AppTheme.ui(
          size: widget.hideChromeHeader
              ? AppTokens.textEditorMobile
              : AppTokens.textEditorDesktop,
          color: AppTokens.inkSecondary,
        ),
      ),
    );
  }
}

/// Renders a LaTeX display math block (`$$ ... $$`) with Unicode math symbol
/// prettification inside a calm monospace instrument frame.
class _MathBlockCard extends StatelessWidget {
  const _MathBlockCard({required this.expression});

  final String expression;

  @override
  Widget build(BuildContext context) {
    return LatexMath(expression: expression, inline: false);
  }
}

class _FootnotesSection extends StatelessWidget {
  const _FootnotesSection({required this.footnotes});

  final List<({String id, String text})> footnotes;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: AppTokens.space4),
      padding: const EdgeInsets.only(top: AppTokens.space3),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: AppTokens.borderSubtle, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final fn in footnotes)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.space1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '[${fn.id}] ',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      weight: FontWeight.w600,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      fn.text,
                      style: AppTheme.ui(
                        size: AppTokens.textMeta,
                        color: AppTokens.inkSecondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
