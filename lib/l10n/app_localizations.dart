import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('tr'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Locus'**
  String get appTitle;

  /// No description provided for @menuTooltip.
  ///
  /// In en, this message translates to:
  /// **'Vault & settings'**
  String get menuTooltip;

  /// No description provided for @openFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder…'**
  String get openFolder;

  /// No description provided for @reloadFolder.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get reloadFolder;

  /// No description provided for @loadDemoNotes.
  ///
  /// In en, this message translates to:
  /// **'Demo notes'**
  String get loadDemoNotes;

  /// No description provided for @checkForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// No description provided for @updateAvailableTag.
  ///
  /// In en, this message translates to:
  /// **'Update ({tag})'**
  String updateAvailableTag(String tag);

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get languageSystem;

  /// No description provided for @languageTurkish.
  ///
  /// In en, this message translates to:
  /// **'Türkçe'**
  String get languageTurkish;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search notes…'**
  String get searchHint;

  /// No description provided for @searchHintShortcut.
  ///
  /// In en, this message translates to:
  /// **'Search notes… (Ctrl+K)'**
  String get searchHintShortcut;

  /// No description provided for @searchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search notes'**
  String get searchTooltip;

  /// No description provided for @closeSearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearchTooltip;

  /// No description provided for @newNoteTooltip.
  ///
  /// In en, this message translates to:
  /// **'New note (Ctrl+N)'**
  String get newNoteTooltip;

  /// No description provided for @viewAndFiltersTooltip.
  ///
  /// In en, this message translates to:
  /// **'View & filters'**
  String get viewAndFiltersTooltip;

  /// No description provided for @showNotePanelTooltip.
  ///
  /// In en, this message translates to:
  /// **'Show note'**
  String get showNotePanelTooltip;

  /// No description provided for @hideNotePanelTooltip.
  ///
  /// In en, this message translates to:
  /// **'Hide note'**
  String get hideNotePanelTooltip;

  /// No description provided for @viewAndFiltersTitle.
  ///
  /// In en, this message translates to:
  /// **'View & filters'**
  String get viewAndFiltersTitle;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get viewAll;

  /// No description provided for @viewFocus.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get viewFocus;

  /// No description provided for @focusDepthNear.
  ///
  /// In en, this message translates to:
  /// **'Near'**
  String get focusDepthNear;

  /// No description provided for @focusDepthWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get focusDepthWide;

  /// No description provided for @focusBadge.
  ///
  /// In en, this message translates to:
  /// **'Focus · {title}'**
  String focusBadge(String title);

  /// No description provided for @studyModeOff.
  ///
  /// In en, this message translates to:
  /// **'Study mode: Off'**
  String get studyModeOff;

  /// No description provided for @studyModeHideTitles.
  ///
  /// In en, this message translates to:
  /// **'Study: Hide titles'**
  String get studyModeHideTitles;

  /// No description provided for @studyModeHideLinks.
  ///
  /// In en, this message translates to:
  /// **'Study: Hide links'**
  String get studyModeHideLinks;

  /// No description provided for @studyModeHideAll.
  ///
  /// In en, this message translates to:
  /// **'Study: Hide all'**
  String get studyModeHideAll;

  /// No description provided for @revealAllTooltip.
  ///
  /// In en, this message translates to:
  /// **'Show all hidden labels'**
  String get revealAllTooltip;

  /// No description provided for @connectNotesAction.
  ///
  /// In en, this message translates to:
  /// **'Connect notes (L)'**
  String get connectNotesAction;

  /// No description provided for @exitConnectNotesAction.
  ///
  /// In en, this message translates to:
  /// **'Done connecting (L)'**
  String get exitConnectNotesAction;

  /// No description provided for @connectModeBanner.
  ///
  /// In en, this message translates to:
  /// **'Drag from one note to another to link'**
  String get connectModeBanner;

  /// No description provided for @linksSection.
  ///
  /// In en, this message translates to:
  /// **'Links'**
  String get linksSection;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterPlainLinks.
  ///
  /// In en, this message translates to:
  /// **'Plain'**
  String get filterPlainLinks;

  /// No description provided for @tagsSection.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tagsSection;

  /// No description provided for @statsSummary.
  ///
  /// In en, this message translates to:
  /// **'{notes} notes · {links} links'**
  String statsSummary(int notes, int links);

  /// No description provided for @zoomInTooltip.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get zoomInTooltip;

  /// No description provided for @zoomOutTooltip.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get zoomOutTooltip;

  /// No description provided for @fitViewTooltip.
  ///
  /// In en, this message translates to:
  /// **'Fit to screen (F)'**
  String get fitViewTooltip;

  /// No description provided for @newNoteDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'New note'**
  String get newNoteDialogTitle;

  /// No description provided for @newNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Note title (e.g. Separation of Powers)'**
  String get newNoteHint;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @connectDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect notes'**
  String get connectDialogTitle;

  /// No description provided for @loadingTitle.
  ///
  /// In en, this message translates to:
  /// **'Loading notes…'**
  String get loadingTitle;

  /// No description provided for @loadingDetail.
  ///
  /// In en, this message translates to:
  /// **'Reading Markdown files and mapping links.'**
  String get loadingDetail;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not open folder'**
  String get errorTitle;

  /// No description provided for @emptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Markdown notes found'**
  String get emptyTitle;

  /// No description provided for @emptyDetail.
  ///
  /// In en, this message translates to:
  /// **'This folder has no .md files yet. Open another folder or try the demo notes.'**
  String get emptyDetail;

  /// No description provided for @guideBroader.
  ///
  /// In en, this message translates to:
  /// **'Broader'**
  String get guideBroader;

  /// No description provided for @guideNarrower.
  ///
  /// In en, this message translates to:
  /// **'Narrower'**
  String get guideNarrower;

  /// No description provided for @guideBasisCause.
  ///
  /// In en, this message translates to:
  /// **'Basis & cause'**
  String get guideBasisCause;

  /// No description provided for @guideExceptionContrast.
  ///
  /// In en, this message translates to:
  /// **'Exception & contrast'**
  String get guideExceptionContrast;

  /// No description provided for @relParent.
  ///
  /// In en, this message translates to:
  /// **'Broader'**
  String get relParent;

  /// No description provided for @relChild.
  ///
  /// In en, this message translates to:
  /// **'Narrower'**
  String get relChild;

  /// No description provided for @relBasis.
  ///
  /// In en, this message translates to:
  /// **'Basis'**
  String get relBasis;

  /// No description provided for @relCause.
  ///
  /// In en, this message translates to:
  /// **'Cause'**
  String get relCause;

  /// No description provided for @relException.
  ///
  /// In en, this message translates to:
  /// **'Exception'**
  String get relException;

  /// No description provided for @relContrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get relContrast;

  /// No description provided for @noNoteSelected.
  ///
  /// In en, this message translates to:
  /// **'Select a note on the canvas to read or edit it.'**
  String get noNoteSelected;

  /// No description provided for @focusNoteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Focus on this note'**
  String get focusNoteTooltip;

  /// No description provided for @expandPanelTooltip.
  ///
  /// In en, this message translates to:
  /// **'Expand panel'**
  String get expandPanelTooltip;

  /// No description provided for @restorePanelTooltip.
  ///
  /// In en, this message translates to:
  /// **'Restore panel size'**
  String get restorePanelTooltip;

  /// No description provided for @savedLabel.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get savedLabel;

  /// No description provided for @unsavedLabel.
  ///
  /// In en, this message translates to:
  /// **'Editing…'**
  String get unsavedLabel;

  /// No description provided for @savingLabel.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get savingLabel;

  /// No description provided for @connectionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connections ({count})'**
  String connectionsTitle(int count);

  /// No description provided for @addLink.
  ///
  /// In en, this message translates to:
  /// **'Add link'**
  String get addLink;

  /// No description provided for @noConnectionsYet.
  ///
  /// In en, this message translates to:
  /// **'No connections yet.'**
  String get noConnectionsYet;

  /// No description provided for @outgoingLinks.
  ///
  /// In en, this message translates to:
  /// **'Links to'**
  String get outgoingLinks;

  /// No description provided for @incomingLinks.
  ///
  /// In en, this message translates to:
  /// **'Linked from'**
  String get incomingLinks;

  /// No description provided for @targetNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Note title'**
  String get targetNoteHint;

  /// No description provided for @optionalConditionHint.
  ///
  /// In en, this message translates to:
  /// **'Condition or note (optional)'**
  String get optionalConditionHint;

  /// No description provided for @missingNoteBanner.
  ///
  /// In en, this message translates to:
  /// **'This note has not been created yet.'**
  String get missingNoteBanner;

  /// No description provided for @createNoteButton.
  ///
  /// In en, this message translates to:
  /// **'Create note'**
  String get createNoteButton;

  /// No description provided for @emptyNoteBody.
  ///
  /// In en, this message translates to:
  /// **'No content yet. Click Edit to start writing.'**
  String get emptyNoteBody;

  /// No description provided for @editorEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Start writing…'**
  String get editorEmptyHint;

  /// No description provided for @windowMinimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get windowMinimize;

  /// No description provided for @windowMaximize.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get windowMaximize;

  /// No description provided for @windowRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get windowRestore;

  /// No description provided for @linkSuggestionsPrefix.
  ///
  /// In en, this message translates to:
  /// **'Link →'**
  String get linkSuggestionsPrefix;

  /// No description provided for @advancedFrontmatterTooltip.
  ///
  /// In en, this message translates to:
  /// **'Toggle note properties (YAML)'**
  String get advancedFrontmatterTooltip;

  /// No description provided for @removeLinkTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove link'**
  String get removeLinkTooltip;

  /// No description provided for @changeLinkTypeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Change link type'**
  String get changeLinkTypeTooltip;

  /// No description provided for @quickLinkButton.
  ///
  /// In en, this message translates to:
  /// **'[[Link]]'**
  String get quickLinkButton;

  /// No description provided for @quickRelationButton.
  ///
  /// In en, this message translates to:
  /// **'type:: [[ ]]'**
  String get quickRelationButton;

  /// No description provided for @updatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Updates'**
  String get updatesTitle;

  /// No description provided for @updatesManagedByFlathub.
  ///
  /// In en, this message translates to:
  /// **'Updates are managed by Flathub. New versions are installed automatically by Flathub.'**
  String get updatesManagedByFlathub;

  /// No description provided for @checkingUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get checkingUpdates;

  /// No description provided for @updateVersionAvailable.
  ///
  /// In en, this message translates to:
  /// **'Locus {tag} is available'**
  String updateVersionAvailable(String tag);

  /// No description provided for @downloadingProgress.
  ///
  /// In en, this message translates to:
  /// **'Downloading… {percent}%'**
  String downloadingProgress(int percent);

  /// No description provided for @updateVerifiedReady.
  ///
  /// In en, this message translates to:
  /// **'Verified · Ready to install'**
  String get updateVerifiedReady;

  /// No description provided for @updateDownloadedReady.
  ///
  /// In en, this message translates to:
  /// **'Downloaded · Ready to install'**
  String get updateDownloadedReady;

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'You are on the latest version.'**
  String get upToDate;

  /// No description provided for @openInstaller.
  ///
  /// In en, this message translates to:
  /// **'Open installer'**
  String get openInstaller;

  /// No description provided for @downloadUpdate.
  ///
  /// In en, this message translates to:
  /// **'Download update'**
  String get downloadUpdate;

  /// No description provided for @updateRestarting.
  ///
  /// In en, this message translates to:
  /// **'Installing update and restarting…'**
  String get updateRestarting;

  /// No description provided for @updateInstallerOpened.
  ///
  /// In en, this message translates to:
  /// **'System installer opened. Follow the prompts to finish.'**
  String get updateInstallerOpened;

  /// No description provided for @updateManualInstall.
  ///
  /// In en, this message translates to:
  /// **'Downloaded to the opened folder. Finish the installation from there.'**
  String get updateManualInstall;

  /// No description provided for @updateSignatureInvalid.
  ///
  /// In en, this message translates to:
  /// **'The update signature could not be verified. Update refused.'**
  String get updateSignatureInvalid;

  /// No description provided for @checkAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get checkAgain;

  /// No description provided for @recentFolders.
  ///
  /// In en, this message translates to:
  /// **'Recent folders'**
  String get recentFolders;

  /// No description provided for @foldersSection.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get foldersSection;

  /// No description provided for @vaultRootFolder.
  ///
  /// In en, this message translates to:
  /// **'Vault root'**
  String get vaultRootFolder;

  /// No description provided for @folderFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get folderFieldLabel;

  /// No description provided for @hideFolderTooltip.
  ///
  /// In en, this message translates to:
  /// **'Hide folder from graph'**
  String get hideFolderTooltip;

  /// No description provided for @showFolderTooltip.
  ///
  /// In en, this message translates to:
  /// **'Show folder in graph'**
  String get showFolderTooltip;

  /// No description provided for @folderScopeBadge.
  ///
  /// In en, this message translates to:
  /// **'Folder · {folder}'**
  String folderScopeBadge(String folder);

  /// No description provided for @autoArrangeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Auto-arrange layout'**
  String get autoArrangeTooltip;

  /// No description provided for @quickCardTitle.
  ///
  /// In en, this message translates to:
  /// **'New concept card'**
  String get quickCardTitle;

  /// No description provided for @quickCardSummaryHint.
  ///
  /// In en, this message translates to:
  /// **'Core rule or 1-sentence summary (optional)'**
  String get quickCardSummaryHint;

  /// No description provided for @quickLinkedCardTitle.
  ///
  /// In en, this message translates to:
  /// **'New linked concept'**
  String get quickLinkedCardTitle;

  /// No description provided for @relationTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Link type'**
  String get relationTypeLabel;

  /// No description provided for @filesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get filesTooltip;

  /// No description provided for @filesTitle.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get filesTitle;

  /// No description provided for @commandPaletteTitle.
  ///
  /// In en, this message translates to:
  /// **'Command palette'**
  String get commandPaletteTitle;

  /// No description provided for @commandPaletteHint.
  ///
  /// In en, this message translates to:
  /// **'Type a command…'**
  String get commandPaletteHint;

  /// No description provided for @quickSwitcherTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick switcher'**
  String get quickSwitcherTitle;

  /// No description provided for @quickSwitcherHint.
  ///
  /// In en, this message translates to:
  /// **'Jump to a note…'**
  String get quickSwitcherHint;

  /// No description provided for @globalSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'Search in vault'**
  String get globalSearchTitle;

  /// No description provided for @globalSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search notes…'**
  String get globalSearchHint;

  /// No description provided for @contextPanelTitle.
  ///
  /// In en, this message translates to:
  /// **'Note panels'**
  String get contextPanelTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @dailyNoteCommand.
  ///
  /// In en, this message translates to:
  /// **'Open today\'s daily note'**
  String get dailyNoteCommand;

  /// No description provided for @newFromTemplateCommand.
  ///
  /// In en, this message translates to:
  /// **'New note from template…'**
  String get newFromTemplateCommand;

  /// No description provided for @toggleBookmarkCommand.
  ///
  /// In en, this message translates to:
  /// **'Bookmark / remove bookmark'**
  String get toggleBookmarkCommand;

  /// No description provided for @openBookmarksCommand.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get openBookmarksCommand;

  /// No description provided for @newFolderCommand.
  ///
  /// In en, this message translates to:
  /// **'New folder…'**
  String get newFolderCommand;

  /// No description provided for @renameCommand.
  ///
  /// In en, this message translates to:
  /// **'Rename…'**
  String get renameCommand;

  /// No description provided for @moveCommand.
  ///
  /// In en, this message translates to:
  /// **'Move to folder…'**
  String get moveCommand;

  /// No description provided for @deleteToTrashCommand.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get deleteToTrashCommand;

  /// No description provided for @trashTitle.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get trashTitle;

  /// No description provided for @trashEmpty.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty'**
  String get trashEmpty;

  /// No description provided for @restoreCommand.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreCommand;

  /// No description provided for @restoredMessage.
  ///
  /// In en, this message translates to:
  /// **'Restored {path}'**
  String restoredMessage(String path);

  /// No description provided for @trashedMessage.
  ///
  /// In en, this message translates to:
  /// **'Moved to trash: {path}'**
  String trashedMessage(String path);

  /// No description provided for @renameDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get renameDialogTitle;

  /// No description provided for @moveDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Move to folder'**
  String get moveDialogTitle;

  /// No description provided for @newFolderDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolderDialogTitle;

  /// No description provided for @nameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameLabel;

  /// No description provided for @folderPathHint.
  ///
  /// In en, this message translates to:
  /// **'Folder (optional, e.g. Notes/Sub)'**
  String get folderPathHint;

  /// No description provided for @confirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirmLabel;

  /// No description provided for @actionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get actionsLabel;

  /// No description provided for @explorerNoVault.
  ///
  /// In en, this message translates to:
  /// **'Open a vault folder to browse files.'**
  String get explorerNoVault;

  /// No description provided for @searchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get searchNoResults;

  /// No description provided for @searchingLabel.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get searchingLabel;

  /// No description provided for @searchResultCount.
  ///
  /// In en, this message translates to:
  /// **'{count} results'**
  String searchResultCount(int count);

  /// No description provided for @searchHistory.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get searchHistory;

  /// No description provided for @searchClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get searchClearHistory;

  /// No description provided for @searchOperatorsHint.
  ///
  /// In en, this message translates to:
  /// **'Try: tag:hukuk, path:notes, line:(a b), -excluded, /regex/'**
  String get searchOperatorsHint;

  /// No description provided for @commandPaletteEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching commands'**
  String get commandPaletteEmpty;

  /// No description provided for @quickSwitcherEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching notes'**
  String get quickSwitcherEmpty;

  /// No description provided for @settingsGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneral;

  /// No description provided for @settingsFiles.
  ///
  /// In en, this message translates to:
  /// **'Files & links'**
  String get settingsFiles;

  /// No description provided for @settingsEditor.
  ///
  /// In en, this message translates to:
  /// **'Editor'**
  String get settingsEditor;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get settingsShortcuts;

  /// No description provided for @settingsModules.
  ///
  /// In en, this message translates to:
  /// **'Modules'**
  String get settingsModules;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get settingsFontSize;

  /// No description provided for @settingsReducedMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get settingsReducedMotion;

  /// No description provided for @settingsDailyFolder.
  ///
  /// In en, this message translates to:
  /// **'Daily notes folder'**
  String get settingsDailyFolder;

  /// No description provided for @settingsTemplatesFolder.
  ///
  /// In en, this message translates to:
  /// **'Templates folder'**
  String get settingsTemplatesFolder;

  /// No description provided for @settingsBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get settingsBookmarks;

  /// No description provided for @settingsResetShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Reset all shortcuts'**
  String get settingsResetShortcuts;

  /// No description provided for @settingsShortcutHint.
  ///
  /// In en, this message translates to:
  /// **'Click a shortcut to edit it'**
  String get settingsShortcutHint;

  /// No description provided for @settingsModuleEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get settingsModuleEnabled;

  /// No description provided for @settingsModuleRequiredBy.
  ///
  /// In en, this message translates to:
  /// **'Required by: {modules}'**
  String settingsModuleRequiredBy(String modules);

  /// No description provided for @shortcutEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit shortcut'**
  String get shortcutEditTitle;

  /// No description provided for @shortcutPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'e.g. Ctrl+Shift+F'**
  String get shortcutPlaceholder;

  /// No description provided for @shortcutInvalid.
  ///
  /// In en, this message translates to:
  /// **'Shortcut could not be parsed'**
  String get shortcutInvalid;

  /// No description provided for @shortcutSaved.
  ///
  /// In en, this message translates to:
  /// **'Shortcut saved'**
  String get shortcutSaved;

  /// No description provided for @settingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Settings saved'**
  String get settingsSaved;

  /// No description provided for @templateChooserTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a template'**
  String get templateChooserTitle;

  /// No description provided for @templateEmpty.
  ///
  /// In en, this message translates to:
  /// **'No templates found in {folder}'**
  String templateEmpty(String folder);

  /// No description provided for @templateCreatedNote.
  ///
  /// In en, this message translates to:
  /// **'Note created from template'**
  String get templateCreatedNote;

  /// No description provided for @templatesFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get templatesFallbackTitle;

  /// No description provided for @bookmarksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet'**
  String get bookmarksEmpty;

  /// No description provided for @bookmarkAdded.
  ///
  /// In en, this message translates to:
  /// **'Bookmarked'**
  String get bookmarkAdded;

  /// No description provided for @bookmarkRemoved.
  ///
  /// In en, this message translates to:
  /// **'Bookmark removed'**
  String get bookmarkRemoved;

  /// No description provided for @panelBacklinks.
  ///
  /// In en, this message translates to:
  /// **'Backlinks'**
  String get panelBacklinks;

  /// No description provided for @panelOutgoing.
  ///
  /// In en, this message translates to:
  /// **'Outgoing links'**
  String get panelOutgoing;

  /// No description provided for @panelUnlinked.
  ///
  /// In en, this message translates to:
  /// **'Unlinked mentions'**
  String get panelUnlinked;

  /// No description provided for @panelOutline.
  ///
  /// In en, this message translates to:
  /// **'Outline'**
  String get panelOutline;

  /// No description provided for @panelProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get panelProperties;

  /// No description provided for @panelTags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get panelTags;

  /// No description provided for @panelLocalGraph.
  ///
  /// In en, this message translates to:
  /// **'Local graph'**
  String get panelLocalGraph;

  /// No description provided for @panelNoNote.
  ///
  /// In en, this message translates to:
  /// **'Select a note to inspect its connections.'**
  String get panelNoNote;

  /// No description provided for @panelEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get panelEmpty;

  /// No description provided for @panelUnresolved.
  ///
  /// In en, this message translates to:
  /// **'Unresolved links'**
  String get panelUnresolved;

  /// No description provided for @propertyKey.
  ///
  /// In en, this message translates to:
  /// **'Property'**
  String get propertyKey;

  /// No description provided for @propertyValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get propertyValue;

  /// No description provided for @addProperty.
  ///
  /// In en, this message translates to:
  /// **'Add property'**
  String get addProperty;

  /// No description provided for @removeProperty.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeProperty;

  /// No description provided for @propertyAdded.
  ///
  /// In en, this message translates to:
  /// **'Property saved'**
  String get propertyAdded;

  /// No description provided for @propertyRemoved.
  ///
  /// In en, this message translates to:
  /// **'Property removed'**
  String get propertyRemoved;

  /// No description provided for @tagFilterHint.
  ///
  /// In en, this message translates to:
  /// **'Filter tags'**
  String get tagFilterHint;

  /// No description provided for @editorFindHint.
  ///
  /// In en, this message translates to:
  /// **'Find in note'**
  String get editorFindHint;

  /// No description provided for @editorReplaceHint.
  ///
  /// In en, this message translates to:
  /// **'Replace with'**
  String get editorReplaceHint;

  /// No description provided for @editorReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get editorReplace;

  /// No description provided for @editorReplaceAll.
  ///
  /// In en, this message translates to:
  /// **'Replace all'**
  String get editorReplaceAll;

  /// No description provided for @editorFindNext.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get editorFindNext;

  /// No description provided for @editorHistoryTooltip.
  ///
  /// In en, this message translates to:
  /// **'Version history'**
  String get editorHistoryTooltip;

  /// No description provided for @historyTitle.
  ///
  /// In en, this message translates to:
  /// **'Version history'**
  String get historyTitle;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved versions yet'**
  String get historyEmpty;

  /// No description provided for @historyRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get historyRestore;

  /// No description provided for @historyRestored.
  ///
  /// In en, this message translates to:
  /// **'Version restored'**
  String get historyRestored;

  /// No description provided for @historySnapshotAt.
  ///
  /// In en, this message translates to:
  /// **'{date}'**
  String historySnapshotAt(String date);

  /// No description provided for @wordCountLabel.
  ///
  /// In en, this message translates to:
  /// **'{words} words · {chars} chars'**
  String wordCountLabel(int words, int chars);

  /// No description provided for @saveConflict.
  ///
  /// In en, this message translates to:
  /// **'This note changed on disk. Reload before saving again.'**
  String get saveConflict;

  /// No description provided for @wordCountOnly.
  ///
  /// In en, this message translates to:
  /// **'{words} words'**
  String wordCountOnly(int words);

  /// No description provided for @noteConflictReload.
  ///
  /// In en, this message translates to:
  /// **'Reload from disk'**
  String get noteConflictReload;

  /// No description provided for @noteConflictKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep my version'**
  String get noteConflictKeep;

  /// No description provided for @tabsTitle.
  ///
  /// In en, this message translates to:
  /// **'Open tabs'**
  String get tabsTitle;

  /// No description provided for @splitRight.
  ///
  /// In en, this message translates to:
  /// **'Split right'**
  String get splitRight;

  /// No description provided for @splitDown.
  ///
  /// In en, this message translates to:
  /// **'Split down'**
  String get splitDown;

  /// No description provided for @closeTab.
  ///
  /// In en, this message translates to:
  /// **'Close tab'**
  String get closeTab;

  /// No description provided for @workspaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get workspaceTitle;

  /// No description provided for @workspaceEmpty.
  ///
  /// In en, this message translates to:
  /// **'No notes open'**
  String get workspaceEmpty;

  /// No description provided for @commandToggleStudy.
  ///
  /// In en, this message translates to:
  /// **'Cycle study mode'**
  String get commandToggleStudy;

  /// No description provided for @commandToggleView.
  ///
  /// In en, this message translates to:
  /// **'Toggle graph view'**
  String get commandToggleView;

  /// No description provided for @commandFitView.
  ///
  /// In en, this message translates to:
  /// **'Fit graph to view'**
  String get commandFitView;

  /// No description provided for @commandToggleLinkMode.
  ///
  /// In en, this message translates to:
  /// **'Toggle connect mode'**
  String get commandToggleLinkMode;

  /// No description provided for @commandNewNote.
  ///
  /// In en, this message translates to:
  /// **'New note'**
  String get commandNewNote;

  /// No description provided for @commandOpenVault.
  ///
  /// In en, this message translates to:
  /// **'Open vault folder…'**
  String get commandOpenVault;

  /// No description provided for @commandReloadVault.
  ///
  /// In en, this message translates to:
  /// **'Reload vault'**
  String get commandReloadVault;

  /// No description provided for @commandLoadDemo.
  ///
  /// In en, this message translates to:
  /// **'Load demo notes'**
  String get commandLoadDemo;

  /// No description provided for @commandOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get commandOpenSettings;

  /// No description provided for @commandOpenFiles.
  ///
  /// In en, this message translates to:
  /// **'Toggle file explorer'**
  String get commandOpenFiles;

  /// No description provided for @commandToggleContextPanel.
  ///
  /// In en, this message translates to:
  /// **'Toggle note panels'**
  String get commandToggleContextPanel;

  /// No description provided for @commandCheckUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get commandCheckUpdates;

  /// No description provided for @moduleGraphName.
  ///
  /// In en, this message translates to:
  /// **'Concept graph'**
  String get moduleGraphName;

  /// No description provided for @moduleGraphDesc.
  ///
  /// In en, this message translates to:
  /// **'Network, focus lens and recall views'**
  String get moduleGraphDesc;

  /// No description provided for @moduleFilesName.
  ///
  /// In en, this message translates to:
  /// **'File explorer'**
  String get moduleFilesName;

  /// No description provided for @moduleFilesDesc.
  ///
  /// In en, this message translates to:
  /// **'Browse, create, rename, move and trash notes'**
  String get moduleFilesDesc;

  /// No description provided for @moduleSearchName.
  ///
  /// In en, this message translates to:
  /// **'Search & switcher'**
  String get moduleSearchName;

  /// No description provided for @moduleSearchDesc.
  ///
  /// In en, this message translates to:
  /// **'Full-text vault search and quick note switcher'**
  String get moduleSearchDesc;

  /// No description provided for @moduleEditorName.
  ///
  /// In en, this message translates to:
  /// **'Editor'**
  String get moduleEditorName;

  /// No description provided for @moduleEditorDesc.
  ///
  /// In en, this message translates to:
  /// **'Markdown source and reading views, history and bookmarks'**
  String get moduleEditorDesc;

  /// No description provided for @moduleDailyName.
  ///
  /// In en, this message translates to:
  /// **'Daily notes'**
  String get moduleDailyName;

  /// No description provided for @moduleDailyDesc.
  ///
  /// In en, this message translates to:
  /// **'Create and open today\'s note'**
  String get moduleDailyDesc;

  /// No description provided for @moduleTemplatesName.
  ///
  /// In en, this message translates to:
  /// **'Templates'**
  String get moduleTemplatesName;

  /// No description provided for @moduleTemplatesDesc.
  ///
  /// In en, this message translates to:
  /// **'Create notes from template files'**
  String get moduleTemplatesDesc;

  /// No description provided for @moduleCommandsName.
  ///
  /// In en, this message translates to:
  /// **'Command palette'**
  String get moduleCommandsName;

  /// No description provided for @moduleCommandsDesc.
  ///
  /// In en, this message translates to:
  /// **'Run any command from the keyboard'**
  String get moduleCommandsDesc;

  /// No description provided for @modulePanelsName.
  ///
  /// In en, this message translates to:
  /// **'Note panels'**
  String get modulePanelsName;

  /// No description provided for @modulePanelsDesc.
  ///
  /// In en, this message translates to:
  /// **'Backlinks, outgoing links, outline, properties and tags'**
  String get modulePanelsDesc;

  /// No description provided for @moduleBookmarksName.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get moduleBookmarksName;

  /// No description provided for @moduleBookmarksDesc.
  ///
  /// In en, this message translates to:
  /// **'Bookmark notes for quick access'**
  String get moduleBookmarksDesc;

  /// No description provided for @backlinkFrom.
  ///
  /// In en, this message translates to:
  /// **'from {source}'**
  String backlinkFrom(String source);

  /// No description provided for @newPropertyDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Add property'**
  String get newPropertyDialogTitle;

  /// No description provided for @newFolderCreated.
  ///
  /// In en, this message translates to:
  /// **'Folder created'**
  String get newFolderCreated;

  /// No description provided for @renamedTo.
  ///
  /// In en, this message translates to:
  /// **'Renamed to {name}'**
  String renamedTo(String name);

  /// No description provided for @movedTo.
  ///
  /// In en, this message translates to:
  /// **'Moved to {path}'**
  String movedTo(String path);

  /// No description provided for @noteCreated.
  ///
  /// In en, this message translates to:
  /// **'Note created'**
  String get noteCreated;

  /// No description provided for @noChangesLabel.
  ///
  /// In en, this message translates to:
  /// **'No changes'**
  String get noChangesLabel;

  /// No description provided for @openNoteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open note'**
  String get openNoteTooltip;

  /// No description provided for @moduleDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'Module is currently disabled'**
  String get moduleDisabledHint;

  /// No description provided for @providerLabel.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get providerLabel;

  /// No description provided for @pluginsTitle.
  ///
  /// In en, this message translates to:
  /// **'Plugins'**
  String get pluginsTitle;

  /// No description provided for @pluginsReload.
  ///
  /// In en, this message translates to:
  /// **'Reload plugins'**
  String get pluginsReload;

  /// No description provided for @pluginPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get pluginPermissions;

  /// No description provided for @pluginCommands.
  ///
  /// In en, this message translates to:
  /// **'Commands'**
  String get pluginCommands;

  /// No description provided for @pluginViews.
  ///
  /// In en, this message translates to:
  /// **'Views'**
  String get pluginViews;

  /// No description provided for @pluginLogs.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get pluginLogs;

  /// No description provided for @pluginApproveTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow plugin?'**
  String get pluginApproveTitle;

  /// No description provided for @pluginApproveBody.
  ///
  /// In en, this message translates to:
  /// **'{name} requests these permissions:'**
  String pluginApproveBody(String name);

  /// No description provided for @pluginApprove.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get pluginApprove;

  /// No description provided for @pluginEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get pluginEnabled;

  /// No description provided for @pluginNoPlugins.
  ///
  /// In en, this message translates to:
  /// **'No plugins found in .locus/plugins'**
  String get pluginNoPlugins;

  /// No description provided for @pluginOpenView.
  ///
  /// In en, this message translates to:
  /// **'Open view'**
  String get pluginOpenView;

  /// No description provided for @pluginLoaded.
  ///
  /// In en, this message translates to:
  /// **'Loaded'**
  String get pluginLoaded;

  /// No description provided for @pluginNotLoaded.
  ///
  /// In en, this message translates to:
  /// **'Not loaded'**
  String get pluginNotLoaded;

  /// No description provided for @pluginApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get pluginApproved;

  /// No description provided for @pluginDataFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Plugin data is stored in .locus/plugins/{id}/data.json'**
  String pluginDataFolderHint(String id);

  /// No description provided for @pluginRunCommand.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get pluginRunCommand;

  /// No description provided for @pluginSaveSettings.
  ///
  /// In en, this message translates to:
  /// **'Ayarları kaydet'**
  String get pluginSaveSettings;

  /// No description provided for @pluginSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Ayarlar kaydedildi'**
  String get pluginSettingsSaved;

  /// No description provided for @relationQueryTitle.
  ///
  /// In en, this message translates to:
  /// **'Relation query'**
  String get relationQueryTitle;

  /// No description provided for @relationQueryAllTypes.
  ///
  /// In en, this message translates to:
  /// **'All types'**
  String get relationQueryAllTypes;

  /// No description provided for @relationQueryQualifiedOnly.
  ///
  /// In en, this message translates to:
  /// **'Qualified only'**
  String get relationQueryQualifiedOnly;

  /// No description provided for @relationQueryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No relations match'**
  String get relationQueryEmpty;

  /// No description provided for @relationQueryCount.
  ///
  /// In en, this message translates to:
  /// **'{count} relations'**
  String relationQueryCount(int count);

  /// No description provided for @relationQueryFilterHint.
  ///
  /// In en, this message translates to:
  /// **'Filter relations…'**
  String get relationQueryFilterHint;

  /// No description provided for @commandRelationQuery.
  ///
  /// In en, this message translates to:
  /// **'Open relation query'**
  String get commandRelationQuery;

  /// No description provided for @localGraphHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a neighbour to open it'**
  String get localGraphHint;

  /// No description provided for @ribbonFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get ribbonFiles;

  /// No description provided for @ribbonSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get ribbonSearch;

  /// No description provided for @ribbonBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get ribbonBookmarks;

  /// No description provided for @ribbonQuickSwitcher.
  ///
  /// In en, this message translates to:
  /// **'Quick switcher'**
  String get ribbonQuickSwitcher;

  /// No description provided for @ribbonCommands.
  ///
  /// In en, this message translates to:
  /// **'Command palette'**
  String get ribbonCommands;

  /// No description provided for @ribbonGraph.
  ///
  /// In en, this message translates to:
  /// **'Graph view'**
  String get ribbonGraph;

  /// No description provided for @ribbonRelations.
  ///
  /// In en, this message translates to:
  /// **'Relation query'**
  String get ribbonRelations;

  /// No description provided for @ribbonSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get ribbonSettings;

  /// No description provided for @ribbonPlugins.
  ///
  /// In en, this message translates to:
  /// **'Plugins'**
  String get ribbonPlugins;

  /// No description provided for @newTab.
  ///
  /// In en, this message translates to:
  /// **'New tab'**
  String get newTab;

  /// No description provided for @toggleLeftSidebar.
  ///
  /// In en, this message translates to:
  /// **'Toggle left sidebar'**
  String get toggleLeftSidebar;

  /// No description provided for @toggleRightSidebar.
  ///
  /// In en, this message translates to:
  /// **'Toggle right sidebar'**
  String get toggleRightSidebar;

  /// No description provided for @toggleRibbon.
  ///
  /// In en, this message translates to:
  /// **'Toggle ribbon'**
  String get toggleRibbon;

  /// No description provided for @statusBacklinks.
  ///
  /// In en, this message translates to:
  /// **'{count} backlinks'**
  String statusBacklinks(Object count);

  /// No description provided for @statusEditing.
  ///
  /// In en, this message translates to:
  /// **'Editing'**
  String get statusEditing;

  /// No description provided for @statusSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get statusSource;

  /// No description provided for @statusReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get statusReading;

  /// No description provided for @commandNewTab.
  ///
  /// In en, this message translates to:
  /// **'New tab'**
  String get commandNewTab;

  /// No description provided for @commandCloseTab.
  ///
  /// In en, this message translates to:
  /// **'Close current tab'**
  String get commandCloseTab;

  /// No description provided for @commandSplitRight.
  ///
  /// In en, this message translates to:
  /// **'Split right'**
  String get commandSplitRight;

  /// No description provided for @commandSplitDown.
  ///
  /// In en, this message translates to:
  /// **'Split down'**
  String get commandSplitDown;

  /// No description provided for @commandToggleLeft.
  ///
  /// In en, this message translates to:
  /// **'Toggle left sidebar'**
  String get commandToggleLeft;

  /// No description provided for @commandToggleRight.
  ///
  /// In en, this message translates to:
  /// **'Toggle right sidebar'**
  String get commandToggleRight;

  /// No description provided for @commandGraphView.
  ///
  /// In en, this message translates to:
  /// **'Open graph view'**
  String get commandGraphView;

  /// No description provided for @commandBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Open bookmarks'**
  String get commandBookmarks;

  /// No description provided for @commandFiles.
  ///
  /// In en, this message translates to:
  /// **'Show files'**
  String get commandFiles;

  /// No description provided for @sidebarFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get sidebarFiles;

  /// No description provided for @sidebarSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get sidebarSearch;

  /// No description provided for @sidebarBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get sidebarBookmarks;

  /// No description provided for @searchSidebarHint.
  ///
  /// In en, this message translates to:
  /// **'Search notes…'**
  String get searchSidebarHint;

  /// No description provided for @searchEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Type to search this vault.'**
  String get searchEmptyHint;

  /// No description provided for @panelView.
  ///
  /// In en, this message translates to:
  /// **'Panel'**
  String get panelView;

  /// No description provided for @paneEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tabs open. Use the ribbon to open one.'**
  String get paneEmpty;

  /// No description provided for @tabMenuClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get tabMenuClose;

  /// No description provided for @tabMenuPin.
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get tabMenuPin;

  /// No description provided for @tabMenuUnpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get tabMenuUnpin;

  /// No description provided for @tabMenuSplitRight.
  ///
  /// In en, this message translates to:
  /// **'Split right'**
  String get tabMenuSplitRight;

  /// No description provided for @tabMenuSplitDown.
  ///
  /// In en, this message translates to:
  /// **'Split down'**
  String get tabMenuSplitDown;

  /// No description provided for @tabMenuNewTab.
  ///
  /// In en, this message translates to:
  /// **'New tab'**
  String get tabMenuNewTab;

  /// No description provided for @vaultManagerTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage vaults'**
  String get vaultManagerTitle;

  /// No description provided for @explorerSortNameAsc.
  ///
  /// In en, this message translates to:
  /// **'Name (A to Z)'**
  String get explorerSortNameAsc;

  /// No description provided for @explorerSortNameDesc.
  ///
  /// In en, this message translates to:
  /// **'Name (Z to A)'**
  String get explorerSortNameDesc;

  /// No description provided for @explorerSortModifiedNew.
  ///
  /// In en, this message translates to:
  /// **'Modified (new to old)'**
  String get explorerSortModifiedNew;

  /// No description provided for @explorerSortModifiedOld.
  ///
  /// In en, this message translates to:
  /// **'Modified (old to new)'**
  String get explorerSortModifiedOld;

  /// No description provided for @explorerSortTooltip.
  ///
  /// In en, this message translates to:
  /// **'Change sort order'**
  String get explorerSortTooltip;

  /// No description provided for @explorerExpandAll.
  ///
  /// In en, this message translates to:
  /// **'Expand all'**
  String get explorerExpandAll;

  /// No description provided for @explorerCollapseAll.
  ///
  /// In en, this message translates to:
  /// **'Collapse all'**
  String get explorerCollapseAll;

  /// No description provided for @explorerAutoReveal.
  ///
  /// In en, this message translates to:
  /// **'Auto-reveal active file'**
  String get explorerAutoReveal;

  /// No description provided for @duplicateCommand.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicateCommand;

  /// No description provided for @copyPathCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get copyPathCommand;

  /// No description provided for @copyLocusUrlCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy Locus URL'**
  String get copyLocusUrlCommand;

  /// No description provided for @copyPathDone.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get copyPathDone;

  /// No description provided for @vaultCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Create new vault'**
  String get vaultCreateTitle;

  /// No description provided for @vaultOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open folder as vault'**
  String get vaultOpenFolder;

  /// No description provided for @vaultNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Vault name'**
  String get vaultNameLabel;

  /// No description provided for @vaultParentLabel.
  ///
  /// In en, this message translates to:
  /// **'Parent folder'**
  String get vaultParentLabel;

  /// No description provided for @vaultBrowseFolder.
  ///
  /// In en, this message translates to:
  /// **'Browse…'**
  String get vaultBrowseFolder;

  /// No description provided for @vaultCreateAction.
  ///
  /// In en, this message translates to:
  /// **'Create vault'**
  String get vaultCreateAction;

  /// No description provided for @vaultOpenAction.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get vaultOpenAction;

  /// No description provided for @vaultRenameAction.
  ///
  /// In en, this message translates to:
  /// **'Rename vault'**
  String get vaultRenameAction;

  /// No description provided for @vaultMoveAction.
  ///
  /// In en, this message translates to:
  /// **'Move vault'**
  String get vaultMoveAction;

  /// No description provided for @vaultCopyPathAction.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get vaultCopyPathAction;

  /// No description provided for @vaultCopyIdAction.
  ///
  /// In en, this message translates to:
  /// **'Copy vault ID'**
  String get vaultCopyIdAction;

  /// No description provided for @vaultRemoveAction.
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get vaultRemoveAction;

  /// No description provided for @vaultActiveBadge.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get vaultActiveBadge;

  /// No description provided for @vaultCreatedNotice.
  ///
  /// In en, this message translates to:
  /// **'Vault created'**
  String get vaultCreatedNotice;

  /// No description provided for @vaultRenamedNotice.
  ///
  /// In en, this message translates to:
  /// **'Vault renamed'**
  String get vaultRenamedNotice;

  /// No description provided for @vaultMovedNotice.
  ///
  /// In en, this message translates to:
  /// **'Vault moved'**
  String get vaultMovedNotice;

  /// No description provided for @vaultManagerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No vaults yet. Open a folder or create a new vault.'**
  String get vaultManagerEmpty;

  /// No description provided for @vaultRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename vault'**
  String get vaultRenameTitle;

  /// No description provided for @vaultMoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Move vault'**
  String get vaultMoveTitle;

  /// No description provided for @vaultMoveParentLabel.
  ///
  /// In en, this message translates to:
  /// **'New parent folder'**
  String get vaultMoveParentLabel;

  /// No description provided for @vaultExistsError.
  ///
  /// In en, this message translates to:
  /// **'A folder with that name already exists.'**
  String get vaultExistsError;

  /// No description provided for @vaultPathLabel.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get vaultPathLabel;

  /// No description provided for @editorModeLive.
  ///
  /// In en, this message translates to:
  /// **'Live Preview'**
  String get editorModeLive;

  /// No description provided for @editorModeSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get editorModeSource;

  /// No description provided for @tabMenuStack.
  ///
  /// In en, this message translates to:
  /// **'Stack tabs'**
  String get tabMenuStack;

  /// No description provided for @tabMenuUnstack.
  ///
  /// In en, this message translates to:
  /// **'Unstack tabs'**
  String get tabMenuUnstack;

  /// No description provided for @openInNewTab.
  ///
  /// In en, this message translates to:
  /// **'Open in new tab'**
  String get openInNewTab;

  /// No description provided for @openToRight.
  ///
  /// In en, this message translates to:
  /// **'Open to the right'**
  String get openToRight;

  /// No description provided for @revealInFilesystem.
  ///
  /// In en, this message translates to:
  /// **'Reveal in file system'**
  String get revealInFilesystem;

  /// No description provided for @openInDefaultApp.
  ///
  /// In en, this message translates to:
  /// **'Open in default app'**
  String get openInDefaultApp;

  /// No description provided for @searchInFolder.
  ///
  /// In en, this message translates to:
  /// **'Search in folder'**
  String get searchInFolder;

  /// No description provided for @trashSelected.
  ///
  /// In en, this message translates to:
  /// **'Move selected to trash'**
  String get trashSelected;

  /// No description provided for @moveSelected.
  ///
  /// In en, this message translates to:
  /// **'Move selected to folder…'**
  String get moveSelected;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @confirmDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String confirmDeleteTitle(String name);

  /// No description provided for @confirmDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'The file will be moved to the vault trash.'**
  String get confirmDeleteBody;

  /// No description provided for @deletePermanently.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get deletePermanently;

  /// No description provided for @settingsTrashBehavior.
  ///
  /// In en, this message translates to:
  /// **'Deleted files'**
  String get settingsTrashBehavior;

  /// No description provided for @settingsTrashVault.
  ///
  /// In en, this message translates to:
  /// **'Move to vault trash (.trash)'**
  String get settingsTrashVault;

  /// No description provided for @settingsTrashPermanent.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get settingsTrashPermanent;

  /// No description provided for @settingsConfirmDelete.
  ///
  /// In en, this message translates to:
  /// **'Confirm file deletion'**
  String get settingsConfirmDelete;

  /// No description provided for @slashHeading1.
  ///
  /// In en, this message translates to:
  /// **'Heading 1'**
  String get slashHeading1;

  /// No description provided for @slashHeading2.
  ///
  /// In en, this message translates to:
  /// **'Heading 2'**
  String get slashHeading2;

  /// No description provided for @slashBulletList.
  ///
  /// In en, this message translates to:
  /// **'Bulleted list'**
  String get slashBulletList;

  /// No description provided for @slashNumberedList.
  ///
  /// In en, this message translates to:
  /// **'Numbered list'**
  String get slashNumberedList;

  /// No description provided for @slashTaskList.
  ///
  /// In en, this message translates to:
  /// **'Task list'**
  String get slashTaskList;

  /// No description provided for @slashQuote.
  ///
  /// In en, this message translates to:
  /// **'Quote'**
  String get slashQuote;

  /// No description provided for @slashCallout.
  ///
  /// In en, this message translates to:
  /// **'Callout'**
  String get slashCallout;

  /// No description provided for @slashCodeBlock.
  ///
  /// In en, this message translates to:
  /// **'Code block'**
  String get slashCodeBlock;

  /// No description provided for @slashTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get slashTable;

  /// No description provided for @slashDivider.
  ///
  /// In en, this message translates to:
  /// **'Divider'**
  String get slashDivider;

  /// No description provided for @slashInternalLink.
  ///
  /// In en, this message translates to:
  /// **'Internal link'**
  String get slashInternalLink;

  /// No description provided for @pinnedNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Pinned note'**
  String get pinnedNoteTitle;

  /// No description provided for @calloutTitle.
  ///
  /// In en, this message translates to:
  /// **'Callout'**
  String get calloutTitle;

  /// No description provided for @copyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get copyCode;

  /// No description provided for @searchSortRelevance.
  ///
  /// In en, this message translates to:
  /// **'Relevance'**
  String get searchSortRelevance;

  /// No description provided for @searchSortFileName.
  ///
  /// In en, this message translates to:
  /// **'File name (A to Z)'**
  String get searchSortFileName;

  /// No description provided for @searchSortModifiedNew.
  ///
  /// In en, this message translates to:
  /// **'Modified (new to old)'**
  String get searchSortModifiedNew;

  /// No description provided for @searchSortModifiedOld.
  ///
  /// In en, this message translates to:
  /// **'Modified (old to new)'**
  String get searchSortModifiedOld;

  /// No description provided for @searchMatchCase.
  ///
  /// In en, this message translates to:
  /// **'Match case'**
  String get searchMatchCase;

  /// No description provided for @searchRegex.
  ///
  /// In en, this message translates to:
  /// **'Regular expression'**
  String get searchRegex;

  /// No description provided for @searchCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse results'**
  String get searchCollapse;

  /// No description provided for @searchExplain.
  ///
  /// In en, this message translates to:
  /// **'Explain search terms'**
  String get searchExplain;

  /// No description provided for @searchCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy search results'**
  String get searchCopy;

  /// No description provided for @searchSave.
  ///
  /// In en, this message translates to:
  /// **'Bookmark search'**
  String get searchSave;

  /// No description provided for @searchSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved searches'**
  String get searchSaved;

  /// No description provided for @searchResultsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} results · {ms} ms'**
  String searchResultsCount(int count, String ms);

  /// No description provided for @searchExplainTitle.
  ///
  /// In en, this message translates to:
  /// **'How this query is read'**
  String get searchExplainTitle;

  /// No description provided for @searchExplainFilter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get searchExplainFilter;

  /// No description provided for @searchExplainPhrase.
  ///
  /// In en, this message translates to:
  /// **'Exact phrase'**
  String get searchExplainPhrase;

  /// No description provided for @searchExplainRegex.
  ///
  /// In en, this message translates to:
  /// **'Regular expression'**
  String get searchExplainRegex;

  /// No description provided for @searchExplainNegation.
  ///
  /// In en, this message translates to:
  /// **'Excluded term'**
  String get searchExplainNegation;

  /// No description provided for @searchExplainOr.
  ///
  /// In en, this message translates to:
  /// **'Either side'**
  String get searchExplainOr;

  /// No description provided for @searchExplainTerm.
  ///
  /// In en, this message translates to:
  /// **'Search term'**
  String get searchExplainTerm;

  /// No description provided for @searchExplainProperty.
  ///
  /// In en, this message translates to:
  /// **'Property'**
  String get searchExplainProperty;

  /// No description provided for @searchExplainTask.
  ///
  /// In en, this message translates to:
  /// **'Task filter'**
  String get searchExplainTask;

  /// No description provided for @commandPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get commandPinned;

  /// No description provided for @commandPinCommand.
  ///
  /// In en, this message translates to:
  /// **'Pin command'**
  String get commandPinCommand;

  /// No description provided for @commandUnpinCommand.
  ///
  /// In en, this message translates to:
  /// **'Unpin command'**
  String get commandUnpinCommand;

  /// No description provided for @quickCreate.
  ///
  /// In en, this message translates to:
  /// **'Create \"{name}\"'**
  String quickCreate(String name);

  /// No description provided for @quickFileMenu.
  ///
  /// In en, this message translates to:
  /// **'File actions'**
  String get quickFileMenu;

  /// No description provided for @renameDialogTitleExisting.
  ///
  /// In en, this message translates to:
  /// **'Rename note'**
  String get renameDialogTitleExisting;

  /// No description provided for @clearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearHistory;

  /// No description provided for @saveLayout.
  ///
  /// In en, this message translates to:
  /// **'Save layout'**
  String get saveLayout;

  /// No description provided for @layoutNameHint.
  ///
  /// In en, this message translates to:
  /// **'Layout name'**
  String get layoutNameHint;

  /// No description provided for @loadLayout.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get loadLayout;

  /// No description provided for @deleteLayout.
  ///
  /// In en, this message translates to:
  /// **'Delete layout'**
  String get deleteLayout;

  /// No description provided for @noSavedLayouts.
  ///
  /// In en, this message translates to:
  /// **'No saved layouts yet.'**
  String get noSavedLayouts;

  /// No description provided for @layoutSaved.
  ///
  /// In en, this message translates to:
  /// **'Layout saved'**
  String get layoutSaved;

  /// No description provided for @layoutLoaded.
  ///
  /// In en, this message translates to:
  /// **'Layout loaded'**
  String get layoutLoaded;

  /// No description provided for @workspaceLayoutsTitle.
  ///
  /// In en, this message translates to:
  /// **'Workspace layouts'**
  String get workspaceLayoutsTitle;

  /// No description provided for @settingsHotkeys.
  ///
  /// In en, this message translates to:
  /// **'Hotkeys'**
  String get settingsHotkeys;

  /// No description provided for @settingsCorePlugins.
  ///
  /// In en, this message translates to:
  /// **'Core plugins'**
  String get settingsCorePlugins;

  /// No description provided for @settingsPlugins.
  ///
  /// In en, this message translates to:
  /// **'Community plugins'**
  String get settingsPlugins;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search settings…'**
  String get settingsSearchHint;

  /// No description provided for @settingsNoResults.
  ///
  /// In en, this message translates to:
  /// **'No settings match'**
  String get settingsNoResults;

  /// No description provided for @settingsVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsVersion;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// No description provided for @settingsThemeNeomodern.
  ///
  /// In en, this message translates to:
  /// **'Neomodern (Monokrom + REC)'**
  String get settingsThemeNeomodern;

  /// No description provided for @settingsEditorLiveDefault.
  ///
  /// In en, this message translates to:
  /// **'Default editing mode'**
  String get settingsEditorLiveDefault;

  /// No description provided for @settingsEditorLivePreview.
  ///
  /// In en, this message translates to:
  /// **'Live Preview'**
  String get settingsEditorLivePreview;

  /// No description provided for @settingsEditorSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get settingsEditorSource;

  /// No description provided for @settingsAboutText.
  ///
  /// In en, this message translates to:
  /// **'Locus — local-first Markdown knowledge graph with typed relations.'**
  String get settingsAboutText;

  /// No description provided for @settingsPluginCenterHint.
  ///
  /// In en, this message translates to:
  /// **'Enable, disable and configure sandboxed plugins from the plugin manager.'**
  String get settingsPluginCenterHint;

  /// No description provided for @settingsOpenPluginManager.
  ///
  /// In en, this message translates to:
  /// **'Open plugin manager'**
  String get settingsOpenPluginManager;

  /// No description provided for @settingsInterface.
  ///
  /// In en, this message translates to:
  /// **'Interface'**
  String get settingsInterface;

  /// No description provided for @mobileBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get mobileBack;

  /// No description provided for @mobileForward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get mobileForward;

  /// No description provided for @mobileMore.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get mobileMore;

  /// No description provided for @mobileTabs.
  ///
  /// In en, this message translates to:
  /// **'Tabs'**
  String get mobileTabs;

  /// No description provided for @mobileEditorBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get mobileEditorBold;

  /// No description provided for @mobileFormattingTooltip.
  ///
  /// In en, this message translates to:
  /// **'Formatting'**
  String get mobileFormattingTooltip;

  /// No description provided for @mobileCursorIndentTooltip.
  ///
  /// In en, this message translates to:
  /// **'Cursor & indent'**
  String get mobileCursorIndentTooltip;

  /// No description provided for @mobileHideKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Hide keyboard'**
  String get mobileHideKeyboard;

  /// No description provided for @mobileInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get mobileInsert;

  /// No description provided for @mobileItalic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get mobileItalic;

  /// No description provided for @mobileChecklist.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get mobileChecklist;

  /// No description provided for @mobileQuote.
  ///
  /// In en, this message translates to:
  /// **'Quote'**
  String get mobileQuote;

  /// No description provided for @mobileInlineCode.
  ///
  /// In en, this message translates to:
  /// **'Inline code'**
  String get mobileInlineCode;

  /// No description provided for @mobileStrikethrough.
  ///
  /// In en, this message translates to:
  /// **'Strikethrough'**
  String get mobileStrikethrough;

  /// No description provided for @mobileHighlight.
  ///
  /// In en, this message translates to:
  /// **'Highlight'**
  String get mobileHighlight;

  /// No description provided for @mobileMoveLeft.
  ///
  /// In en, this message translates to:
  /// **'Move left'**
  String get mobileMoveLeft;

  /// No description provided for @mobileMoveRight.
  ///
  /// In en, this message translates to:
  /// **'Move right'**
  String get mobileMoveRight;

  /// No description provided for @mobileMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get mobileMoveUp;

  /// No description provided for @mobileMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get mobileMoveDown;

  /// No description provided for @mobileOutdent.
  ///
  /// In en, this message translates to:
  /// **'Outdent'**
  String get mobileOutdent;

  /// No description provided for @mobileIndent.
  ///
  /// In en, this message translates to:
  /// **'Indent'**
  String get mobileIndent;

  /// No description provided for @mobileToggleMode.
  ///
  /// In en, this message translates to:
  /// **'Toggle Live Preview / Source'**
  String get mobileToggleMode;

  /// No description provided for @mobileFind.
  ///
  /// In en, this message translates to:
  /// **'Find in note'**
  String get mobileFind;

  /// No description provided for @undoLabel.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undoLabel;

  /// No description provided for @redoLabel.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get redoLabel;

  /// No description provided for @pluginInstallFolder.
  ///
  /// In en, this message translates to:
  /// **'Install from folder'**
  String get pluginInstallFolder;

  /// No description provided for @pluginInstallZip.
  ///
  /// In en, this message translates to:
  /// **'Install from .zip'**
  String get pluginInstallZip;

  /// No description provided for @pluginUninstall.
  ///
  /// In en, this message translates to:
  /// **'Uninstall'**
  String get pluginUninstall;

  /// No description provided for @pluginUninstallConfirm.
  ///
  /// In en, this message translates to:
  /// **'Uninstall plugin \"{name}\"?'**
  String pluginUninstallConfirm(String name);

  /// No description provided for @pluginInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed plugin: {name}'**
  String pluginInstalled(String name);

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System (auto)'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeImport.
  ///
  /// In en, this message translates to:
  /// **'Import JSON theme'**
  String get settingsThemeImport;

  /// No description provided for @settingsThemeImported.
  ///
  /// In en, this message translates to:
  /// **'Theme imported: {name}'**
  String settingsThemeImported(String name);

  /// No description provided for @settingsThemeImportError.
  ///
  /// In en, this message translates to:
  /// **'Could not import theme: {error}'**
  String settingsThemeImportError(String error);

  /// No description provided for @settingsThemeDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete theme'**
  String get settingsThemeDelete;

  /// No description provided for @settingsThemeCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get settingsThemeCustom;

  /// No description provided for @settingsThemeVaultRequired.
  ///
  /// In en, this message translates to:
  /// **'Open a local vault to import custom themes.'**
  String get settingsThemeVaultRequired;

  /// No description provided for @pluginInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get pluginInstall;

  /// No description provided for @pluginBundledCatalogTitle.
  ///
  /// In en, this message translates to:
  /// **'Official Bundled Plugins (API v2)'**
  String get pluginBundledCatalogTitle;

  /// No description provided for @settingsEditorDefaultView.
  ///
  /// In en, this message translates to:
  /// **'Default view for notes'**
  String get settingsEditorDefaultView;

  /// No description provided for @settingsEditorViewEdit.
  ///
  /// In en, this message translates to:
  /// **'Editing (Live Preview)'**
  String get settingsEditorViewEdit;

  /// No description provided for @settingsEditorViewReading.
  ///
  /// In en, this message translates to:
  /// **'Reading view'**
  String get settingsEditorViewReading;

  /// No description provided for @quickNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick notes'**
  String get quickNotesTitle;

  /// No description provided for @quickNotesPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Take a note...'**
  String get quickNotesPlaceholder;

  /// No description provided for @quickNotesPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get quickNotesPinned;

  /// No description provided for @quickNotesOthers.
  ///
  /// In en, this message translates to:
  /// **'Others'**
  String get quickNotesOthers;

  /// No description provided for @quickNotesChecklist.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get quickNotesChecklist;

  /// No description provided for @quickNotesPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get quickNotesPhoto;

  /// No description provided for @pdfCitePage.
  ///
  /// In en, this message translates to:
  /// **'Cite page'**
  String get pdfCitePage;

  /// No description provided for @pdfOpenExternal.
  ///
  /// In en, this message translates to:
  /// **'Open externally'**
  String get pdfOpenExternal;

  /// No description provided for @mediaRecordVoice.
  ///
  /// In en, this message translates to:
  /// **'Record voice'**
  String get mediaRecordVoice;

  /// No description provided for @mediaStopRecording.
  ///
  /// In en, this message translates to:
  /// **'Stop recording'**
  String get mediaStopRecording;

  /// No description provided for @mediaCapturePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get mediaCapturePhoto;

  /// No description provided for @mediaInsertTimestamp.
  ///
  /// In en, this message translates to:
  /// **'Insert timestamp'**
  String get mediaInsertTimestamp;

  /// No description provided for @mediaPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get mediaPlay;

  /// No description provided for @mediaPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get mediaPause;

  /// No description provided for @rssTitle.
  ///
  /// In en, this message translates to:
  /// **'RSS Reader'**
  String get rssTitle;

  /// No description provided for @rssAllItems.
  ///
  /// In en, this message translates to:
  /// **'All items'**
  String get rssAllItems;

  /// No description provided for @rssUnread.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get rssUnread;

  /// No description provided for @rssStarred.
  ///
  /// In en, this message translates to:
  /// **'Starred'**
  String get rssStarred;

  /// No description provided for @rssFeeds.
  ///
  /// In en, this message translates to:
  /// **'Feeds'**
  String get rssFeeds;

  /// No description provided for @rssAddFeed.
  ///
  /// In en, this message translates to:
  /// **'Add feed'**
  String get rssAddFeed;

  /// No description provided for @rssRefreshAll.
  ///
  /// In en, this message translates to:
  /// **'Refresh all'**
  String get rssRefreshAll;

  /// No description provided for @rssRules.
  ///
  /// In en, this message translates to:
  /// **'Rules'**
  String get rssRules;

  /// No description provided for @rssOpml.
  ///
  /// In en, this message translates to:
  /// **'OPML'**
  String get rssOpml;

  /// No description provided for @rssSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search articles...'**
  String get rssSearchHint;

  /// No description provided for @rssRichHtml.
  ///
  /// In en, this message translates to:
  /// **'Rich HTML'**
  String get rssRichHtml;

  /// No description provided for @rssMarkdownView.
  ///
  /// In en, this message translates to:
  /// **'Markdown'**
  String get rssMarkdownView;

  /// No description provided for @rssOpenInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get rssOpenInBrowser;

  /// No description provided for @rssFetchFullText.
  ///
  /// In en, this message translates to:
  /// **'Fetch full text'**
  String get rssFetchFullText;

  /// No description provided for @rssSaveToVault.
  ///
  /// In en, this message translates to:
  /// **'Save to vault'**
  String get rssSaveToVault;

  /// No description provided for @rssOpenSavedNote.
  ///
  /// In en, this message translates to:
  /// **'Open note'**
  String get rssOpenSavedNote;

  /// No description provided for @rssQuoteToNote.
  ///
  /// In en, this message translates to:
  /// **'Quote to note'**
  String get rssQuoteToNote;

  /// No description provided for @rssMarkRead.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get rssMarkRead;

  /// No description provided for @rssMarkUnread.
  ///
  /// In en, this message translates to:
  /// **'Mark as unread'**
  String get rssMarkUnread;

  /// No description provided for @rssStar.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get rssStar;

  /// No description provided for @rssUnstar.
  ///
  /// In en, this message translates to:
  /// **'Unstar'**
  String get rssUnstar;

  /// No description provided for @rssNoFeeds.
  ///
  /// In en, this message translates to:
  /// **'No feeds yet. Add a feed or import an OPML file.'**
  String get rssNoFeeds;

  /// No description provided for @rssNoItems.
  ///
  /// In en, this message translates to:
  /// **'No articles match this filter.'**
  String get rssNoItems;

  /// No description provided for @rssSelectItem.
  ///
  /// In en, this message translates to:
  /// **'Select an article to read.'**
  String get rssSelectItem;

  /// No description provided for @rssFeedUrlHint.
  ///
  /// In en, this message translates to:
  /// **'Website, RSS, Atom, JSON Feed, or YouTube URL'**
  String get rssFeedUrlHint;

  /// No description provided for @rssFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Folder (optional)'**
  String get rssFolderHint;

  /// No description provided for @rssTargetFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Vault target folder'**
  String get rssTargetFolderHint;

  /// No description provided for @rssAutoSaveMode.
  ///
  /// In en, this message translates to:
  /// **'Auto-save mode'**
  String get rssAutoSaveMode;

  /// No description provided for @rssModeManual.
  ///
  /// In en, this message translates to:
  /// **'Manual (read only)'**
  String get rssModeManual;

  /// No description provided for @rssModeStar.
  ///
  /// In en, this message translates to:
  /// **'Star to vault'**
  String get rssModeStar;

  /// No description provided for @rssModeRules.
  ///
  /// In en, this message translates to:
  /// **'Rule-based auto-save'**
  String get rssModeRules;

  /// No description provided for @rssModeDigest.
  ///
  /// In en, this message translates to:
  /// **'Daily digest'**
  String get rssModeDigest;

  /// No description provided for @rssFetchFullTextOpt.
  ///
  /// In en, this message translates to:
  /// **'Fetch full text on save'**
  String get rssFetchFullTextOpt;

  /// No description provided for @rssDownloadImagesOpt.
  ///
  /// In en, this message translates to:
  /// **'Archive images locally'**
  String get rssDownloadImagesOpt;

  /// No description provided for @rssAddRule.
  ///
  /// In en, this message translates to:
  /// **'Add rule'**
  String get rssAddRule;

  /// No description provided for @rssRuleNameHint.
  ///
  /// In en, this message translates to:
  /// **'Rule name'**
  String get rssRuleNameHint;

  /// No description provided for @rssRulePatternHint.
  ///
  /// In en, this message translates to:
  /// **'Keyword or regex pattern'**
  String get rssRulePatternHint;

  /// No description provided for @rssRuleRegex.
  ///
  /// In en, this message translates to:
  /// **'Use regex'**
  String get rssRuleRegex;

  /// No description provided for @rssRuleTagsHint.
  ///
  /// In en, this message translates to:
  /// **'Tags (comma separated)'**
  String get rssRuleTagsHint;

  /// No description provided for @rssOpmlImport.
  ///
  /// In en, this message translates to:
  /// **'Import OPML'**
  String get rssOpmlImport;

  /// No description provided for @rssOpmlExport.
  ///
  /// In en, this message translates to:
  /// **'Export OPML'**
  String get rssOpmlExport;

  /// No description provided for @rssPodcastPlay.
  ///
  /// In en, this message translates to:
  /// **'Play episode'**
  String get rssPodcastPlay;

  /// No description provided for @rssQuoteDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Send quote to note'**
  String get rssQuoteDialogTitle;

  /// No description provided for @rssQuoteHint.
  ///
  /// In en, this message translates to:
  /// **'Edit or trim quote text...'**
  String get rssQuoteHint;

  /// No description provided for @rssSendQuote.
  ///
  /// In en, this message translates to:
  /// **'Insert quote'**
  String get rssSendQuote;

  /// No description provided for @tabMenuCloseAll.
  ///
  /// In en, this message translates to:
  /// **'Close all tabs'**
  String get tabMenuCloseAll;

  /// No description provided for @vaultSafetyTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup & health'**
  String get vaultSafetyTitle;

  /// No description provided for @vaultSafetyDescription.
  ///
  /// In en, this message translates to:
  /// **'Back up notes, attachments, themes and plugins. Restores always create a new vault folder and never overwrite the current vault.'**
  String get vaultSafetyDescription;

  /// No description provided for @vaultBackupAction.
  ///
  /// In en, this message translates to:
  /// **'Back up vault'**
  String get vaultBackupAction;

  /// No description provided for @vaultRestoreAction.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup…'**
  String get vaultRestoreAction;

  /// No description provided for @vaultHealthAction.
  ///
  /// In en, this message translates to:
  /// **'Check vault health'**
  String get vaultHealthAction;

  /// No description provided for @vaultBackupRequiresVault.
  ///
  /// In en, this message translates to:
  /// **'Open a local vault first.'**
  String get vaultBackupRequiresVault;

  /// No description provided for @vaultBackupSuccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup created'**
  String get vaultBackupSuccessTitle;

  /// No description provided for @vaultBackupSummary.
  ///
  /// In en, this message translates to:
  /// **'{files} files · {size}'**
  String vaultBackupSummary(int files, String size);

  /// No description provided for @vaultBackupSkippedSymlinks.
  ///
  /// In en, this message translates to:
  /// **'{count} symbolic links skipped'**
  String vaultBackupSkippedSymlinks(int count);

  /// No description provided for @vaultRestoredNotice.
  ///
  /// In en, this message translates to:
  /// **'Restored as a new vault: {name}'**
  String vaultRestoredNotice(String name);

  /// No description provided for @vaultHealthTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault health'**
  String get vaultHealthTitle;

  /// No description provided for @vaultHealthSummary.
  ///
  /// In en, this message translates to:
  /// **'{notes} notes · {files} files'**
  String vaultHealthSummary(int notes, int files);

  /// No description provided for @vaultHealthBrokenLinks.
  ///
  /// In en, this message translates to:
  /// **'Broken links: {count}'**
  String vaultHealthBrokenLinks(int count);

  /// No description provided for @vaultHealthMissingAttachments.
  ///
  /// In en, this message translates to:
  /// **'Missing attachments: {count}'**
  String vaultHealthMissingAttachments(int count);

  /// No description provided for @vaultHealthOrphans.
  ///
  /// In en, this message translates to:
  /// **'Orphan notes: {count}'**
  String vaultHealthOrphans(int count);

  /// No description provided for @vaultHealthEmptyNotes.
  ///
  /// In en, this message translates to:
  /// **'Empty notes: {count}'**
  String vaultHealthEmptyNotes(int count);

  /// No description provided for @vaultHealthNoIssues.
  ///
  /// In en, this message translates to:
  /// **'No broken links, missing attachments, orphan or empty notes found.'**
  String get vaultHealthNoIssues;

  /// No description provided for @vaultHealthIssueBrokenLink.
  ///
  /// In en, this message translates to:
  /// **'Broken link'**
  String get vaultHealthIssueBrokenLink;

  /// No description provided for @vaultHealthIssueMissingAttachment.
  ///
  /// In en, this message translates to:
  /// **'Missing attachment'**
  String get vaultHealthIssueMissingAttachment;

  /// No description provided for @vaultHealthIssueOrphan.
  ///
  /// In en, this message translates to:
  /// **'Orphan note'**
  String get vaultHealthIssueOrphan;

  /// No description provided for @vaultHealthIssueEmpty.
  ///
  /// In en, this message translates to:
  /// **'Empty note'**
  String get vaultHealthIssueEmpty;

  /// No description provided for @vaultHealthMoreIssues.
  ///
  /// In en, this message translates to:
  /// **'…and {count} more'**
  String vaultHealthMoreIssues(int count);

  /// No description provided for @pdfZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get pdfZoomOut;

  /// No description provided for @pdfZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get pdfZoomIn;

  /// No description provided for @pdfTextView.
  ///
  /// In en, this message translates to:
  /// **'Text view'**
  String get pdfTextView;

  /// No description provided for @pdfHighlightMode.
  ///
  /// In en, this message translates to:
  /// **'Highlight'**
  String get pdfHighlightMode;

  /// No description provided for @pdfHighlightModeHint.
  ///
  /// In en, this message translates to:
  /// **'Drag on the page to highlight a passage.'**
  String get pdfHighlightModeHint;

  /// No description provided for @pdfHighlights.
  ///
  /// In en, this message translates to:
  /// **'Highlights'**
  String get pdfHighlights;

  /// No description provided for @pdfNoHighlights.
  ///
  /// In en, this message translates to:
  /// **'No highlights yet. Turn on Highlight and drag on the page.'**
  String get pdfNoHighlights;

  /// No description provided for @pdfHighlightQuote.
  ///
  /// In en, this message translates to:
  /// **'Quote (optional)'**
  String get pdfHighlightQuote;

  /// No description provided for @pdfHighlightNote.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get pdfHighlightNote;

  /// No description provided for @pdfHighlightDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete highlight'**
  String get pdfHighlightDelete;

  /// No description provided for @pdfHighlightGoToPage.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String pdfHighlightGoToPage(int page);

  /// No description provided for @pdfHighlightSendToNote.
  ///
  /// In en, this message translates to:
  /// **'Send to note'**
  String get pdfHighlightSendToNote;

  /// No description provided for @pdfHighlightAdded.
  ///
  /// In en, this message translates to:
  /// **'Highlight sent to note'**
  String get pdfHighlightAdded;

  /// No description provided for @settingsTrashSystem.
  ///
  /// In en, this message translates to:
  /// **'OS System Trash'**
  String get settingsTrashSystem;

  /// No description provided for @settingsCheckUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get settingsCheckUpdates;

  /// No description provided for @settingsCheckUpdatesDesc.
  ///
  /// In en, this message translates to:
  /// **'Check GitHub Releases for a newer version of Locus'**
  String get settingsCheckUpdatesDesc;

  /// No description provided for @settingsThemeDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete custom theme \"{name}\"?'**
  String settingsThemeDeleteConfirm(String name);

  /// No description provided for @shortcutPressKeys.
  ///
  /// In en, this message translates to:
  /// **'Press a key combination…'**
  String get shortcutPressKeys;

  /// No description provided for @shortcutConflictWarning.
  ///
  /// In en, this message translates to:
  /// **'Already assigned to: {command}'**
  String shortcutConflictWarning(String command);

  /// No description provided for @shortcutClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get shortcutClear;

  /// No description provided for @shortcutResetSingle.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get shortcutResetSingle;

  /// No description provided for @settingsLanguageDesc.
  ///
  /// In en, this message translates to:
  /// **'Interface display language'**
  String get settingsLanguageDesc;

  /// No description provided for @settingsEditorLiveDefaultDesc.
  ///
  /// In en, this message translates to:
  /// **'Default editing surface for Markdown notes'**
  String get settingsEditorLiveDefaultDesc;

  /// No description provided for @settingsEditorDefaultViewDesc.
  ///
  /// In en, this message translates to:
  /// **'Mode used when opening a note'**
  String get settingsEditorDefaultViewDesc;

  /// No description provided for @settingsConfirmDeleteDesc.
  ///
  /// In en, this message translates to:
  /// **'Ask for confirmation before deleting notes'**
  String get settingsConfirmDeleteDesc;

  /// No description provided for @settingsTrashBehaviorDesc.
  ///
  /// In en, this message translates to:
  /// **'Where deleted files are moved'**
  String get settingsTrashBehaviorDesc;

  /// No description provided for @settingsReducedMotionDesc.
  ///
  /// In en, this message translates to:
  /// **'Minimize UI animations and transitions'**
  String get settingsReducedMotionDesc;

  /// No description provided for @vaultHealthFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get vaultHealthFilterAll;

  /// No description provided for @vaultHealthCreateNote.
  ///
  /// In en, this message translates to:
  /// **'Create note'**
  String get vaultHealthCreateNote;

  /// No description provided for @vaultHealthOpenNote.
  ///
  /// In en, this message translates to:
  /// **'Open note'**
  String get vaultHealthOpenNote;

  /// No description provided for @vaultNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a vault name'**
  String get vaultNameRequired;

  /// No description provided for @vaultParentRequired.
  ///
  /// In en, this message translates to:
  /// **'Select a parent folder'**
  String get vaultParentRequired;

  /// No description provided for @pluginsTabInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get pluginsTabInstalled;

  /// No description provided for @pluginsTabCatalog.
  ///
  /// In en, this message translates to:
  /// **'Built-in catalog'**
  String get pluginsTabCatalog;

  /// No description provided for @pluginsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Filter plugins…'**
  String get pluginsSearchHint;

  /// No description provided for @pluginSettingsToggle.
  ///
  /// In en, this message translates to:
  /// **'Plugin settings'**
  String get pluginSettingsToggle;

  /// No description provided for @relationColSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get relationColSource;

  /// No description provided for @relationColRelation.
  ///
  /// In en, this message translates to:
  /// **'Relation'**
  String get relationColRelation;

  /// No description provided for @relationColTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get relationColTarget;

  /// No description provided for @relationColCondition.
  ///
  /// In en, this message translates to:
  /// **'Condition'**
  String get relationColCondition;

  /// No description provided for @relationGhostCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Create note \"{name}\"?'**
  String relationGhostCreateTitle(String name);

  /// No description provided for @relationGhostCreateBody.
  ///
  /// In en, this message translates to:
  /// **'This target does not exist yet. Create a new note and open it?'**
  String get relationGhostCreateBody;

  /// No description provided for @updateCancelDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancel download'**
  String get updateCancelDownload;

  /// No description provided for @updateDownloadCancelled.
  ///
  /// In en, this message translates to:
  /// **'Download cancelled.'**
  String get updateDownloadCancelled;

  /// No description provided for @updateNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the update server. Check your internet connection and try again.'**
  String get updateNetworkError;

  /// No description provided for @updateDownloadingBytes.
  ///
  /// In en, this message translates to:
  /// **'Downloading {received} / {total}'**
  String updateDownloadingBytes(String received, String total);

  /// No description provided for @updateDownloadingUnknown.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get updateDownloadingUnknown;

  /// No description provided for @mobileAttachImage.
  ///
  /// In en, this message translates to:
  /// **'Attach image'**
  String get mobileAttachImage;

  /// No description provided for @mobileMathBlock.
  ///
  /// In en, this message translates to:
  /// **'Math block (\$\$)'**
  String get mobileMathBlock;

  /// No description provided for @mobileH1.
  ///
  /// In en, this message translates to:
  /// **'Heading 1'**
  String get mobileH1;

  /// No description provided for @mobileH2.
  ///
  /// In en, this message translates to:
  /// **'Heading 2'**
  String get mobileH2;

  /// No description provided for @mobileH3.
  ///
  /// In en, this message translates to:
  /// **'Heading 3'**
  String get mobileH3;

  /// No description provided for @mobileBulletList.
  ///
  /// In en, this message translates to:
  /// **'Bullet list'**
  String get mobileBulletList;

  /// No description provided for @mobileNumberedList.
  ///
  /// In en, this message translates to:
  /// **'Numbered list'**
  String get mobileNumberedList;

  /// No description provided for @mobileWikiLink.
  ///
  /// In en, this message translates to:
  /// **'Wikilink'**
  String get mobileWikiLink;

  /// No description provided for @canvasAddText.
  ///
  /// In en, this message translates to:
  /// **'Text card'**
  String get canvasAddText;

  /// No description provided for @canvasAddNote.
  ///
  /// In en, this message translates to:
  /// **'Add note'**
  String get canvasAddNote;

  /// No description provided for @canvasAddGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get canvasAddGroup;

  /// No description provided for @canvasFitView.
  ///
  /// In en, this message translates to:
  /// **'Fit view'**
  String get canvasFitView;

  /// No description provided for @canvasDeleteSelected.
  ///
  /// In en, this message translates to:
  /// **'Delete selected'**
  String get canvasDeleteSelected;

  /// No description provided for @canvasSearchNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Search notes to add…'**
  String get canvasSearchNotesHint;

  /// No description provided for @basesAddColumn.
  ///
  /// In en, this message translates to:
  /// **'New column'**
  String get basesAddColumn;

  /// No description provided for @basesNewNote.
  ///
  /// In en, this message translates to:
  /// **'New note in Base'**
  String get basesNewNote;

  /// No description provided for @basesUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Unassigned'**
  String get basesUnassigned;

  /// No description provided for @quickNotesAllVault.
  ///
  /// In en, this message translates to:
  /// **'All vault'**
  String get quickNotesAllVault;

  /// No description provided for @quickNotesInboxOnly.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get quickNotesInboxOnly;

  /// No description provided for @quickNotesEmptyInbox.
  ///
  /// In en, this message translates to:
  /// **'Inbox is empty. Capture a quick note above or view the whole vault.'**
  String get quickNotesEmptyInbox;

  /// No description provided for @rssMarkAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get rssMarkAllRead;

  /// No description provided for @rssDeleteFeed.
  ///
  /// In en, this message translates to:
  /// **'Delete feed'**
  String get rssDeleteFeed;

  /// No description provided for @rssRefreshFeed.
  ///
  /// In en, this message translates to:
  /// **'Refresh feed'**
  String get rssRefreshFeed;

  /// No description provided for @rssExportOpml.
  ///
  /// In en, this message translates to:
  /// **'Export OPML'**
  String get rssExportOpml;

  /// No description provided for @pdfGoToPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Go to page'**
  String get pdfGoToPageTitle;

  /// No description provided for @mediaOpenExternal.
  ///
  /// In en, this message translates to:
  /// **'Open in external player'**
  String get mediaOpenExternal;

  /// No description provided for @mediaVideoExternalHint.
  ///
  /// In en, this message translates to:
  /// **'Video playback opens in your system media player.'**
  String get mediaVideoExternalHint;

  /// No description provided for @mediaSpeedLabel.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get mediaSpeedLabel;

  /// No description provided for @graphUnlockNode.
  ///
  /// In en, this message translates to:
  /// **'Unlock node'**
  String get graphUnlockNode;

  /// No description provided for @graphLockNode.
  ///
  /// In en, this message translates to:
  /// **'Lock node'**
  String get graphLockNode;

  /// No description provided for @localGraphDepth.
  ///
  /// In en, this message translates to:
  /// **'Depth {depth}'**
  String localGraphDepth(int depth);

  /// No description provided for @tableTools.
  ///
  /// In en, this message translates to:
  /// **'Table tools'**
  String get tableTools;

  /// No description provided for @tableToolsNotInTable.
  ///
  /// In en, this message translates to:
  /// **'Place the cursor inside a Markdown table first.'**
  String get tableToolsNotInTable;

  /// No description provided for @tableToolsSummary.
  ///
  /// In en, this message translates to:
  /// **'{rows} rows · {cols} columns'**
  String tableToolsSummary(Object cols, Object rows);

  /// No description provided for @tableColumnAlignment.
  ///
  /// In en, this message translates to:
  /// **'Column alignment'**
  String get tableColumnAlignment;

  /// No description provided for @tableAlignLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get tableAlignLeft;

  /// No description provided for @tableAlignCenter.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get tableAlignCenter;

  /// No description provided for @tableAlignRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get tableAlignRight;

  /// No description provided for @tableAlignNone.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get tableAlignNone;

  /// No description provided for @tableInsertRowBelow.
  ///
  /// In en, this message translates to:
  /// **'Add row'**
  String get tableInsertRowBelow;

  /// No description provided for @tableDeleteRow.
  ///
  /// In en, this message translates to:
  /// **'Delete row'**
  String get tableDeleteRow;

  /// No description provided for @tableInsertColumnRight.
  ///
  /// In en, this message translates to:
  /// **'Add column'**
  String get tableInsertColumnRight;

  /// No description provided for @tableDeleteColumn.
  ///
  /// In en, this message translates to:
  /// **'Delete column'**
  String get tableDeleteColumn;

  /// No description provided for @exportHtml.
  ///
  /// In en, this message translates to:
  /// **'Export as HTML'**
  String get exportHtml;

  /// No description provided for @exportPdf.
  ///
  /// In en, this message translates to:
  /// **'Export as PDF'**
  String get exportPdf;

  /// No description provided for @printNote.
  ///
  /// In en, this message translates to:
  /// **'Print note'**
  String get printNote;

  /// No description provided for @exportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Saved: {file}'**
  String exportSuccess(String file);

  /// No description provided for @replaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault-wide find & replace'**
  String get replaceTitle;

  /// No description provided for @replaceModeFind.
  ///
  /// In en, this message translates to:
  /// **'Find & replace'**
  String get replaceModeFind;

  /// No description provided for @replaceModeTag.
  ///
  /// In en, this message translates to:
  /// **'Rename tag'**
  String get replaceModeTag;

  /// No description provided for @replaceFindLabel.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get replaceFindLabel;

  /// No description provided for @replaceWithLabel.
  ///
  /// In en, this message translates to:
  /// **'Replace with'**
  String get replaceWithLabel;

  /// No description provided for @replaceOldTag.
  ///
  /// In en, this message translates to:
  /// **'Old tag'**
  String get replaceOldTag;

  /// No description provided for @replaceNewTag.
  ///
  /// In en, this message translates to:
  /// **'New tag'**
  String get replaceNewTag;

  /// No description provided for @replaceCaseSensitive.
  ///
  /// In en, this message translates to:
  /// **'Match case'**
  String get replaceCaseSensitive;

  /// No description provided for @replaceWholeWord.
  ///
  /// In en, this message translates to:
  /// **'Whole word'**
  String get replaceWholeWord;

  /// No description provided for @replacePreviewSummary.
  ///
  /// In en, this message translates to:
  /// **'{notes} notes · {matches} changes'**
  String replacePreviewSummary(int notes, int matches);

  /// No description provided for @replaceEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Type text to preview vault-wide changes.'**
  String get replaceEmptyHint;

  /// No description provided for @replaceNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches found.'**
  String get replaceNoMatches;

  /// No description provided for @replacePreviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'Run a search to preview changes.'**
  String get replacePreviewEmpty;

  /// No description provided for @replaceApply.
  ///
  /// In en, this message translates to:
  /// **'Apply changes'**
  String get replaceApply;

  /// No description provided for @replaceApplied.
  ///
  /// In en, this message translates to:
  /// **'{count} notes updated'**
  String replaceApplied(int count);

  /// No description provided for @replaceConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply vault changes?'**
  String get replaceConfirmTitle;

  /// No description provided for @replaceConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This will update {notes} notes ({matches} changes). Recovery snapshots are kept.'**
  String replaceConfirmBody(int notes, int matches);

  /// No description provided for @replaceMatchesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} changes'**
  String replaceMatchesCount(int count);

  /// No description provided for @commandGlobalReplace.
  ///
  /// In en, this message translates to:
  /// **'Vault-wide find & replace'**
  String get commandGlobalReplace;

  /// No description provided for @vaultHealthIssueUnusedAttachment.
  ///
  /// In en, this message translates to:
  /// **'Unused attachment'**
  String get vaultHealthIssueUnusedAttachment;

  /// No description provided for @vaultHealthUnusedAttachments.
  ///
  /// In en, this message translates to:
  /// **'Unused attachments: {count}'**
  String vaultHealthUnusedAttachments(int count);

  /// No description provided for @vaultHealthTrashAttachment.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get vaultHealthTrashAttachment;

  /// No description provided for @deleteNoteAttachmentsOption.
  ///
  /// In en, this message translates to:
  /// **'Also move {count} linked attachments to trash'**
  String deleteNoteAttachmentsOption(int count);

  /// No description provided for @historySnapshotLabel.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get historySnapshotLabel;

  /// No description provided for @historyCurrentLabel.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get historyCurrentLabel;

  /// No description provided for @historyNoDiff.
  ///
  /// In en, this message translates to:
  /// **'This version is identical to the current note.'**
  String get historyNoDiff;

  /// No description provided for @extractSelectionToNote.
  ///
  /// In en, this message translates to:
  /// **'Extract selection to new note'**
  String get extractSelectionToNote;

  /// No description provided for @extractTitle.
  ///
  /// In en, this message translates to:
  /// **'New note title'**
  String get extractTitle;

  /// No description provided for @extractNoSelection.
  ///
  /// In en, this message translates to:
  /// **'Select text in edit mode first.'**
  String get extractNoSelection;

  /// No description provided for @extractCreate.
  ///
  /// In en, this message translates to:
  /// **'Extract'**
  String get extractCreate;

  /// No description provided for @extractSuccess.
  ///
  /// In en, this message translates to:
  /// **'Created [[{title}]]'**
  String extractSuccess(String title);

  /// No description provided for @mergeNoteCommand.
  ///
  /// In en, this message translates to:
  /// **'Merge another note…'**
  String get mergeNoteCommand;

  /// No description provided for @mergeDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Merge note'**
  String get mergeDialogTitle;

  /// No description provided for @mergeSelectNote.
  ///
  /// In en, this message translates to:
  /// **'Choose a note to merge'**
  String get mergeSelectNote;

  /// No description provided for @mergeDeleteSource.
  ///
  /// In en, this message translates to:
  /// **'Move source note to trash'**
  String get mergeDeleteSource;

  /// No description provided for @mergeSuccess.
  ///
  /// In en, this message translates to:
  /// **'Merged {title}'**
  String mergeSuccess(String title);

  /// No description provided for @mergeNoNotes.
  ///
  /// In en, this message translates to:
  /// **'No other notes to merge.'**
  String get mergeNoNotes;

  /// No description provided for @mergeAction.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get mergeAction;

  /// No description provided for @remindersTitle.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get remindersTitle;

  /// No description provided for @commandReminders.
  ///
  /// In en, this message translates to:
  /// **'Due tasks & reminders'**
  String get commandReminders;

  /// No description provided for @remindersEmpty.
  ///
  /// In en, this message translates to:
  /// **'No dated open tasks. Add due:: YYYY-MM-DD or 📅 YYYY-MM-DD to a task.'**
  String get remindersEmpty;

  /// No description provided for @remindersDueCount.
  ///
  /// In en, this message translates to:
  /// **'{count} due'**
  String remindersDueCount(int count);

  /// No description provided for @remindersShowAll.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get remindersShowAll;

  /// No description provided for @remindersUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get remindersUpcoming;

  /// No description provided for @remindersOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get remindersOverdue;

  /// No description provided for @remindersToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get remindersToday;

  /// No description provided for @reminderDue.
  ///
  /// In en, this message translates to:
  /// **'Task due: {task}'**
  String reminderDue(String task);

  /// No description provided for @reminderOpenNote.
  ///
  /// In en, this message translates to:
  /// **'Open note'**
  String get reminderOpenNote;

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Locus'**
  String get onboardingTitle;

  /// No description provided for @onboardingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Local-first knowledge base for your notes, sources and ideas — nothing leaves your device.'**
  String get onboardingSubtitle;

  /// No description provided for @onboardingPickVault.
  ///
  /// In en, this message translates to:
  /// **'Choose my vault'**
  String get onboardingPickVault;

  /// No description provided for @onboardingPickVaultDesc.
  ///
  /// In en, this message translates to:
  /// **'Open an existing Markdown folder on this device.'**
  String get onboardingPickVaultDesc;

  /// No description provided for @onboardingTrySample.
  ///
  /// In en, this message translates to:
  /// **'Try the sample vault'**
  String get onboardingTrySample;

  /// No description provided for @onboardingTrySampleDesc.
  ///
  /// In en, this message translates to:
  /// **'Explore with pre-made notes and links, then switch anytime.'**
  String get onboardingTrySampleDesc;

  /// No description provided for @onboardingImportNotion.
  ///
  /// In en, this message translates to:
  /// **'Import from Notion'**
  String get onboardingImportNotion;

  /// No description provided for @onboardingImportNotionDesc.
  ///
  /// In en, this message translates to:
  /// **'Turn a Notion Export → Markdown & CSV ZIP into a local vault.'**
  String get onboardingImportNotionDesc;

  /// No description provided for @onboardingSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get onboardingSkip;

  /// No description provided for @onboardingImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String onboardingImportFailed(String error);

  /// No description provided for @dropFilesHere.
  ///
  /// In en, this message translates to:
  /// **'Drop files here'**
  String get dropFilesHere;

  /// No description provided for @dropFilesHint.
  ///
  /// In en, this message translates to:
  /// **'Markdown becomes a note; images, PDFs and media become attachments.'**
  String get dropFilesHint;

  /// No description provided for @droppedAttachmentsImported.
  ///
  /// In en, this message translates to:
  /// **'{count} attachments imported'**
  String droppedAttachmentsImported(int count);

  /// No description provided for @droppedNotesImported.
  ///
  /// In en, this message translates to:
  /// **'{count} notes imported'**
  String droppedNotesImported(int count);

  /// No description provided for @droppedImportErrors.
  ///
  /// In en, this message translates to:
  /// **'{count} files could not be imported'**
  String droppedImportErrors(int count);

  /// No description provided for @settingsSpellcheckLanguages.
  ///
  /// In en, this message translates to:
  /// **'Active spellcheck languages'**
  String get settingsSpellcheckLanguages;

  /// No description provided for @settingsSpellcheckLanguagesDesc.
  ///
  /// In en, this message translates to:
  /// **'A word is accepted when it is valid in any active language.'**
  String get settingsSpellcheckLanguagesDesc;

  /// No description provided for @spellcheckAddToDictionary.
  ///
  /// In en, this message translates to:
  /// **'Add to dictionary'**
  String get spellcheckAddToDictionary;

  /// No description provided for @settingsSpellcheck.
  ///
  /// In en, this message translates to:
  /// **'Spellcheck (Turkish + English)'**
  String get settingsSpellcheck;

  /// No description provided for @settingsSpellcheckDesc.
  ///
  /// In en, this message translates to:
  /// **'Underline unknown words locally with bundled offline dictionaries; no data leaves your device.'**
  String get settingsSpellcheckDesc;

  /// No description provided for @spellcheckCommand.
  ///
  /// In en, this message translates to:
  /// **'Spellcheck'**
  String get spellcheckCommand;

  /// No description provided for @spellcheckEmpty.
  ///
  /// In en, this message translates to:
  /// **'No spelling mistakes found.'**
  String get spellcheckEmpty;

  /// No description provided for @spellcheckNoSuggestions.
  ///
  /// In en, this message translates to:
  /// **'No suggestions'**
  String get spellcheckNoSuggestions;

  /// No description provided for @filePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get filePreview;

  /// No description provided for @fileOpenExternal.
  ///
  /// In en, this message translates to:
  /// **'Open in system app'**
  String get fileOpenExternal;

  /// No description provided for @fileCopyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get fileCopyPath;

  /// No description provided for @csvSummary.
  ///
  /// In en, this message translates to:
  /// **'{rows} rows · {cols} columns'**
  String csvSummary(Object cols, Object rows);

  /// No description provided for @csvConvertBase.
  ///
  /// In en, this message translates to:
  /// **'Convert to .base'**
  String get csvConvertBase;

  /// No description provided for @csvConvertedBase.
  ///
  /// In en, this message translates to:
  /// **'Created {name}'**
  String csvConvertedBase(Object name);

  /// No description provided for @csvEmpty.
  ///
  /// In en, this message translates to:
  /// **'This CSV file has no rows.'**
  String get csvEmpty;

  /// No description provided for @csvTruncated.
  ///
  /// In en, this message translates to:
  /// **'Showing first {shown} of {total} rows.'**
  String csvTruncated(Object shown, Object total);

  /// No description provided for @heicConvert.
  ///
  /// In en, this message translates to:
  /// **'Convert to JPEG'**
  String get heicConvert;

  /// No description provided for @heicConverting.
  ///
  /// In en, this message translates to:
  /// **'Converting…'**
  String get heicConverting;

  /// No description provided for @heicConvertFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not decode this HEIC image. Convert it to JPEG first.'**
  String get heicConvertFailed;

  /// No description provided for @svgLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'SVG file could not be loaded.'**
  String get svgLoadFailed;

  /// No description provided for @docxImportMarkdown.
  ///
  /// In en, this message translates to:
  /// **'Import as Markdown'**
  String get docxImportMarkdown;

  /// No description provided for @docxImported.
  ///
  /// In en, this message translates to:
  /// **'DOCX imported as a new Markdown note.'**
  String get docxImported;

  /// No description provided for @docxImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not import DOCX.'**
  String get docxImportFailed;

  /// No description provided for @docxEmpty.
  ///
  /// In en, this message translates to:
  /// **'This DOCX document has no readable text.'**
  String get docxEmpty;

  /// No description provided for @unknownFileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{type} · {size}'**
  String unknownFileSubtitle(Object size, Object type);

  /// No description provided for @emptyTrash.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty'**
  String get emptyTrash;

  /// No description provided for @focusMode.
  ///
  /// In en, this message translates to:
  /// **'Focus mode'**
  String get focusMode;

  /// No description provided for @typewriterMode.
  ///
  /// In en, this message translates to:
  /// **'Typewriter scrolling'**
  String get typewriterMode;

  /// No description provided for @autoPair.
  ///
  /// In en, this message translates to:
  /// **'Auto-pair brackets'**
  String get autoPair;

  /// No description provided for @lockNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Lock note'**
  String get lockNoteTitle;

  /// No description provided for @lockNoteMenu.
  ///
  /// In en, this message translates to:
  /// **'Lock note…'**
  String get lockNoteMenu;

  /// No description provided for @lockRemoveMenu.
  ///
  /// In en, this message translates to:
  /// **'Remove note lock'**
  String get lockRemoveMenu;

  /// No description provided for @lockPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get lockPassword;

  /// No description provided for @lockConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get lockConfirmPassword;

  /// No description provided for @lockPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match or are empty.'**
  String get lockPasswordMismatch;

  /// No description provided for @lockLockButton.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get lockLockButton;

  /// No description provided for @lockLockedDone.
  ///
  /// In en, this message translates to:
  /// **'Note encrypted and locked.'**
  String get lockLockedDone;

  /// No description provided for @lockRemoved.
  ///
  /// In en, this message translates to:
  /// **'Note lock removed.'**
  String get lockRemoved;

  /// No description provided for @lockFailed.
  ///
  /// In en, this message translates to:
  /// **'Note lock operation failed.'**
  String get lockFailed;

  /// No description provided for @lockNoteLockedHint.
  ///
  /// In en, this message translates to:
  /// **'This note is encrypted. Enter the password to unlock it for this session.'**
  String get lockNoteLockedHint;

  /// No description provided for @lockWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password.'**
  String get lockWrongPassword;

  /// No description provided for @lockUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get lockUnlock;

  /// No description provided for @supertagsTitle.
  ///
  /// In en, this message translates to:
  /// **'Supertags'**
  String get supertagsTitle;

  /// No description provided for @supertagsHint.
  ///
  /// In en, this message translates to:
  /// **'Tags mapped to empty YAML fields. Example: kitap → yazar, puan, durum'**
  String get supertagsHint;

  /// No description provided for @supertagsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No supertag schemas defined yet.'**
  String get supertagsEmpty;

  /// No description provided for @supertagsClear.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get supertagsClear;

  /// No description provided for @supertagsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add / update'**
  String get supertagsAdd;

  /// No description provided for @supertagTagLabel.
  ///
  /// In en, this message translates to:
  /// **'Tag'**
  String get supertagTagLabel;

  /// No description provided for @supertagTagHint.
  ///
  /// In en, this message translates to:
  /// **'kitap'**
  String get supertagTagHint;

  /// No description provided for @supertagFieldsLabel.
  ///
  /// In en, this message translates to:
  /// **'Fields (comma separated)'**
  String get supertagFieldsLabel;

  /// No description provided for @supertagFieldsHint.
  ///
  /// In en, this message translates to:
  /// **'yazar, puan, durum'**
  String get supertagFieldsHint;

  /// No description provided for @supertagAddField.
  ///
  /// In en, this message translates to:
  /// **'Add field'**
  String get supertagAddField;

  /// No description provided for @smartFoldersTitle.
  ///
  /// In en, this message translates to:
  /// **'Smart folders'**
  String get smartFoldersTitle;

  /// No description provided for @readingTimeShort.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min read'**
  String readingTimeShort(Object minutes);

  /// No description provided for @sketchTitle.
  ///
  /// In en, this message translates to:
  /// **'Sketch'**
  String get sketchTitle;

  /// No description provided for @sketchDesc.
  ///
  /// In en, this message translates to:
  /// **'Pure-Flutter diagram board with .excalidraw compatibility and SVG export.'**
  String get sketchDesc;

  /// No description provided for @sketchAddBox.
  ///
  /// In en, this message translates to:
  /// **'Box'**
  String get sketchAddBox;

  /// No description provided for @sketchAddEllipse.
  ///
  /// In en, this message translates to:
  /// **'Ellipse'**
  String get sketchAddEllipse;

  /// No description provided for @sketchAddText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get sketchAddText;

  /// No description provided for @sketchConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get sketchConnect;

  /// No description provided for @sketchExportSvg.
  ///
  /// In en, this message translates to:
  /// **'Export SVG'**
  String get sketchExportSvg;

  /// No description provided for @sketchExported.
  ///
  /// In en, this message translates to:
  /// **'Exported {name}'**
  String sketchExported(Object name);

  /// No description provided for @sketchEditLabel.
  ///
  /// In en, this message translates to:
  /// **'Edit label'**
  String get sketchEditLabel;

  /// No description provided for @canvasTidyUp.
  ///
  /// In en, this message translates to:
  /// **'Tidy up'**
  String get canvasTidyUp;

  /// No description provided for @canvasOpenBoard.
  ///
  /// In en, this message translates to:
  /// **'Open Canvas'**
  String get canvasOpenBoard;

  /// No description provided for @pdfHighlightSendToCanvas.
  ///
  /// In en, this message translates to:
  /// **'Add to Canvas'**
  String get pdfHighlightSendToCanvas;

  /// No description provided for @pdfHighlightAddedToCanvas.
  ///
  /// In en, this message translates to:
  /// **'Added to {name}'**
  String pdfHighlightAddedToCanvas(Object name);

  /// No description provided for @homeTitle.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homeTitle;

  /// No description provided for @homeModuleDesc.
  ///
  /// In en, this message translates to:
  /// **'Customizable dashboard with a writing heatmap, calendar, RSS highlights and quick capture.'**
  String get homeModuleDesc;

  /// No description provided for @homeEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get homeEdit;

  /// No description provided for @homeDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get homeDone;

  /// No description provided for @homeDailyNote.
  ///
  /// In en, this message translates to:
  /// **'Daily note'**
  String get homeDailyNote;

  /// No description provided for @homeNewNote.
  ///
  /// In en, this message translates to:
  /// **'Quick note'**
  String get homeNewNote;

  /// No description provided for @homeAddWidget.
  ///
  /// In en, this message translates to:
  /// **'Add widget'**
  String get homeAddWidget;

  /// No description provided for @homeResetLayout.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get homeResetLayout;

  /// No description provided for @homeEditHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the handle to reorder · resize, hide or remove widgets'**
  String get homeEditHint;

  /// No description provided for @homeAddWidgetCore.
  ///
  /// In en, this message translates to:
  /// **'Core widgets'**
  String get homeAddWidgetCore;

  /// No description provided for @homeAddWidgetModules.
  ///
  /// In en, this message translates to:
  /// **'Modules & plugins'**
  String get homeAddWidgetModules;

  /// No description provided for @homeEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your home is empty'**
  String get homeEmptyTitle;

  /// No description provided for @homeEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Add widgets to shape your calm workspace.'**
  String get homeEmptyBody;

  /// No description provided for @homeHiddenBadge.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get homeHiddenBadge;

  /// No description provided for @homeWidgetDrag.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get homeWidgetDrag;

  /// No description provided for @homeWidgetSpan.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get homeWidgetSpan;

  /// No description provided for @homeWidgetSpanLabel.
  ///
  /// In en, this message translates to:
  /// **'{span} column(s)'**
  String homeWidgetSpanLabel(Object span);

  /// No description provided for @homeWidgetSettings.
  ///
  /// In en, this message translates to:
  /// **'Widget settings'**
  String get homeWidgetSettings;

  /// No description provided for @homeWidgetSettingsDone.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get homeWidgetSettingsDone;

  /// No description provided for @homeRemoveWidget.
  ///
  /// In en, this message translates to:
  /// **'Remove widget'**
  String get homeRemoveWidget;

  /// No description provided for @homeHideWidget.
  ///
  /// In en, this message translates to:
  /// **'Hide widget'**
  String get homeHideWidget;

  /// No description provided for @homeShowWidget.
  ///
  /// In en, this message translates to:
  /// **'Show widget'**
  String get homeShowWidget;

  /// No description provided for @homeHeatmapTitle.
  ///
  /// In en, this message translates to:
  /// **'Writing heatmap'**
  String get homeHeatmapTitle;

  /// No description provided for @homeHeatmapDesc.
  ///
  /// In en, this message translates to:
  /// **'Daily writing activity with streaks and per-day notes.'**
  String get homeHeatmapDesc;

  /// No description provided for @homeHeatmapSettingsWeeks.
  ///
  /// In en, this message translates to:
  /// **'Weeks shown'**
  String get homeHeatmapSettingsWeeks;

  /// No description provided for @homeHeatmapStreakLabel.
  ///
  /// In en, this message translates to:
  /// **'Streak'**
  String get homeHeatmapStreakLabel;

  /// No description provided for @homeHeatmapActiveLabel.
  ///
  /// In en, this message translates to:
  /// **'Active days'**
  String get homeHeatmapActiveLabel;

  /// No description provided for @homeHeatmapWeekLabel.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get homeHeatmapWeekLabel;

  /// No description provided for @homeHeatmapDaysValue.
  ///
  /// In en, this message translates to:
  /// **'{count} days'**
  String homeHeatmapDaysValue(Object count);

  /// No description provided for @homeHeatmapTooltip.
  ///
  /// In en, this message translates to:
  /// **'{date} · {count} notes'**
  String homeHeatmapTooltip(Object count, Object date);

  /// No description provided for @homeHeatmapNoActivity.
  ///
  /// In en, this message translates to:
  /// **'No activity recorded for this day.'**
  String get homeHeatmapNoActivity;

  /// No description provided for @homeHeatmapNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'{count} notes'**
  String homeHeatmapNotesTitle(Object count);

  /// No description provided for @homeHeatmapWords.
  ///
  /// In en, this message translates to:
  /// **'{words} words'**
  String homeHeatmapWords(Object words);

  /// No description provided for @homeCalendarTitle.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get homeCalendarTitle;

  /// No description provided for @homeCalendarDesc.
  ///
  /// In en, this message translates to:
  /// **'Mini monthly calendar with daily notes, tasks and dated notes.'**
  String get homeCalendarDesc;

  /// No description provided for @homeCalendarPrevMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get homeCalendarPrevMonth;

  /// No description provided for @homeCalendarToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get homeCalendarToday;

  /// No description provided for @homeCalendarNextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get homeCalendarNextMonth;

  /// No description provided for @homeCalendarDayTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open {date} in calendar'**
  String homeCalendarDayTooltip(Object date);

  /// No description provided for @homeRecentTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent & bookmarks'**
  String get homeRecentTitle;

  /// No description provided for @homeRecentDesc.
  ///
  /// In en, this message translates to:
  /// **'Continue where you left off or open a bookmark.'**
  String get homeRecentDesc;

  /// No description provided for @homeLimitSetting.
  ///
  /// In en, this message translates to:
  /// **'Item limit'**
  String get homeLimitSetting;

  /// No description provided for @homeRecentTabRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get homeRecentTabRecent;

  /// No description provided for @homeRecentTabBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get homeRecentTabBookmarks;

  /// No description provided for @homeRecentEmpty.
  ///
  /// In en, this message translates to:
  /// **'No notes yet.'**
  String get homeRecentEmpty;

  /// No description provided for @homeBookmarksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet.'**
  String get homeBookmarksEmpty;

  /// No description provided for @homeRssTitle.
  ///
  /// In en, this message translates to:
  /// **'RSS highlights'**
  String get homeRssTitle;

  /// No description provided for @homeRssDesc.
  ///
  /// In en, this message translates to:
  /// **'Starred or unread latest RSS items.'**
  String get homeRssDesc;

  /// No description provided for @homeRssEmpty.
  ///
  /// In en, this message translates to:
  /// **'No feeds or highlights yet.'**
  String get homeRssEmpty;

  /// No description provided for @homeRssOpen.
  ///
  /// In en, this message translates to:
  /// **'Open RSS'**
  String get homeRssOpen;

  /// No description provided for @homeCaptureTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick capture'**
  String get homeCaptureTitle;

  /// No description provided for @homeCaptureDesc.
  ///
  /// In en, this message translates to:
  /// **'Capture a thought into Inbox or today\'s daily note without leaving Home.'**
  String get homeCaptureDesc;

  /// No description provided for @homeCaptureHint.
  ///
  /// In en, this message translates to:
  /// **'Capture something quickly…'**
  String get homeCaptureHint;

  /// No description provided for @homeCaptureSubmit.
  ///
  /// In en, this message translates to:
  /// **'Save capture'**
  String get homeCaptureSubmit;

  /// No description provided for @homeCaptureTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get homeCaptureTarget;

  /// No description provided for @homeCaptureTargetInbox.
  ///
  /// In en, this message translates to:
  /// **'Inbox note'**
  String get homeCaptureTargetInbox;

  /// No description provided for @homeCaptureTargetDaily.
  ///
  /// In en, this message translates to:
  /// **'Daily note'**
  String get homeCaptureTargetDaily;

  /// No description provided for @homeCaptureSavedInbox.
  ///
  /// In en, this message translates to:
  /// **'Saved to Inbox'**
  String get homeCaptureSavedInbox;

  /// No description provided for @homeCaptureSavedDaily.
  ///
  /// In en, this message translates to:
  /// **'Saved to daily note'**
  String get homeCaptureSavedDaily;

  /// No description provided for @homeTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Open tasks'**
  String get homeTasksTitle;

  /// No description provided for @homeTasksDesc.
  ///
  /// In en, this message translates to:
  /// **'Open [ ] tasks from your vault; check them off right here.'**
  String get homeTasksDesc;

  /// No description provided for @homeTasksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No open tasks.'**
  String get homeTasksEmpty;

  /// No description provided for @homeVaultHealthTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault pulse'**
  String get homeVaultHealthTitle;

  /// No description provided for @homeVaultHealthDesc.
  ///
  /// In en, this message translates to:
  /// **'Note count, broken links and orphans at a glance.'**
  String get homeVaultHealthDesc;

  /// No description provided for @homeVaultHealthNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get homeVaultHealthNotes;

  /// No description provided for @homeVaultHealthBroken.
  ///
  /// In en, this message translates to:
  /// **'Broken links'**
  String get homeVaultHealthBroken;

  /// No description provided for @homeVaultHealthOrphans.
  ///
  /// In en, this message translates to:
  /// **'Orphans'**
  String get homeVaultHealthOrphans;

  /// No description provided for @homeVaultHealthOpen.
  ///
  /// In en, this message translates to:
  /// **'Open vault health'**
  String get homeVaultHealthOpen;

  /// No description provided for @homeConceptTitle.
  ///
  /// In en, this message translates to:
  /// **'Concept spotlight'**
  String get homeConceptTitle;

  /// No description provided for @homeConceptDesc.
  ///
  /// In en, this message translates to:
  /// **'A connected concept from today\'s vault with graph and recall shortcuts.'**
  String get homeConceptDesc;

  /// No description provided for @homeConceptEmpty.
  ///
  /// In en, this message translates to:
  /// **'No connected concept to spotlight yet.'**
  String get homeConceptEmpty;

  /// No description provided for @homeConceptGraph.
  ///
  /// In en, this message translates to:
  /// **'Focus graph'**
  String get homeConceptGraph;

  /// No description provided for @homeConceptRecall.
  ///
  /// In en, this message translates to:
  /// **'Active Recall'**
  String get homeConceptRecall;

  /// No description provided for @homeConceptLinks.
  ///
  /// In en, this message translates to:
  /// **'{count} links'**
  String homeConceptLinks(Object count);

  /// No description provided for @homeConceptBasis.
  ///
  /// In en, this message translates to:
  /// **'basis'**
  String get homeConceptBasis;

  /// No description provided for @homeConceptException.
  ///
  /// In en, this message translates to:
  /// **'exception'**
  String get homeConceptException;

  /// No description provided for @settingsOpenHomeOnStartup.
  ///
  /// In en, this message translates to:
  /// **'Open Home on startup'**
  String get settingsOpenHomeOnStartup;

  /// No description provided for @settingsOpenHomeOnStartupDesc.
  ///
  /// In en, this message translates to:
  /// **'Start new local vaults on the Home dashboard instead of a note.'**
  String get settingsOpenHomeOnStartupDesc;

  /// No description provided for @settingsHomeForNewTab.
  ///
  /// In en, this message translates to:
  /// **'Home in new tabs'**
  String get settingsHomeForNewTab;

  /// No description provided for @settingsHomeForNewTabDesc.
  ///
  /// In en, this message translates to:
  /// **'New tab button opens the Home dashboard.'**
  String get settingsHomeForNewTabDesc;

  /// No description provided for @dictionaryLookupAction.
  ///
  /// In en, this message translates to:
  /// **'Look up in dictionary'**
  String get dictionaryLookupAction;

  /// No description provided for @dictionarySearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search a word'**
  String get dictionarySearchHint;

  /// No description provided for @dictionaryNotFound.
  ///
  /// In en, this message translates to:
  /// **'Not found in the dictionary.'**
  String get dictionaryNotFound;

  /// No description provided for @dictionaryNotFoundFor.
  ///
  /// In en, this message translates to:
  /// **'“{word}” was not found in the dictionary.'**
  String dictionaryNotFoundFor(String word);

  /// No description provided for @dictionaryPosNoun.
  ///
  /// In en, this message translates to:
  /// **'noun'**
  String get dictionaryPosNoun;

  /// No description provided for @dictionaryPosVerb.
  ///
  /// In en, this message translates to:
  /// **'verb'**
  String get dictionaryPosVerb;

  /// No description provided for @dictionaryPosAdjective.
  ///
  /// In en, this message translates to:
  /// **'adjective'**
  String get dictionaryPosAdjective;

  /// No description provided for @dictionaryPosAdverb.
  ///
  /// In en, this message translates to:
  /// **'adverb'**
  String get dictionaryPosAdverb;

  /// No description provided for @dictionarySynonyms.
  ///
  /// In en, this message translates to:
  /// **'Synonyms'**
  String get dictionarySynonyms;

  /// No description provided for @moduleDictionaryName.
  ///
  /// In en, this message translates to:
  /// **'Dictionary'**
  String get moduleDictionaryName;

  /// No description provided for @moduleDictionaryDesc.
  ///
  /// In en, this message translates to:
  /// **'Offline English dictionary lookup for selected words'**
  String get moduleDictionaryDesc;

  /// No description provided for @selectionAddLink.
  ///
  /// In en, this message translates to:
  /// **'Add link'**
  String get selectionAddLink;

  /// No description provided for @selectionAddExternalLink.
  ///
  /// In en, this message translates to:
  /// **'Add external link'**
  String get selectionAddExternalLink;

  /// No description provided for @selectionSearchVault.
  ///
  /// In en, this message translates to:
  /// **'Search vault for selection'**
  String get selectionSearchVault;

  /// No description provided for @selectionPastePlain.
  ///
  /// In en, this message translates to:
  /// **'Paste as plain text'**
  String get selectionPastePlain;

  /// No description provided for @selectionSuggestLinked.
  ///
  /// In en, this message translates to:
  /// **'Suggest linked note'**
  String get selectionSuggestLinked;

  /// No description provided for @selectionHeadingMenu.
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get selectionHeadingMenu;

  /// No description provided for @selectionFormatMenu.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get selectionFormatMenu;

  /// No description provided for @selectionInsertMenu.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get selectionInsertMenu;

  /// No description provided for @selectionHeadingNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal text'**
  String get selectionHeadingNormal;

  /// No description provided for @selectionFormatBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get selectionFormatBold;

  /// No description provided for @selectionFormatItalic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get selectionFormatItalic;

  /// No description provided for @selectionFormatStrike.
  ///
  /// In en, this message translates to:
  /// **'Strikethrough'**
  String get selectionFormatStrike;

  /// No description provided for @selectionFormatCode.
  ///
  /// In en, this message translates to:
  /// **'Inline code'**
  String get selectionFormatCode;

  /// No description provided for @selectionFormatQuote.
  ///
  /// In en, this message translates to:
  /// **'Quote'**
  String get selectionFormatQuote;

  /// No description provided for @selectionFormatBulletList.
  ///
  /// In en, this message translates to:
  /// **'Bullet list'**
  String get selectionFormatBulletList;

  /// No description provided for @selectionFormatNumberedList.
  ///
  /// In en, this message translates to:
  /// **'Numbered list'**
  String get selectionFormatNumberedList;

  /// No description provided for @selectionFormatTaskList.
  ///
  /// In en, this message translates to:
  /// **'Task list'**
  String get selectionFormatTaskList;

  /// No description provided for @selectionInsertCallout.
  ///
  /// In en, this message translates to:
  /// **'Callout'**
  String get selectionInsertCallout;

  /// No description provided for @selectionInsertMath.
  ///
  /// In en, this message translates to:
  /// **'Math block'**
  String get selectionInsertMath;

  /// No description provided for @selectionInsertTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get selectionInsertTable;

  /// No description provided for @selectionInsertCodeBlock.
  ///
  /// In en, this message translates to:
  /// **'Code block'**
  String get selectionInsertCodeBlock;

  /// No description provided for @selectionInsertDivider.
  ///
  /// In en, this message translates to:
  /// **'Divider'**
  String get selectionInsertDivider;

  /// No description provided for @selectionSourceNotFound.
  ///
  /// In en, this message translates to:
  /// **'Selection could not be matched to the note source.'**
  String get selectionSourceNotFound;

  /// No description provided for @linkNoteDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Link to note'**
  String get linkNoteDialogTitle;

  /// No description provided for @linkNoteDialogLabel.
  ///
  /// In en, this message translates to:
  /// **'Note name'**
  String get linkNoteDialogLabel;

  /// No description provided for @externalLinkDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Add external link'**
  String get externalLinkDialogTitle;

  /// No description provided for @externalLinkUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'URL'**
  String get externalLinkUrlLabel;

  /// No description provided for @linkedNoteSuggestionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Suggested linked notes'**
  String get linkedNoteSuggestionsTitle;

  /// No description provided for @linkedNoteNoSuggestions.
  ///
  /// In en, this message translates to:
  /// **'No matching notes found.'**
  String get linkedNoteNoSuggestions;

  /// No description provided for @vaultSwitcherTooltip.
  ///
  /// In en, this message translates to:
  /// **'Switch vault'**
  String get vaultSwitcherTooltip;

  /// No description provided for @vaultRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent vaults'**
  String get vaultRecent;

  /// No description provided for @statusCharacters.
  ///
  /// In en, this message translates to:
  /// **'{count} characters'**
  String statusCharacters(Object count);

  /// No description provided for @fileStatsTitle.
  ///
  /// In en, this message translates to:
  /// **'File statistics'**
  String get fileStatsTitle;

  /// No description provided for @fileStatsWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get fileStatsWords;

  /// No description provided for @fileStatsCharacters.
  ///
  /// In en, this message translates to:
  /// **'Characters'**
  String get fileStatsCharacters;

  /// No description provided for @fileStatsReadingTime.
  ///
  /// In en, this message translates to:
  /// **'Reading time'**
  String get fileStatsReadingTime;

  /// No description provided for @fileStatsSize.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get fileStatsSize;

  /// No description provided for @fileStatsCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get fileStatsCreated;

  /// No description provided for @fileStatsModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get fileStatsModified;

  /// No description provided for @fileStatsBacklinks.
  ///
  /// In en, this message translates to:
  /// **'Backlinks'**
  String get fileStatsBacklinks;

  /// No description provided for @fileStatsOutgoing.
  ///
  /// In en, this message translates to:
  /// **'Outgoing links'**
  String get fileStatsOutgoing;

  /// No description provided for @fileStatsPath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get fileStatsPath;

  /// No description provided for @fileStatsReadingMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String fileStatsReadingMinutes(Object minutes);

  /// No description provided for @tabMenuOptions.
  ///
  /// In en, this message translates to:
  /// **'Tab options'**
  String get tabMenuOptions;

  /// No description provided for @tabMenuBookmarkTabs.
  ///
  /// In en, this message translates to:
  /// **'Bookmark tabs…'**
  String get tabMenuBookmarkTabs;

  /// No description provided for @noteMenuChangeIcon.
  ///
  /// In en, this message translates to:
  /// **'Change note icon'**
  String get noteMenuChangeIcon;

  /// No description provided for @copyRelativePath.
  ///
  /// In en, this message translates to:
  /// **'Copy relative path'**
  String get copyRelativePath;

  /// No description provided for @copyAbsolutePath.
  ///
  /// In en, this message translates to:
  /// **'Copy absolute path'**
  String get copyAbsolutePath;

  /// No description provided for @openInLocalGraph.
  ///
  /// In en, this message translates to:
  /// **'Open in linked view'**
  String get openInLocalGraph;

  /// No description provided for @showInExplorer.
  ///
  /// In en, this message translates to:
  /// **'Show in explorer'**
  String get showInExplorer;

  /// No description provided for @noteIconPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose note icon'**
  String get noteIconPickerTitle;

  /// No description provided for @noteIconClear.
  ///
  /// In en, this message translates to:
  /// **'Remove icon'**
  String get noteIconClear;

  /// No description provided for @noteIconCustomHint.
  ///
  /// In en, this message translates to:
  /// **'Emoji or short text'**
  String get noteIconCustomHint;

  /// No description provided for @noteIconApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get noteIconApply;

  /// No description provided for @externalLinkTextLabel.
  ///
  /// In en, this message translates to:
  /// **'Link text'**
  String get externalLinkTextLabel;

  /// No description provided for @settingsModuleContributions.
  ///
  /// In en, this message translates to:
  /// **'{commands} commands · {views} views'**
  String settingsModuleContributions(int commands, int views);

  /// No description provided for @settingsModuleSettings.
  ///
  /// In en, this message translates to:
  /// **'Module settings'**
  String get settingsModuleSettings;

  /// No description provided for @settingsModuleCommands.
  ///
  /// In en, this message translates to:
  /// **'Commands & shortcuts'**
  String get settingsModuleCommands;

  /// No description provided for @settingsModuleCommandsFor.
  ///
  /// In en, this message translates to:
  /// **'Commands & shortcuts · {name}'**
  String settingsModuleCommandsFor(String name);

  /// No description provided for @settingsOpenInHotkeys.
  ///
  /// In en, this message translates to:
  /// **'Open in Hotkeys'**
  String get settingsOpenInHotkeys;

  /// No description provided for @pluginSafeMode.
  ///
  /// In en, this message translates to:
  /// **'Safe mode'**
  String get pluginSafeMode;

  /// No description provided for @pluginSafeModeDesc.
  ///
  /// In en, this message translates to:
  /// **'Disables all community plugins until you turn safe mode off.'**
  String get pluginSafeModeDesc;

  /// No description provided for @pluginSafeModeEnabled.
  ///
  /// In en, this message translates to:
  /// **'Safe mode is on — community plugins are disabled.'**
  String get pluginSafeModeEnabled;

  /// No description provided for @pluginEnableSafeMode.
  ///
  /// In en, this message translates to:
  /// **'Enable safe mode'**
  String get pluginEnableSafeMode;

  /// No description provided for @pluginAutoUpdateCheck.
  ///
  /// In en, this message translates to:
  /// **'Auto-update bundled plugins'**
  String get pluginAutoUpdateCheck;

  /// No description provided for @pluginUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get pluginUpdateAvailable;

  /// No description provided for @pluginUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get pluginUpdate;

  /// No description provided for @pluginUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated plugin: {name} {version}'**
  String pluginUpdated(String name, String version);

  /// No description provided for @pluginDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get pluginDetails;

  /// No description provided for @pluginDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Plugin details'**
  String get pluginDetailsTitle;

  /// No description provided for @pluginDataFolder.
  ///
  /// In en, this message translates to:
  /// **'Data folder'**
  String get pluginDataFolder;

  /// No description provided for @pluginViewLogs.
  ///
  /// In en, this message translates to:
  /// **'View logs'**
  String get pluginViewLogs;

  /// No description provided for @pluginNoLogs.
  ///
  /// In en, this message translates to:
  /// **'No log entries yet'**
  String get pluginNoLogs;

  /// No description provided for @pluginRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get pluginRetry;

  /// No description provided for @pluginMoreActions.
  ///
  /// In en, this message translates to:
  /// **'Plugin actions'**
  String get pluginMoreActions;

  /// No description provided for @pluginDetailId.
  ///
  /// In en, this message translates to:
  /// **'ID'**
  String get pluginDetailId;

  /// No description provided for @pluginDetailAuthor.
  ///
  /// In en, this message translates to:
  /// **'Author'**
  String get pluginDetailAuthor;

  /// No description provided for @pluginDetailStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get pluginDetailStatus;

  /// No description provided for @pluginDetailApiVersion.
  ///
  /// In en, this message translates to:
  /// **'API version'**
  String get pluginDetailApiVersion;

  /// No description provided for @pluginDetailKeybindings.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get pluginDetailKeybindings;

  /// No description provided for @pluginDetailCodeBlocks.
  ///
  /// In en, this message translates to:
  /// **'Code blocks'**
  String get pluginDetailCodeBlocks;

  /// No description provided for @pluginCatalogInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get pluginCatalogInstalled;

  /// No description provided for @mermaidDiagramTitle.
  ///
  /// In en, this message translates to:
  /// **'Mermaid diagram'**
  String get mermaidDiagramTitle;

  /// No description provided for @mermaidRenderError.
  ///
  /// In en, this message translates to:
  /// **'Could not render Mermaid diagram'**
  String get mermaidRenderError;

  /// No description provided for @mermaidUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This diagram type is not supported yet.'**
  String get mermaidUnsupported;

  /// No description provided for @mermaidShowSource.
  ///
  /// In en, this message translates to:
  /// **'Show source'**
  String get mermaidShowSource;

  /// No description provided for @mermaidHideSource.
  ///
  /// In en, this message translates to:
  /// **'Hide source'**
  String get mermaidHideSource;

  /// No description provided for @mermaidResetZoom.
  ///
  /// In en, this message translates to:
  /// **'Reset zoom'**
  String get mermaidResetZoom;

  /// No description provided for @mermaidFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get mermaidFullscreen;

  /// No description provided for @mermaidExitFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Exit fullscreen'**
  String get mermaidExitFullscreen;

  /// No description provided for @mermaidEditSource.
  ///
  /// In en, this message translates to:
  /// **'Edit source'**
  String get mermaidEditSource;

  /// No description provided for @mermaidCopySvg.
  ///
  /// In en, this message translates to:
  /// **'Copy SVG'**
  String get mermaidCopySvg;

  /// No description provided for @mermaidCopySvgDone.
  ///
  /// In en, this message translates to:
  /// **'SVG copied to clipboard'**
  String get mermaidCopySvgDone;

  /// No description provided for @mermaidExportSvg.
  ///
  /// In en, this message translates to:
  /// **'Export SVG'**
  String get mermaidExportSvg;

  /// No description provided for @mermaidExportPng.
  ///
  /// In en, this message translates to:
  /// **'Export PNG'**
  String get mermaidExportPng;

  /// No description provided for @mermaidExportSketch.
  ///
  /// In en, this message translates to:
  /// **'Export to Sketch'**
  String get mermaidExportSketch;

  /// No description provided for @mermaidExported.
  ///
  /// In en, this message translates to:
  /// **'Exported {name}'**
  String mermaidExported(String name);

  /// No description provided for @mermaidExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export diagram'**
  String get mermaidExportFailed;

  /// No description provided for @slashMermaid.
  ///
  /// In en, this message translates to:
  /// **'Mermaid diagram'**
  String get slashMermaid;

  /// No description provided for @settingsModuleNoSettings.
  ///
  /// In en, this message translates to:
  /// **'No settings'**
  String get settingsModuleNoSettings;

  /// No description provided for @settingsGraphAmbientMotion.
  ///
  /// In en, this message translates to:
  /// **'Ambient graph motion'**
  String get settingsGraphAmbientMotion;

  /// No description provided for @settingsGraphAmbientMotionDesc.
  ///
  /// In en, this message translates to:
  /// **'Gentle variable sway on overview graph nodes. Off by default to avoid idle GPU/CPU wakeups.'**
  String get settingsGraphAmbientMotionDesc;

  /// No description provided for @settingsInlineBacklinks.
  ///
  /// In en, this message translates to:
  /// **'Show backlinks below note'**
  String get settingsInlineBacklinks;

  /// No description provided for @settingsInlineBacklinksDesc.
  ///
  /// In en, this message translates to:
  /// **'Show a collapsible backlinks section at the end of the reading view.'**
  String get settingsInlineBacklinksDesc;

  /// No description provided for @moduleRandomName.
  ///
  /// In en, this message translates to:
  /// **'Random note'**
  String get moduleRandomName;

  /// No description provided for @moduleRandomDesc.
  ///
  /// In en, this message translates to:
  /// **'Open a random note from the current vault.'**
  String get moduleRandomDesc;

  /// No description provided for @commandRandomNote.
  ///
  /// In en, this message translates to:
  /// **'Open random note'**
  String get commandRandomNote;

  /// No description provided for @panelFootnotes.
  ///
  /// In en, this message translates to:
  /// **'Footnotes'**
  String get panelFootnotes;

  /// No description provided for @splitNoteCommand.
  ///
  /// In en, this message translates to:
  /// **'Split note…'**
  String get splitNoteCommand;

  /// No description provided for @splitNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Split note'**
  String get splitNoteTitle;

  /// No description provided for @splitAtCursor.
  ///
  /// In en, this message translates to:
  /// **'At cursor'**
  String get splitAtCursor;

  /// No description provided for @splitAtHeadingHint.
  ///
  /// In en, this message translates to:
  /// **'Choose where to split'**
  String get splitAtHeadingHint;

  /// No description provided for @splitNoTargets.
  ///
  /// In en, this message translates to:
  /// **'Place the cursor or add a heading to split.'**
  String get splitNoTargets;

  /// No description provided for @splitEmptyAfter.
  ///
  /// In en, this message translates to:
  /// **'There is no content after the split point.'**
  String get splitEmptyAfter;

  /// No description provided for @splitSuccess.
  ///
  /// In en, this message translates to:
  /// **'Split into [[{title}]]'**
  String splitSuccess(String title);

  /// No description provided for @openSlidesCommand.
  ///
  /// In en, this message translates to:
  /// **'Start slideshow'**
  String get openSlidesCommand;

  /// No description provided for @slidesTitle.
  ///
  /// In en, this message translates to:
  /// **'Slides'**
  String get slidesTitle;

  /// No description provided for @slidesNoSlides.
  ///
  /// In en, this message translates to:
  /// **'No slides found. Separate slides with ---.'**
  String get slidesNoSlides;

  /// No description provided for @slidesPrev.
  ///
  /// In en, this message translates to:
  /// **'Previous slide'**
  String get slidesPrev;

  /// No description provided for @slidesNext.
  ///
  /// In en, this message translates to:
  /// **'Next slide'**
  String get slidesNext;

  /// No description provided for @slidesCounter.
  ///
  /// In en, this message translates to:
  /// **'{current} / {total}'**
  String slidesCounter(int current, int total);

  /// No description provided for @uniqueNoteCommand.
  ///
  /// In en, this message translates to:
  /// **'Create unique note'**
  String get uniqueNoteCommand;

  /// No description provided for @uniqueNoteGroup.
  ///
  /// In en, this message translates to:
  /// **'Unique note'**
  String get uniqueNoteGroup;

  /// No description provided for @uniqueNoteDesc.
  ///
  /// In en, this message translates to:
  /// **'Create a Zettelkasten-style note with a YYYYMMDDHHmm title and optional template.'**
  String get uniqueNoteDesc;

  /// No description provided for @uniqueNoteDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Unique note'**
  String get uniqueNoteDialogTitle;

  /// No description provided for @uniqueNoteTemplate.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get uniqueNoteTemplate;

  /// No description provided for @uniqueNoteBlankTemplate.
  ///
  /// In en, this message translates to:
  /// **'Blank'**
  String get uniqueNoteBlankTemplate;

  /// No description provided for @pluginNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get pluginNotInstalled;

  /// No description provided for @pluginExperimental.
  ///
  /// In en, this message translates to:
  /// **'Experimental'**
  String get pluginExperimental;

  /// No description provided for @collapseSection.
  ///
  /// In en, this message translates to:
  /// **'Collapse section'**
  String get collapseSection;

  /// No description provided for @expandSection.
  ///
  /// In en, this message translates to:
  /// **'Expand section'**
  String get expandSection;

  /// No description provided for @calendarTitle.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendarTitle;

  /// No description provided for @calendarModuleDesc.
  ///
  /// In en, this message translates to:
  /// **'Full-screen month, week and agenda view of notes, tasks and calendar subscriptions.'**
  String get calendarModuleDesc;

  /// No description provided for @calendarViewMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get calendarViewMonth;

  /// No description provided for @calendarViewWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get calendarViewWeek;

  /// No description provided for @calendarViewAgenda.
  ///
  /// In en, this message translates to:
  /// **'Agenda'**
  String get calendarViewAgenda;

  /// No description provided for @calendarPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get calendarPrevious;

  /// No description provided for @calendarNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get calendarNext;

  /// No description provided for @calendarToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get calendarToday;

  /// No description provided for @calendarAdd.
  ///
  /// In en, this message translates to:
  /// **'Add entry'**
  String get calendarAdd;

  /// No description provided for @calendarQuickAddTitle.
  ///
  /// In en, this message translates to:
  /// **'New calendar entry'**
  String get calendarQuickAddTitle;

  /// No description provided for @calendarQuickAddTask.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get calendarQuickAddTask;

  /// No description provided for @calendarQuickAddNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get calendarQuickAddNote;

  /// No description provided for @calendarQuickAddTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get calendarQuickAddTitleLabel;

  /// No description provided for @calendarQuickAddTime.
  ///
  /// In en, this message translates to:
  /// **'Time (HH:MM, optional)'**
  String get calendarQuickAddTime;

  /// No description provided for @calendarQuickAddType.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get calendarQuickAddType;

  /// No description provided for @calendarTemplateNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get calendarTemplateNote;

  /// No description provided for @calendarTemplateLecture.
  ///
  /// In en, this message translates to:
  /// **'Lecture'**
  String get calendarTemplateLecture;

  /// No description provided for @calendarTemplateMeeting.
  ///
  /// In en, this message translates to:
  /// **'Meeting'**
  String get calendarTemplateMeeting;

  /// No description provided for @calendarTemplateExam.
  ///
  /// In en, this message translates to:
  /// **'Exam'**
  String get calendarTemplateExam;

  /// No description provided for @calendarQuickAddSave.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get calendarQuickAddSave;

  /// No description provided for @calendarQuickAddTaskAdded.
  ///
  /// In en, this message translates to:
  /// **'Task added to the daily note'**
  String get calendarQuickAddTaskAdded;

  /// No description provided for @calendarQuickAddNoteCreated.
  ///
  /// In en, this message translates to:
  /// **'Context note created'**
  String get calendarQuickAddNoteCreated;

  /// No description provided for @calendarDailyNote.
  ///
  /// In en, this message translates to:
  /// **'Daily note'**
  String get calendarDailyNote;

  /// No description provided for @calendarOpenDailyNote.
  ///
  /// In en, this message translates to:
  /// **'Open daily note'**
  String get calendarOpenDailyNote;

  /// No description provided for @calendarNoEvents.
  ///
  /// In en, this message translates to:
  /// **'No entries for this day.'**
  String get calendarNoEvents;

  /// No description provided for @calendarAgendaEmpty.
  ///
  /// In en, this message translates to:
  /// **'No upcoming entries.'**
  String get calendarAgendaEmpty;

  /// No description provided for @calendarAllDay.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get calendarAllDay;

  /// No description provided for @calendarTaskSource.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get calendarTaskSource;

  /// No description provided for @calendarFrontmatterSource.
  ///
  /// In en, this message translates to:
  /// **'Note field'**
  String get calendarFrontmatterSource;

  /// No description provided for @calendarExternalSource.
  ///
  /// In en, this message translates to:
  /// **'Subscription'**
  String get calendarExternalSource;

  /// No description provided for @calendarCompleteTask.
  ///
  /// In en, this message translates to:
  /// **'Mark task complete'**
  String get calendarCompleteTask;

  /// No description provided for @calendarRescheduleHint.
  ///
  /// In en, this message translates to:
  /// **'Drag to another day to reschedule'**
  String get calendarRescheduleHint;

  /// No description provided for @calendarSources.
  ///
  /// In en, this message translates to:
  /// **'Calendar sources'**
  String get calendarSources;

  /// No description provided for @calendarSubscriptions.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions (.ics)'**
  String get calendarSubscriptions;

  /// No description provided for @calendarAddSubscription.
  ///
  /// In en, this message translates to:
  /// **'Add subscription'**
  String get calendarAddSubscription;

  /// No description provided for @calendarSubscriptionName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get calendarSubscriptionName;

  /// No description provided for @calendarSubscriptionUrl.
  ///
  /// In en, this message translates to:
  /// **'ICS URL'**
  String get calendarSubscriptionUrl;

  /// No description provided for @calendarSubscriptionRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get calendarSubscriptionRefresh;

  /// No description provided for @calendarSubscriptionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get calendarSubscriptionRemove;

  /// No description provided for @calendarSubscriptionEmpty.
  ///
  /// In en, this message translates to:
  /// **'No external calendar subscriptions yet.'**
  String get calendarSubscriptionEmpty;

  /// No description provided for @calendarSubscriptionRealVaultHint.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions are stored in the vault\'s .locus/calendar folder.'**
  String get calendarSubscriptionRealVaultHint;

  /// No description provided for @calendarSubscriptionRefreshAll.
  ///
  /// In en, this message translates to:
  /// **'Refresh all'**
  String get calendarSubscriptionRefreshAll;

  /// No description provided for @calendarSubscriptionInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid http(s) URL'**
  String get calendarSubscriptionInvalidUrl;

  /// No description provided for @calendarSubscriptionAdded.
  ///
  /// In en, this message translates to:
  /// **'Subscription added'**
  String get calendarSubscriptionAdded;

  /// No description provided for @calendarSubscriptionRemoved.
  ///
  /// In en, this message translates to:
  /// **'Subscription removed'**
  String get calendarSubscriptionRemoved;

  /// No description provided for @calendarSubscriptionRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Refreshed: {count} events'**
  String calendarSubscriptionRefreshed(Object count);

  /// No description provided for @calendarSubscriptionRefreshError.
  ///
  /// In en, this message translates to:
  /// **'Could not refresh: {message}'**
  String calendarSubscriptionRefreshError(Object message);

  /// No description provided for @calendarExportIcs.
  ///
  /// In en, this message translates to:
  /// **'Export .ics'**
  String get calendarExportIcs;

  /// No description provided for @calendarExportDone.
  ///
  /// In en, this message translates to:
  /// **'Exported to {path}'**
  String calendarExportDone(Object path);

  /// No description provided for @calendarExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export calendar'**
  String get calendarExportFailed;

  /// No description provided for @calendarEventDialogCreateNote.
  ///
  /// In en, this message translates to:
  /// **'Create note'**
  String get calendarEventDialogCreateNote;

  /// No description provided for @calendarEventDialogLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get calendarEventDialogLocation;

  /// No description provided for @calendarEventDialogCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendarEventDialogCalendar;

  /// No description provided for @calendarMoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not move entry'**
  String get calendarMoveFailed;

  /// No description provided for @calendarCompleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete task'**
  String get calendarCompleteFailed;

  /// No description provided for @calendarSelectedDay.
  ///
  /// In en, this message translates to:
  /// **'Selected day'**
  String get calendarSelectedDay;

  /// No description provided for @calendarNoSourcesHint.
  ///
  /// In en, this message translates to:
  /// **'Local notes, tasks and dated fields are always included.'**
  String get calendarNoSourcesHint;

  /// No description provided for @settingsAi.
  ///
  /// In en, this message translates to:
  /// **'AI access'**
  String get settingsAi;

  /// No description provided for @settingsAiDesc.
  ///
  /// In en, this message translates to:
  /// **'Local MCP bridge that lets external AI clients read your vault and propose or apply changes under your control.'**
  String get settingsAiDesc;

  /// No description provided for @mcpEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable AI access (MCP)'**
  String get mcpEnable;

  /// No description provided for @mcpEnableDesc.
  ///
  /// In en, this message translates to:
  /// **'Master switch. When off, the local bridge socket is closed and no client can connect.'**
  String get mcpEnableDesc;

  /// No description provided for @mcpStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Bridge running'**
  String get mcpStatusRunning;

  /// No description provided for @mcpStatusStopped.
  ///
  /// In en, this message translates to:
  /// **'Bridge stopped'**
  String get mcpStatusStopped;

  /// No description provided for @mcpEndpointLabel.
  ///
  /// In en, this message translates to:
  /// **'Endpoint: {path}'**
  String mcpEndpointLabel(String path);

  /// No description provided for @mcpDefaultModeHint.
  ///
  /// In en, this message translates to:
  /// **'New clients always start in Proposer mode: they can read and suggest changes, but every write waits for your approval.'**
  String get mcpDefaultModeHint;

  /// No description provided for @mcpClients.
  ///
  /// In en, this message translates to:
  /// **'Approved clients'**
  String get mcpClients;

  /// No description provided for @mcpNoClients.
  ///
  /// In en, this message translates to:
  /// **'No AI clients approved yet.'**
  String get mcpNoClients;

  /// No description provided for @mcpClientName.
  ///
  /// In en, this message translates to:
  /// **'Client name'**
  String get mcpClientName;

  /// No description provided for @mcpAddClient.
  ///
  /// In en, this message translates to:
  /// **'Add client'**
  String get mcpAddClient;

  /// No description provided for @mcpRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get mcpRevoke;

  /// No description provided for @mcpUnrevoke.
  ///
  /// In en, this message translates to:
  /// **'Re-enable'**
  String get mcpUnrevoke;

  /// No description provided for @mcpRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get mcpRemove;

  /// No description provided for @mcpRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get mcpRevoked;

  /// No description provided for @mcpModeReader.
  ///
  /// In en, this message translates to:
  /// **'Reader'**
  String get mcpModeReader;

  /// No description provided for @mcpModeProposer.
  ///
  /// In en, this message translates to:
  /// **'Proposer'**
  String get mcpModeProposer;

  /// No description provided for @mcpModeWriter.
  ///
  /// In en, this message translates to:
  /// **'Writer'**
  String get mcpModeWriter;

  /// No description provided for @mcpModeReaderDesc.
  ///
  /// In en, this message translates to:
  /// **'Read-only access to notes, search and graph relations.'**
  String get mcpModeReaderDesc;

  /// No description provided for @mcpModeProposerDesc.
  ///
  /// In en, this message translates to:
  /// **'Can read and suggest edits; every change waits for your approval in Locus.'**
  String get mcpModeProposerDesc;

  /// No description provided for @mcpModeWriterDesc.
  ///
  /// In en, this message translates to:
  /// **'Can write, rename and trash notes directly, with snapshots and undo.'**
  String get mcpModeWriterDesc;

  /// No description provided for @mcpWriteScope.
  ///
  /// In en, this message translates to:
  /// **'Write scope folders'**
  String get mcpWriteScope;

  /// No description provided for @mcpWriteScopeHint.
  ///
  /// In en, this message translates to:
  /// **'Comma-separated vault folders (for example: Inbox, Ders). Empty means the whole vault.'**
  String get mcpWriteScopeHint;

  /// No description provided for @mcpPendingConnections.
  ///
  /// In en, this message translates to:
  /// **'Pending connection requests'**
  String get mcpPendingConnections;

  /// No description provided for @mcpNoPendingConnections.
  ///
  /// In en, this message translates to:
  /// **'No pending connection requests.'**
  String get mcpNoPendingConnections;

  /// No description provided for @mcpPendingConnectionItem.
  ///
  /// In en, this message translates to:
  /// **'{name} requests access'**
  String mcpPendingConnectionItem(String name);

  /// No description provided for @mcpApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get mcpApprove;

  /// No description provided for @mcpReject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get mcpReject;

  /// No description provided for @mcpProposals.
  ///
  /// In en, this message translates to:
  /// **'Pending edit proposals'**
  String get mcpProposals;

  /// No description provided for @mcpNoProposals.
  ///
  /// In en, this message translates to:
  /// **'No pending proposals.'**
  String get mcpNoProposals;

  /// No description provided for @mcpAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get mcpAccept;

  /// No description provided for @mcpProposalBy.
  ///
  /// In en, this message translates to:
  /// **'Proposed by {name}'**
  String mcpProposalBy(String name);

  /// No description provided for @mcpResolvedProposals.
  ///
  /// In en, this message translates to:
  /// **'Resolved proposals'**
  String get mcpResolvedProposals;

  /// No description provided for @mcpProposalAccepted.
  ///
  /// In en, this message translates to:
  /// **'Accepted'**
  String get mcpProposalAccepted;

  /// No description provided for @mcpProposalRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get mcpProposalRejected;

  /// No description provided for @mcpProposalFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get mcpProposalFailed;

  /// No description provided for @mcpProposalKindEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get mcpProposalKindEdit;

  /// No description provided for @mcpProposalKindCreate.
  ///
  /// In en, this message translates to:
  /// **'Create note'**
  String get mcpProposalKindCreate;

  /// No description provided for @mcpProposalKindAppend.
  ///
  /// In en, this message translates to:
  /// **'Append'**
  String get mcpProposalKindAppend;

  /// No description provided for @mcpProposalKindRename.
  ///
  /// In en, this message translates to:
  /// **'Rename / move'**
  String get mcpProposalKindRename;

  /// No description provided for @mcpProposalKindTrash.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get mcpProposalKindTrash;

  /// No description provided for @mcpAuditLog.
  ///
  /// In en, this message translates to:
  /// **'AI activity'**
  String get mcpAuditLog;

  /// No description provided for @mcpNoAudit.
  ///
  /// In en, this message translates to:
  /// **'No AI activity yet.'**
  String get mcpNoAudit;

  /// No description provided for @mcpUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get mcpUndo;

  /// No description provided for @mcpUndoFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not undo this action'**
  String get mcpUndoFailed;

  /// No description provided for @mcpAttentionConnection.
  ///
  /// In en, this message translates to:
  /// **'An AI client is asking to connect to Locus.'**
  String get mcpAttentionConnection;

  /// No description provided for @mcpAttentionProposal.
  ///
  /// In en, this message translates to:
  /// **'An AI edit proposal is waiting for approval.'**
  String get mcpAttentionProposal;

  /// No description provided for @mcpOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open AI settings'**
  String get mcpOpenSettings;

  /// No description provided for @mcpShimTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect an AI client'**
  String get mcpShimTitle;

  /// No description provided for @mcpShimHint.
  ///
  /// In en, this message translates to:
  /// **'Add this command as a local stdio MCP server in your AI client. Locus must be open with this vault loaded:'**
  String get mcpShimHint;

  /// No description provided for @mcpShimCommand.
  ///
  /// In en, this message translates to:
  /// **'locus-mcp --vault {path}'**
  String mcpShimCommand(String path);

  /// No description provided for @mcpCopyCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get mcpCopyCommand;

  /// No description provided for @mcpCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get mcpCopied;

  /// No description provided for @mcpTokenTitle.
  ///
  /// In en, this message translates to:
  /// **'Client token created'**
  String get mcpTokenTitle;

  /// No description provided for @mcpTokenBody.
  ///
  /// In en, this message translates to:
  /// **'Copy this token now; it is only shown once. The stdio shim stores it automatically after the first approved connection.'**
  String get mcpTokenBody;

  /// No description provided for @mcpSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update AI access settings'**
  String get mcpSaveFailed;

  /// No description provided for @mcpScopeWholeVault.
  ///
  /// In en, this message translates to:
  /// **'Whole vault'**
  String get mcpScopeWholeVault;

  /// No description provided for @mcpScopeFolders.
  ///
  /// In en, this message translates to:
  /// **'Write scope: {folders}'**
  String mcpScopeFolders(String folders);

  /// No description provided for @mcpNoActiveEditor.
  ///
  /// In en, this message translates to:
  /// **'No active note editor'**
  String get mcpNoActiveEditor;

  /// No description provided for @largeNoteSourceBanner.
  ///
  /// In en, this message translates to:
  /// **'Large note opened in Source mode for smooth editing.'**
  String get largeNoteSourceBanner;

  /// No description provided for @largeNoteEnableLive.
  ///
  /// In en, this message translates to:
  /// **'Use Live Preview'**
  String get largeNoteEnableLive;

  /// No description provided for @noteConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Note changed on disk'**
  String get noteConflictTitle;

  /// No description provided for @noteConflictAutoMergeReady.
  ///
  /// In en, this message translates to:
  /// **'Changes do not overlap and can be merged automatically.'**
  String get noteConflictAutoMergeReady;

  /// No description provided for @noteConflictCount.
  ///
  /// In en, this message translates to:
  /// **'{count} conflicting section(s) found.'**
  String noteConflictCount(int count);

  /// No description provided for @noteConflictAutoMerge.
  ///
  /// In en, this message translates to:
  /// **'Auto-merge'**
  String get noteConflictAutoMerge;

  /// No description provided for @noteConflictMergeWithMarkers.
  ///
  /// In en, this message translates to:
  /// **'Merge with markers'**
  String get noteConflictMergeWithMarkers;

  /// No description provided for @noteConflictViewDiff.
  ///
  /// In en, this message translates to:
  /// **'View diff'**
  String get noteConflictViewDiff;

  /// No description provided for @noteConflictHideDiff.
  ///
  /// In en, this message translates to:
  /// **'Hide diff'**
  String get noteConflictHideDiff;

  /// No description provided for @noteConflictLocalLabel.
  ///
  /// In en, this message translates to:
  /// **'Local (your version)'**
  String get noteConflictLocalLabel;

  /// No description provided for @noteConflictExternalLabel.
  ///
  /// In en, this message translates to:
  /// **'External (on disk)'**
  String get noteConflictExternalLabel;

  /// No description provided for @splitLivePreviewBadge.
  ///
  /// In en, this message translates to:
  /// **'Live preview'**
  String get splitLivePreviewBadge;

  /// No description provided for @splitScrollSyncOn.
  ///
  /// In en, this message translates to:
  /// **'Scroll sync on'**
  String get splitScrollSyncOn;

  /// No description provided for @splitScrollSyncOff.
  ///
  /// In en, this message translates to:
  /// **'Scroll sync off'**
  String get splitScrollSyncOff;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'tr':
      return AppLocalizationsTr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
