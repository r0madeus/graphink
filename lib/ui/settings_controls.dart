part of 'settings_screen.dart';

extension _SettingsOverlayControls on _SettingsOverlayState {
  bool _isHandledByController(String key) =>
      key == 'daily-notes.folder' || key == 'templates.folder';

  Future<void> _confirmDeleteCustomTheme(
    BuildContext context,
    AppLocalizations l10n,
    LocusPalette palette,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(l10n.settingsThemeDelete),
        content: Text(
          l10n.settingsThemeDeleteConfirm(palette.name),
          style: AppTheme.ui(
            size: AppTokens.textMeta,
            color: AppTokens.inkSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: AppTheme.destructiveButtonStyle(),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.settingsThemeDelete),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await widget.controller.deleteCustomTheme(palette.id);
    }
  }

  Widget _choiceChip(String label, bool selected, VoidCallback onTap) {
    return CapsuleSurface(label: label, selected: selected, onTap: onTap);
  }

  Widget _buildSchemaField(
    SettingField field,
    ModuleRegistry registry,
    AppLocalizations l10n, {
    VoidCallback? onChanged,
  }) {
    void changed() {
      onChanged?.call();
      _updateState(() {});
    }

    switch (field.kind) {
      case SettingKind.toggle:
        final value = registry.settings.getBool(
          field.key,
          fallback: field.defaultValue == true,
        );
        return _settingRow(
          title: field.label(l10n),
          control: Switch(
            value: value,
            onChanged: (next) {
              registry.settings.set(field.key, next);
              changed();
            },
          ),
        );
      case SettingKind.dropdown:
        final current = registry.settings.getString(
          field.key,
          fallback: field.defaultValue?.toString() ?? '',
        );
        final safeValue = field.options.contains(current)
            ? current
            : (field.options.isNotEmpty ? field.options.first : null);
        return _settingRow(
          title: field.label(l10n),
          control: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: DropdownButton<String>(
              isExpanded: true,
              dropdownColor: AppTokens.overlay,
              value: safeValue,
              items: [
                for (final option in field.options)
                  DropdownMenuItem<String>(
                    value: option,
                    child: Text(
                      field.optionLabelBuilder?.call(l10n, option) ?? option,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.ui(size: AppTokens.textMeta),
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  registry.settings.set(field.key, value);
                  changed();
                }
              },
            ),
          ),
        );
      case SettingKind.number:
        final value = registry.settings.getInt(
          field.key,
          fallback: (field.defaultValue as num?)?.toInt() ?? 0,
        );
        return _settingRow(
          title: field.label(l10n),
          control: SizedBox(
            width: 140,
            child: TextFormField(
              key: ValueKey<String>('setting-num-${field.key}'),
              initialValue: '$value',
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: const InputDecoration(isDense: true),
              onChanged: (text) {
                final parsed = int.tryParse(text.trim());
                if (parsed != null) registry.settings.set(field.key, parsed);
              },
            ),
          ),
        );
      case SettingKind.text:
        final value = registry.settings.getString(
          field.key,
          fallback: field.defaultValue?.toString() ?? '',
        );
        return _settingRow(
          title: field.label(l10n),
          control: SizedBox(
            width: 200,
            child: TextFormField(
              key: ValueKey<String>('setting-${field.key}'),
              initialValue: value,
              style: AppTheme.ui(size: AppTokens.textMeta),
              decoration: const InputDecoration(isDense: true),
              onChanged: (text) =>
                  registry.settings.set(field.key, text.trim()),
            ),
          ),
        );
    }
  }

