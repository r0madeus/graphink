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
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('tr'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Graphink'**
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

  /// No description provided for @checkingUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get checkingUpdates;

  /// No description provided for @updateVersionAvailable.
  ///
  /// In en, this message translates to:
  /// **'Graphink {tag} is available'**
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
