// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Graphink';

  @override
  String get menuTooltip => 'Vault & settings';

  @override
  String get openFolder => 'Open folder…';

  @override
  String get reloadFolder => 'Reload';

  @override
  String get loadDemoNotes => 'Demo notes';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String updateAvailableTag(String tag) {
    return 'Update ($tag)';
  }

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System default';

  @override
  String get languageTurkish => 'Türkçe';

  @override
  String get languageEnglish => 'English';

  @override
  String get searchHint => 'Search notes…';

  @override
  String get searchHintShortcut => 'Search notes… (Ctrl+K)';

  @override
  String get searchTooltip => 'Search notes';

  @override
  String get closeSearchTooltip => 'Close search';

  @override
  String get newNoteTooltip => 'New note (Ctrl+N)';

  @override
  String get viewAndFiltersTooltip => 'View & filters';

  @override
  String get showNotePanelTooltip => 'Show note';

  @override
  String get hideNotePanelTooltip => 'Hide note';

  @override
  String get viewAndFiltersTitle => 'View & filters';

  @override
  String get viewAll => 'All';

  @override
  String get viewFocus => 'Focus';

  @override
  String get focusDepthNear => 'Near';

  @override
  String get focusDepthWide => 'Wide';

  @override
  String focusBadge(String title) {
    return 'Focus · $title';
  }

  @override
  String get studyModeOff => 'Study mode: Off';

  @override
  String get studyModeHideTitles => 'Study: Hide titles';

  @override
  String get studyModeHideLinks => 'Study: Hide links';

  @override
  String get studyModeHideAll => 'Study: Hide all';

  @override
  String get revealAllTooltip => 'Show all hidden labels';

  @override
  String get connectNotesAction => 'Connect notes (L)';

  @override
  String get exitConnectNotesAction => 'Done connecting (L)';

  @override
  String get connectModeBanner => 'Drag from one note to another to link';

  @override
  String get linksSection => 'Links';

  @override
  String get filterAll => 'All';

  @override
  String get filterPlainLinks => 'Plain';

  @override
  String get tagsSection => 'Tags';

  @override
  String statsSummary(int notes, int links) {
    return '$notes notes · $links links';
  }

  @override
  String get zoomInTooltip => 'Zoom in';

  @override
  String get zoomOutTooltip => 'Zoom out';

  @override
  String get fitViewTooltip => 'Fit to screen (F)';

  @override
  String get newNoteDialogTitle => 'New note';

  @override
  String get newNoteHint => 'Note title (e.g. Separation of Powers)';

  @override
  String get cancel => 'Cancel';

  @override
  String get create => 'Create';

  @override
  String get save => 'Save';

  @override
  String get edit => 'Edit';

  @override
  String get close => 'Close';

  @override
  String get connectDialogTitle => 'Connect notes';

  @override
  String get loadingTitle => 'Loading notes…';

  @override
  String get loadingDetail => 'Reading Markdown files and mapping links.';

  @override
  String get errorTitle => 'Could not open folder';

  @override
  String get emptyTitle => 'No Markdown notes found';

  @override
  String get emptyDetail =>
      'This folder has no .md files yet. Open another folder or try the demo notes.';

  @override
  String get guideBroader => 'Broader';

  @override
  String get guideNarrower => 'Narrower';

  @override
  String get guideBasisCause => 'Basis & cause';

  @override
  String get guideExceptionContrast => 'Exception & contrast';

  @override
  String get relParent => 'Broader';

  @override
  String get relChild => 'Narrower';

  @override
  String get relBasis => 'Basis';

  @override
  String get relCause => 'Cause';

  @override
  String get relException => 'Exception';

  @override
  String get relContrast => 'Contrast';

  @override
  String get noNoteSelected =>
      'Select a note on the canvas to read or edit it.';

  @override
  String get focusNoteTooltip => 'Focus on this note';

  @override
  String get expandPanelTooltip => 'Expand panel';

  @override
  String get restorePanelTooltip => 'Restore panel size';

  @override
  String get savedLabel => 'Saved';

  @override
  String get unsavedLabel => 'Editing…';

  @override
  String get savingLabel => 'Saving…';

  @override
  String connectionsTitle(int count) {
    return 'Connections ($count)';
  }

  @override
  String get addLink => 'Add link';

  @override
  String get noConnectionsYet => 'No connections yet.';

  @override
  String get outgoingLinks => 'Links to';

  @override
  String get incomingLinks => 'Linked from';

  @override
  String get targetNoteHint => 'Note title';

  @override
  String get optionalConditionHint => 'Condition or note (optional)';

  @override
  String get missingNoteBanner => 'This note has not been created yet.';

  @override
  String get createNoteButton => 'Create note';

  @override
  String get emptyNoteBody => 'No content yet. Click Edit to start writing.';

  @override
  String get linkSuggestionsPrefix => 'Link →';

  @override
  String get advancedFrontmatterTooltip => 'Toggle note properties (YAML)';

  @override
  String get removeLinkTooltip => 'Remove link';

  @override
  String get changeLinkTypeTooltip => 'Change link type';

  @override
  String get quickLinkButton => '[[Link]]';

  @override
  String get quickRelationButton => 'type:: [[ ]]';

  @override
  String get updatesTitle => 'Updates';

  @override
  String get checkingUpdates => 'Checking for updates…';

  @override
  String updateVersionAvailable(String tag) {
    return 'Graphink $tag is available';
  }

  @override
  String downloadingProgress(int percent) {
    return 'Downloading… $percent%';
  }

  @override
  String get updateVerifiedReady => 'Verified · Ready to install';

  @override
  String get updateDownloadedReady => 'Downloaded · Ready to install';

  @override
  String get upToDate => 'You are on the latest version.';

  @override
  String get openInstaller => 'Open installer';

  @override
  String get downloadUpdate => 'Download update';

  @override
  String get checkAgain => 'Check again';

  @override
  String get recentFolders => 'Recent folders';

  @override
  String get foldersSection => 'Folders';

  @override
  String get vaultRootFolder => 'Vault root';

  @override
  String get folderFieldLabel => 'Folder';

  @override
  String get hideFolderTooltip => 'Hide folder from graph';

  @override
  String get showFolderTooltip => 'Show folder in graph';

  @override
  String folderScopeBadge(String folder) {
    return 'Folder · $folder';
  }

  @override
  String get autoArrangeTooltip => 'Auto-arrange layout';

  @override
  String get quickCardTitle => 'New concept card';

  @override
  String get quickCardSummaryHint =>
      'Core rule or 1-sentence summary (optional)';

  @override
  String get quickLinkedCardTitle => 'New linked concept';

  @override
  String get relationTypeLabel => 'Link type';
}
