// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Locus';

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
  String get editorEmptyHint => 'Start writing…';

  @override
  String get windowMinimize => 'Minimize';

  @override
  String get windowMaximize => 'Maximize';

  @override
  String get windowRestore => 'Restore';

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
  String get updatesManagedByFlathub =>
      'Updates are managed by Flathub. New versions are installed automatically by Flathub.';

  @override
  String get checkingUpdates => 'Checking for updates…';

  @override
  String updateVersionAvailable(String tag) {
    return 'Locus $tag is available';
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
  String get updateRestarting => 'Installing update and restarting…';

  @override
  String get updateInstallerOpened =>
      'System installer opened. Follow the prompts to finish.';

  @override
  String get updateManualInstall =>
      'Downloaded to the opened folder. Finish the installation from there.';

  @override
  String get updateSignatureInvalid =>
      'The update signature could not be verified. Update refused.';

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

  @override
  String get filesTooltip => 'Files';

  @override
  String get filesTitle => 'Files';

  @override
  String get commandPaletteTitle => 'Command palette';

  @override
  String get commandPaletteHint => 'Type a command…';

  @override
  String get quickSwitcherTitle => 'Quick switcher';

  @override
  String get quickSwitcherHint => 'Jump to a note…';

  @override
  String get globalSearchTitle => 'Search in vault';

  @override
  String get globalSearchHint => 'Search notes…';

  @override
  String get contextPanelTitle => 'Note panels';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get dailyNoteCommand => 'Open today\'s daily note';

  @override
  String get newFromTemplateCommand => 'New note from template…';

  @override
  String get toggleBookmarkCommand => 'Bookmark / remove bookmark';

  @override
  String get openBookmarksCommand => 'Bookmarks';

  @override
  String get newFolderCommand => 'New folder…';

  @override
  String get renameCommand => 'Rename…';

  @override
  String get moveCommand => 'Move to folder…';

  @override
  String get deleteToTrashCommand => 'Move to trash';

  @override
  String get trashTitle => 'Trash';

  @override
  String get trashEmpty => 'Trash is empty';

  @override
  String get restoreCommand => 'Restore';

  @override
  String restoredMessage(String path) {
    return 'Restored $path';
  }

  @override
  String trashedMessage(String path) {
    return 'Moved to trash: $path';
  }

  @override
  String get renameDialogTitle => 'Rename';

  @override
  String get moveDialogTitle => 'Move to folder';

  @override
  String get newFolderDialogTitle => 'New folder';

  @override
  String get nameLabel => 'Name';

  @override
  String get folderPathHint => 'Folder (optional, e.g. Notes/Sub)';

  @override
  String get confirmLabel => 'Confirm';

  @override
  String get actionsLabel => 'Actions';

  @override
  String get explorerNoVault => 'Open a vault folder to browse files.';

  @override
  String get searchNoResults => 'No results';

  @override
  String get searchingLabel => 'Searching…';

  @override
  String searchResultCount(int count) {
    return '$count results';
  }

  @override
  String get searchHistory => 'Recent searches';

  @override
  String get searchClearHistory => 'Clear history';

  @override
  String get searchOperatorsHint =>
      'Try: tag:hukuk, path:notes, line:(a b), -excluded, /regex/';

  @override
  String get commandPaletteEmpty => 'No matching commands';

  @override
  String get quickSwitcherEmpty => 'No matching notes';

  @override
  String get settingsGeneral => 'General';

  @override
  String get settingsFiles => 'Files & links';

  @override
  String get settingsEditor => 'Editor';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsShortcuts => 'Shortcuts';

  @override
  String get settingsModules => 'Modules';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsFontSize => 'Font size';

  @override
  String get settingsReducedMotion => 'Reduce motion';

  @override
  String get settingsDailyFolder => 'Daily notes folder';

  @override
  String get settingsTemplatesFolder => 'Templates folder';

  @override
  String get settingsBookmarks => 'Bookmarks';

  @override
  String get settingsResetShortcuts => 'Reset all shortcuts';

  @override
  String get settingsShortcutHint => 'Click a shortcut to edit it';

  @override
  String get settingsModuleEnabled => 'Enabled';

  @override
  String settingsModuleRequiredBy(String modules) {
    return 'Required by: $modules';
  }

  @override
  String get shortcutEditTitle => 'Edit shortcut';

  @override
  String get shortcutPlaceholder => 'e.g. Ctrl+Shift+F';

  @override
  String get shortcutInvalid => 'Shortcut could not be parsed';

  @override
  String get shortcutSaved => 'Shortcut saved';

  @override
  String get settingsSaved => 'Settings saved';

  @override
  String get templateChooserTitle => 'Choose a template';

  @override
  String templateEmpty(String folder) {
    return 'No templates found in $folder';
  }

  @override
  String get templateCreatedNote => 'Note created from template';

  @override
  String get templatesFallbackTitle => 'Note';

  @override
  String get bookmarksEmpty => 'No bookmarks yet';

  @override
  String get bookmarkAdded => 'Bookmarked';

  @override
  String get bookmarkRemoved => 'Bookmark removed';

  @override
  String get panelBacklinks => 'Backlinks';

  @override
  String get panelOutgoing => 'Outgoing links';

  @override
  String get panelUnlinked => 'Unlinked mentions';

  @override
  String get panelOutline => 'Outline';

  @override
  String get panelProperties => 'Properties';

  @override
  String get panelTags => 'Tags';

  @override
  String get panelLocalGraph => 'Local graph';

  @override
  String get panelNoNote => 'Select a note to inspect its connections.';

  @override
  String get panelEmpty => 'Nothing here yet';

  @override
  String get panelUnresolved => 'Unresolved links';

  @override
  String get propertyKey => 'Property';

  @override
  String get propertyValue => 'Value';

  @override
  String get addProperty => 'Add property';

  @override
  String get removeProperty => 'Remove';

  @override
  String get propertyAdded => 'Property saved';

  @override
  String get propertyRemoved => 'Property removed';

  @override
  String get tagFilterHint => 'Filter tags';

  @override
  String get editorFindHint => 'Find in note';

  @override
  String get editorReplaceHint => 'Replace with';

  @override
  String get editorReplace => 'Replace';

  @override
  String get editorReplaceAll => 'Replace all';

  @override
  String get editorFindNext => 'Next match';

  @override
  String get editorHistoryTooltip => 'Version history';

  @override
  String get historyTitle => 'Version history';

  @override
  String get historyEmpty => 'No saved versions yet';

  @override
  String get historyRestore => 'Restore';

  @override
  String get historyRestored => 'Version restored';

  @override
  String historySnapshotAt(String date) {
    return '$date';
  }

  @override
  String wordCountLabel(int words, int chars) {
    return '$words words · $chars chars';
  }

  @override
  String get saveConflict =>
      'This note changed on disk. Reload before saving again.';

  @override
  String wordCountOnly(int words) {
    return '$words words';
  }

  @override
  String get noteConflictReload => 'Reload from disk';

  @override
  String get noteConflictKeep => 'Keep my version';

  @override
  String get tabsTitle => 'Open tabs';

  @override
  String get splitRight => 'Split right';

  @override
  String get splitDown => 'Split down';

  @override
  String get closeTab => 'Close tab';

  @override
  String get workspaceTitle => 'Workspace';

  @override
  String get workspaceEmpty => 'No notes open';

  @override
  String get commandToggleStudy => 'Cycle study mode';

  @override
  String get commandToggleView => 'Toggle graph view';

  @override
  String get commandFitView => 'Fit graph to view';

  @override
  String get commandToggleLinkMode => 'Toggle connect mode';

  @override
  String get commandNewNote => 'New note';

  @override
  String get commandOpenVault => 'Open vault folder…';

  @override
  String get commandReloadVault => 'Reload vault';

  @override
  String get commandLoadDemo => 'Load demo notes';

  @override
  String get commandOpenSettings => 'Open settings';

  @override
  String get commandOpenFiles => 'Toggle file explorer';

  @override
  String get commandToggleContextPanel => 'Toggle note panels';

  @override
  String get commandCheckUpdates => 'Check for updates';

  @override
  String get moduleGraphName => 'Concept graph';

  @override
  String get moduleGraphDesc => 'Network, focus lens and recall views';

  @override
  String get moduleFilesName => 'File explorer';

  @override
  String get moduleFilesDesc => 'Browse, create, rename, move and trash notes';

  @override
  String get moduleSearchName => 'Search & switcher';

  @override
  String get moduleSearchDesc =>
      'Full-text vault search and quick note switcher';

  @override
  String get moduleEditorName => 'Editor';

  @override
  String get moduleEditorDesc =>
      'Markdown source and reading views, history and bookmarks';

  @override
  String get moduleDailyName => 'Daily notes';

  @override
  String get moduleDailyDesc => 'Create and open today\'s note';

  @override
  String get moduleTemplatesName => 'Templates';

  @override
  String get moduleTemplatesDesc => 'Create notes from template files';

  @override
  String get moduleCommandsName => 'Command palette';

  @override
  String get moduleCommandsDesc => 'Run any command from the keyboard';

  @override
  String get modulePanelsName => 'Note panels';

  @override
  String get modulePanelsDesc =>
      'Backlinks, outgoing links, outline, properties and tags';

  @override
  String get moduleBookmarksName => 'Bookmarks';

  @override
  String get moduleBookmarksDesc => 'Bookmark notes for quick access';

  @override
  String backlinkFrom(String source) {
    return 'from $source';
  }

  @override
  String get newPropertyDialogTitle => 'Add property';

  @override
  String get newFolderCreated => 'Folder created';

  @override
  String renamedTo(String name) {
    return 'Renamed to $name';
  }

  @override
  String movedTo(String path) {
    return 'Moved to $path';
  }

  @override
  String get noteCreated => 'Note created';

  @override
  String get noChangesLabel => 'No changes';

  @override
  String get openNoteTooltip => 'Open note';

  @override
  String get moduleDisabledHint => 'Module is currently disabled';

  @override
  String get providerLabel => 'Error';

  @override
  String get pluginsTitle => 'Plugins';

  @override
  String get pluginsReload => 'Reload plugins';

  @override
  String get pluginPermissions => 'Permissions';

  @override
  String get pluginCommands => 'Commands';

  @override
  String get pluginViews => 'Views';

  @override
  String get pluginLogs => 'Logs';

  @override
  String get pluginApproveTitle => 'Allow plugin?';

  @override
  String pluginApproveBody(String name) {
    return '$name requests these permissions:';
  }

  @override
  String get pluginApprove => 'Allow';

  @override
  String get pluginEnabled => 'Enabled';

  @override
  String get pluginNoPlugins => 'No plugins found in .locus/plugins';

  @override
  String get pluginOpenView => 'Open view';

  @override
  String get pluginLoaded => 'Loaded';

  @override
  String get pluginNotLoaded => 'Not loaded';

  @override
  String get pluginApproved => 'Approved';

  @override
  String pluginDataFolderHint(String id) {
    return 'Plugin data is stored in .locus/plugins/$id/data.json';
  }

  @override
  String get pluginRunCommand => 'Run';

  @override
  String get pluginSaveSettings => 'Ayarları kaydet';

  @override
  String get pluginSettingsSaved => 'Ayarlar kaydedildi';

  @override
  String get relationQueryTitle => 'Relation query';

  @override
  String get relationQueryAllTypes => 'All types';

  @override
  String get relationQueryQualifiedOnly => 'Qualified only';

  @override
  String get relationQueryEmpty => 'No relations match';

  @override
  String relationQueryCount(int count) {
    return '$count relations';
  }

  @override
  String get relationQueryFilterHint => 'Filter relations…';

  @override
  String get commandRelationQuery => 'Open relation query';

  @override
  String get localGraphHint => 'Tap a neighbour to open it';

  @override
  String get ribbonFiles => 'Files';

  @override
  String get ribbonSearch => 'Search';

  @override
  String get ribbonBookmarks => 'Bookmarks';

  @override
  String get ribbonQuickSwitcher => 'Quick switcher';

  @override
  String get ribbonCommands => 'Command palette';

  @override
  String get ribbonGraph => 'Graph view';

  @override
  String get ribbonRelations => 'Relation query';

  @override
  String get ribbonSettings => 'Settings';

  @override
  String get ribbonPlugins => 'Plugins';

  @override
  String get newTab => 'New tab';

  @override
  String get toggleLeftSidebar => 'Toggle left sidebar';

  @override
  String get toggleRightSidebar => 'Toggle right sidebar';

  @override
  String get toggleRibbon => 'Toggle ribbon';

  @override
  String statusBacklinks(Object count) {
    return '$count backlinks';
  }

  @override
  String get statusEditing => 'Editing';

  @override
  String get statusSource => 'Source';

  @override
  String get statusReading => 'Reading';

  @override
  String get commandNewTab => 'New tab';

  @override
  String get commandCloseTab => 'Close current tab';

  @override
  String get commandSplitRight => 'Split right';

  @override
  String get commandSplitDown => 'Split down';

  @override
  String get commandToggleLeft => 'Toggle left sidebar';

  @override
  String get commandToggleRight => 'Toggle right sidebar';

  @override
  String get commandGraphView => 'Open graph view';

  @override
  String get commandBookmarks => 'Open bookmarks';

  @override
  String get commandFiles => 'Show files';

  @override
  String get sidebarFiles => 'Files';

  @override
  String get sidebarSearch => 'Search';

  @override
  String get sidebarBookmarks => 'Bookmarks';

  @override
  String get searchSidebarHint => 'Search notes…';

  @override
  String get searchEmptyHint => 'Type to search this vault.';

  @override
  String get panelView => 'Panel';

  @override
  String get paneEmpty => 'No tabs open. Use the ribbon to open one.';

  @override
  String get tabMenuClose => 'Close';

  @override
  String get tabMenuPin => 'Pin';

  @override
  String get tabMenuUnpin => 'Unpin';

  @override
  String get tabMenuSplitRight => 'Split right';

  @override
  String get tabMenuSplitDown => 'Split down';

  @override
  String get tabMenuNewTab => 'New tab';

  @override
  String get vaultManagerTitle => 'Manage vaults';

  @override
  String get explorerSortNameAsc => 'Name (A to Z)';

  @override
  String get explorerSortNameDesc => 'Name (Z to A)';

  @override
  String get explorerSortModifiedNew => 'Modified (new to old)';

  @override
  String get explorerSortModifiedOld => 'Modified (old to new)';

  @override
  String get explorerSortTooltip => 'Change sort order';

  @override
  String get explorerExpandAll => 'Expand all';

  @override
  String get explorerCollapseAll => 'Collapse all';

  @override
  String get explorerAutoReveal => 'Auto-reveal active file';

  @override
  String get duplicateCommand => 'Duplicate';

  @override
  String get copyPathCommand => 'Copy path';

  @override
  String get copyLocusUrlCommand => 'Copy Locus URL';

  @override
  String get copyPathDone => 'Copied to clipboard';

  @override
  String get vaultCreateTitle => 'Create new vault';

  @override
  String get vaultOpenFolder => 'Open folder as vault';

  @override
  String get vaultNameLabel => 'Vault name';

  @override
  String get vaultParentLabel => 'Parent folder';

  @override
  String get vaultBrowseFolder => 'Browse…';

  @override
  String get vaultCreateAction => 'Create vault';

  @override
  String get vaultOpenAction => 'Open';

  @override
  String get vaultRenameAction => 'Rename vault';

  @override
  String get vaultMoveAction => 'Move vault';

  @override
  String get vaultCopyPathAction => 'Copy path';

  @override
  String get vaultCopyIdAction => 'Copy vault ID';

  @override
  String get vaultRemoveAction => 'Remove from list';

  @override
  String get vaultActiveBadge => 'Open';

  @override
  String get vaultCreatedNotice => 'Vault created';

  @override
  String get vaultRenamedNotice => 'Vault renamed';

  @override
  String get vaultMovedNotice => 'Vault moved';

  @override
  String get vaultManagerEmpty =>
      'No vaults yet. Open a folder or create a new vault.';

  @override
  String get vaultRenameTitle => 'Rename vault';

  @override
  String get vaultMoveTitle => 'Move vault';

  @override
  String get vaultMoveParentLabel => 'New parent folder';

  @override
  String get vaultExistsError => 'A folder with that name already exists.';

  @override
  String get vaultPathLabel => 'Path';

  @override
  String get editorModeLive => 'Live Preview';

  @override
  String get editorModeSource => 'Source';

  @override
  String get tabMenuStack => 'Stack tabs';

  @override
  String get tabMenuUnstack => 'Unstack tabs';

  @override
  String get openInNewTab => 'Open in new tab';

  @override
  String get openToRight => 'Open to the right';

  @override
  String get revealInFilesystem => 'Reveal in file system';

  @override
  String get openInDefaultApp => 'Open in default app';

  @override
  String get searchInFolder => 'Search in folder';

  @override
  String get trashSelected => 'Move selected to trash';

  @override
  String get moveSelected => 'Move selected to folder…';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String confirmDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get confirmDeleteBody => 'The file will be moved to the vault trash.';

  @override
  String get deletePermanently => 'Delete permanently';

  @override
  String get settingsTrashBehavior => 'Deleted files';

  @override
  String get settingsTrashVault => 'Move to vault trash (.trash)';

  @override
  String get settingsTrashPermanent => 'Delete permanently';

  @override
  String get settingsConfirmDelete => 'Confirm file deletion';

  @override
  String get slashHeading1 => 'Heading 1';

  @override
  String get slashHeading2 => 'Heading 2';

  @override
  String get slashBulletList => 'Bulleted list';

  @override
  String get slashNumberedList => 'Numbered list';

  @override
  String get slashTaskList => 'Task list';

  @override
  String get slashQuote => 'Quote';

  @override
  String get slashCallout => 'Callout';

  @override
  String get slashCodeBlock => 'Code block';

  @override
  String get slashTable => 'Table';

  @override
  String get slashDivider => 'Divider';

  @override
  String get slashInternalLink => 'Internal link';

  @override
  String get pinnedNoteTitle => 'Pinned note';

  @override
  String get calloutTitle => 'Callout';

  @override
  String get copyCode => 'Copy code';

  @override
  String get searchSortRelevance => 'Relevance';

  @override
  String get searchSortFileName => 'File name (A to Z)';

  @override
  String get searchSortModifiedNew => 'Modified (new to old)';

  @override
  String get searchSortModifiedOld => 'Modified (old to new)';

  @override
  String get searchMatchCase => 'Match case';

  @override
  String get searchRegex => 'Regular expression';

  @override
  String get searchCollapse => 'Collapse results';

  @override
  String get searchExplain => 'Explain search terms';

  @override
  String get searchCopy => 'Copy search results';

  @override
  String get searchSave => 'Bookmark search';

  @override
  String get searchSaved => 'Saved searches';

  @override
  String searchResultsCount(int count, String ms) {
    return '$count results · $ms ms';
  }

  @override
  String get searchExplainTitle => 'How this query is read';

  @override
  String get searchExplainFilter => 'Filter';

  @override
  String get searchExplainPhrase => 'Exact phrase';

  @override
  String get searchExplainRegex => 'Regular expression';

  @override
  String get searchExplainNegation => 'Excluded term';

  @override
  String get searchExplainOr => 'Either side';

  @override
  String get searchExplainTerm => 'Search term';

  @override
  String get searchExplainProperty => 'Property';

  @override
  String get searchExplainTask => 'Task filter';

  @override
  String get commandPinned => 'Pinned';

  @override
  String get commandPinCommand => 'Pin command';

  @override
  String get commandUnpinCommand => 'Unpin command';

  @override
  String quickCreate(String name) {
    return 'Create \"$name\"';
  }

  @override
  String get quickFileMenu => 'File actions';

  @override
  String get renameDialogTitleExisting => 'Rename note';

  @override
  String get clearHistory => 'Clear';

  @override
  String get saveLayout => 'Save layout';

  @override
  String get layoutNameHint => 'Layout name';

  @override
  String get loadLayout => 'Load';

  @override
  String get deleteLayout => 'Delete layout';

  @override
  String get noSavedLayouts => 'No saved layouts yet.';

  @override
  String get layoutSaved => 'Layout saved';

  @override
  String get layoutLoaded => 'Layout loaded';

  @override
  String get workspaceLayoutsTitle => 'Workspace layouts';

  @override
  String get settingsHotkeys => 'Hotkeys';

  @override
  String get settingsCorePlugins => 'Core plugins';

  @override
  String get settingsPlugins => 'Community plugins';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsSearchHint => 'Search settings…';

  @override
  String get settingsNoResults => 'No settings match';

  @override
  String get settingsVersion => 'Version';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get settingsThemeNeomodern => 'Neomodern (Monokrom + REC)';

  @override
  String get settingsEditorLiveDefault => 'Default editing mode';

  @override
  String get settingsEditorLivePreview => 'Live Preview';

  @override
  String get settingsEditorSource => 'Source';

  @override
  String get settingsAboutText =>
      'Locus — local-first Markdown knowledge graph with typed relations.';

  @override
  String get settingsPluginCenterHint =>
      'Enable, disable and configure sandboxed plugins from the plugin manager.';

  @override
  String get settingsOpenPluginManager => 'Open plugin manager';

  @override
  String get settingsInterface => 'Interface';

  @override
  String get mobileBack => 'Back';

  @override
  String get mobileForward => 'Forward';

  @override
  String get mobileMore => 'More options';

  @override
  String get mobileTabs => 'Tabs';

  @override
  String get mobileEditorBold => 'Bold';

  @override
  String get mobileFormattingTooltip => 'Formatting';

  @override
  String get mobileCursorIndentTooltip => 'Cursor & indent';

  @override
  String get mobileHideKeyboard => 'Hide keyboard';

  @override
  String get mobileInsert => 'Insert';

  @override
  String get mobileItalic => 'Italic';

  @override
  String get mobileChecklist => 'Checklist';

  @override
  String get mobileQuote => 'Quote';

  @override
  String get mobileInlineCode => 'Inline code';

  @override
  String get mobileStrikethrough => 'Strikethrough';

  @override
  String get mobileHighlight => 'Highlight';

  @override
  String get mobileMoveLeft => 'Move left';

  @override
  String get mobileMoveRight => 'Move right';

  @override
  String get mobileMoveUp => 'Move up';

  @override
  String get mobileMoveDown => 'Move down';

  @override
  String get mobileOutdent => 'Outdent';

  @override
  String get mobileIndent => 'Indent';

  @override
  String get mobileToggleMode => 'Toggle Live Preview / Source';

  @override
  String get mobileFind => 'Find in note';

  @override
  String get undoLabel => 'Undo';

  @override
  String get redoLabel => 'Redo';

  @override
  String get pluginInstallFolder => 'Install from folder';

  @override
  String get pluginInstallZip => 'Install from .zip';

  @override
  String get pluginUninstall => 'Uninstall';

  @override
  String pluginUninstallConfirm(String name) {
    return 'Uninstall plugin \"$name\"?';
  }

  @override
  String pluginInstalled(String name) {
    return 'Installed plugin: $name';
  }

  @override
  String get settingsThemeSystem => 'System (auto)';

  @override
  String get settingsThemeImport => 'Import JSON theme';

  @override
  String settingsThemeImported(String name) {
    return 'Theme imported: $name';
  }

  @override
  String settingsThemeImportError(String error) {
    return 'Could not import theme: $error';
  }

  @override
  String get settingsThemeDelete => 'Delete theme';

  @override
  String get settingsThemeCustom => 'Custom';

  @override
  String get settingsThemeVaultRequired =>
      'Open a local vault to import custom themes.';

  @override
  String get pluginInstall => 'Install';

  @override
  String get pluginBundledCatalogTitle => 'Official Bundled Plugins (API v2)';

  @override
  String get settingsEditorDefaultView => 'Default view for notes';

  @override
  String get settingsEditorViewEdit => 'Editing (Live Preview)';

  @override
  String get settingsEditorViewReading => 'Reading view';

  @override
  String get quickNotesTitle => 'Quick notes';

  @override
  String get quickNotesPlaceholder => 'Take a note...';

  @override
  String get quickNotesPinned => 'Pinned';

  @override
  String get quickNotesOthers => 'Others';

  @override
  String get quickNotesChecklist => 'Checklist';

  @override
  String get quickNotesPhoto => 'Photo';

  @override
  String get pdfCitePage => 'Cite page';

  @override
  String get pdfOpenExternal => 'Open externally';

  @override
  String get mediaRecordVoice => 'Record voice';

  @override
  String get mediaStopRecording => 'Stop recording';

  @override
  String get mediaCapturePhoto => 'Take photo';

  @override
  String get mediaInsertTimestamp => 'Insert timestamp';

  @override
  String get mediaPlay => 'Play';

  @override
  String get mediaPause => 'Pause';

  @override
  String get rssTitle => 'RSS Reader';

  @override
  String get rssAllItems => 'All items';

  @override
  String get rssUnread => 'Unread';

  @override
  String get rssStarred => 'Starred';

  @override
  String get rssFeeds => 'Feeds';

  @override
  String get rssAddFeed => 'Add feed';

  @override
  String get rssRefreshAll => 'Refresh all';

  @override
  String get rssRules => 'Rules';

  @override
  String get rssOpml => 'OPML';

  @override
  String get rssSearchHint => 'Search articles...';

  @override
  String get rssRichHtml => 'Rich HTML';

  @override
  String get rssMarkdownView => 'Markdown';

  @override
  String get rssOpenInBrowser => 'Open in browser';

  @override
  String get rssFetchFullText => 'Fetch full text';

  @override
  String get rssSaveToVault => 'Save to vault';

  @override
  String get rssOpenSavedNote => 'Open note';

  @override
  String get rssQuoteToNote => 'Quote to note';

  @override
  String get rssMarkRead => 'Mark as read';

  @override
  String get rssMarkUnread => 'Mark as unread';

  @override
  String get rssStar => 'Star';

  @override
  String get rssUnstar => 'Unstar';

  @override
  String get rssNoFeeds => 'No feeds yet. Add a feed or import an OPML file.';

  @override
  String get rssNoItems => 'No articles match this filter.';

  @override
  String get rssSelectItem => 'Select an article to read.';

  @override
  String get rssFeedUrlHint => 'Website, RSS, Atom, JSON Feed, or YouTube URL';

  @override
  String get rssFolderHint => 'Folder (optional)';

  @override
  String get rssTargetFolderHint => 'Vault target folder';

  @override
  String get rssAutoSaveMode => 'Auto-save mode';

  @override
  String get rssModeManual => 'Manual (read only)';

  @override
  String get rssModeStar => 'Star to vault';

  @override
  String get rssModeRules => 'Rule-based auto-save';

  @override
  String get rssModeDigest => 'Daily digest';

  @override
  String get rssFetchFullTextOpt => 'Fetch full text on save';

  @override
  String get rssDownloadImagesOpt => 'Archive images locally';

  @override
  String get rssAddRule => 'Add rule';

  @override
  String get rssRuleNameHint => 'Rule name';

  @override
  String get rssRulePatternHint => 'Keyword or regex pattern';

  @override
  String get rssRuleRegex => 'Use regex';

  @override
  String get rssRuleTagsHint => 'Tags (comma separated)';

  @override
  String get rssOpmlImport => 'Import OPML';

  @override
  String get rssOpmlExport => 'Export OPML';

  @override
  String get rssPodcastPlay => 'Play episode';

  @override
  String get rssQuoteDialogTitle => 'Send quote to note';

  @override
  String get rssQuoteHint => 'Edit or trim quote text...';

  @override
  String get rssSendQuote => 'Insert quote';

  @override
  String get tabMenuCloseAll => 'Close all tabs';

  @override
  String get vaultSafetyTitle => 'Backup & health';

  @override
  String get vaultSafetyDescription =>
      'Back up notes, attachments, themes and plugins. Restores always create a new vault folder and never overwrite the current vault.';

  @override
  String get vaultBackupAction => 'Back up vault';

  @override
  String get vaultRestoreAction => 'Restore from backup…';

  @override
  String get vaultHealthAction => 'Check vault health';

  @override
  String get vaultBackupRequiresVault => 'Open a local vault first.';

  @override
  String get vaultBackupSuccessTitle => 'Backup created';

  @override
  String vaultBackupSummary(int files, String size) {
    return '$files files · $size';
  }

  @override
  String vaultBackupSkippedSymlinks(int count) {
    return '$count symbolic links skipped';
  }

  @override
  String vaultRestoredNotice(String name) {
    return 'Restored as a new vault: $name';
  }

  @override
  String get vaultHealthTitle => 'Vault health';

  @override
  String vaultHealthSummary(int notes, int files) {
    return '$notes notes · $files files';
  }

  @override
  String vaultHealthBrokenLinks(int count) {
    return 'Broken links: $count';
  }

  @override
  String vaultHealthMissingAttachments(int count) {
    return 'Missing attachments: $count';
  }

  @override
  String vaultHealthOrphans(int count) {
    return 'Orphan notes: $count';
  }

  @override
  String vaultHealthEmptyNotes(int count) {
    return 'Empty notes: $count';
  }

  @override
  String get vaultHealthNoIssues =>
      'No broken links, missing attachments, orphan or empty notes found.';

  @override
  String get vaultHealthIssueBrokenLink => 'Broken link';

  @override
  String get vaultHealthIssueMissingAttachment => 'Missing attachment';

  @override
  String get vaultHealthIssueOrphan => 'Orphan note';

  @override
  String get vaultHealthIssueEmpty => 'Empty note';

  @override
  String vaultHealthMoreIssues(int count) {
    return '…and $count more';
  }

  @override
  String get pdfZoomOut => 'Zoom out';

  @override
  String get pdfZoomIn => 'Zoom in';

  @override
  String get pdfTextView => 'Text view';

  @override
  String get pdfHighlightMode => 'Highlight';

  @override
  String get pdfHighlightModeHint => 'Drag on the page to highlight a passage.';

  @override
  String get pdfHighlights => 'Highlights';

  @override
  String get pdfNoHighlights =>
      'No highlights yet. Turn on Highlight and drag on the page.';

  @override
  String get pdfHighlightQuote => 'Quote (optional)';

  @override
  String get pdfHighlightNote => 'Note (optional)';

  @override
  String get pdfHighlightDelete => 'Delete highlight';

  @override
  String pdfHighlightGoToPage(int page) {
    return 'Page $page';
  }

  @override
  String get pdfHighlightSendToNote => 'Send to note';

  @override
  String get pdfHighlightAdded => 'Highlight sent to note';

  @override
  String get settingsTrashSystem => 'OS System Trash';

  @override
  String get settingsCheckUpdates => 'Check for updates';

  @override
  String get settingsCheckUpdatesDesc =>
      'Check GitHub Releases for a newer version of Locus';

  @override
  String settingsThemeDeleteConfirm(String name) {
    return 'Delete custom theme \"$name\"?';
  }

  @override
  String get shortcutPressKeys => 'Press a key combination…';

  @override
  String shortcutConflictWarning(String command) {
    return 'Already assigned to: $command';
  }

  @override
  String get shortcutClear => 'Clear';

  @override
  String get shortcutResetSingle => 'Reset';

  @override
  String get settingsLanguageDesc => 'Interface display language';

  @override
  String get settingsEditorLiveDefaultDesc =>
      'Default editing surface for Markdown notes';

  @override
  String get settingsEditorDefaultViewDesc => 'Mode used when opening a note';

  @override
  String get settingsConfirmDeleteDesc =>
      'Ask for confirmation before deleting notes';

  @override
  String get settingsTrashBehaviorDesc => 'Where deleted files are moved';

  @override
  String get settingsReducedMotionDesc =>
      'Minimize UI animations and transitions';

  @override
  String get vaultHealthFilterAll => 'All';

  @override
  String get vaultHealthCreateNote => 'Create note';

  @override
  String get vaultHealthOpenNote => 'Open note';

  @override
  String get vaultNameRequired => 'Enter a vault name';

  @override
  String get vaultParentRequired => 'Select a parent folder';

  @override
  String get pluginsTabInstalled => 'Installed';

  @override
  String get pluginsTabCatalog => 'Built-in catalog';

  @override
  String get pluginsSearchHint => 'Filter plugins…';

  @override
  String get pluginSettingsToggle => 'Plugin settings';

  @override
  String get relationColSource => 'Source';

  @override
  String get relationColRelation => 'Relation';

  @override
  String get relationColTarget => 'Target';

  @override
  String get relationColCondition => 'Condition';

  @override
  String relationGhostCreateTitle(String name) {
    return 'Create note \"$name\"?';
  }

  @override
  String get relationGhostCreateBody =>
      'This target does not exist yet. Create a new note and open it?';

  @override
  String get updateCancelDownload => 'Cancel download';

  @override
  String get updateDownloadCancelled => 'Download cancelled.';

  @override
  String get updateNetworkError =>
      'Could not reach the update server. Check your internet connection and try again.';

  @override
  String updateDownloadingBytes(String received, String total) {
    return 'Downloading $received / $total';
  }

  @override
  String get updateDownloadingUnknown => 'Downloading…';

  @override
  String get mobileAttachImage => 'Attach image';

  @override
  String get mobileMathBlock => 'Math block (\$\$)';

  @override
  String get mobileH1 => 'Heading 1';

  @override
  String get mobileH2 => 'Heading 2';

  @override
  String get mobileH3 => 'Heading 3';

  @override
  String get mobileBulletList => 'Bullet list';

  @override
  String get mobileNumberedList => 'Numbered list';

  @override
  String get mobileWikiLink => 'Wikilink';

  @override
  String get canvasAddText => 'Text card';

  @override
  String get canvasAddNote => 'Add note';

  @override
  String get canvasAddGroup => 'Group';

  @override
  String get canvasFitView => 'Fit view';

  @override
  String get canvasDeleteSelected => 'Delete selected';

  @override
  String get canvasSearchNotesHint => 'Search notes to add…';

  @override
  String get basesAddColumn => 'New column';

  @override
  String get basesNewNote => 'New note in Base';

  @override
  String get basesUnassigned => 'Unassigned';

  @override
  String get quickNotesAllVault => 'All vault';

  @override
  String get quickNotesInboxOnly => 'Inbox';

  @override
  String get quickNotesEmptyInbox =>
      'Inbox is empty. Capture a quick note above or view the whole vault.';

  @override
  String get rssMarkAllRead => 'Mark all read';

  @override
  String get rssDeleteFeed => 'Delete feed';

  @override
  String get rssRefreshFeed => 'Refresh feed';

  @override
  String get rssExportOpml => 'Export OPML';

  @override
  String get pdfGoToPageTitle => 'Go to page';

  @override
  String get mediaOpenExternal => 'Open in external player';

  @override
  String get mediaVideoExternalHint =>
      'Video playback opens in your system media player.';

  @override
  String get mediaSpeedLabel => 'Speed';

  @override
  String get graphUnlockNode => 'Unlock node';

  @override
  String get graphLockNode => 'Lock node';

  @override
  String localGraphDepth(int depth) {
    return 'Depth $depth';
  }

  @override
  String get tableTools => 'Table tools';

  @override
  String get tableToolsNotInTable =>
      'Place the cursor inside a Markdown table first.';

  @override
  String tableToolsSummary(Object cols, Object rows) {
    return '$rows rows · $cols columns';
  }

  @override
  String get tableColumnAlignment => 'Column alignment';

  @override
  String get tableAlignLeft => 'Left';

  @override
  String get tableAlignCenter => 'Center';

  @override
  String get tableAlignRight => 'Right';

  @override
  String get tableAlignNone => 'Default';

  @override
  String get tableInsertRowBelow => 'Add row';

  @override
  String get tableDeleteRow => 'Delete row';

  @override
  String get tableInsertColumnRight => 'Add column';

  @override
  String get tableDeleteColumn => 'Delete column';

  @override
  String get exportHtml => 'Export as HTML';

  @override
  String get exportPdf => 'Export as PDF';

  @override
  String get printNote => 'Print note';

  @override
  String exportSuccess(String file) {
    return 'Saved: $file';
  }

  @override
  String get replaceTitle => 'Vault-wide find & replace';

  @override
  String get replaceModeFind => 'Find & replace';

  @override
  String get replaceModeTag => 'Rename tag';

  @override
  String get replaceFindLabel => 'Find';

  @override
  String get replaceWithLabel => 'Replace with';

  @override
  String get replaceOldTag => 'Old tag';

  @override
  String get replaceNewTag => 'New tag';

  @override
  String get replaceCaseSensitive => 'Match case';

  @override
  String get replaceWholeWord => 'Whole word';

  @override
  String replacePreviewSummary(int notes, int matches) {
    return '$notes notes · $matches changes';
  }

  @override
  String get replaceEmptyHint => 'Type text to preview vault-wide changes.';

  @override
  String get replaceNoMatches => 'No matches found.';

  @override
  String get replacePreviewEmpty => 'Run a search to preview changes.';

  @override
  String get replaceApply => 'Apply changes';

  @override
  String replaceApplied(int count) {
    return '$count notes updated';
  }

  @override
  String get replaceConfirmTitle => 'Apply vault changes?';

  @override
  String replaceConfirmBody(int notes, int matches) {
    return 'This will update $notes notes ($matches changes). Recovery snapshots are kept.';
  }

  @override
  String replaceMatchesCount(int count) {
    return '$count changes';
  }

  @override
  String get commandGlobalReplace => 'Vault-wide find & replace';

  @override
  String get vaultHealthIssueUnusedAttachment => 'Unused attachment';

  @override
  String vaultHealthUnusedAttachments(int count) {
    return 'Unused attachments: $count';
  }

  @override
  String get vaultHealthTrashAttachment => 'Move to trash';

  @override
  String deleteNoteAttachmentsOption(int count) {
    return 'Also move $count linked attachments to trash';
  }

  @override
  String get historySnapshotLabel => 'Version';

  @override
  String get historyCurrentLabel => 'Current';

  @override
  String get historyNoDiff => 'This version is identical to the current note.';

  @override
  String get extractSelectionToNote => 'Extract selection to new note';

  @override
  String get extractTitle => 'New note title';

  @override
  String get extractNoSelection => 'Select text in edit mode first.';

  @override
  String get extractCreate => 'Extract';

  @override
  String extractSuccess(String title) {
    return 'Created [[$title]]';
  }

  @override
  String get mergeNoteCommand => 'Merge another note…';

  @override
  String get mergeDialogTitle => 'Merge note';

  @override
  String get mergeSelectNote => 'Choose a note to merge';

  @override
  String get mergeDeleteSource => 'Move source note to trash';

  @override
  String mergeSuccess(String title) {
    return 'Merged $title';
  }

  @override
  String get mergeNoNotes => 'No other notes to merge.';

  @override
  String get mergeAction => 'Merge';

  @override
  String get remindersTitle => 'Reminders';

  @override
  String get commandReminders => 'Due tasks & reminders';

  @override
  String get remindersEmpty =>
      'No dated open tasks. Add due:: YYYY-MM-DD or 📅 YYYY-MM-DD to a task.';

  @override
  String remindersDueCount(int count) {
    return '$count due';
  }

  @override
  String get remindersShowAll => 'Show all';

  @override
  String get remindersUpcoming => 'Upcoming';

  @override
  String get remindersOverdue => 'Overdue';

  @override
  String get remindersToday => 'Today';

  @override
  String reminderDue(String task) {
    return 'Task due: $task';
  }

  @override
  String get reminderOpenNote => 'Open note';

  @override
  String get onboardingTitle => 'Welcome to Locus';

  @override
  String get onboardingSubtitle =>
      'Local-first knowledge base for your notes, sources and ideas — nothing leaves your device.';

  @override
  String get onboardingPickVault => 'Choose my vault';

  @override
  String get onboardingPickVaultDesc =>
      'Open an existing Markdown folder on this device.';

  @override
  String get onboardingTrySample => 'Try the sample vault';

  @override
  String get onboardingTrySampleDesc =>
      'Explore with pre-made notes and links, then switch anytime.';

  @override
  String get onboardingImportNotion => 'Import from Notion';

  @override
  String get onboardingImportNotionDesc =>
      'Turn a Notion Export → Markdown & CSV ZIP into a local vault.';

  @override
  String get onboardingSkip => 'Skip for now';

  @override
  String onboardingImportFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String get dropFilesHere => 'Drop files here';

  @override
  String get dropFilesHint =>
      'Markdown becomes a note; images, PDFs and media become attachments.';

  @override
  String droppedAttachmentsImported(int count) {
    return '$count attachments imported';
  }

  @override
  String droppedNotesImported(int count) {
    return '$count notes imported';
  }

  @override
  String droppedImportErrors(int count) {
    return '$count files could not be imported';
  }

  @override
  String get settingsSpellcheckLanguages => 'Active spellcheck languages';

  @override
  String get settingsSpellcheckLanguagesDesc =>
      'A word is accepted when it is valid in any active language.';

  @override
  String get spellcheckAddToDictionary => 'Add to dictionary';

  @override
  String get settingsSpellcheck => 'Spellcheck (Turkish + English)';

  @override
  String get settingsSpellcheckDesc =>
      'Underline unknown words locally with bundled offline dictionaries; no data leaves your device.';

  @override
  String get spellcheckCommand => 'Spellcheck';

  @override
  String get spellcheckEmpty => 'No spelling mistakes found.';

  @override
  String get spellcheckNoSuggestions => 'No suggestions';

  @override
  String get filePreview => 'Preview';

  @override
  String get fileOpenExternal => 'Open in system app';

  @override
  String get fileCopyPath => 'Copy path';

  @override
  String csvSummary(Object cols, Object rows) {
    return '$rows rows · $cols columns';
  }

  @override
  String get csvConvertBase => 'Convert to .base';

  @override
  String csvConvertedBase(Object name) {
    return 'Created $name';
  }

  @override
  String get csvEmpty => 'This CSV file has no rows.';

  @override
  String csvTruncated(Object shown, Object total) {
    return 'Showing first $shown of $total rows.';
  }

  @override
  String get heicConvert => 'Convert to JPEG';

  @override
  String get heicConverting => 'Converting…';

  @override
  String get heicConvertFailed =>
      'Could not decode this HEIC image. Convert it to JPEG first.';

  @override
  String get svgLoadFailed => 'SVG file could not be loaded.';

  @override
  String get docxImportMarkdown => 'Import as Markdown';

  @override
  String get docxImported => 'DOCX imported as a new Markdown note.';

  @override
  String get docxImportFailed => 'Could not import DOCX.';

  @override
  String get docxEmpty => 'This DOCX document has no readable text.';

  @override
  String unknownFileSubtitle(Object size, Object type) {
    return '$type · $size';
  }

  @override
  String get emptyTrash => 'Trash is empty';

  @override
  String get focusMode => 'Focus mode';

  @override
  String get typewriterMode => 'Typewriter scrolling';

  @override
  String get autoPair => 'Auto-pair brackets';

  @override
  String get lockNoteTitle => 'Lock note';

  @override
  String get lockNoteMenu => 'Lock note…';

  @override
  String get lockRemoveMenu => 'Remove note lock';

  @override
  String get lockPassword => 'Password';

  @override
  String get lockConfirmPassword => 'Confirm password';

  @override
  String get lockPasswordMismatch => 'Passwords do not match or are empty.';

  @override
  String get lockLockButton => 'Lock';

  @override
  String get lockLockedDone => 'Note encrypted and locked.';

  @override
  String get lockRemoved => 'Note lock removed.';

  @override
  String get lockFailed => 'Note lock operation failed.';

  @override
  String get lockNoteLockedHint =>
      'This note is encrypted. Enter the password to unlock it for this session.';

  @override
  String get lockWrongPassword => 'Wrong password.';

  @override
  String get lockUnlock => 'Unlock';

  @override
  String get supertagsTitle => 'Supertags';

  @override
  String get supertagsHint =>
      'Tags mapped to empty YAML fields. Example: kitap → yazar, puan, durum';

  @override
  String get supertagsEmpty => 'No supertag schemas defined yet.';

  @override
  String get supertagsClear => 'Clear all';

  @override
  String get supertagsAdd => 'Add / update';

  @override
  String get supertagTagLabel => 'Tag';

  @override
  String get supertagTagHint => 'kitap';

  @override
  String get supertagFieldsLabel => 'Fields (comma separated)';

  @override
  String get supertagFieldsHint => 'yazar, puan, durum';

  @override
  String get supertagAddField => 'Add field';

  @override
  String get smartFoldersTitle => 'Smart folders';

  @override
  String readingTimeShort(Object minutes) {
    return '$minutes min read';
  }

  @override
  String get sketchTitle => 'Sketch';

  @override
  String get sketchDesc =>
      'Pure-Flutter diagram board with .excalidraw compatibility and SVG export.';

  @override
  String get sketchAddBox => 'Box';

  @override
  String get sketchAddEllipse => 'Ellipse';

  @override
  String get sketchAddText => 'Text';

  @override
  String get sketchConnect => 'Connect';

  @override
  String get sketchExportSvg => 'Export SVG';

  @override
  String sketchExported(Object name) {
    return 'Exported $name';
  }

  @override
  String get sketchEditLabel => 'Edit label';

  @override
  String get canvasTidyUp => 'Tidy up';

  @override
  String get canvasOpenBoard => 'Open Canvas';

  @override
  String get pdfHighlightSendToCanvas => 'Add to Canvas';

  @override
  String pdfHighlightAddedToCanvas(Object name) {
    return 'Added to $name';
  }

  @override
  String get homeTitle => 'Home';

  @override
  String get homeModuleDesc =>
      'Customizable dashboard with a writing heatmap, calendar, RSS highlights and quick capture.';

  @override
  String get homeEdit => 'Edit';

  @override
  String get homeDone => 'Done';

  @override
  String get homeDailyNote => 'Daily note';

  @override
  String get homeNewNote => 'Quick note';

  @override
  String get homeAddWidget => 'Add widget';

  @override
  String get homeResetLayout => 'Reset to defaults';

  @override
  String get homeEditHint =>
      'Drag the handle to reorder · resize, hide or remove widgets';

  @override
  String get homeAddWidgetCore => 'Core widgets';

  @override
  String get homeAddWidgetModules => 'Modules & plugins';

  @override
  String get homeEmptyTitle => 'Your home is empty';

  @override
  String get homeEmptyBody => 'Add widgets to shape your calm workspace.';

  @override
  String get homeHiddenBadge => 'Hidden';

  @override
  String get homeWidgetDrag => 'Drag to reorder';

  @override
  String get homeWidgetSpan => 'Width';

  @override
  String homeWidgetSpanLabel(Object span) {
    return '$span column(s)';
  }

  @override
  String get homeWidgetSettings => 'Widget settings';

  @override
  String get homeWidgetSettingsDone => 'Close';

  @override
  String get homeRemoveWidget => 'Remove widget';

  @override
  String get homeHideWidget => 'Hide widget';

  @override
  String get homeShowWidget => 'Show widget';

  @override
  String get homeHeatmapTitle => 'Writing heatmap';

  @override
  String get homeHeatmapDesc =>
      'Daily writing activity with streaks and per-day notes.';

  @override
  String get homeHeatmapSettingsWeeks => 'Weeks shown';

  @override
  String get homeHeatmapStreakLabel => 'Streak';

  @override
  String get homeHeatmapActiveLabel => 'Active days';

  @override
  String get homeHeatmapWeekLabel => 'This week';

  @override
  String homeHeatmapDaysValue(Object count) {
    return '$count days';
  }

  @override
  String homeHeatmapTooltip(Object count, Object date) {
    return '$date · $count notes';
  }

  @override
  String get homeHeatmapNoActivity => 'No activity recorded for this day.';

  @override
  String homeHeatmapNotesTitle(Object count) {
    return '$count notes';
  }

  @override
  String homeHeatmapWords(Object words) {
    return '$words words';
  }

  @override
  String get homeCalendarTitle => 'Calendar';

  @override
  String get homeCalendarDesc =>
      'Mini monthly calendar with daily notes, tasks and dated notes.';

  @override
  String get homeCalendarPrevMonth => 'Previous month';

  @override
  String get homeCalendarToday => 'Today';

  @override
  String get homeCalendarNextMonth => 'Next month';

  @override
  String homeCalendarDayTooltip(Object date) {
    return 'Open $date in calendar';
  }

  @override
  String get homeRecentTitle => 'Recent & bookmarks';

  @override
  String get homeRecentDesc =>
      'Continue where you left off or open a bookmark.';

  @override
  String get homeLimitSetting => 'Item limit';

  @override
  String get homeRecentTabRecent => 'Recent';

  @override
  String get homeRecentTabBookmarks => 'Bookmarks';

  @override
  String get homeRecentEmpty => 'No notes yet.';

  @override
  String get homeBookmarksEmpty => 'No bookmarks yet.';

  @override
  String get homeRssTitle => 'RSS highlights';

  @override
  String get homeRssDesc => 'Starred or unread latest RSS items.';

  @override
  String get homeRssEmpty => 'No feeds or highlights yet.';

  @override
  String get homeRssOpen => 'Open RSS';

  @override
  String get homeCaptureTitle => 'Quick capture';

  @override
  String get homeCaptureDesc =>
      'Capture a thought into Inbox or today\'s daily note without leaving Home.';

  @override
  String get homeCaptureHint => 'Capture something quickly…';

  @override
  String get homeCaptureSubmit => 'Save capture';

  @override
  String get homeCaptureTarget => 'Target';

  @override
  String get homeCaptureTargetInbox => 'Inbox note';

  @override
  String get homeCaptureTargetDaily => 'Daily note';

  @override
  String get homeCaptureSavedInbox => 'Saved to Inbox';

  @override
  String get homeCaptureSavedDaily => 'Saved to daily note';

  @override
  String get homeTasksTitle => 'Open tasks';

  @override
  String get homeTasksDesc =>
      'Open [ ] tasks from your vault; check them off right here.';

  @override
  String get homeTasksEmpty => 'No open tasks.';

  @override
  String get homeVaultHealthTitle => 'Vault pulse';

  @override
  String get homeVaultHealthDesc =>
      'Note count, broken links and orphans at a glance.';

  @override
  String get homeVaultHealthNotes => 'Notes';

  @override
  String get homeVaultHealthBroken => 'Broken links';

  @override
  String get homeVaultHealthOrphans => 'Orphans';

  @override
  String get homeVaultHealthOpen => 'Open vault health';

  @override
  String get homeConceptTitle => 'Concept spotlight';

  @override
  String get homeConceptDesc =>
      'A connected concept from today\'s vault with graph and recall shortcuts.';

  @override
  String get homeConceptEmpty => 'No connected concept to spotlight yet.';

  @override
  String get homeConceptGraph => 'Focus graph';

  @override
  String get homeConceptRecall => 'Active Recall';

  @override
  String homeConceptLinks(Object count) {
    return '$count links';
  }

  @override
  String get homeConceptBasis => 'basis';

  @override
  String get homeConceptException => 'exception';

  @override
  String get settingsOpenHomeOnStartup => 'Open Home on startup';

  @override
  String get settingsOpenHomeOnStartupDesc =>
      'Start new local vaults on the Home dashboard instead of a note.';

  @override
  String get settingsHomeForNewTab => 'Home in new tabs';

  @override
  String get settingsHomeForNewTabDesc =>
      'New tab button opens the Home dashboard.';

  @override
  String get dictionaryLookupAction => 'Look up in dictionary';

  @override
  String get dictionarySearchHint => 'Search a word';

  @override
  String get dictionaryNotFound => 'Not found in the dictionary.';

  @override
  String dictionaryNotFoundFor(String word) {
    return '“$word” was not found in the dictionary.';
  }

  @override
  String get dictionaryPosNoun => 'noun';

  @override
  String get dictionaryPosVerb => 'verb';

  @override
  String get dictionaryPosAdjective => 'adjective';

  @override
  String get dictionaryPosAdverb => 'adverb';

  @override
  String get dictionarySynonyms => 'Synonyms';

  @override
  String get moduleDictionaryName => 'Dictionary';

  @override
  String get moduleDictionaryDesc =>
      'Offline English dictionary lookup for selected words';

  @override
  String get selectionAddLink => 'Add link';

  @override
  String get selectionAddExternalLink => 'Add external link';

  @override
  String get selectionSearchVault => 'Search vault for selection';

  @override
  String get selectionPastePlain => 'Paste as plain text';

  @override
  String get selectionSuggestLinked => 'Suggest linked note';

  @override
  String get selectionHeadingMenu => 'Heading';

  @override
  String get selectionFormatMenu => 'Format';

  @override
  String get selectionInsertMenu => 'Insert';

  @override
  String get selectionHeadingNormal => 'Normal text';

  @override
  String get selectionFormatBold => 'Bold';

  @override
  String get selectionFormatItalic => 'Italic';

  @override
  String get selectionFormatStrike => 'Strikethrough';

  @override
  String get selectionFormatCode => 'Inline code';

  @override
  String get selectionFormatQuote => 'Quote';

  @override
  String get selectionFormatBulletList => 'Bullet list';

  @override
  String get selectionFormatNumberedList => 'Numbered list';

  @override
  String get selectionFormatTaskList => 'Task list';

  @override
  String get selectionInsertCallout => 'Callout';

  @override
  String get selectionInsertMath => 'Math block';

  @override
  String get selectionInsertTable => 'Table';

  @override
  String get selectionInsertCodeBlock => 'Code block';

  @override
  String get selectionInsertDivider => 'Divider';

  @override
  String get selectionSourceNotFound =>
      'Selection could not be matched to the note source.';

  @override
  String get linkNoteDialogTitle => 'Link to note';

  @override
  String get linkNoteDialogLabel => 'Note name';

  @override
  String get externalLinkDialogTitle => 'Add external link';

  @override
  String get externalLinkUrlLabel => 'URL';

  @override
  String get linkedNoteSuggestionsTitle => 'Suggested linked notes';

  @override
  String get linkedNoteNoSuggestions => 'No matching notes found.';

  @override
  String get vaultSwitcherTooltip => 'Switch vault';

  @override
  String get vaultRecent => 'Recent vaults';

  @override
  String statusCharacters(Object count) {
    return '$count characters';
  }

  @override
  String get fileStatsTitle => 'File statistics';

  @override
  String get fileStatsWords => 'Words';

  @override
  String get fileStatsCharacters => 'Characters';

  @override
  String get fileStatsReadingTime => 'Reading time';

  @override
  String get fileStatsSize => 'File size';

  @override
  String get fileStatsCreated => 'Created';

  @override
  String get fileStatsModified => 'Modified';

  @override
  String get fileStatsBacklinks => 'Backlinks';

  @override
  String get fileStatsOutgoing => 'Outgoing links';

  @override
  String get fileStatsPath => 'Path';

  @override
  String fileStatsReadingMinutes(Object minutes) {
    return '$minutes min';
  }

  @override
  String get tabMenuOptions => 'Tab options';

  @override
  String get tabMenuBookmarkTabs => 'Bookmark tabs…';

  @override
  String get noteMenuChangeIcon => 'Change note icon';

  @override
  String get copyRelativePath => 'Copy relative path';

  @override
  String get copyAbsolutePath => 'Copy absolute path';

  @override
  String get openInLocalGraph => 'Open in linked view';

  @override
  String get showInExplorer => 'Show in explorer';

  @override
  String get noteIconPickerTitle => 'Choose note icon';

  @override
  String get noteIconClear => 'Remove icon';

  @override
  String get noteIconCustomHint => 'Emoji or short text';

  @override
  String get noteIconApply => 'Apply';

  @override
  String get externalLinkTextLabel => 'Link text';

  @override
  String settingsModuleContributions(int commands, int views) {
    return '$commands commands · $views views';
  }

  @override
  String get settingsModuleSettings => 'Module settings';

  @override
  String get settingsModuleCommands => 'Commands & shortcuts';

  @override
  String settingsModuleCommandsFor(String name) {
    return 'Commands & shortcuts · $name';
  }

  @override
  String get settingsOpenInHotkeys => 'Open in Hotkeys';

  @override
  String get pluginSafeMode => 'Safe mode';

  @override
  String get pluginSafeModeDesc =>
      'Disables all community plugins until you turn safe mode off.';

  @override
  String get pluginSafeModeEnabled =>
      'Safe mode is on — community plugins are disabled.';

  @override
  String get pluginEnableSafeMode => 'Enable safe mode';

  @override
  String get pluginAutoUpdateCheck => 'Auto-update bundled plugins';

  @override
  String get pluginUpdateAvailable => 'Update available';

  @override
  String get pluginUpdate => 'Update';

  @override
  String pluginUpdated(String name, String version) {
    return 'Updated plugin: $name $version';
  }

  @override
  String get pluginDetails => 'Details';

  @override
  String get pluginDetailsTitle => 'Plugin details';

  @override
  String get pluginDataFolder => 'Data folder';

  @override
  String get pluginViewLogs => 'View logs';

  @override
  String get pluginNoLogs => 'No log entries yet';

  @override
  String get pluginRetry => 'Retry';

  @override
  String get pluginMoreActions => 'Plugin actions';

  @override
  String get pluginDetailId => 'ID';

  @override
  String get pluginDetailAuthor => 'Author';

  @override
  String get pluginDetailStatus => 'Status';

  @override
  String get pluginDetailApiVersion => 'API version';

  @override
  String get pluginDetailKeybindings => 'Shortcuts';

  @override
  String get pluginDetailCodeBlocks => 'Code blocks';

  @override
  String get pluginCatalogInstalled => 'Installed';

  @override
  String get mermaidDiagramTitle => 'Mermaid diagram';

  @override
  String get mermaidRenderError => 'Could not render Mermaid diagram';

  @override
  String get mermaidUnsupported => 'This diagram type is not supported yet.';

  @override
  String get mermaidShowSource => 'Show source';

  @override
  String get mermaidHideSource => 'Hide source';

  @override
  String get mermaidResetZoom => 'Reset zoom';

  @override
  String get mermaidFullscreen => 'Fullscreen';

  @override
  String get mermaidExitFullscreen => 'Exit fullscreen';

  @override
  String get mermaidEditSource => 'Edit source';

  @override
  String get mermaidCopySvg => 'Copy SVG';

  @override
  String get mermaidCopySvgDone => 'SVG copied to clipboard';

  @override
  String get mermaidExportSvg => 'Export SVG';

  @override
  String get mermaidExportPng => 'Export PNG';

  @override
  String get mermaidExportSketch => 'Export to Sketch';

  @override
  String mermaidExported(String name) {
    return 'Exported $name';
  }

  @override
  String get mermaidExportFailed => 'Could not export diagram';

  @override
  String get slashMermaid => 'Mermaid diagram';

  @override
  String get settingsModuleNoSettings => 'No settings';

  @override
  String get settingsGraphAmbientMotion => 'Ambient graph motion';

  @override
  String get settingsGraphAmbientMotionDesc =>
      'Gentle variable sway on overview graph nodes. Off by default to avoid idle GPU/CPU wakeups.';

  @override
  String get settingsInlineBacklinks => 'Show backlinks below note';

  @override
  String get settingsInlineBacklinksDesc =>
      'Show a collapsible backlinks section at the end of the reading view.';

  @override
  String get moduleRandomName => 'Random note';

  @override
  String get moduleRandomDesc => 'Open a random note from the current vault.';

  @override
  String get commandRandomNote => 'Open random note';

  @override
  String get panelFootnotes => 'Footnotes';

  @override
  String get splitNoteCommand => 'Split note…';

  @override
  String get splitNoteTitle => 'Split note';

  @override
  String get splitAtCursor => 'At cursor';

  @override
  String get splitAtHeadingHint => 'Choose where to split';

  @override
  String get splitNoTargets => 'Place the cursor or add a heading to split.';

  @override
  String get splitEmptyAfter => 'There is no content after the split point.';

  @override
  String splitSuccess(String title) {
    return 'Split into [[$title]]';
  }

  @override
  String get openSlidesCommand => 'Start slideshow';

  @override
  String get slidesTitle => 'Slides';

  @override
  String get slidesNoSlides => 'No slides found. Separate slides with ---.';

  @override
  String get slidesPrev => 'Previous slide';

  @override
  String get slidesNext => 'Next slide';

  @override
  String slidesCounter(int current, int total) {
    return '$current / $total';
  }

  @override
  String get uniqueNoteCommand => 'Create unique note';

  @override
  String get uniqueNoteGroup => 'Unique note';

  @override
  String get uniqueNoteDesc =>
      'Create a Zettelkasten-style note with a YYYYMMDDHHmm title and optional template.';

  @override
  String get uniqueNoteDialogTitle => 'Unique note';

  @override
  String get uniqueNoteTemplate => 'Template';

  @override
  String get uniqueNoteBlankTemplate => 'Blank';

  @override
  String get pluginNotInstalled => 'Not installed';

  @override
  String get pluginExperimental => 'Experimental';

  @override
  String get collapseSection => 'Collapse section';

  @override
  String get expandSection => 'Expand section';

  @override
  String get calendarTitle => 'Calendar';

  @override
  String get calendarModuleDesc =>
      'Full-screen month, week and agenda view of notes, tasks and calendar subscriptions.';

  @override
  String get calendarViewMonth => 'Month';

  @override
  String get calendarViewWeek => 'Week';

  @override
  String get calendarViewAgenda => 'Agenda';

  @override
  String get calendarPrevious => 'Previous';

  @override
  String get calendarNext => 'Next';

  @override
  String get calendarToday => 'Today';

  @override
  String get calendarAdd => 'Add entry';

  @override
  String get calendarQuickAddTitle => 'New calendar entry';

  @override
  String get calendarQuickAddTask => 'Task';

  @override
  String get calendarQuickAddNote => 'Note';

  @override
  String get calendarQuickAddTitleLabel => 'Title';

  @override
  String get calendarQuickAddTime => 'Time (HH:MM, optional)';

  @override
  String get calendarQuickAddType => 'Template';

  @override
  String get calendarTemplateNote => 'Note';

  @override
  String get calendarTemplateLecture => 'Lecture';

  @override
  String get calendarTemplateMeeting => 'Meeting';

  @override
  String get calendarTemplateExam => 'Exam';

  @override
  String get calendarQuickAddSave => 'Add';

  @override
  String get calendarQuickAddTaskAdded => 'Task added to the daily note';

  @override
  String get calendarQuickAddNoteCreated => 'Context note created';

  @override
  String get calendarDailyNote => 'Daily note';

  @override
  String get calendarOpenDailyNote => 'Open daily note';

  @override
  String get calendarNoEvents => 'No entries for this day.';

  @override
  String get calendarAgendaEmpty => 'No upcoming entries.';

  @override
  String get calendarAllDay => 'All day';

  @override
  String get calendarTaskSource => 'Task';

  @override
  String get calendarFrontmatterSource => 'Note field';

  @override
  String get calendarExternalSource => 'Subscription';

  @override
  String get calendarCompleteTask => 'Mark task complete';

  @override
  String get calendarRescheduleHint => 'Drag to another day to reschedule';

  @override
  String get calendarSources => 'Calendar sources';

  @override
  String get calendarSubscriptions => 'Subscriptions (.ics)';

  @override
  String get calendarAddSubscription => 'Add subscription';

  @override
  String get calendarSubscriptionName => 'Name';

  @override
  String get calendarSubscriptionUrl => 'ICS URL';

  @override
  String get calendarSubscriptionRefresh => 'Refresh';

  @override
  String get calendarSubscriptionRemove => 'Remove';

  @override
  String get calendarSubscriptionEmpty =>
      'No external calendar subscriptions yet.';

  @override
  String get calendarSubscriptionRealVaultHint =>
      'Subscriptions are stored in the vault\'s .locus/calendar folder.';

  @override
  String get calendarSubscriptionRefreshAll => 'Refresh all';

  @override
  String get calendarSubscriptionInvalidUrl => 'Enter a valid http(s) URL';

  @override
  String get calendarSubscriptionAdded => 'Subscription added';

  @override
  String get calendarSubscriptionRemoved => 'Subscription removed';

  @override
  String calendarSubscriptionRefreshed(Object count) {
    return 'Refreshed: $count events';
  }

  @override
  String calendarSubscriptionRefreshError(Object message) {
    return 'Could not refresh: $message';
  }

  @override
  String get calendarExportIcs => 'Export .ics';

  @override
  String calendarExportDone(Object path) {
    return 'Exported to $path';
  }

  @override
  String get calendarExportFailed => 'Could not export calendar';

  @override
  String get calendarEventDialogCreateNote => 'Create note';

  @override
  String get calendarEventDialogLocation => 'Location';

  @override
  String get calendarEventDialogCalendar => 'Calendar';

  @override
  String get calendarMoveFailed => 'Could not move entry';

  @override
  String get calendarCompleteFailed => 'Could not complete task';

  @override
  String get calendarSelectedDay => 'Selected day';

  @override
  String get calendarNoSourcesHint =>
      'Local notes, tasks and dated fields are always included.';

  @override
  String get settingsAi => 'AI access';

  @override
  String get settingsAiDesc =>
      'Local MCP bridge that lets external AI clients read your vault and propose or apply changes under your control.';

  @override
  String get mcpEnable => 'Enable AI access (MCP)';

  @override
  String get mcpEnableDesc =>
      'Master switch. When off, the local bridge socket is closed and no client can connect.';

  @override
  String get mcpStatusRunning => 'Bridge running';

  @override
  String get mcpStatusStopped => 'Bridge stopped';

  @override
  String mcpEndpointLabel(String path) {
    return 'Endpoint: $path';
  }

  @override
  String get mcpDefaultModeHint =>
      'New clients always start in Proposer mode: they can read and suggest changes, but every write waits for your approval.';

  @override
  String get mcpClients => 'Approved clients';

  @override
  String get mcpNoClients => 'No AI clients approved yet.';

  @override
  String get mcpClientName => 'Client name';

  @override
  String get mcpAddClient => 'Add client';

  @override
  String get mcpRevoke => 'Revoke';

  @override
  String get mcpUnrevoke => 'Re-enable';

  @override
  String get mcpRemove => 'Remove';

  @override
  String get mcpRevoked => 'Revoked';

  @override
  String get mcpModeReader => 'Reader';

  @override
  String get mcpModeProposer => 'Proposer';

  @override
  String get mcpModeWriter => 'Writer';

  @override
  String get mcpModeReaderDesc =>
      'Read-only access to notes, search and graph relations.';

  @override
  String get mcpModeProposerDesc =>
      'Can read and suggest edits; every change waits for your approval in Locus.';

  @override
  String get mcpModeWriterDesc =>
      'Can write, rename and trash notes directly, with snapshots and undo.';

  @override
  String get mcpWriteScope => 'Write scope folders';

  @override
  String get mcpWriteScopeHint =>
      'Comma-separated vault folders (for example: Inbox, Ders). Empty means the whole vault.';

  @override
  String get mcpPendingConnections => 'Pending connection requests';

  @override
  String get mcpNoPendingConnections => 'No pending connection requests.';

  @override
  String mcpPendingConnectionItem(String name) {
    return '$name requests access';
  }

  @override
  String get mcpApprove => 'Approve';

  @override
  String get mcpReject => 'Reject';

  @override
  String get mcpProposals => 'Pending edit proposals';

  @override
  String get mcpNoProposals => 'No pending proposals.';

  @override
  String get mcpAccept => 'Accept';

  @override
  String mcpProposalBy(String name) {
    return 'Proposed by $name';
  }

  @override
  String get mcpResolvedProposals => 'Resolved proposals';

  @override
  String get mcpProposalAccepted => 'Accepted';

  @override
  String get mcpProposalRejected => 'Rejected';

  @override
  String get mcpProposalFailed => 'Failed';

  @override
  String get mcpProposalKindEdit => 'Edit';

  @override
  String get mcpProposalKindCreate => 'Create note';

  @override
  String get mcpProposalKindAppend => 'Append';

  @override
  String get mcpProposalKindRename => 'Rename / move';

  @override
  String get mcpProposalKindTrash => 'Move to trash';

  @override
  String get mcpAuditLog => 'AI activity';

  @override
  String get mcpNoAudit => 'No AI activity yet.';

  @override
  String get mcpUndo => 'Undo';

  @override
  String get mcpUndoFailed => 'Could not undo this action';

  @override
  String get mcpAttentionConnection =>
      'An AI client is asking to connect to Locus.';

  @override
  String get mcpAttentionProposal =>
      'An AI edit proposal is waiting for approval.';

  @override
  String get mcpOpenSettings => 'Open AI settings';

  @override
  String get mcpShimTitle => 'Connect an AI client';

  @override
  String get mcpShimHint =>
      'Add this command as a local stdio MCP server in your AI client. Locus must be open with this vault loaded:';

  @override
  String mcpShimCommand(String path) {
    return 'locus-mcp --vault $path';
  }

  @override
  String get mcpCopyCommand => 'Copy command';

  @override
  String get mcpCopied => 'Copied';

  @override
  String get mcpTokenTitle => 'Client token created';

  @override
  String get mcpTokenBody =>
      'Copy this token now; it is only shown once. The stdio shim stores it automatically after the first approved connection.';

  @override
  String get mcpSaveFailed => 'Could not update AI access settings';

  @override
  String get mcpScopeWholeVault => 'Whole vault';

  @override
  String mcpScopeFolders(String folders) {
    return 'Write scope: $folders';
  }

  @override
  String get mcpNoActiveEditor => 'No active note editor';

  @override
  String get largeNoteSourceBanner =>
      'Large note opened in Source mode for smooth editing.';

  @override
  String get largeNoteEnableLive => 'Use Live Preview';

  @override
  String get noteConflictTitle => 'Note changed on disk';

  @override
  String get noteConflictAutoMergeReady =>
      'Changes do not overlap and can be merged automatically.';

  @override
  String noteConflictCount(int count) {
    return '$count conflicting section(s) found.';
  }

  @override
  String get noteConflictAutoMerge => 'Auto-merge';

  @override
  String get noteConflictMergeWithMarkers => 'Merge with markers';

  @override
  String get noteConflictViewDiff => 'View diff';

  @override
  String get noteConflictHideDiff => 'Hide diff';

  @override
  String get noteConflictLocalLabel => 'Local (your version)';

  @override
  String get noteConflictExternalLabel => 'External (on disk)';

  @override
  String get splitLivePreviewBadge => 'Live preview';

  @override
  String get splitScrollSyncOn => 'Scroll sync on';

  @override
  String get splitScrollSyncOff => 'Scroll sync off';
}