  Widget _shortcutRow(
    BuildContext context,
    ModuleRegistry registry,
    AppCommand command,
    AppLocalizations l10n,
  ) {
    final bindings = registry.keybindings.bindingsFor(command.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          hoverColor: AppTokens.hoverBg,
          onTap: () => _editShortcut(context, registry, command, l10n),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.space5,
              vertical: AppTokens.space3,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    command.label(l10n),
                    style: AppTheme.ui(size: AppTokens.textMeta),
                  ),
                ),
                if (bindings.isEmpty)
                  Text(
                    '—',
                    style: AppTheme.ui(
                      size: AppTokens.textKicker,
                      color: AppTokens.inkMuted,
                      tabular: true,
                    ),
                  )
                else
                  Wrap(
                    spacing: 4,
                    children: [
                      for (final b in bindings)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTokens.elevated,
                            border: Border.all(color: AppTokens.borderSubtle),
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusXs,
                            ),
                          ),
                          child: Text(
                            KeyChord.format(b),
                            style: AppTheme.mono(
                              size: AppTokens.textKicker,
                              color: AppTokens.inkSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Divider(
          height: 1,
          indent: AppTokens.space5,
          endIndent: AppTokens.space5,
          color: AppTokens.borderSubtle,
        ),
      ],
    );
  }

  Future<void> _editShortcut(
    BuildContext context,
    ModuleRegistry registry,
    AppCommand command,
    AppLocalizations l10n,
  ) async {
    final current = registry.keybindings
        .bindingsFor(command.id)
        .map(KeyChord.format)
        .join(', ');
    final result = await showDialog<_ShortcutRecorderResult>(
      context: context,
      builder: (_) => _ShortcutRecorderDialog(
        command: command,
        initialChord: current,
        registry: registry,
        l10n: l10n,
      ),
    );
    if (result == null) return;
    if (result.resetToDefault) {
      registry.keybindings.reset(command.id);
      if (mounted) _updateState(() {});
      return;
    }
    final chords = result.chordText
        .split(',')
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    final ok = registry.keybindings.bind(command.id, chords);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppTokens.overlay,
        content: Text(
          ok ? l10n.shortcutSaved : l10n.shortcutInvalid,
          style: AppTheme.ui(size: AppTokens.textMeta),
        ),
      ),
    );
    _updateState(() {});
  }

  Widget _moduleRow(
    BuildContext context,
    ModuleRegistry registry,
    LocusModule module,
    AppLocalizations l10n,
  ) {
    final touch = isTouchLayout(context);
    final enabled = registry.isEnabled(module.id);
    final requiredBy = registry.modules
        .where(
          (other) =>
              registry.isEnabled(other.id) &&
              other.requires.contains(module.id),
        )
        .map((other) => other.nameBuilder(l10n))
        .toList();
    final schema = registry.settingsSchemas[module.id];
    final hasSettings = schema != null && schema.fields.isNotEmpty;
    final moduleCommands = registry.commands.commands
        .where((command) => command.moduleId == module.id)
        .toList(growable: false);
    final moduleViews = registry.viewTypes.values
        .where((view) => view.moduleId == module.id)
        .length;
    final controllerManaged =
        hasSettings &&
        schema.fields.every((field) => _isHandledByController(field.key));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space5,
            vertical: AppTokens.space3,
          ),
          child: Row(
            children: [
              Icon(
                module.icon ?? LucideIcons.puzzle,
                size: AppTokens.iconSm,
                color: AppTokens.inkSecondary,
              ),
              const SizedBox(width: AppTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      module.nameBuilder(l10n),
                      style: AppTheme.ui(size: AppTokens.textBody),
                    ),
                    if (module.descriptionBuilder != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          module.descriptionBuilder!(l10n),
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.inkMuted,
                            height: 1.4,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        [
                          l10n.settingsModuleContributions(
                            moduleCommands.length,
                            moduleViews,
                          ),
                          if (!hasSettings) l10n.settingsModuleNoSettings,
                        ].join(' · '),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          color: AppTokens.inkMuted,
                          tabular: true,
                        ),
                      ),
                    ),
                    if (requiredBy.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          l10n.settingsModuleRequiredBy(requiredBy.join(', ')),
                          style: AppTheme.ui(
                            size: AppTokens.textKicker,
                            color: AppTokens.statusWarn,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (hasSettings)
                IconButton(
                  key: ValueKey<String>('module-settings-${module.id}'),
                  tooltip: l10n.settingsModuleSettings,
                  iconSize: AppTokens.iconSm,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints.tightFor(
                    width: touch ? kMinTouchTarget : 36,
                    height: touch ? kMinTouchTarget : 36,
                  ),
                  onPressed: () {
                    if (controllerManaged) {
                      _updateState(() {
                        _searchController.clear();
                        _query = '';
                        _category = _SettingsCategory.files;
                      });
                      return;
                    }
                    _showModuleSettings(
                      context,
                      registry,
                      module,
                      schema,
                      l10n,
                    );
                  },
                  icon: Icon(
                    LucideIcons.settings,
                    color: AppTokens.inkSecondary,
                  ),
                ),
              if (moduleCommands.isNotEmpty || moduleViews > 0)
                IconButton(
                  key: ValueKey<String>('module-commands-${module.id}'),
                  tooltip: l10n.settingsModuleCommands,
                  iconSize: AppTokens.iconSm,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints.tightFor(
                    width: touch ? kMinTouchTarget : 36,
                    height: touch ? kMinTouchTarget : 36,
                  ),
                  onPressed: () => _showModuleCommands(
                    context,
                    registry,
                    module,
                    moduleCommands,
                    l10n,
                  ),
                  icon: Icon(
                    LucideIcons.terminal,
                    color: AppTokens.inkSecondary,
                  ),
                ),
              Switch(
                value: enabled,
                onChanged: (value) async {
                  await registry.setEnabled(module.id, value);
                  if (mounted) _updateState(() {});
                },
              ),
            ],
          ),
        ),
        Divider(
          height: 1,
          indent: AppTokens.space5,
          endIndent: AppTokens.space5,
          color: AppTokens.borderSubtle,
        ),
      ],
    );
  }

  Future<void> _showModuleSettings(
    BuildContext context,
    ModuleRegistry registry,
    LocusModule module,
    SettingsSchema schema,
    AppLocalizations l10n,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: AppTokens.overlay,
          title: Text(
            module.nameBuilder(l10n),
            style: AppTheme.ui(
              size: AppTokens.textSection,
              weight: FontWeight.w600,
            ),
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final field in schema.fields)
                    _buildSchemaField(
                      field,
                      registry,
                      l10n,
                      onChanged: () => setDialogState(() {}),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.close),
            ),
          ],
        ),
      ),
    );
    if (mounted) _updateState(() {});
  }

  Future<void> _showModuleCommands(
    BuildContext context,
    ModuleRegistry registry,
    LocusModule module,
    List<AppCommand> commands,
    AppLocalizations l10n,
  ) async {
    final buttonStyle = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.space2,
        vertical: AppTokens.space1,
      ),
      minimumSize: const Size(32, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final result = await showDialog<Object>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTokens.overlay,
        title: Text(
          l10n.settingsModuleCommandsFor(module.nameBuilder(l10n)),
          style: AppTheme.ui(
            size: AppTokens.textSection,
            weight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final command in commands)
                  InkWell(
                    key: ValueKey<String>('module-command-${command.id}'),
                    hoverColor: AppTokens.hoverBg,
                    onTap: () => Navigator.of(dialogContext).pop(command),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppTokens.space2,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              command.label(l10n),
                              style: AppTheme.ui(size: AppTokens.textMeta),
                            ),
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Wrap(
                            spacing: 4,
                            children: [
                              for (final binding
                                  in registry.keybindings.bindingsFor(
                                    command.id,
                                  ))
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTokens.elevated,
                                    border: Border.all(
                                      color: AppTokens.borderSubtle,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppTokens.radiusXs,
                                    ),
                                  ),
                                  child: Text(
                                    KeyChord.format(binding),
                                    style: AppTheme.mono(
                                      size: AppTokens.textKicker,
                                      color: AppTokens.inkSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            style: buttonStyle,
            onPressed: () => Navigator.of(dialogContext).pop('hotkeys'),
            child: Text(
              l10n.settingsOpenInHotkeys,
              style: AppTheme.ui(size: AppTokens.textMeta),
            ),
          ),
          TextButton(
            style: buttonStyle,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
    if (!mounted || !context.mounted) return;
    if (result == 'hotkeys') {
      final name = module.nameBuilder(l10n);
      _searchController.text = name;
      _updateState(() {
        _query = name;
        _category = _SettingsCategory.hotkeys;
      });
    } else if (result is AppCommand) {
      await _editShortcut(context, registry, result, l10n);
    }
  }

  Future<void> _importJsonTheme(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (widget.controller.snapshot.isSample ||
        widget.controller.snapshot.rootPath.isEmpty) {
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.settingsThemeVaultRequired)),
      );
      return;
    }
    final picked = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: 'JSON', extensions: <String>['json']),
      ],
    );
    if (picked == null || picked.path.isEmpty) return;
    try {
      final imported = await widget.controller.importThemeFile(picked.path);
      if (!mounted || imported == null) return;
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.settingsThemeImported(imported.name))),
      );
    } catch (err) {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.settingsThemeImportError('$err'))),
      );
    }
  }

  Widget _themeOptionCard({
    required String label,
    required List<Color> swatches,
    required bool selected,
    required VoidCallback onTap,
    String? badge,
    VoidCallback? onDelete,
    String? deleteTooltip,
  }) {
    final touch = isTouchLayout(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      hoverColor: AppTokens.hoverBg,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppTokens.duration(
          AppTokens.motionMicro,
          reducedMotion: MediaQuery.disableAnimationsOf(context),
        ),
        curve: AppTokens.curveStandard,
        padding: const EdgeInsets.all(AppTokens.space3),
        decoration: BoxDecoration(
          color: selected ? AppTokens.activeBg : AppTokens.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(
            color: selected ? AppTokens.accentPrimary : AppTokens.borderSubtle,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final color in swatches)
              Container(
                width: 11,
                height: 11,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTokens.borderSubtle,
                    width: 0.75,
                  ),
                ),
              ),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTheme.ui(
                size: AppTokens.textMeta,
                weight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppTokens.inkPrimary : AppTokens.inkSecondary,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: AppTokens.space2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTokens.elevated.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                ),
                child: Text(
                  badge,
                  style: AppTheme.ui(
                    size: AppTokens.textKicker,
                    weight: FontWeight.w500,
                    color: AppTokens.inkMuted,
                    tabular: true,
                  ),
                ),
              ),
            ],
            if (onDelete != null) ...[
              const SizedBox(width: AppTokens.space1),
              IconButton(
                tooltip: deleteTooltip ?? '',
                iconSize: AppTokens.iconXs,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(
                  minWidth: touch ? 36 : 24,
                  minHeight: touch ? 36 : 24,
                ),
                onPressed: onDelete,
                icon: Icon(LucideIcons.trash2, color: AppTokens.inkMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShortcutRecorderResult {
  const _ShortcutRecorderResult({
    this.chordText = '',
    this.resetToDefault = false,
  });

  final String chordText;
  final bool resetToDefault;
}

class _ShortcutRecorderDialog extends StatefulWidget {
  const _ShortcutRecorderDialog({
    required this.command,
    required this.initialChord,
    required this.registry,
    required this.l10n,
  });

  final AppCommand command;
  final String initialChord;
  final ModuleRegistry registry;
  final AppLocalizations l10n;

  @override
  State<_ShortcutRecorderDialog> createState() =>
      _ShortcutRecorderDialogState();
}

class _ShortcutRecorderDialogState extends State<_ShortcutRecorderDialog> {
  late String _captured;
  String? _conflictCommandLabel;

  @override
  void initState() {
    super.initState();
    _captured = widget.initialChord;
    _checkConflict(_captured);
  }

  bool _isModifierKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.control ||
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.shift ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.alt ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight ||
        key == LogicalKeyboardKey.meta ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight;
  }

  void _checkConflict(String chordText) {
    _conflictCommandLabel = null;
    final parsed = KeyChord.parse(chordText.trim());
    if (parsed == null) return;
    final formatted = KeyChord.format(parsed);
    for (final other in widget.registry.commands.commands) {
      if (other.id == widget.command.id) continue;
      final bindings = widget.registry.keybindings.bindingsFor(other.id);
      if (bindings.any((b) => KeyChord.format(b) == formatted)) {
        _conflictCommandLabel = other.label(widget.l10n);
        return;
      }
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (_isModifierKey(key)) return KeyEventResult.handled;

    final hardware = HardwareKeyboard.instance;
    final activator = SingleActivator(
      key,
      control: hardware.isControlPressed,
      shift: hardware.isShiftPressed,
      alt: hardware.isAltPressed,
      meta: hardware.isMetaPressed,
    );
    final formatted = KeyChord.format(activator);
    if (KeyChord.parse(formatted) != null) {
      setState(() {
        _captured = formatted;
        _checkConflict(_captured);
      });
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      backgroundColor: AppTokens.overlay,
      title: Text(l10n.shortcutEditTitle),
      content: Focus(
        autofocus: true,
        onKeyEvent: _handleKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.command.label(l10n),
              style: AppTheme.ui(
                size: AppTokens.textBody,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppTokens.space2),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space3,
                vertical: AppTokens.space3,
              ),
              decoration: BoxDecoration(
                color: AppTokens.surface,
                border: Border.all(color: AppTokens.accentPrimary, width: 1.5),
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Text(
                _captured.isEmpty ? l10n.shortcutPressKeys : _captured,
                textAlign: TextAlign.center,
                style: AppTheme.mono(
                  size: AppTokens.textBody,
                  color: _captured.isEmpty
                      ? AppTokens.inkMuted
                      : AppTokens.inkPrimary,
                ),
              ),
            ),
            if (_conflictCommandLabel != null) ...[
              const SizedBox(height: AppTokens.space2),
              Text(
                l10n.shortcutConflictWarning(_conflictCommandLabel!),
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.statusWarn,
                ),
              ),
            ],
            const SizedBox(height: AppTokens.space2),
            Wrap(
              spacing: AppTokens.space2,
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _captured = '';
                    _conflictCommandLabel = null;
                  }),
                  child: Text(l10n.shortcutClear),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context)
                      .pop(const _ShortcutRecorderResult(resetToDefault: true)),
                  child: Text(l10n.shortcutResetSingle),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context)
                  .pop(_ShortcutRecorderResult(chordText: _captured)),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
