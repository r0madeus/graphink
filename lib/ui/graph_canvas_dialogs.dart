part of 'graph_canvas.dart';

class _ConnectRelationDialog extends StatefulWidget {
  const _ConnectRelationDialog({
    required this.sourceLabel,
    required this.targetLabel,
  });

  final String sourceLabel;
  final String targetLabel;

  @override
  State<_ConnectRelationDialog> createState() => _ConnectRelationDialogState();
}

class _ConnectRelationDialogState extends State<_ConnectRelationDialog> {
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: BorderSide(color: AppTokens.borderStrong, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.connectDialogTitle,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              Text(
                '${widget.sourceLabel} → ${widget.targetLabel}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _noteController,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.optionalConditionHint,
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              Wrap(
                spacing: AppTokens.space2,
                runSpacing: AppTokens.space2,
                children: _canvasRelationPresets.map((type) {
                  final isSignal = type == 'exception' || type == 'contrast';
                  return OutlinedButton(
                    onPressed: () => Navigator.of(context)
                        .pop((type, _noteController.text)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: isSignal
                            ? AppTokens.signalRec
                            : AppTokens.borderStrong,
                        width: 1,
                      ),
                      foregroundColor: isSignal
                          ? AppTokens.signalRec
                          : AppTokens.inkPrimary,
                    ),
                    child: Text(localizedRelationLabel(l10n, type)),
                  );
                }).toList(growable: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickCardDialog extends StatefulWidget {
  const _QuickCardDialog();

  @override
  State<_QuickCardDialog> createState() => _QuickCardDialogState();
}

class _QuickCardDialogState extends State<_QuickCardDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _summaryController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((_titleController.text, _summaryController.text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: BorderSide(color: AppTokens.borderStrong, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.quickCardTitle,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _titleController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(hintText: l10n.newNoteHint),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: _summaryController,
                maxLines: 2,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.quickCardSummaryHint,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  FilledButton(
                    onPressed: _submit,
                    child: Text(l10n.create),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickLinkedCardDialog extends StatefulWidget {
  const _QuickLinkedCardDialog({required this.sourceLabel});

  final String sourceLabel;

  @override
  State<_QuickLinkedCardDialog> createState() => _QuickLinkedCardDialogState();
}

class _QuickLinkedCardDialogState extends State<_QuickLinkedCardDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  String _selectedType = 'basis';

  @override
  void dispose() {
    _titleController.dispose();
    _summaryController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((
      _titleController.text,
      _summaryController.text,
      _selectedType,
      _noteController.text,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      backgroundColor: AppTokens.overlay,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        side: BorderSide(color: AppTokens.borderStrong, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.quickLinkedCardTitle,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  weight: FontWeight.w500,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.sourceLabel} → …',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.ui(
                  size: AppTokens.textBody,
                  weight: FontWeight.w600,
                  color: AppTokens.inkPrimary,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              TextField(
                controller: _titleController,
                autofocus: true,
                style: AppTheme.ui(size: AppTokens.textBody),
                decoration: InputDecoration(hintText: l10n.newNoteHint),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: _summaryController,
                maxLines: 2,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.quickCardSummaryHint,
                ),
              ),
              const SizedBox(height: AppTokens.space3),
              Text(
                l10n.relationTypeLabel,
                style: AppTheme.ui(
                  size: AppTokens.textKicker,
                  color: AppTokens.inkMuted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _canvasRelationPresets.map((type) {
                  final isSelected = _selectedType == type;
                  final isSignal = type == 'exception' || type == 'contrast';
                  return InkWell(
                    onTap: () => setState(() => _selectedType = type),
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isSignal
                                ? AppTokens.signalRec
                                : AppTokens.accentPrimary)
                            : AppTokens.surface,
                        borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                        border: Border.all(
                          color: isSelected
                              ? (isSignal
                                  ? AppTokens.signalRec
                                  : AppTokens.accentPrimary)
                              : AppTokens.border,
                        ),
                      ),
                      child: Text(
                        localizedRelationLabel(l10n, type),
                        style: AppTheme.ui(
                          size: AppTokens.textKicker,
                          weight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected
                              ? (isSignal
                                  ? AppTokens.inkPrimary
                                  : AppTokens.accentOnPrimary)
                              : AppTokens.inkSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(growable: false),
              ),
              const SizedBox(height: AppTokens.space2),
              TextField(
                controller: _noteController,
                style: AppTheme.ui(size: AppTokens.textMeta),
                decoration: InputDecoration(
                  hintText: l10n.optionalConditionHint,
                  isDense: true,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppTokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  FilledButton(
                    onPressed: _submit,
                    child: Text(l10n.create),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
