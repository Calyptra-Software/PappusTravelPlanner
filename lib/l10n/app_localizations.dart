import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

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

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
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
    Locale('de'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Pappus Travel Planner'**
  String get appTitle;

  /// No description provided for @tripsTitle.
  ///
  /// In en, this message translates to:
  /// **'My Trips'**
  String get tripsTitle;

  /// No description provided for @newTrip.
  ///
  /// In en, this message translates to:
  /// **'New trip'**
  String get newTrip;

  /// No description provided for @noTripsTitle.
  ///
  /// In en, this message translates to:
  /// **'No trips yet'**
  String get noTripsTitle;

  /// No description provided for @noTripsBody.
  ///
  /// In en, this message translates to:
  /// **'Tap “New trip” to plan your first adventure.'**
  String get noTripsBody;

  /// No description provided for @searchTrips.
  ///
  /// In en, this message translates to:
  /// **'Search trips'**
  String get searchTrips;

  /// No description provided for @searchTripsHint.
  ///
  /// In en, this message translates to:
  /// **'Title, destination or notes'**
  String get searchTripsHint;

  /// No description provided for @filterTrips.
  ///
  /// In en, this message translates to:
  /// **'Filter and sort'**
  String get filterTrips;

  /// No description provided for @filterTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filterTitle;

  /// No description provided for @filterAndSort.
  ///
  /// In en, this message translates to:
  /// **'Filter & sort'**
  String get filterAndSort;

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearFilters;

  /// No description provided for @tripsMatching.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, =1{{shown} of 1 trip} other{{shown} of {total} trips}}'**
  String tripsMatching(int shown, int total);

  /// No description provided for @routinesMatching.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, =1{{shown} of 1 routine} other{{shown} of {total} routines}}'**
  String routinesMatching(int shown, int total);

  /// No description provided for @statusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusLabel;

  /// No description provided for @tripStatusUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get tripStatusUpcoming;

  /// No description provided for @tripStatusOngoing.
  ///
  /// In en, this message translates to:
  /// **'Ongoing'**
  String get tripStatusOngoing;

  /// No description provided for @tripStatusPast.
  ///
  /// In en, this message translates to:
  /// **'Past'**
  String get tripStatusPast;

  /// No description provided for @tripStatusUndated.
  ///
  /// In en, this message translates to:
  /// **'No dates'**
  String get tripStatusUndated;

  /// No description provided for @sortLabel.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sortLabel;

  /// No description provided for @sortDateAsc.
  ///
  /// In en, this message translates to:
  /// **'Date (soonest)'**
  String get sortDateAsc;

  /// No description provided for @sortDateDesc.
  ///
  /// In en, this message translates to:
  /// **'Date (latest)'**
  String get sortDateDesc;

  /// No description provided for @sortNameAsc.
  ///
  /// In en, this message translates to:
  /// **'Name (A–Z)'**
  String get sortNameAsc;

  /// No description provided for @sortCreatedDesc.
  ///
  /// In en, this message translates to:
  /// **'Recently added'**
  String get sortCreatedDesc;

  /// No description provided for @sortExpenseDesc.
  ///
  /// In en, this message translates to:
  /// **'Expenses (highest)'**
  String get sortExpenseDesc;

  /// No description provided for @sortExpenseAsc.
  ///
  /// In en, this message translates to:
  /// **'Expenses (lowest)'**
  String get sortExpenseAsc;

  /// No description provided for @anyDate.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get anyDate;

  /// No description provided for @noTripsFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching trips'**
  String get noTripsFoundTitle;

  /// No description provided for @noTripsFoundBody.
  ///
  /// In en, this message translates to:
  /// **'No trips match “{query}”.'**
  String noTripsFoundBody(String query);

  /// No description provided for @genericError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong:\n{error}'**
  String genericError(String error);

  /// No description provided for @days.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String days(int count);

  /// No description provided for @entries.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 entry} other{{count} entries}}'**
  String entries(int count);

  /// No description provided for @datesNotSet.
  ///
  /// In en, this message translates to:
  /// **'Dates not set'**
  String get datesNotSet;

  /// No description provided for @until.
  ///
  /// In en, this message translates to:
  /// **'Until {date}'**
  String until(String date);

  /// No description provided for @editTrip.
  ///
  /// In en, this message translates to:
  /// **'Edit trip'**
  String get editTrip;

  /// No description provided for @shareTrip.
  ///
  /// In en, this message translates to:
  /// **'Share trip'**
  String get shareTrip;

  /// No description provided for @shareTripSaved.
  ///
  /// In en, this message translates to:
  /// **'Trip file saved.'**
  String get shareTripSaved;

  /// No description provided for @shareTripFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not share this trip.'**
  String get shareTripFailed;

  /// No description provided for @exportPdf.
  ///
  /// In en, this message translates to:
  /// **'Export as PDF'**
  String get exportPdf;

  /// No description provided for @exportPdfFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export this trip as PDF.'**
  String get exportPdfFailed;

  /// Menu entry that writes the lines the trip's entries carry as a GPX file, for opening in a mapping tool.
  ///
  /// In en, this message translates to:
  /// **'Export lines (GPX)…'**
  String get exportGpx;

  /// Shown when the GPX export was asked for on a trip whose entries carry no recorded or computed line.
  ///
  /// In en, this message translates to:
  /// **'This trip has no lines to export'**
  String get exportGpxEmpty;

  /// Shown when writing the GPX file failed.
  ///
  /// In en, this message translates to:
  /// **'Could not export the lines'**
  String get exportGpxFailed;

  /// No description provided for @exportIcs.
  ///
  /// In en, this message translates to:
  /// **'Export to calendar'**
  String get exportIcs;

  /// No description provided for @exportIcsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export this trip to a calendar.'**
  String get exportIcsFailed;

  /// No description provided for @exportAction.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportAction;

  /// No description provided for @pdfSectionsTitle.
  ///
  /// In en, this message translates to:
  /// **'What goes into the PDF'**
  String get pdfSectionsTitle;

  /// No description provided for @pdfSectionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The trip\'s name, dates and participants are always included.'**
  String get pdfSectionsSubtitle;

  /// No description provided for @pdfSectionEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing recorded'**
  String get pdfSectionEmpty;

  /// No description provided for @pdfInclSettlements.
  ///
  /// In en, this message translates to:
  /// **'Settlements included'**
  String get pdfInclSettlements;

  /// No description provided for @pdfLists.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 list} other{{count} lists}}'**
  String pdfLists(int count);

  /// No description provided for @pdfItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String pdfItems(int count);

  /// No description provided for @pdfOtherOptions.
  ///
  /// In en, this message translates to:
  /// **'Other options: {options}'**
  String pdfOtherOptions(String options);

  /// No description provided for @pdfExportedOn.
  ///
  /// In en, this message translates to:
  /// **'Exported {date}'**
  String pdfExportedOn(String date);

  /// No description provided for @importTrip.
  ///
  /// In en, this message translates to:
  /// **'Import trip'**
  String get importTrip;

  /// No description provided for @importTripSuccess.
  ///
  /// In en, this message translates to:
  /// **'Trip imported.'**
  String get importTripSuccess;

  /// No description provided for @importTripInvalid.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a valid shared trip.'**
  String get importTripInvalid;

  /// No description provided for @importTripTooNew.
  ///
  /// In en, this message translates to:
  /// **'This trip was shared from a newer version of the app. Please update to import it.'**
  String get importTripTooNew;

  /// No description provided for @importTripFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not import this trip.'**
  String get importTripFailed;

  /// No description provided for @mergeTripTitle.
  ///
  /// In en, this message translates to:
  /// **'Merge trips'**
  String get mergeTripTitle;

  /// No description provided for @mergeTripMessage.
  ///
  /// In en, this message translates to:
  /// **'“{title}” is already here. Merging brings the changes from the file into it.'**
  String mergeTripMessage(String title);

  /// No description provided for @mergeConflictsTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 detail was changed on both sides} other{{count} details were changed on both sides}}'**
  String mergeConflictsTitle(int count);

  /// No description provided for @mergeKeepMine.
  ///
  /// In en, this message translates to:
  /// **'My version'**
  String get mergeKeepMine;

  /// No description provided for @mergeKeepTheirs.
  ///
  /// In en, this message translates to:
  /// **'The version from the file'**
  String get mergeKeepTheirs;

  /// No description provided for @mergeKeepAllMine.
  ///
  /// In en, this message translates to:
  /// **'All mine'**
  String get mergeKeepAllMine;

  /// No description provided for @mergeKeepAllTheirs.
  ///
  /// In en, this message translates to:
  /// **'All from the file'**
  String get mergeKeepAllTheirs;

  /// No description provided for @mergeChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Changes from the file'**
  String get mergeChangesTitle;

  /// No description provided for @mergeRefuseHint.
  ///
  /// In en, this message translates to:
  /// **'What you leave out is also undone for the others once you send them the trip.'**
  String get mergeRefuseHint;

  /// No description provided for @mergeTakeAll.
  ///
  /// In en, this message translates to:
  /// **'Take all'**
  String get mergeTakeAll;

  /// No description provided for @mergeTakeNone.
  ///
  /// In en, this message translates to:
  /// **'Take none'**
  String get mergeTakeNone;

  /// No description provided for @mergeKeptTitle.
  ///
  /// In en, this message translates to:
  /// **'Kept although deleted'**
  String get mergeKeptTitle;

  /// No description provided for @mergeKeptDeletedHere.
  ///
  /// In en, this message translates to:
  /// **'Deleted here, but changed in the file'**
  String get mergeKeptDeletedHere;

  /// No description provided for @mergeKeptDeletedThere.
  ///
  /// In en, this message translates to:
  /// **'Deleted in the file, but changed here'**
  String get mergeKeptDeletedThere;

  /// No description provided for @mergeAdded.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get mergeAdded;

  /// No description provided for @mergeDeleted.
  ///
  /// In en, this message translates to:
  /// **'Will be deleted'**
  String get mergeDeleted;

  /// No description provided for @mergeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Empty'**
  String get mergeEmpty;

  /// No description provided for @mergeYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get mergeYes;

  /// No description provided for @mergeNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get mergeNo;

  /// No description provided for @mergeTypeEntry.
  ///
  /// In en, this message translates to:
  /// **'Entry'**
  String get mergeTypeEntry;

  /// No description provided for @mergeTypeGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get mergeTypeGroup;

  /// No description provided for @mergeTypeOption.
  ///
  /// In en, this message translates to:
  /// **'Option'**
  String get mergeTypeOption;

  /// No description provided for @mergeTypeCost.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get mergeTypeCost;

  /// No description provided for @mergeTypeAttachment.
  ///
  /// In en, this message translates to:
  /// **'Attachment'**
  String get mergeTypeAttachment;

  /// No description provided for @mergeTypeChecklistItem.
  ///
  /// In en, this message translates to:
  /// **'Checklist item'**
  String get mergeTypeChecklistItem;

  /// No description provided for @mergeTypeTrack.
  ///
  /// In en, this message translates to:
  /// **'Line on the map'**
  String get mergeTypeTrack;

  /// No description provided for @mergeTypeParticipant.
  ///
  /// In en, this message translates to:
  /// **'Participant'**
  String get mergeTypeParticipant;

  /// No description provided for @mergeFieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get mergeFieldName;

  /// No description provided for @mergeFieldColor.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get mergeFieldColor;

  /// No description provided for @mergeFieldCover.
  ///
  /// In en, this message translates to:
  /// **'Cover photo'**
  String get mergeFieldCover;

  /// No description provided for @mergeFieldTimes.
  ///
  /// In en, this message translates to:
  /// **'Times'**
  String get mergeFieldTimes;

  /// No description provided for @mergeFieldRoute.
  ///
  /// In en, this message translates to:
  /// **'Route'**
  String get mergeFieldRoute;

  /// No description provided for @mergeFieldDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display on the map'**
  String get mergeFieldDisplay;

  /// No description provided for @mergeFieldSplit.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get mergeFieldSplit;

  /// No description provided for @mergeFieldPosition.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get mergeFieldPosition;

  /// No description provided for @mergeFieldAssignment.
  ///
  /// In en, this message translates to:
  /// **'Belongs to'**
  String get mergeFieldAssignment;

  /// No description provided for @mergeFieldDone.
  ///
  /// In en, this message translates to:
  /// **'Ticked off'**
  String get mergeFieldDone;

  /// No description provided for @mergeTripAsCopy.
  ///
  /// In en, this message translates to:
  /// **'Import as a copy'**
  String get mergeTripAsCopy;

  /// No description provided for @mergeTripAction.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get mergeTripAction;

  /// No description provided for @mergeTripSuccess.
  ///
  /// In en, this message translates to:
  /// **'Trip merged.'**
  String get mergeTripSuccess;

  /// No description provided for @mergeTripUnchanged.
  ///
  /// In en, this message translates to:
  /// **'All changes in this file have already been taken into account.'**
  String get mergeTripUnchanged;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @mergeFolderMessage.
  ///
  /// In en, this message translates to:
  /// **'Others have changed “{title}”.'**
  String mergeFolderMessage(String title);

  /// No description provided for @mergeFolderRefuseHint.
  ///
  /// In en, this message translates to:
  /// **'What you leave out is also undone for the others.'**
  String get mergeFolderRefuseHint;

  /// No description provided for @sharedFolder.
  ///
  /// In en, this message translates to:
  /// **'Shared folder'**
  String get sharedFolder;

  /// No description provided for @sharedFolderIntro.
  ///
  /// In en, this message translates to:
  /// **'Keep this trip up to date with others through a folder you all have access to, for example with Syncthing. The others open the trip from that folder.'**
  String get sharedFolderIntro;

  /// No description provided for @sharedFolderPrivacy.
  ///
  /// In en, this message translates to:
  /// **'The files in it are not encrypted. Anyone with access to the folder can read the whole trip, including photos and expenses.'**
  String get sharedFolderPrivacy;

  /// No description provided for @sharedFolderPick.
  ///
  /// In en, this message translates to:
  /// **'Choose folder…'**
  String get sharedFolderPick;

  /// No description provided for @sharedFolderCheck.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get sharedFolderCheck;

  /// No description provided for @sharedFolderStop.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get sharedFolderStop;

  /// No description provided for @sharedFolderStopNote.
  ///
  /// In en, this message translates to:
  /// **'If you disconnect, the files in the folder stay there.'**
  String get sharedFolderStopNote;

  /// No description provided for @sharedFolderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The shared folder cannot be reached.'**
  String get sharedFolderUnavailable;

  /// No description provided for @sharedFolderTooNew.
  ///
  /// In en, this message translates to:
  /// **'A file in the shared folder needs a newer version of the app.'**
  String get sharedFolderTooNew;

  /// No description provided for @sharedFolderFailed.
  ///
  /// In en, this message translates to:
  /// **'The shared folder could not be read or written.'**
  String get sharedFolderFailed;

  /// No description provided for @sharedFolderChanges.
  ///
  /// In en, this message translates to:
  /// **'There are changes from others.'**
  String get sharedFolderChanges;

  /// No description provided for @sharedFolderReview.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get sharedFolderReview;

  /// No description provided for @sharedFolderOpen.
  ///
  /// In en, this message translates to:
  /// **'Open trip from folder'**
  String get sharedFolderOpen;

  /// No description provided for @sharedFolderEmpty.
  ///
  /// In en, this message translates to:
  /// **'There is no trip in this folder yet.'**
  String get sharedFolderEmpty;

  /// No description provided for @sharedFolderChoose.
  ///
  /// In en, this message translates to:
  /// **'Which trip?'**
  String get sharedFolderChoose;

  /// No description provided for @sharedFolderHere.
  ///
  /// In en, this message translates to:
  /// **'Already here'**
  String get sharedFolderHere;

  /// No description provided for @sharedFolderChecked.
  ///
  /// In en, this message translates to:
  /// **'Last checked: {time}'**
  String sharedFolderChecked(String time);

  /// No description provided for @undoMerge.
  ///
  /// In en, this message translates to:
  /// **'Undo merge'**
  String get undoMerge;

  /// No description provided for @undoMergeQuestion.
  ///
  /// In en, this message translates to:
  /// **'Undo the merge?'**
  String get undoMergeQuestion;

  /// No description provided for @undoMergeBody.
  ///
  /// In en, this message translates to:
  /// **'You have edited the trip since then. Those changes will be lost too.'**
  String get undoMergeBody;

  /// No description provided for @undoMergeDone.
  ///
  /// In en, this message translates to:
  /// **'Merge undone.'**
  String get undoMergeDone;

  /// No description provided for @undoMergeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not undo the merge.'**
  String get undoMergeFailed;

  /// No description provided for @fieldTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get fieldTitle;

  /// No description provided for @titleHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Summer in Italy'**
  String get titleHint;

  /// No description provided for @titleValidator.
  ///
  /// In en, this message translates to:
  /// **'Enter a title'**
  String get titleValidator;

  /// No description provided for @fieldDestination.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get fieldDestination;

  /// No description provided for @destinationHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Rome, Florence'**
  String get destinationHint;

  /// No description provided for @fieldDates.
  ///
  /// In en, this message translates to:
  /// **'Dates'**
  String get fieldDates;

  /// No description provided for @fieldNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get fieldNotes;

  /// No description provided for @accentColour.
  ///
  /// In en, this message translates to:
  /// **'Accent color'**
  String get accentColour;

  /// No description provided for @customColour.
  ///
  /// In en, this message translates to:
  /// **'Custom color'**
  String get customColour;

  /// No description provided for @pickColour.
  ///
  /// In en, this message translates to:
  /// **'Pick a color'**
  String get pickColour;

  /// No description provided for @hexColour.
  ///
  /// In en, this message translates to:
  /// **'Hex'**
  String get hexColour;

  /// No description provided for @invalidHexColour.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid hex color, e.g. 1565C0'**
  String get invalidHexColour;

  /// No description provided for @createTrip.
  ///
  /// In en, this message translates to:
  /// **'Create trip'**
  String get createTrip;

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get saveChanges;

  /// No description provided for @itineraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Itinerary'**
  String get itineraryTitle;

  /// No description provided for @deleteTrip.
  ///
  /// In en, this message translates to:
  /// **'Delete trip'**
  String get deleteTrip;

  /// No description provided for @deleteTripQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete trip?'**
  String get deleteTripQuestion;

  /// No description provided for @deleteTripBody.
  ///
  /// In en, this message translates to:
  /// **'This will permanently remove the trip and its whole itinerary.'**
  String get deleteTripBody;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @nothingPlanned.
  ///
  /// In en, this message translates to:
  /// **'Nothing planned yet.'**
  String get nothingPlanned;

  /// No description provided for @now.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get now;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @addPlace.
  ///
  /// In en, this message translates to:
  /// **'Add place'**
  String get addPlace;

  /// Quick-add chip that creates a place matching the destination of the day's last transport leg.
  ///
  /// In en, this message translates to:
  /// **'Add {place}'**
  String addArrival(String place);

  /// No description provided for @addTransport.
  ///
  /// In en, this message translates to:
  /// **'Add transport'**
  String get addTransport;

  /// No description provided for @hideEntries.
  ///
  /// In en, this message translates to:
  /// **'Hide entries'**
  String get hideEntries;

  /// No description provided for @showEntries.
  ///
  /// In en, this message translates to:
  /// **'Show entries'**
  String get showEntries;

  /// No description provided for @editPlace.
  ///
  /// In en, this message translates to:
  /// **'Edit place'**
  String get editPlace;

  /// No description provided for @editTransport.
  ///
  /// In en, this message translates to:
  /// **'Edit transport'**
  String get editTransport;

  /// No description provided for @fieldMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get fieldMode;

  /// No description provided for @fieldFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get fieldFrom;

  /// No description provided for @fieldTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get fieldTo;

  /// No description provided for @fieldPlace.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get fieldPlace;

  /// No description provided for @placeHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Colosseum'**
  String get placeHint;

  /// No description provided for @transportLabelOptional.
  ///
  /// In en, this message translates to:
  /// **'Label (optional)'**
  String get transportLabelOptional;

  /// No description provided for @noteTitleOptional.
  ///
  /// In en, this message translates to:
  /// **'Note title (optional)'**
  String get noteTitleOptional;

  /// No description provided for @fieldDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get fieldDay;

  /// No description provided for @timeDeparts.
  ///
  /// In en, this message translates to:
  /// **'Departs'**
  String get timeDeparts;

  /// No description provided for @timeArrives.
  ///
  /// In en, this message translates to:
  /// **'Arrives'**
  String get timeArrives;

  /// No description provided for @timeStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get timeStart;

  /// No description provided for @timeEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get timeEnd;

  /// No description provided for @setTime.
  ///
  /// In en, this message translates to:
  /// **'Set time'**
  String get setTime;

  /// No description provided for @plannedTimes.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get plannedTimes;

  /// No description provided for @actualTimes.
  ///
  /// In en, this message translates to:
  /// **'Actual'**
  String get actualTimes;

  /// No description provided for @actualTimesHint.
  ///
  /// In en, this message translates to:
  /// **'What really happened. The timeline shows how late or early it ran.'**
  String get actualTimesHint;

  /// Label of the item form's field saying which day an entry ends on; 'Arrives' for a transport leg, 'Ends' (endDayEnds) for a place.
  ///
  /// In en, this message translates to:
  /// **'Arrives'**
  String get endDayArrives;

  /// No description provided for @endDayEnds.
  ///
  /// In en, this message translates to:
  /// **'Ends'**
  String get endDayEnds;

  /// No description provided for @endDaySame.
  ///
  /// In en, this message translates to:
  /// **'Same day'**
  String get endDaySame;

  /// Value of the end-day field for a flight over the date line that lands the day before it left.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get endDayBefore;

  /// The day an entry ends on, counted from the day it starts on.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Next day} other{{count} days later}}'**
  String endDayLater(int count);

  /// No description provided for @endDayEarlier.
  ///
  /// In en, this message translates to:
  /// **'One day earlier'**
  String get endDayEarlier;

  /// No description provided for @endDayLaterButton.
  ///
  /// In en, this message translates to:
  /// **'One day later'**
  String get endDayLaterButton;

  /// Title of the sheet with the time zones a transport leg departs and arrives in, and tooltip of the button that opens it.
  ///
  /// In en, this message translates to:
  /// **'Time zones'**
  String get timeZones;

  /// Title of the search for the time zone a transport leg departs in.
  ///
  /// In en, this message translates to:
  /// **'Time zone at departure'**
  String get timeZoneFrom;

  /// Title of the search for the time zone a transport leg arrives in.
  ///
  /// In en, this message translates to:
  /// **'Time zone at the destination'**
  String get timeZoneTo;

  /// Button in the form of a transport leg that may arrive in another time zone, such as a flight.
  ///
  /// In en, this message translates to:
  /// **'Different time zone at the destination?'**
  String get timeZoneHint;

  /// Label of the search field for a time zone.
  ///
  /// In en, this message translates to:
  /// **'City or country'**
  String get timeZoneSearch;

  /// Shown when no time zone matches the search. Time zones are named after a few cities only.
  ///
  /// In en, this message translates to:
  /// **'No matches. Try the country or a larger city.'**
  String get timeZoneNoMatch;

  /// Heading over the time zones this trip already uses, and the device's, at the top of the list.
  ///
  /// In en, this message translates to:
  /// **'Already used'**
  String get timeZonesUsed;

  /// Button that takes over the time zones chosen for a transport leg.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get timeZonesApply;

  /// Tooltip of the button that removes the time zones of a transport leg.
  ///
  /// In en, this message translates to:
  /// **'Remove time zones'**
  String get timeZonesRemove;

  /// No description provided for @endBeforeStart.
  ///
  /// In en, this message translates to:
  /// **'The end is before the start. Is it on a later day?'**
  String get endBeforeStart;

  /// On the day a transport leg that left on an earlier day arrives: when it arrives.
  ///
  /// In en, this message translates to:
  /// **'Arrives {time}'**
  String continuationArrives(String time);

  /// On the day an entry that began on an earlier day ends: when it ends.
  ///
  /// In en, this message translates to:
  /// **'Until {time}'**
  String continuationUntil(String time);

  /// No description provided for @continuationEnds.
  ///
  /// In en, this message translates to:
  /// **'Ends this day'**
  String get continuationEnds;

  /// No description provided for @continuationAllDay.
  ///
  /// In en, this message translates to:
  /// **'Continues all day'**
  String get continuationAllDay;

  /// No description provided for @continuationStarted.
  ///
  /// In en, this message translates to:
  /// **'Continued from an earlier day'**
  String get continuationStarted;

  /// No description provided for @notesOptional.
  ///
  /// In en, this message translates to:
  /// **'Notes (optional)'**
  String get notesOptional;

  /// No description provided for @noteFormatBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get noteFormatBold;

  /// No description provided for @noteFormatItalic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get noteFormatItalic;

  /// No description provided for @noteFormatStruck.
  ///
  /// In en, this message translates to:
  /// **'Strikethrough'**
  String get noteFormatStruck;

  /// No description provided for @noteFormatHeading.
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get noteFormatHeading;

  /// No description provided for @noteFormatBullets.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get noteFormatBullets;

  /// No description provided for @noteFormatNumbers.
  ///
  /// In en, this message translates to:
  /// **'Numbered list'**
  String get noteFormatNumbers;

  /// No description provided for @noteFormatLink.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get noteFormatLink;

  /// No description provided for @noteFormatAddress.
  ///
  /// In en, this message translates to:
  /// **'Web or e-mail address'**
  String get noteFormatAddress;

  /// No description provided for @noteFormatHelp.
  ///
  /// In en, this message translates to:
  /// **'Formatting notes'**
  String get noteFormatHelp;

  /// No description provided for @noteFormatIntro.
  ///
  /// In en, this message translates to:
  /// **'Notes are formatted with Markdown. The buttons below the field set the signs for you, and the formatting shows once the note is saved.'**
  String get noteFormatIntro;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @searchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get searchNoMatches;

  /// Row in a search picker that adds what was typed as a new entry
  ///
  /// In en, this message translates to:
  /// **'Add “{query}”'**
  String searchAdd(String query);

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

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageGerman.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get languageGerman;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get languageChinese;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @databaseSection.
  ///
  /// In en, this message translates to:
  /// **'Database'**
  String get databaseSection;

  /// No description provided for @currentDatabase.
  ///
  /// In en, this message translates to:
  /// **'Current database'**
  String get currentDatabase;

  /// No description provided for @dbOpen.
  ///
  /// In en, this message translates to:
  /// **'Open database…'**
  String get dbOpen;

  /// No description provided for @dbOpenSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Point the app at an existing .sqlite file'**
  String get dbOpenSubtitle;

  /// No description provided for @dbNew.
  ///
  /// In en, this message translates to:
  /// **'New database…'**
  String get dbNew;

  /// No description provided for @dbNewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create an empty database at a chosen location'**
  String get dbNewSubtitle;

  /// No description provided for @dbNewEmpty.
  ///
  /// In en, this message translates to:
  /// **'New empty database'**
  String get dbNewEmpty;

  /// No description provided for @dbNewEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start over with no trips'**
  String get dbNewEmptySubtitle;

  /// No description provided for @dbNewEmptyConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Start a new database?'**
  String get dbNewEmptyConfirmTitle;

  /// No description provided for @dbNewEmptyConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This deletes all current trips and starts from an empty database. It can\'t be undone — export a copy first if you want to keep the data.'**
  String get dbNewEmptyConfirmBody;

  /// No description provided for @dbNewEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Start new'**
  String get dbNewEmptyAction;

  /// No description provided for @dbNewEmptyDone.
  ///
  /// In en, this message translates to:
  /// **'Started a new empty database'**
  String get dbNewEmptyDone;

  /// No description provided for @dbImport.
  ///
  /// In en, this message translates to:
  /// **'Import database…'**
  String get dbImport;

  /// No description provided for @dbImportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Replace the current data with a .sqlite file'**
  String get dbImportSubtitle;

  /// No description provided for @dbExport.
  ///
  /// In en, this message translates to:
  /// **'Export database…'**
  String get dbExport;

  /// No description provided for @dbExportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Save a copy of the current database'**
  String get dbExportSubtitle;

  /// No description provided for @dbReset.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get dbReset;

  /// No description provided for @dbResetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use the app\'s default database location'**
  String get dbResetSubtitle;

  /// No description provided for @dbImportConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Import database?'**
  String get dbImportConfirmTitle;

  /// No description provided for @dbImportConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This replaces all current trips with the contents of the selected file. It can\'t be undone.'**
  String get dbImportConfirmBody;

  /// No description provided for @dbImportAction.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get dbImportAction;

  /// No description provided for @dbOpened.
  ///
  /// In en, this message translates to:
  /// **'Database opened'**
  String get dbOpened;

  /// No description provided for @dbCreated.
  ///
  /// In en, this message translates to:
  /// **'New database created'**
  String get dbCreated;

  /// No description provided for @dbImported.
  ///
  /// In en, this message translates to:
  /// **'Database imported'**
  String get dbImported;

  /// No description provided for @dbExported.
  ///
  /// In en, this message translates to:
  /// **'Database exported'**
  String get dbExported;

  /// No description provided for @dbResetDone.
  ///
  /// In en, this message translates to:
  /// **'Switched to the default database'**
  String get dbResetDone;

  /// No description provided for @dbError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t complete the operation: {error}'**
  String dbError(String error);

  /// No description provided for @modeWalk.
  ///
  /// In en, this message translates to:
  /// **'Walk'**
  String get modeWalk;

  /// No description provided for @modeBike.
  ///
  /// In en, this message translates to:
  /// **'Bike'**
  String get modeBike;

  /// No description provided for @modeCar.
  ///
  /// In en, this message translates to:
  /// **'Car'**
  String get modeCar;

  /// No description provided for @modeTaxi.
  ///
  /// In en, this message translates to:
  /// **'Taxi'**
  String get modeTaxi;

  /// No description provided for @modeBus.
  ///
  /// In en, this message translates to:
  /// **'Bus'**
  String get modeBus;

  /// No description provided for @modeTrain.
  ///
  /// In en, this message translates to:
  /// **'Train'**
  String get modeTrain;

  /// No description provided for @modeTram.
  ///
  /// In en, this message translates to:
  /// **'Tram'**
  String get modeTram;

  /// No description provided for @modeSubway.
  ///
  /// In en, this message translates to:
  /// **'Subway'**
  String get modeSubway;

  /// No description provided for @modeFerry.
  ///
  /// In en, this message translates to:
  /// **'Ferry'**
  String get modeFerry;

  /// No description provided for @modeFlight.
  ///
  /// In en, this message translates to:
  /// **'Flight'**
  String get modeFlight;

  /// No description provided for @modeOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get modeOther;

  /// No description provided for @modeSki.
  ///
  /// In en, this message translates to:
  /// **'Ski'**
  String get modeSki;

  /// No description provided for @widgetNoTripsTitle.
  ///
  /// In en, this message translates to:
  /// **'No trips yet'**
  String get widgetNoTripsTitle;

  /// No description provided for @widgetNoTripsBody.
  ///
  /// In en, this message translates to:
  /// **'Tap to plan your next adventure'**
  String get widgetNoTripsBody;

  /// No description provided for @widgetInDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{in 1 day} other{in {count} days}}'**
  String widgetInDays(int count);

  /// No description provided for @widgetTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Starts tomorrow'**
  String get widgetTomorrow;

  /// No description provided for @widgetEndedYesterday.
  ///
  /// In en, this message translates to:
  /// **'Ended yesterday'**
  String get widgetEndedYesterday;

  /// No description provided for @widgetEndedDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Ended 1 day ago} other{Ended {count} days ago}}'**
  String widgetEndedDaysAgo(int count);

  /// No description provided for @widgetDayXofY.
  ///
  /// In en, this message translates to:
  /// **'Day {current} of {total}'**
  String widgetDayXofY(int current, int total);

  /// No description provided for @widgetTodayHeader.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get widgetTodayHeader;

  /// No description provided for @widgetMoreItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{+1 more} other{+{count} more}}'**
  String widgetMoreItems(int count);

  /// No description provided for @addCost.
  ///
  /// In en, this message translates to:
  /// **'Add expense'**
  String get addCost;

  /// No description provided for @editCost.
  ///
  /// In en, this message translates to:
  /// **'Edit expense'**
  String get editCost;

  /// No description provided for @costAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get costAmount;

  /// No description provided for @costCurrency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get costCurrency;

  /// No description provided for @costReason.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get costReason;

  /// No description provided for @costReasonHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Hotel, Dinner, Train ticket'**
  String get costReasonHint;

  /// No description provided for @costReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Category name'**
  String get costReasonLabel;

  /// No description provided for @costAmountInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount'**
  String get costAmountInvalid;

  /// No description provided for @costReasonRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a category'**
  String get costReasonRequired;

  /// No description provided for @costsTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get costsTotal;

  /// No description provided for @costs.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get costs;

  /// Heading for trip-wide expenses not tied to a specific place or transport
  ///
  /// In en, this message translates to:
  /// **'General expenses'**
  String get generalCosts;

  /// No description provided for @costReasonsSection.
  ///
  /// In en, this message translates to:
  /// **'Expense categories'**
  String get costReasonsSection;

  /// No description provided for @costReasonDisplay.
  ///
  /// In en, this message translates to:
  /// **'Show on expense chips'**
  String get costReasonDisplay;

  /// No description provided for @costReasonDisplayIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get costReasonDisplayIcon;

  /// No description provided for @costReasonDisplayText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get costReasonDisplayText;

  /// No description provided for @costReasonDisplayBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get costReasonDisplayBoth;

  /// No description provided for @costReasonDisplayHelp.
  ///
  /// In en, this message translates to:
  /// **'How categories appear on expense chips — Icon: only the symbol; Text: only the name; Both: symbol and name. The amount is always shown.'**
  String get costReasonDisplayHelp;

  /// No description provided for @costReasonAdd.
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get costReasonAdd;

  /// No description provided for @costReasonAddTitle.
  ///
  /// In en, this message translates to:
  /// **'New category'**
  String get costReasonAddTitle;

  /// No description provided for @costReasonRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename category'**
  String get costReasonRenameTitle;

  /// No description provided for @costReasonChooseIcon.
  ///
  /// In en, this message translates to:
  /// **'Choose an icon'**
  String get costReasonChooseIcon;

  /// No description provided for @costReasonDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete category?'**
  String get costReasonDeleteConfirmTitle;

  /// No description provided for @costReasonDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'\"{reason}\" will be removed from the category list. Existing expenses keep their text.'**
  String costReasonDeleteConfirmBody(String reason);

  /// No description provided for @noCostReasons.
  ///
  /// In en, this message translates to:
  /// **'No saved categories yet'**
  String get noCostReasons;

  /// No description provided for @transportModesSection.
  ///
  /// In en, this message translates to:
  /// **'Transport modes'**
  String get transportModesSection;

  /// No description provided for @transportModeAdd.
  ///
  /// In en, this message translates to:
  /// **'Add mode'**
  String get transportModeAdd;

  /// No description provided for @transportModeAddTitle.
  ///
  /// In en, this message translates to:
  /// **'New transport mode'**
  String get transportModeAddTitle;

  /// No description provided for @transportModeRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename mode'**
  String get transportModeRenameTitle;

  /// No description provided for @transportModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get transportModeLabel;

  /// No description provided for @transportModeHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Gondola'**
  String get transportModeHint;

  /// No description provided for @transportModeChooseIcon.
  ///
  /// In en, this message translates to:
  /// **'Choose an icon'**
  String get transportModeChooseIcon;

  /// No description provided for @transportModeDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete mode?'**
  String get transportModeDeleteConfirmTitle;

  /// No description provided for @transportModeDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'\"{mode}\" will be removed from the mode list. Existing transport legs that used it keep their route but lose their mode.'**
  String transportModeDeleteConfirmBody(String mode);

  /// No description provided for @noTransportModes.
  ///
  /// In en, this message translates to:
  /// **'No transport modes yet'**
  String get noTransportModes;

  /// No description provided for @costPaidBy.
  ///
  /// In en, this message translates to:
  /// **'Paid by'**
  String get costPaidBy;

  /// No description provided for @costPaid.
  ///
  /// In en, this message translates to:
  /// **'Already paid'**
  String get costPaid;

  /// No description provided for @costPaidFor.
  ///
  /// In en, this message translates to:
  /// **'Paid for'**
  String get costPaidFor;

  /// No description provided for @costInvited.
  ///
  /// In en, this message translates to:
  /// **'Invited'**
  String get costInvited;

  /// No description provided for @costInvitedBy.
  ///
  /// In en, this message translates to:
  /// **'Invited by {payer}'**
  String costInvitedBy(String payer);

  /// No description provided for @costInvitedHint.
  ///
  /// In en, this message translates to:
  /// **'Invited people pay nothing back. Tap a name above to invite only some.'**
  String get costInvitedHint;

  /// No description provided for @costPaidByNone.
  ///
  /// In en, this message translates to:
  /// **'Unassigned'**
  String get costPaidByNone;

  /// No description provided for @costPaidByName.
  ///
  /// In en, this message translates to:
  /// **'Paid by {name}'**
  String costPaidByName(String name);

  /// Records money handed from one person to another to settle a debt — not an expense
  ///
  /// In en, this message translates to:
  /// **'Record settlement'**
  String get addTransfer;

  /// No description provided for @editTransfer.
  ///
  /// In en, this message translates to:
  /// **'Edit settlement'**
  String get editTransfer;

  /// No description provided for @transfer.
  ///
  /// In en, this message translates to:
  /// **'Settlement'**
  String get transfer;

  /// No description provided for @transfers.
  ///
  /// In en, this message translates to:
  /// **'Settlements'**
  String get transfers;

  /// No description provided for @transferFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get transferFrom;

  /// No description provided for @transferTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get transferTo;

  /// No description provided for @transferPersonRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a person'**
  String get transferPersonRequired;

  /// No description provided for @transferSamePerson.
  ///
  /// In en, this message translates to:
  /// **'Choose two different people'**
  String get transferSamePerson;

  /// No description provided for @transferAmountPositive.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount above zero'**
  String get transferAmountPositive;

  /// No description provided for @transferBetween.
  ///
  /// In en, this message translates to:
  /// **'{from} → {to}'**
  String transferBetween(String from, String to);

  /// No description provided for @transferHint.
  ///
  /// In en, this message translates to:
  /// **'Settlements move money between people. They change the balances only — never the trip\'s total.'**
  String get transferHint;

  /// No description provided for @reimbursement.
  ///
  /// In en, this message translates to:
  /// **'Reimbursement'**
  String get reimbursement;

  /// No description provided for @reimbursements.
  ///
  /// In en, this message translates to:
  /// **'Reimbursements'**
  String get reimbursements;

  /// No description provided for @transferReimbursement.
  ///
  /// In en, this message translates to:
  /// **'Reimbursement from outside the group'**
  String get transferReimbursement;

  /// No description provided for @transferReimbursementHint.
  ///
  /// In en, this message translates to:
  /// **'For money that came from outside the trip, such as an employer\'s allowance. It changes nobody\'s balance and never the trip\'s total, but shows up in the statistics.'**
  String get transferReimbursementHint;

  /// No description provided for @currenciesSection.
  ///
  /// In en, this message translates to:
  /// **'Currencies'**
  String get currenciesSection;

  /// No description provided for @currencyAdd.
  ///
  /// In en, this message translates to:
  /// **'Add currency'**
  String get currencyAdd;

  /// No description provided for @currencyAddTitle.
  ///
  /// In en, this message translates to:
  /// **'New currency'**
  String get currencyAddTitle;

  /// No description provided for @currencyEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit currency'**
  String get currencyEditTitle;

  /// No description provided for @currencyCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get currencyCode;

  /// No description provided for @currencyCodeSearchHint.
  ///
  /// In en, this message translates to:
  /// **'A code or a name, e.g. JPY or yen'**
  String get currencyCodeSearchHint;

  /// Under the code of a currency being added: its name, and that Update rates finds a rate for it
  ///
  /// In en, this message translates to:
  /// **'{name} · rates can be fetched'**
  String currencyCatalogMatch(String name);

  /// No description provided for @currencyCatalogNoMatch.
  ///
  /// In en, this message translates to:
  /// **'Rates for this code cannot be fetched.'**
  String get currencyCatalogNoMatch;

  /// No description provided for @currencyCodeRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a code'**
  String get currencyCodeRequired;

  /// No description provided for @currencySymbol.
  ///
  /// In en, this message translates to:
  /// **'Symbol'**
  String get currencySymbol;

  /// No description provided for @currencySymbolHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. ¥'**
  String get currencySymbolHint;

  /// No description provided for @currencyRate.
  ///
  /// In en, this message translates to:
  /// **'Exchange rate'**
  String get currencyRate;

  /// No description provided for @currencyRateInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a number above zero'**
  String get currencyRateInvalid;

  /// No description provided for @currencyRateNone.
  ///
  /// In en, this message translates to:
  /// **'No rate set'**
  String get currencyRateNone;

  /// What one unit of a currency is worth in the base currency
  ///
  /// In en, this message translates to:
  /// **'1 {code} = {rate} {base}'**
  String currencyRateExplains(String code, String rate, String base);

  /// No description provided for @currencyRateHelp.
  ///
  /// In en, this message translates to:
  /// **'What one {code} is worth in {base}. Leave empty if you would rather not convert.'**
  String currencyRateHelp(String code, String base);

  /// No description provided for @currencyBase.
  ///
  /// In en, this message translates to:
  /// **'Base currency'**
  String get currencyBase;

  /// No description provided for @currencyBaseHelp.
  ///
  /// In en, this message translates to:
  /// **'Every rate is expressed in the base currency, and it is the one new expenses start in. Totals across several currencies are converted into it — beside the exact per-currency figures, never instead of them.'**
  String get currencyBaseHelp;

  /// No description provided for @currencyMakeBase.
  ///
  /// In en, this message translates to:
  /// **'Make base currency'**
  String get currencyMakeBase;

  /// No description provided for @currencyRebaseWarnTitle.
  ///
  /// In en, this message translates to:
  /// **'Change the base currency?'**
  String get currencyRebaseWarnTitle;

  /// No description provided for @currencyRebaseWarnBody.
  ///
  /// In en, this message translates to:
  /// **'\"{code}\" has no exchange rate, so the other currencies\' rates cannot be re-expressed against it and will be cleared. You can enter them again afterwards.'**
  String currencyRebaseWarnBody(String code);

  /// No description provided for @currencyInUse.
  ///
  /// In en, this message translates to:
  /// **'Used by {count, plural, =1{1 expense} other{{count} expenses}}'**
  String currencyInUse(int count);

  /// The day a fetched exchange rate was published, after the rate
  ///
  /// In en, this message translates to:
  /// **'As of {date}'**
  String currencyRateAsOf(String date);

  /// No description provided for @currencyFetchRates.
  ///
  /// In en, this message translates to:
  /// **'Update rates'**
  String get currencyFetchRates;

  /// Credit under the button that fetches exchange rates; links to the service's site.
  ///
  /// In en, this message translates to:
  /// **'Rates from Frankfurter (frankfurter.dev)'**
  String get currencyFetchRatesSource;

  /// No description provided for @currencyFetchRatesDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Updated 1 rate.} other{Updated {count} rates.}}'**
  String currencyFetchRatesDone(int count);

  /// Currency codes the exchange rate server has no rate for, comma-separated
  ///
  /// In en, this message translates to:
  /// **'No rate available for {codes}.'**
  String currencyFetchRatesMissing(String codes);

  /// No description provided for @currencyFetchRatesOffline.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the exchange rate server.'**
  String get currencyFetchRatesOffline;

  /// No description provided for @currencyFetchRatesUnknownBase.
  ///
  /// In en, this message translates to:
  /// **'The exchange rate server has no rates for {code}. Choose another base currency to fetch rates.'**
  String currencyFetchRatesUnknownBase(String code);

  /// No description provided for @currencyFetchRatesFailed.
  ///
  /// In en, this message translates to:
  /// **'The exchange rate server did not return any rates. Try again later.'**
  String get currencyFetchRatesFailed;

  /// No description provided for @exchangeRateServer.
  ///
  /// In en, this message translates to:
  /// **'Exchange rate data'**
  String get exchangeRateServer;

  /// No description provided for @exchangeRateServerHint.
  ///
  /// In en, this message translates to:
  /// **'A Frankfurter server, e.g. https://rates.example.org/v2'**
  String get exchangeRateServerHint;

  /// No description provided for @currencyDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete currency?'**
  String get currencyDeleteConfirmTitle;

  /// No description provided for @currencyDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'\"{code}\" will be removed from the currency list.'**
  String currencyDeleteConfirmBody(String code);

  /// No description provided for @currencyDeleteBlockedInUse.
  ///
  /// In en, this message translates to:
  /// **'\"{code}\" is still used by {count, plural, =1{1 expense} other{{count} expenses}}. An amount cannot be left without a currency.'**
  String currencyDeleteBlockedInUse(String code, int count);

  /// No description provided for @currencyDeleteBlockedBase.
  ///
  /// In en, this message translates to:
  /// **'The base currency cannot be deleted. Make another one the base first.'**
  String get currencyDeleteBlockedBase;

  /// No description provided for @currencyCodeTaken.
  ///
  /// In en, this message translates to:
  /// **'That code is already in the list'**
  String get currencyCodeTaken;

  /// No description provided for @noCurrencies.
  ///
  /// In en, this message translates to:
  /// **'No currencies yet'**
  String get noCurrencies;

  /// No description provided for @peopleSection.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get peopleSection;

  /// No description provided for @noPeople.
  ///
  /// In en, this message translates to:
  /// **'No saved people yet'**
  String get noPeople;

  /// No description provided for @personAdd.
  ///
  /// In en, this message translates to:
  /// **'Add person'**
  String get personAdd;

  /// No description provided for @personAddTitle.
  ///
  /// In en, this message translates to:
  /// **'New person'**
  String get personAddTitle;

  /// No description provided for @personRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename person'**
  String get personRenameTitle;

  /// No description provided for @personLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get personLabel;

  /// No description provided for @personHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Alex'**
  String get personHint;

  /// No description provided for @personDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete person?'**
  String get personDeleteConfirmTitle;

  /// No description provided for @personDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will be removed from the people list. Existing expenses keep their payer.'**
  String personDeleteConfirmBody(String name);

  /// No description provided for @personMarkAsMe.
  ///
  /// In en, this message translates to:
  /// **'Mark as me'**
  String get personMarkAsMe;

  /// No description provided for @personIsMe.
  ///
  /// In en, this message translates to:
  /// **'This is me'**
  String get personIsMe;

  /// No description provided for @myCostsTotal.
  ///
  /// In en, this message translates to:
  /// **'My expenses'**
  String get myCostsTotal;

  /// No description provided for @expenseScopeAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get expenseScopeAll;

  /// No description provided for @expenseScopeMine.
  ///
  /// In en, this message translates to:
  /// **'Mine'**
  String get expenseScopeMine;

  /// No description provided for @participants.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get participants;

  /// No description provided for @addParticipant.
  ///
  /// In en, this message translates to:
  /// **'Add participant'**
  String get addParticipant;

  /// No description provided for @statsTitle.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get statsTitle;

  /// No description provided for @statsAllTripsTitle.
  ///
  /// In en, this message translates to:
  /// **'Overall statistics'**
  String get statsAllTripsTitle;

  /// Title of the screen showing a trip's places and legs on a map.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get mapTitle;

  /// Tooltip of the action opening a trip's map.
  ///
  /// In en, this message translates to:
  /// **'Show on map'**
  String get mapOpen;

  /// Title of the sheet listing the trips a tapped line belongs to, when more than one runs under the finger.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 trip here} other{{count} trips here}}'**
  String mapTripsHere(int count);

  /// Title of the sheet listing the entries whose lines lie under one tap on a trip's map, when several do.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 entry here} other{{count} entries here}}'**
  String mapEntriesHere(int count);

  /// Heading of the control choosing the color one itinerary entry is drawn in on the map.
  ///
  /// In en, this message translates to:
  /// **'Color on the map'**
  String get mapColor;

  /// Explains what the entry's map color applies to.
  ///
  /// In en, this message translates to:
  /// **'Colors this entry\'s line or pin. Everything else about the trip is unaffected.'**
  String get mapColorHint;

  /// Tooltip of the swatch that leaves an entry in its trip's accent color instead of giving it one of its own.
  ///
  /// In en, this message translates to:
  /// **'Trip color'**
  String get mapColorTrip;

  /// Heading of the list of lines the map may draw for a leg: its recorded or computed lines, and the straight line between its ends.
  ///
  /// In en, this message translates to:
  /// **'Lines on the map'**
  String get trackSection;

  /// Button that picks a GPX file and stores its lines on this entry.
  ///
  /// In en, this message translates to:
  /// **'Import GPX…'**
  String get trackImport;

  /// Button that hands the lines stored on this entry, as a GPX file, to an app that opens GPX, such as a navigation app; where none takes it, to the share sheet.
  ///
  /// In en, this message translates to:
  /// **'Open in another app…'**
  String get trackOpen;

  /// Tooltip of the button that deletes one of the lines stored on this entry.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get trackRemove;

  /// Tooltip of the eye button on a line the map is not drawing; pressing it draws this one.
  ///
  /// In en, this message translates to:
  /// **'Draw on the map'**
  String get trackShow;

  /// Tooltip of the eye button on a line the map is drawing; pressing it stops drawing this one, without deleting it.
  ///
  /// In en, this message translates to:
  /// **'Do not draw'**
  String get trackHide;

  /// Button that deletes every line stored on this entry at once. Offered only when there are several.
  ///
  /// In en, this message translates to:
  /// **'Remove all'**
  String get trackRemoveAll;

  /// A line somebody actually travelled, as opposed to one a router proposed.
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get trackSourceRecorded;

  /// A line that came out of a GPX file.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get trackSourceImported;

  /// A line a router worked out between two ends, which the map draws dashed because nobody is known to have followed it.
  ///
  /// In en, this message translates to:
  /// **'Computed route'**
  String get trackSourceRouted;

  /// Title of the Android notification shown while the app records the device's position as a track.
  ///
  /// In en, this message translates to:
  /// **'Recording a track'**
  String get recordingNotificationTitle;

  /// Body of the Android notification shown while a track is being recorded.
  ///
  /// In en, this message translates to:
  /// **'Pappus is recording your position. Stop it in the app.'**
  String get recordingNotificationText;

  /// Name of the Android notification channel for the notification shown while a track is recorded; users see it in the system's notification settings.
  ///
  /// In en, this message translates to:
  /// **'Track recording'**
  String get recordingNotificationChannel;

  /// Tooltip of the map button that starts recording the device's position as a track.
  ///
  /// In en, this message translates to:
  /// **'Record a track'**
  String get mapRecordStart;

  /// Tooltip of the map button while a track is being recorded.
  ///
  /// In en, this message translates to:
  /// **'Stop recording'**
  String get mapRecordStop;

  /// Shown when the record button is pressed while another trip holds a recording that was not yet attached to entries or thrown away. {trip} is that trip's title.
  ///
  /// In en, this message translates to:
  /// **'A recording from “{trip}” has not been filed yet. File or discard it there first.'**
  String mapRecordElsewhere(String trip);

  /// Band over the map while a track is recorded. {distance} is how far it runs so far, e.g. "1.2 km"; {time} is when it started, e.g. "14:05".
  ///
  /// In en, this message translates to:
  /// **'Recording · {distance} · since {time}'**
  String recordingRunning(String distance, String time);

  /// Band over the map for a recording that was stopped and not yet attached to entries.
  ///
  /// In en, this message translates to:
  /// **'Recording stopped · {distance}'**
  String recordingStopped(String distance);

  /// Band over the map for a recording that was still running when the app was closed or stopped by the system.
  ///
  /// In en, this message translates to:
  /// **'Recording interrupted · {distance}'**
  String recordingInterrupted(String distance);

  /// Button on the recording band: record further, into the same recording.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get recordingContinue;

  /// Button on the recording band: divide the recorded line among the trip's entries, the same way an imported GPX file is.
  ///
  /// In en, this message translates to:
  /// **'Attach to entries…'**
  String get recordingFile;

  /// Button (and dialog confirm) that throws a recording away.
  ///
  /// In en, this message translates to:
  /// **'Discard recording'**
  String get recordingDiscard;

  /// Confirmation before throwing a recording away.
  ///
  /// In en, this message translates to:
  /// **'Discard this recording? What was recorded is lost.'**
  String get recordingDiscardQuestion;

  /// Shown when a recording holds fewer than two positions and so cannot be attached to entries.
  ///
  /// In en, this message translates to:
  /// **'Nothing was recorded that could be drawn yet'**
  String get recordingEmpty;

  /// Explanation in the time-zone picker of the track import, for a recording made by the app itself.
  ///
  /// In en, this message translates to:
  /// **'The recording stores UTC. It is shown in the zone the phone was in when it started; pick another if the entries\' times are in a different one.'**
  String get trackRecordingZoneHintRecorded;

  /// Stands where a line's length would, when the stored line cannot be read or holds fewer than two points — the map draws nothing for it either way.
  ///
  /// In en, this message translates to:
  /// **'Nothing to draw'**
  String get trackNotDrawable;

  /// Shown when a leg has no stored line and not both of its ends placed, so the map draws nothing for it.
  ///
  /// In en, this message translates to:
  /// **'None — a leg is drawn once both of its ends have coordinates.'**
  String get trackNone;

  /// A leg's row for the straight line the map draws between its two ends when no other line is drawn; followed by the distance.
  ///
  /// In en, this message translates to:
  /// **'Straight line'**
  String get trackChord;

  /// How many lines an entry carries; a recording that stopped and resumed arrives as several.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line} other{{count} lines}}'**
  String trackCount(int count);

  /// Title of the screen that spreads one GPX across the entries it covers.
  ///
  /// In en, this message translates to:
  /// **'Import a recorded line'**
  String get trackImportTitle;

  /// Title of the sheet where the covered entries are ticked.
  ///
  /// In en, this message translates to:
  /// **'Which entries does it cover?'**
  String get trackPickEntries;

  /// Explains that the selection must be contiguous.
  ///
  /// In en, this message translates to:
  /// **'Pick a run of entries in one go — the line is divided between them.'**
  String get trackPickEntriesHint;

  /// Second line of the picker's hint, shown only when the plan holds a decision.
  ///
  /// In en, this message translates to:
  /// **'Where the plan forks, pick the option the line followed.'**
  String get trackPickOptionHint;

  /// Tooltip of the switch that points the import at one option of a decision.
  ///
  /// In en, this message translates to:
  /// **'Which option did the line follow?'**
  String get trackPickOption;

  /// Says that the line is about to be imported into a road not taken. Switching here does not settle the decision.
  ///
  /// In en, this message translates to:
  /// **'Not the option the trip follows'**
  String get trackOptionNotChosen;

  /// Asks the user to point at the handover between two legs.
  ///
  /// In en, this message translates to:
  /// **'Tap where “{before}” hands over to “{after}”'**
  String trackTapBoundary(String before, String after);

  /// The selected handover is already placed; a tap moves it.
  ///
  /// In en, this message translates to:
  /// **'Tap to move where “{before}” hands over to “{after}”'**
  String trackMoveBoundary(String before, String after);

  /// Chip selecting which handover the next tap on the map places.
  ///
  /// In en, this message translates to:
  /// **'Handover {number}'**
  String trackHandoverChip(int number);

  /// Writes the divided line onto the entries.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get trackImportConfirm;

  /// Says what the import will do, since it changes entries and not only the map.
  ///
  /// In en, this message translates to:
  /// **'{legs, plural, =1{1 entry} other{{legs} entries}}, {ends, plural, =0{no coordinates set} =1{1 coordinate set} other{{ends} coordinates set}}'**
  String trackImportSummary(int legs, int ends);

  /// Shown when the selection holds only places, which cannot carry a line.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one transport leg'**
  String get trackNoLegsPicked;

  /// Confirmation after a GPX import.
  ///
  /// In en, this message translates to:
  /// **'Line imported'**
  String get trackImported;

  /// Shown when a GPX file held no track or route with at least two points.
  ///
  /// In en, this message translates to:
  /// **'No line in that file'**
  String get trackNothingInFile;

  /// Shown when the picked file could not be parsed as GPX.
  ///
  /// In en, this message translates to:
  /// **'That file is not readable GPX'**
  String get trackInvalidFile;

  /// Warning on the GPX import screen when the recording's timestamps share no day with the selected entries. Both placeholders are formatted dates or date ranges.
  ///
  /// In en, this message translates to:
  /// **'Recorded on {recorded}, but the entries are on {planned}'**
  String trackRecordedOtherDay(String recorded, String planned);

  /// Row on the GPX import screen opening the list of actual departure/arrival times read off the recording; count is how many are ticked to be written.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No actual times from the recording} =1{1 actual time from the recording} other{{count} actual times from the recording}}'**
  String trackActualTimesSummary(int count);

  /// Title of the sheet listing the actual times a GPX import can write onto the legs.
  ///
  /// In en, this message translates to:
  /// **'Actual times from the recording'**
  String get trackActualTimesTitle;

  /// When the GPX recording ran, in the chosen time zone, e.g. 'Recorded 09:12 – 11:47'.
  ///
  /// In en, this message translates to:
  /// **'Recorded {span}'**
  String trackRecordingSpan(String span);

  /// Label of the UTC-offset picker on the GPX import's actual-times sheet.
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get trackRecordingZone;

  /// Explains the time-zone picker: GPX times are UTC, the app's are wall-clock times.
  ///
  /// In en, this message translates to:
  /// **'The file stores UTC. Pick the zone the entries\' times are in.'**
  String get trackRecordingZoneHint;

  /// A row offering the recording's departure time as a leg's actual departure.
  ///
  /// In en, this message translates to:
  /// **'{entry}: departure'**
  String trackActualDeparture(String entry);

  /// A row offering the recording's arrival time as a leg's actual arrival.
  ///
  /// In en, this message translates to:
  /// **'{entry}: arrival'**
  String trackActualArrival(String entry);

  /// A row offering the arrival read off the recording as a place's actual start.
  ///
  /// In en, this message translates to:
  /// **'{entry}: start'**
  String trackActualStart(String entry);

  /// A row offering the departure read off the recording as a place's actual end.
  ///
  /// In en, this message translates to:
  /// **'{entry}: end'**
  String trackActualEnd(String entry);

  /// Subtitle of a row whose leg already holds a different actual time; unticked by default.
  ///
  /// In en, this message translates to:
  /// **'{time}, replaces {existing}'**
  String trackActualReplaces(String time, String existing);

  /// Shown on the actual-times sheet when the recording offers no time to write.
  ///
  /// In en, this message translates to:
  /// **'Nothing to take over: the recording agrees with what is entered, or falls on other days.'**
  String get trackActualNone;

  /// Tooltip of the map's zoom-in button.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get mapZoomIn;

  /// Tooltip of the map's zoom-out button.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get mapZoomOut;

  /// Tooltip of the map's button that opens the list of map styles, and the heading of that list.
  ///
  /// In en, this message translates to:
  /// **'Map style'**
  String get mapStyle;

  /// Line under the OpenStreetMap entry in the list of map styles.
  ///
  /// In en, this message translates to:
  /// **'The standard map'**
  String get mapStyleEveryday;

  /// Line under the OpenTopoMap entry in the list of map styles.
  ///
  /// In en, this message translates to:
  /// **'Hiking, with contour lines and relief'**
  String get mapStyleTopographic;

  /// Line under the CyclOSM entry in the list of map styles.
  ///
  /// In en, this message translates to:
  /// **'Cycling, with bike routes and paths'**
  String get mapStyleCycling;

  /// Line under the Humanitarian entry in the list of map styles.
  ///
  /// In en, this message translates to:
  /// **'A calmer, more muted look'**
  String get mapStyleMuted;

  /// Line under the ÖPNVKarte entry in the list of map styles: a map showing bus, tram, subway and train lines labeled with their numbers.
  ///
  /// In en, this message translates to:
  /// **'Public transport, with line numbers'**
  String get mapStylePublicTransport;

  /// Line under the entry for the tile server the user set in settings, in the list of map styles. The entry itself is named after the server's host.
  ///
  /// In en, this message translates to:
  /// **'Your own tile server'**
  String get mapStyleOwnServer;

  /// Heading of the optional layers drawn over any map style, in the map style sheet.
  ///
  /// In en, this message translates to:
  /// **'Show on top'**
  String get mapOverlays;

  /// Name of the map overlay showing ski slopes and lifts.
  ///
  /// In en, this message translates to:
  /// **'Ski slopes and lifts'**
  String get mapOverlaySkiSlopes;

  /// Name of the map overlay showing railway lines.
  ///
  /// In en, this message translates to:
  /// **'Railways'**
  String get mapOverlayRailways;

  /// Name of the map overlay showing nautical seamarks: buoys, lighthouses and their light sectors.
  ///
  /// In en, this message translates to:
  /// **'Seamarks and lights'**
  String get mapOverlaySeamarks;

  /// Tooltip of the country map's button that opens the map on the whole screen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen map'**
  String get mapFullscreen;

  /// Tooltip of the button that closes the fullscreen country map.
  ///
  /// In en, this message translates to:
  /// **'Leave fullscreen'**
  String get mapExitFullscreen;

  /// Tooltip of the map button that switches the device's own position on.
  ///
  /// In en, this message translates to:
  /// **'Show my position'**
  String get mapMyLocationShow;

  /// Tooltip of the same button while the device's position is being shown: a press centers the map on it, a long press switches it off again.
  ///
  /// In en, this message translates to:
  /// **'Center on my position (long press to hide)'**
  String get mapMyLocationCenter;

  /// Tooltip of the map picker's button that puts the mark on the device's own position.
  ///
  /// In en, this message translates to:
  /// **'Use my position'**
  String get mapUseMyLocation;

  /// Shown when the user dismissed the system's location permission dialog.
  ///
  /// In en, this message translates to:
  /// **'Location access was declined'**
  String get mapLocationDenied;

  /// Shown when the permission was denied permanently, so only the system settings can grant it.
  ///
  /// In en, this message translates to:
  /// **'Location access is blocked for this app'**
  String get mapLocationBlocked;

  /// Shown when the device's location service itself is off.
  ///
  /// In en, this message translates to:
  /// **'Location is switched off on this device'**
  String get mapLocationServiceOff;

  /// Shown when the device has no position to give — no receiver, no fix, or an error.
  ///
  /// In en, this message translates to:
  /// **'Could not determine your position'**
  String get mapLocationFailed;

  /// Action on the location message, opening the system settings where it can be granted or switched on.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get mapLocationOpenSettings;

  /// Confirms the position under the crosshair in the map picker.
  ///
  /// In en, this message translates to:
  /// **'Use this point'**
  String get mapPickConfirm;

  /// Title of the map picker when choosing where a place is.
  ///
  /// In en, this message translates to:
  /// **'Pick the place'**
  String get mapPickTitlePlace;

  /// Title of the map picker when choosing where a leg starts.
  ///
  /// In en, this message translates to:
  /// **'Pick the starting point'**
  String get mapPickTitleFrom;

  /// Title of the map picker when choosing where a leg ends.
  ///
  /// In en, this message translates to:
  /// **'Pick the destination'**
  String get mapPickTitleTo;

  /// Label of the field holding an entry's position.
  ///
  /// In en, this message translates to:
  /// **'Coordinates'**
  String get coordinatesLabel;

  /// Label of the field holding a leg's departure position.
  ///
  /// In en, this message translates to:
  /// **'Coordinates of the starting point'**
  String get coordinatesFrom;

  /// Label of the field holding a leg's arrival position.
  ///
  /// In en, this message translates to:
  /// **'Coordinates of the destination'**
  String get coordinatesTo;

  /// Shown in place of a position that has not been chosen.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get coordinatesNone;

  /// Opens the map picker for this position.
  ///
  /// In en, this message translates to:
  /// **'Choose on map'**
  String get coordinatesPick;

  /// Clears a position that was chosen earlier.
  ///
  /// In en, this message translates to:
  /// **'Remove position'**
  String get coordinatesClear;

  /// Shown in the map picker until a position has been chosen.
  ///
  /// In en, this message translates to:
  /// **'Tap the map to place a point'**
  String get mapPickHint;

  /// Takes the device's own reading as the start or end of a connection search.
  ///
  /// In en, this message translates to:
  /// **'Use my position'**
  String get connectionUseMyPosition;

  /// Opens the map to pick a coordinate as a search endpoint.
  ///
  /// In en, this message translates to:
  /// **'Choose on map'**
  String get connectionPickOnMap;

  /// Name of the overview's map view, beside list and calendar.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get mapView;

  /// No description provided for @statsOpen.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get statsOpen;

  /// No description provided for @statsAllTripsOpen.
  ///
  /// In en, this message translates to:
  /// **'Overall statistics'**
  String get statsAllTripsOpen;

  /// No description provided for @statsTabExpenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get statsTabExpenses;

  /// How much of a region has been visited.
  ///
  /// In en, this message translates to:
  /// **'{visited} of {total} · {percent}%'**
  String countriesRatio(int visited, int total, int percent);

  /// Heading of the total across every region.
  ///
  /// In en, this message translates to:
  /// **'Worldwide'**
  String get countriesWorld;

  /// Region name.
  ///
  /// In en, this message translates to:
  /// **'Africa'**
  String get regionAfrica;

  /// Region name.
  ///
  /// In en, this message translates to:
  /// **'Asia'**
  String get regionAsia;

  /// Region name.
  ///
  /// In en, this message translates to:
  /// **'Europe'**
  String get regionEurope;

  /// Region name.
  ///
  /// In en, this message translates to:
  /// **'North America'**
  String get regionNorthAmerica;

  /// Region name.
  ///
  /// In en, this message translates to:
  /// **'South America'**
  String get regionSouthAmerica;

  /// Region name.
  ///
  /// In en, this message translates to:
  /// **'Australia and Oceania'**
  String get regionOceania;

  /// Region name.
  ///
  /// In en, this message translates to:
  /// **'Antarctica'**
  String get regionAntarctica;

  /// Tab showing which countries the trips touched.
  ///
  /// In en, this message translates to:
  /// **'Countries'**
  String get statsTabCountries;

  /// How many countries have been visited.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No country yet} =1{1 country} other{{count} countries}}'**
  String countriesVisited(int count);

  /// No description provided for @statsTabTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get statsTabTransport;

  /// No description provided for @statsNoData.
  ///
  /// In en, this message translates to:
  /// **'No expenses to analyze yet'**
  String get statsNoData;

  /// No description provided for @statsDaysTitle.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get statsDaysTitle;

  /// No description provided for @statsAllDays.
  ///
  /// In en, this message translates to:
  /// **'All days'**
  String get statsAllDays;

  /// No description provided for @statsDaysMatching.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, =1{{shown} of 1 day} other{{shown} of {total} days}}'**
  String statsDaysMatching(int shown, int total);

  /// No description provided for @statsTripCostsLeftOut.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Not counted: 1 expense for the whole trip} other{Not counted: {count} expenses for the whole trip}}'**
  String statsTripCostsLeftOut(int count);

  /// No description provided for @statsNoTransport.
  ///
  /// In en, this message translates to:
  /// **'No transport legs to analyze yet'**
  String get statsNoTransport;

  /// No description provided for @statsByCategory.
  ///
  /// In en, this message translates to:
  /// **'By category'**
  String get statsByCategory;

  /// No description provided for @statsByMode.
  ///
  /// In en, this message translates to:
  /// **'By mode'**
  String get statsByMode;

  /// No description provided for @statsScopeLegs.
  ///
  /// In en, this message translates to:
  /// **'Legs'**
  String get statsScopeLegs;

  /// No description provided for @statsScopeTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get statsScopeTime;

  /// No description provided for @statsLegs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 leg} other{{count} legs}}'**
  String statsLegs(int count);

  /// No description provided for @statsTotalTime.
  ///
  /// In en, this message translates to:
  /// **'{duration} total'**
  String statsTotalTime(String duration);

  /// No description provided for @statsScopeDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance'**
  String get statsScopeDistance;

  /// No description provided for @statsChordShare.
  ///
  /// In en, this message translates to:
  /// **'{distance} of it as the crow flies'**
  String statsChordShare(String distance);

  /// No description provided for @statsClimb.
  ///
  /// In en, this message translates to:
  /// **'↑ {ascent}  ↓ {descent}'**
  String statsClimb(String ascent, String descent);

  /// No description provided for @statsClimbCoverage.
  ///
  /// In en, this message translates to:
  /// **'heights for {covered} of {total}'**
  String statsClimbCoverage(String covered, String total);

  /// No description provided for @statsUnmeasuredLegs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 leg with no measurable length} other{{count} legs with no measurable length}}'**
  String statsUnmeasuredLegs(int count);

  /// No description provided for @statsByPerson.
  ///
  /// In en, this message translates to:
  /// **'By person'**
  String get statsByPerson;

  /// No description provided for @statsScopePaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get statsScopePaid;

  /// No description provided for @statsScopeShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get statsScopeShare;

  /// No description provided for @statsScopeBalances.
  ///
  /// In en, this message translates to:
  /// **'Balances'**
  String get statsScopeBalances;

  /// No description provided for @statsPaidShort.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get statsPaidShort;

  /// No description provided for @statsShareShort.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get statsShareShort;

  /// No description provided for @statsSettleUp.
  ///
  /// In en, this message translates to:
  /// **'Settle up'**
  String get statsSettleUp;

  /// No description provided for @statsSettledUp.
  ///
  /// In en, this message translates to:
  /// **'Everyone\'s even — nothing to settle.'**
  String get statsSettledUp;

  /// No description provided for @statsGetsBack.
  ///
  /// In en, this message translates to:
  /// **'gets back'**
  String get statsGetsBack;

  /// No description provided for @statsOwes.
  ///
  /// In en, this message translates to:
  /// **'owes'**
  String get statsOwes;

  /// No description provided for @statsEven.
  ///
  /// In en, this message translates to:
  /// **'even'**
  String get statsEven;

  /// No description provided for @statsExpenses.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 expense} other{{count} expenses}}'**
  String statsExpenses(int count);

  /// No description provided for @statsPaidAmount.
  ///
  /// In en, this message translates to:
  /// **'{amount} paid ({percent}%)'**
  String statsPaidAmount(String amount, int percent);

  /// No description provided for @statsOpenAmount.
  ///
  /// In en, this message translates to:
  /// **'{amount} open ({percent}%)'**
  String statsOpenAmount(String amount, int percent);

  /// No description provided for @statsTransfer.
  ///
  /// In en, this message translates to:
  /// **'{from} pays {to}'**
  String statsTransfer(String from, String to);

  /// Button on a suggested settle-up payment: books it as an actual settlement
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get statsRecordSettlement;

  /// No description provided for @statsSettlementSent.
  ///
  /// In en, this message translates to:
  /// **'paid back {amount}'**
  String statsSettlementSent(String amount);

  /// No description provided for @statsSettlementReceived.
  ///
  /// In en, this message translates to:
  /// **'received {amount}'**
  String statsSettlementReceived(String amount);

  /// No description provided for @statsInvitedTo.
  ///
  /// In en, this message translates to:
  /// **'invited to {amount}'**
  String statsInvitedTo(String amount);

  /// No description provided for @statsInvitedOthers.
  ///
  /// In en, this message translates to:
  /// **'invited others to {amount}'**
  String statsInvitedOthers(String amount);

  /// No description provided for @statsReimbursedAmount.
  ///
  /// In en, this message translates to:
  /// **'{amount} reimbursed'**
  String statsReimbursedAmount(String amount);

  /// No description provided for @statsReimbursedBy.
  ///
  /// In en, this message translates to:
  /// **'Reimbursed by'**
  String get statsReimbursedBy;

  /// No description provided for @statsNoSource.
  ///
  /// In en, this message translates to:
  /// **'No source'**
  String get statsNoSource;

  /// No description provided for @statsReimbursementLine.
  ///
  /// In en, this message translates to:
  /// **'share {share} · reimbursed {reimbursed} · own cost {own}'**
  String statsReimbursementLine(String share, String reimbursed, String own);

  /// No description provided for @checklist.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get checklist;

  /// No description provided for @checklistAddHint.
  ///
  /// In en, this message translates to:
  /// **'Add an item…'**
  String get checklistAddHint;

  /// No description provided for @checklistEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit item'**
  String get checklistEditTitle;

  /// No description provided for @checklistRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename checklist'**
  String get checklistRenameTitle;

  /// No description provided for @checklistNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New checklist'**
  String get checklistNewTitle;

  /// No description provided for @checklistAdd.
  ///
  /// In en, this message translates to:
  /// **'Add checklist'**
  String get checklistAdd;

  /// No description provided for @checklistDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete checklist?'**
  String get checklistDeleteTitle;

  /// No description provided for @checklistDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" and all its items will be removed.'**
  String checklistDeleteBody(String name);

  /// No description provided for @checklistActions.
  ///
  /// In en, this message translates to:
  /// **'Checklist actions'**
  String get checklistActions;

  /// No description provided for @checklistDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete checklist'**
  String get checklistDelete;

  /// No description provided for @checklistDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get checklistDuplicate;

  /// Name given to a checklist duplicated within the same trip.
  ///
  /// In en, this message translates to:
  /// **'{name} (copy)'**
  String checklistCopyTitle(String name);

  /// No description provided for @checklistCopyToTrip.
  ///
  /// In en, this message translates to:
  /// **'Copy to trip…'**
  String get checklistCopyToTrip;

  /// No description provided for @checklistMoveToTrip.
  ///
  /// In en, this message translates to:
  /// **'Move to trip…'**
  String get checklistMoveToTrip;

  /// No description provided for @tripPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Which trip?'**
  String get tripPickerTitle;

  /// No description provided for @checklistNoOtherTrips.
  ///
  /// In en, this message translates to:
  /// **'There is no other trip to put it in yet.'**
  String get checklistNoOtherTrips;

  /// Confirmation after copying a checklist into another trip.
  ///
  /// In en, this message translates to:
  /// **'Copied to “{trip}”. Ticks aren\'t copied — a list is only reusable empty.'**
  String checklistCopiedTo(String trip);

  /// Confirmation after moving a checklist to another trip.
  ///
  /// In en, this message translates to:
  /// **'Moved to “{trip}”.'**
  String checklistMovedTo(String trip);

  /// No description provided for @moveOrCopy.
  ///
  /// In en, this message translates to:
  /// **'Move or copy'**
  String get moveOrCopy;

  /// No description provided for @moveOrCopyHint.
  ///
  /// In en, this message translates to:
  /// **'Pick this entry up, then choose where to put it down — another day, or one option of a choice.'**
  String get moveOrCopyHint;

  /// No description provided for @moveToDots.
  ///
  /// In en, this message translates to:
  /// **'Move to…'**
  String get moveToDots;

  /// No description provided for @copyToDots.
  ///
  /// In en, this message translates to:
  /// **'Copy to…'**
  String get copyToDots;

  /// No description provided for @duplicateEntry.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicateEntry;

  /// No description provided for @moveHere.
  ///
  /// In en, this message translates to:
  /// **'Move here'**
  String get moveHere;

  /// No description provided for @copyHere.
  ///
  /// In en, this message translates to:
  /// **'Copy here'**
  String get copyHere;

  /// Bar shown while an itinerary entry is picked up and waiting to be put down.
  ///
  /// In en, this message translates to:
  /// **'Moving: {entry}'**
  String holdingMove(String entry);

  /// Bar shown while an itinerary entry is picked up to be duplicated elsewhere.
  ///
  /// In en, this message translates to:
  /// **'Copying: {entry}'**
  String holdingCopy(String entry);

  /// No description provided for @holdingHint.
  ///
  /// In en, this message translates to:
  /// **'Tap “Move here” or “Copy here” on any day or option.'**
  String get holdingHint;

  /// No description provided for @untitledEntry.
  ///
  /// In en, this message translates to:
  /// **'Untitled entry'**
  String get untitledEntry;

  /// No description provided for @copiedWithoutCosts.
  ///
  /// In en, this message translates to:
  /// **'Copied. Expenses aren\'t copied — a payment happened only once.'**
  String get copiedWithoutCosts;

  /// Warning after moving or copying an entry into an option that is not the chosen one.
  ///
  /// In en, this message translates to:
  /// **'Put into {option} — it won\'t count toward the trip while another option is chosen.'**
  String putIntoUnchosenOption(String option);

  /// No description provided for @alternatives.
  ///
  /// In en, this message translates to:
  /// **'Alternatives'**
  String get alternatives;

  /// No description provided for @planAlternatives.
  ///
  /// In en, this message translates to:
  /// **'Plan alternatives'**
  String get planAlternatives;

  /// No description provided for @planAlternativesHint.
  ///
  /// In en, this message translates to:
  /// **'Turn this entry into a choice: plan several options and pick the one you go with.'**
  String get planAlternativesHint;

  /// No description provided for @itemInOptionHint.
  ///
  /// In en, this message translates to:
  /// **'Part of an option — it counts toward the trip only while that option is chosen.'**
  String get itemInOptionHint;

  /// No description provided for @decisionDefaultLabel.
  ///
  /// In en, this message translates to:
  /// **'Choice'**
  String get decisionDefaultLabel;

  /// No description provided for @decisionActions.
  ///
  /// In en, this message translates to:
  /// **'Decision actions'**
  String get decisionActions;

  /// No description provided for @decisionRename.
  ///
  /// In en, this message translates to:
  /// **'Rename choice'**
  String get decisionRename;

  /// No description provided for @decisionNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Choice name (optional)'**
  String get decisionNameLabel;

  /// No description provided for @decisionNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Saturday afternoon'**
  String get decisionNameHint;

  /// No description provided for @decisionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete choice'**
  String get decisionDelete;

  /// No description provided for @decisionDeleteQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this choice?'**
  String get decisionDeleteQuestion;

  /// No description provided for @decisionDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Every option and all their entries and expenses are deleted.'**
  String get decisionDeleteBody;

  /// No description provided for @optionLetter.
  ///
  /// In en, this message translates to:
  /// **'Option {letter}'**
  String optionLetter(String letter);

  /// No description provided for @optionChosen.
  ///
  /// In en, this message translates to:
  /// **'Chosen'**
  String get optionChosen;

  /// No description provided for @optionChoose.
  ///
  /// In en, this message translates to:
  /// **'Use this option'**
  String get optionChoose;

  /// No description provided for @optionEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing planned in this option yet.'**
  String get optionEmpty;

  /// No description provided for @optionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add option'**
  String get optionAdd;

  /// No description provided for @optionDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate option'**
  String get optionDuplicate;

  /// No description provided for @optionRename.
  ///
  /// In en, this message translates to:
  /// **'Rename option'**
  String get optionRename;

  /// No description provided for @optionNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Option name (optional)'**
  String get optionNameLabel;

  /// No description provided for @optionNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Museum day'**
  String get optionNameHint;

  /// No description provided for @optionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete option'**
  String get optionDelete;

  /// No description provided for @optionDeleteQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this option?'**
  String get optionDeleteQuestion;

  /// No description provided for @optionDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Its entries and their expenses are deleted with it. The other options are kept.'**
  String get optionDeleteBody;

  /// No description provided for @optionKeepOnly.
  ///
  /// In en, this message translates to:
  /// **'Keep only this option'**
  String get optionKeepOnly;

  /// No description provided for @optionKeepOnlyQuestion.
  ///
  /// In en, this message translates to:
  /// **'Keep only this option?'**
  String get optionKeepOnlyQuestion;

  /// No description provided for @optionKeepOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'Its entries move back into the day and the other options are deleted.'**
  String get optionKeepOnlyBody;

  /// No description provided for @optionPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous option'**
  String get optionPrevious;

  /// No description provided for @optionNext.
  ///
  /// In en, this message translates to:
  /// **'Next option'**
  String get optionNext;

  /// No description provided for @grouping.
  ///
  /// In en, this message translates to:
  /// **'Grouping'**
  String get grouping;

  /// No description provided for @groupActions.
  ///
  /// In en, this message translates to:
  /// **'Group actions'**
  String get groupActions;

  /// No description provided for @groupWithNext.
  ///
  /// In en, this message translates to:
  /// **'Group with next item'**
  String get groupWithNext;

  /// No description provided for @groupRename.
  ///
  /// In en, this message translates to:
  /// **'Rename group'**
  String get groupRename;

  /// Item of a group's menu opening the color all its entries are drawn in on the map.
  ///
  /// In en, this message translates to:
  /// **'Color on the map…'**
  String get groupMapColor;

  /// Explains what the group's map color applies to.
  ///
  /// In en, this message translates to:
  /// **'Colors the lines and pins of all entries in this group. Each one can still be given its own color.'**
  String get groupMapColorHint;

  /// Added to the hint when the group's entries do not share one map color.
  ///
  /// In en, this message translates to:
  /// **'Right now they have different colors.'**
  String get groupMapColorMixed;

  /// No description provided for @groupMoveTo.
  ///
  /// In en, this message translates to:
  /// **'Move group to…'**
  String get groupMoveTo;

  /// No description provided for @groupCopyTo.
  ///
  /// In en, this message translates to:
  /// **'Copy group to…'**
  String get groupCopyTo;

  /// Group menu entry: turn a stretch of the group's entries into a choice that stays inside the group.
  ///
  /// In en, this message translates to:
  /// **'Alternatives for a stretch…'**
  String get groupStretchAlternatives;

  /// No description provided for @stretchSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Alternatives for a stretch'**
  String get stretchSheetTitle;

  /// No description provided for @stretchSheetHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the first and the last entry of the stretch. It becomes option A of a choice inside the group, and the group keeps its shared expenses.'**
  String get stretchSheetHint;

  /// No description provided for @stretchAcrossChoice.
  ///
  /// In en, this message translates to:
  /// **'A stretch can\'t run across a choice.'**
  String get stretchAcrossChoice;

  /// No description provided for @stretchWholeGroup.
  ///
  /// In en, this message translates to:
  /// **'At least one entry has to stay outside the stretch.'**
  String get stretchWholeGroup;

  /// No description provided for @stretchAcrossDays.
  ///
  /// In en, this message translates to:
  /// **'A stretch has to lie on one day.'**
  String get stretchAcrossDays;

  /// No description provided for @planAlternativesForGroup.
  ///
  /// In en, this message translates to:
  /// **'For the whole group'**
  String get planAlternativesForGroup;

  /// No description provided for @planAlternativesForEntry.
  ///
  /// In en, this message translates to:
  /// **'Only for this entry'**
  String get planAlternativesForEntry;

  /// No description provided for @planAlternativesInGroupHint.
  ///
  /// In en, this message translates to:
  /// **'Turn this entry into a choice: for the whole group, or only for this entry, which keeps the group and its shared expenses.'**
  String get planAlternativesInGroupHint;

  /// No description provided for @groupRemoveItem.
  ///
  /// In en, this message translates to:
  /// **'Remove from group'**
  String get groupRemoveItem;

  /// No description provided for @groupUngroup.
  ///
  /// In en, this message translates to:
  /// **'Ungroup'**
  String get groupUngroup;

  /// No description provided for @groupDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get groupDelete;

  /// No description provided for @groupDeleteQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this group?'**
  String get groupDeleteQuestion;

  /// No description provided for @groupDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Its entries and all their expenses are deleted with it, including the shared ones. To keep the entries, ungroup instead.'**
  String get groupDeleteBody;

  /// No description provided for @groupNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group name (optional)'**
  String get groupNameLabel;

  /// No description provided for @groupNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Train to Rome'**
  String get groupNameHint;

  /// No description provided for @groupDefaultLabel.
  ///
  /// In en, this message translates to:
  /// **'Grouped'**
  String get groupDefaultLabel;

  /// No description provided for @groupSharedExpenses.
  ///
  /// In en, this message translates to:
  /// **'Shared expenses'**
  String get groupSharedExpenses;

  /// No description provided for @groupMemberHint.
  ///
  /// In en, this message translates to:
  /// **'Part of a group — shared expenses apply to all its items.'**
  String get groupMemberHint;

  /// No description provided for @calendarView.
  ///
  /// In en, this message translates to:
  /// **'Calendar view'**
  String get calendarView;

  /// No description provided for @listView.
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get listView;

  /// No description provided for @calendarToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get calendarToday;

  /// No description provided for @calendarPreviousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get calendarPreviousMonth;

  /// No description provided for @calendarNextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get calendarNextMonth;

  /// No description provided for @calendarUndatedTitle.
  ///
  /// In en, this message translates to:
  /// **'Undated trips'**
  String get calendarUndatedTitle;

  /// No description provided for @calendarUndatedTooltip.
  ///
  /// In en, this message translates to:
  /// **'Show undated trips'**
  String get calendarUndatedTooltip;

  /// No description provided for @connectionSearch.
  ///
  /// In en, this message translates to:
  /// **'Search connection'**
  String get connectionSearch;

  /// No description provided for @connectionSearchOnline.
  ///
  /// In en, this message translates to:
  /// **'Search online'**
  String get connectionSearchOnline;

  /// No description provided for @connectionFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get connectionFrom;

  /// No description provided for @connectionTo.
  ///
  /// In en, this message translates to:
  /// **'To'**
  String get connectionTo;

  /// No description provided for @connectionVia.
  ///
  /// In en, this message translates to:
  /// **'Via stop'**
  String get connectionVia;

  /// No description provided for @connectionViaAdd.
  ///
  /// In en, this message translates to:
  /// **'Add via stop'**
  String get connectionViaAdd;

  /// No description provided for @connectionViaRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove via stop'**
  String get connectionViaRemove;

  /// No description provided for @connectionViaHint.
  ///
  /// In en, this message translates to:
  /// **'Only stations can be a via stop.'**
  String get connectionViaHint;

  /// No description provided for @connectionViaStay.
  ///
  /// In en, this message translates to:
  /// **'Stay at least'**
  String get connectionViaStay;

  /// No description provided for @connectionViaStayNone.
  ///
  /// In en, this message translates to:
  /// **'No minimum'**
  String get connectionViaStayNone;

  /// Via stops in the collapsed search summary above the results, e.g. 'via Hannover Hbf, Fulda'.
  ///
  /// In en, this message translates to:
  /// **'via {stops}'**
  String connectionSummaryVia(String stops);

  /// No description provided for @connectionEditSearch.
  ///
  /// In en, this message translates to:
  /// **'Edit search'**
  String get connectionEditSearch;

  /// No description provided for @connectionPickPlace.
  ///
  /// In en, this message translates to:
  /// **'Search station or place'**
  String get connectionPickPlace;

  /// No description provided for @connectionPickStop.
  ///
  /// In en, this message translates to:
  /// **'Search station'**
  String get connectionPickStop;

  /// No description provided for @connectionDepart.
  ///
  /// In en, this message translates to:
  /// **'Depart at'**
  String get connectionDepart;

  /// No description provided for @connectionArrive.
  ///
  /// In en, this message translates to:
  /// **'Arrive by'**
  String get connectionArrive;

  /// No description provided for @connectionBudgetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Time to and from stops'**
  String get connectionBudgetsTitle;

  /// No description provided for @connectionBudgetsHint.
  ///
  /// In en, this message translates to:
  /// **'The first and last stretch only apply when you search from an address rather than a station.'**
  String get connectionBudgetsHint;

  /// No description provided for @connectionBudgetAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get connectionBudgetAuto;

  /// No description provided for @connectionBudgetPre.
  ///
  /// In en, this message translates to:
  /// **'To the first stop'**
  String get connectionBudgetPre;

  /// No description provided for @connectionBudgetPost.
  ///
  /// In en, this message translates to:
  /// **'From the last stop'**
  String get connectionBudgetPost;

  /// No description provided for @connectionBudgetDirect.
  ///
  /// In en, this message translates to:
  /// **'Whole way without public transport'**
  String get connectionBudgetDirect;

  /// No description provided for @connectionSummaryToStop.
  ///
  /// In en, this message translates to:
  /// **'≤{minutes} min to stop'**
  String connectionSummaryToStop(int minutes);

  /// No description provided for @connectionSummaryFromStop.
  ///
  /// In en, this message translates to:
  /// **'≤{minutes} min from stop'**
  String connectionSummaryFromStop(int minutes);

  /// No description provided for @connectionSummaryOwnWay.
  ///
  /// In en, this message translates to:
  /// **'≤{minutes} min on your own'**
  String connectionSummaryOwnWay(int minutes);

  /// No description provided for @connectionReplanFromHere.
  ///
  /// In en, this message translates to:
  /// **'Replan from here'**
  String get connectionReplanFromHere;

  /// No description provided for @connectionRoutedTransfers.
  ///
  /// In en, this message translates to:
  /// **'Time changes by the actual walk'**
  String get connectionRoutedTransfers;

  /// No description provided for @connectionRoutedTransfersHint.
  ///
  /// In en, this message translates to:
  /// **'Work out each change from the actual path between the stops on OpenStreetMap, instead of precomputed standard times. Finds tight cross-platform changes; only as accurate as the map.'**
  String get connectionRoutedTransfersHint;

  /// No description provided for @connectionRoutedTransfersImplied.
  ///
  /// In en, this message translates to:
  /// **'Always on for step-free travel.'**
  String get connectionRoutedTransfersImplied;

  /// No description provided for @connectionSummaryRoutedTransfers.
  ///
  /// In en, this message translates to:
  /// **'changes timed by walk'**
  String get connectionSummaryRoutedTransfers;

  /// No description provided for @connectionWheelchair.
  ///
  /// In en, this message translates to:
  /// **'Wheelchair accessible'**
  String get connectionWheelchair;

  /// No description provided for @connectionWheelchairHint.
  ///
  /// In en, this message translates to:
  /// **'Step-free walking and changes, and only services marked as accessible. Many networks publish nothing about this, and then little or nothing is found.'**
  String get connectionWheelchairHint;

  /// No description provided for @connectionNoAccessibleConnections.
  ///
  /// In en, this message translates to:
  /// **'No step-free connections found'**
  String get connectionNoAccessibleConnections;

  /// No description provided for @connectionByBike.
  ///
  /// In en, this message translates to:
  /// **'Traveling by bike'**
  String get connectionByBike;

  /// No description provided for @connectionByBikeHint.
  ///
  /// In en, this message translates to:
  /// **'Cycle the whole way, or to the first stop.'**
  String get connectionByBikeHint;

  /// No description provided for @connectionBikeOnBoard.
  ///
  /// In en, this message translates to:
  /// **'Bike comes along'**
  String get connectionBikeOnBoard;

  /// No description provided for @connectionBikeOnBoardHint.
  ///
  /// In en, this message translates to:
  /// **'Only services that carry bikes. Many networks publish nothing about this, and then nothing is found.'**
  String get connectionBikeOnBoardHint;

  /// No description provided for @connectionCyclingSpeed.
  ///
  /// In en, this message translates to:
  /// **'Cycling speed'**
  String get connectionCyclingSpeed;

  /// No description provided for @connectionCyclingSpeedHint.
  ///
  /// In en, this message translates to:
  /// **'Used for the parts of the journey you ride.'**
  String get connectionCyclingSpeedHint;

  /// No description provided for @connectionNoBikeConnections.
  ///
  /// In en, this message translates to:
  /// **'No connections that take bikes'**
  String get connectionNoBikeConnections;

  /// No description provided for @connectionCancelled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get connectionCancelled;

  /// No description provided for @connectionWithoutTransit.
  ///
  /// In en, this message translates to:
  /// **'Without public transport'**
  String get connectionWithoutTransit;

  /// No description provided for @connectionSearchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No connections found'**
  String get connectionSearchNoResults;

  /// No description provided for @connectionEarlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get connectionEarlier;

  /// No description provided for @connectionLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get connectionLater;

  /// No description provided for @connectionSearchError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the connection service'**
  String get connectionSearchError;

  /// No description provided for @connectionSearchNoTimetable.
  ///
  /// In en, this message translates to:
  /// **'The connection service has no timetable for this date'**
  String get connectionSearchNoTimetable;

  /// No description provided for @connectionSearchUnknownPlace.
  ///
  /// In en, this message translates to:
  /// **'The connection service doesn\'t know one of the places'**
  String get connectionSearchUnknownPlace;

  /// No description provided for @connectionSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'The connection service answered with an error'**
  String get connectionSearchFailed;

  /// No description provided for @connectionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get connectionRetry;

  /// No description provided for @connectionChanges.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Direct} =1{1 change} other{{count} changes}}'**
  String connectionChanges(int count);

  /// No description provided for @connectionChangeIn.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min change in {place}'**
  String connectionChangeIn(int minutes, String place);

  /// No description provided for @connectionChangeBetween.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min change: {from} → {to}'**
  String connectionChangeBetween(int minutes, String from, String to);

  /// No description provided for @connectionChangeNow.
  ///
  /// In en, this message translates to:
  /// **'now {minutes} min'**
  String connectionChangeNow(int minutes);

  /// No description provided for @connectionOptionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Search options'**
  String get connectionOptionsTitle;

  /// No description provided for @connectionOptionsReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get connectionOptionsReset;

  /// No description provided for @connectionMinTransfer.
  ///
  /// In en, this message translates to:
  /// **'Shortest change'**
  String get connectionMinTransfer;

  /// No description provided for @connectionMinTransferHint.
  ///
  /// In en, this message translates to:
  /// **'No connection with less time than this between arriving and departing again.'**
  String get connectionMinTransferHint;

  /// No description provided for @connectionMinTransferAny.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get connectionMinTransferAny;

  /// No description provided for @connectionMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String connectionMinutesShort(int minutes);

  /// No description provided for @connectionHoursShort.
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String connectionHoursShort(int hours);

  /// No description provided for @connectionHoursMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String connectionHoursMinutesShort(int hours, int minutes);

  /// No description provided for @connectionWalkingSpeed.
  ///
  /// In en, this message translates to:
  /// **'Walking speed'**
  String get connectionWalkingSpeed;

  /// No description provided for @connectionWalkingSpeedHint.
  ///
  /// In en, this message translates to:
  /// **'Used for walking to, from and between stops.'**
  String get connectionWalkingSpeedHint;

  /// No description provided for @connectionSpeedValue.
  ///
  /// In en, this message translates to:
  /// **'{speed} km/h'**
  String connectionSpeedValue(String speed);

  /// No description provided for @connectionSpeedNormal.
  ///
  /// In en, this message translates to:
  /// **'normal'**
  String get connectionSpeedNormal;

  /// No description provided for @connectionMaxTransfers.
  ///
  /// In en, this message translates to:
  /// **'Most changes'**
  String get connectionMaxTransfers;

  /// No description provided for @connectionMaxTransfersAny.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get connectionMaxTransfersAny;

  /// No description provided for @connectionMaxTransfersDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get connectionMaxTransfersDirect;

  /// No description provided for @connectionMaxTransfersAtMost.
  ///
  /// In en, this message translates to:
  /// **'≤{count}'**
  String connectionMaxTransfersAtMost(int count);

  /// No description provided for @connectionSummaryMinTransfer.
  ///
  /// In en, this message translates to:
  /// **'changes ≥ {minutes} min'**
  String connectionSummaryMinTransfer(int minutes);

  /// No description provided for @connectionSummaryMaxChanges.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{direct only} =1{max 1 change} other{max {count} changes}}'**
  String connectionSummaryMaxChanges(int count);

  /// No description provided for @connectionModesTitle.
  ///
  /// In en, this message translates to:
  /// **'Means of transport'**
  String get connectionModesTitle;

  /// No description provided for @connectionModesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only these are used when planning the connection.'**
  String get connectionModesSubtitle;

  /// No description provided for @connectionModesAll.
  ///
  /// In en, this message translates to:
  /// **'All means of transport'**
  String get connectionModesAll;

  /// No description provided for @connectionModesNone.
  ///
  /// In en, this message translates to:
  /// **'No means of transport'**
  String get connectionModesNone;

  /// No description provided for @connectionModeLongDistance.
  ///
  /// In en, this message translates to:
  /// **'Long-distance trains'**
  String get connectionModeLongDistance;

  /// No description provided for @connectionModeRegional.
  ///
  /// In en, this message translates to:
  /// **'Regional trains'**
  String get connectionModeRegional;

  /// No description provided for @connectionModeCity.
  ///
  /// In en, this message translates to:
  /// **'Underground & tram'**
  String get connectionModeCity;

  /// No description provided for @connectionModeBus.
  ///
  /// In en, this message translates to:
  /// **'Bus & coach'**
  String get connectionModeBus;

  /// No description provided for @connectionModeFerry.
  ///
  /// In en, this message translates to:
  /// **'Ferry'**
  String get connectionModeFerry;

  /// No description provided for @connectionModeAir.
  ///
  /// In en, this message translates to:
  /// **'Flights'**
  String get connectionModeAir;

  /// No description provided for @connectionModeOther.
  ///
  /// In en, this message translates to:
  /// **'Cable car & other'**
  String get connectionModeOther;

  /// No description provided for @connectionAddToDay.
  ///
  /// In en, this message translates to:
  /// **'Add to day'**
  String get connectionAddToDay;

  /// No description provided for @connectionAdded.
  ///
  /// In en, this message translates to:
  /// **'Connection added'**
  String get connectionAdded;

  /// No description provided for @connectionSaveToTrip.
  ///
  /// In en, this message translates to:
  /// **'Save to trip…'**
  String get connectionSaveToTrip;

  /// Confirmation after saving a looked-up connection into a trip.
  ///
  /// In en, this message translates to:
  /// **'Added to “{trip}”'**
  String connectionSavedTo(String trip);

  /// No description provided for @attributionOsm.
  ///
  /// In en, this message translates to:
  /// **'© OpenStreetMap contributors'**
  String get attributionOsm;

  /// No description provided for @attributionTransitous.
  ///
  /// In en, this message translates to:
  /// **'Timetable data via Transitous'**
  String get attributionTransitous;

  /// No description provided for @dataSourcesSection.
  ///
  /// In en, this message translates to:
  /// **'Data sources'**
  String get dataSourcesSection;

  /// No description provided for @dataSourcesNote.
  ///
  /// In en, this message translates to:
  /// **'Connection search and route planning use openly licensed timetable and map data:'**
  String get dataSourcesNote;

  /// No description provided for @linkOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open {url}'**
  String linkOpenFailed(String url);

  /// No description provided for @transportModeRestoreBuiltin.
  ///
  /// In en, this message translates to:
  /// **'Restore built-in'**
  String get transportModeRestoreBuiltin;

  /// No description provided for @platformShort.
  ///
  /// In en, this message translates to:
  /// **'Pl. {track}'**
  String platformShort(String track);

  /// The platform a leg starts at, named as such because the service gave no platform at the other end to pair it with an arrow. Worded from/to rather than departure/arrival: on a walking transfer, 'departure' reads as the next train's platform rather than this leg's.
  ///
  /// In en, this message translates to:
  /// **'from Pl. {track}'**
  String platformFromShort(String track);

  /// The platform a leg ends at, named as such because the service gave no platform at the other end to pair it with an arrow. See platformFromShort on the wording.
  ///
  /// In en, this message translates to:
  /// **'to Pl. {track}'**
  String platformToShort(String track);

  /// No description provided for @directionTo.
  ///
  /// In en, this message translates to:
  /// **'to {destination}'**
  String directionTo(String destination);

  /// No description provided for @connectionStops.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 stop} other{{count} stops}}'**
  String connectionStops(int count);

  /// No description provided for @connectionStopsCancelled.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 stop canceled} other{{count} stops canceled}}'**
  String connectionStopsCancelled(int count);

  /// Folded list of the stops a vehicle calls at before the traveler boards; origin is where its run starts.
  ///
  /// In en, this message translates to:
  /// **'From {origin} · {count, plural, =1{1 earlier stop} other{{count} earlier stops}}'**
  String connectionStopsBefore(String origin, int count);

  /// Folded list of the stops a vehicle calls at after the traveler gets off; terminus is where its run ends.
  ///
  /// In en, this message translates to:
  /// **'To {terminus} · {count, plural, =1{1 more stop} other{{count} more stops}}'**
  String connectionStopsAfter(String terminus, int count);

  /// Button on an imported leg that loads every stop of the vehicle's run, including those before boarding and after getting off.
  ///
  /// In en, this message translates to:
  /// **'Show the whole route'**
  String get connectionShowRun;

  /// Button on a leg whose whole route is shown, putting the stops before boarding and after getting off away again, in the list and on the map.
  ///
  /// In en, this message translates to:
  /// **'Hide the whole route'**
  String get connectionHideRun;

  /// Shown under the whole-route button when the stops are shown but the line the vehicle takes between them could not be fetched (e.g. offline).
  ///
  /// In en, this message translates to:
  /// **'The route\'s path can\'t be loaded right now'**
  String get connectionRunShapeUnavailable;

  /// No description provided for @connectionRunNotFound.
  ///
  /// In en, this message translates to:
  /// **'This service is no longer in the current timetable'**
  String get connectionRunNotFound;

  /// No description provided for @connectionRunError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the route'**
  String get connectionRunError;

  /// No description provided for @connectionChangePlace.
  ///
  /// In en, this message translates to:
  /// **'Change in {place}'**
  String connectionChangePlace(String place);

  /// No description provided for @connectionChangePlaces.
  ///
  /// In en, this message translates to:
  /// **'Change: {from} → {to}'**
  String connectionChangePlaces(String from, String to);

  /// No description provided for @journeyDetails.
  ///
  /// In en, this message translates to:
  /// **'Show journey'**
  String get journeyDetails;

  /// Title of the screen showing one journey (a run of transport legs) on a map with its stops, when the journey has no label of its own.
  ///
  /// In en, this message translates to:
  /// **'Journey'**
  String get journeyTitle;

  /// Shown on the journey screen when its legs were replaced or deleted while it was open.
  ///
  /// In en, this message translates to:
  /// **'This journey is no longer in the trip.'**
  String get journeyGone;

  /// Above the boarding stop on the journey screen while the vehicle is already running towards it and its run before boarding is hidden; count includes the boarding stop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{On its way, 1 stop away} other{On its way, {count} stops away}}'**
  String journeyVehicleComing(int count);

  /// No description provided for @journeyPlanPosition.
  ///
  /// In en, this message translates to:
  /// **'Where the plan has you now'**
  String get journeyPlanPosition;

  /// No description provided for @routeProgressOnPlan.
  ///
  /// In en, this message translates to:
  /// **'On plan'**
  String get routeProgressOnPlan;

  /// No description provided for @routeProgressAhead.
  ///
  /// In en, this message translates to:
  /// **'{duration} ahead of the plan'**
  String routeProgressAhead(String duration);

  /// No description provided for @routeProgressBehind.
  ///
  /// In en, this message translates to:
  /// **'{duration} behind the plan'**
  String routeProgressBehind(String duration);

  /// Where the traveler stands against a planned route, and when they would arrive at its end.
  ///
  /// In en, this message translates to:
  /// **'{status} · arriving about {time}'**
  String routeProgressArrival(String status, String time);

  /// No description provided for @routeProgressOffRoute.
  ///
  /// In en, this message translates to:
  /// **'Not on the planned route'**
  String get routeProgressOffRoute;

  /// No description provided for @routeProgressNoLocation.
  ///
  /// In en, this message translates to:
  /// **'Switch on your location on the map to see whether you\'re on plan.'**
  String get routeProgressNoLocation;

  /// No description provided for @navigationTitle.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get navigationTitle;

  /// No description provided for @navigationStart.
  ///
  /// In en, this message translates to:
  /// **'Navigate'**
  String get navigationStart;

  /// No description provided for @navigationWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your position…'**
  String get navigationWaiting;

  /// No description provided for @navigationWayBack.
  ///
  /// In en, this message translates to:
  /// **'Way back'**
  String get navigationWayBack;

  /// No description provided for @navigationOnWayBack.
  ///
  /// In en, this message translates to:
  /// **'On the way back to the route'**
  String get navigationOnWayBack;

  /// No description provided for @navigationFollow.
  ///
  /// In en, this message translates to:
  /// **'Follow my position'**
  String get navigationFollow;

  /// How much of the route is left: the distance, followed by the time where the plan has one, as in 12 km · 3 h 10 min.
  ///
  /// In en, this message translates to:
  /// **'{distance} to go'**
  String navigationRemaining(String distance);

  /// No description provided for @navigationNoTurns.
  ///
  /// In en, this message translates to:
  /// **'Part of this route was saved without turns. Open it with Edit route and save it again to get them.'**
  String get navigationNoTurns;

  /// No description provided for @navigationStraight.
  ///
  /// In en, this message translates to:
  /// **'Go straight on'**
  String get navigationStraight;

  /// No description provided for @navigationLeft.
  ///
  /// In en, this message translates to:
  /// **'Turn left'**
  String get navigationLeft;

  /// No description provided for @navigationSlightLeft.
  ///
  /// In en, this message translates to:
  /// **'Bear left'**
  String get navigationSlightLeft;

  /// No description provided for @navigationSharpLeft.
  ///
  /// In en, this message translates to:
  /// **'Turn sharp left'**
  String get navigationSharpLeft;

  /// No description provided for @navigationRight.
  ///
  /// In en, this message translates to:
  /// **'Turn right'**
  String get navigationRight;

  /// No description provided for @navigationSlightRight.
  ///
  /// In en, this message translates to:
  /// **'Bear right'**
  String get navigationSlightRight;

  /// No description provided for @navigationSharpRight.
  ///
  /// In en, this message translates to:
  /// **'Turn sharp right'**
  String get navigationSharpRight;

  /// No description provided for @navigationKeepLeft.
  ///
  /// In en, this message translates to:
  /// **'Keep left'**
  String get navigationKeepLeft;

  /// No description provided for @navigationKeepRight.
  ///
  /// In en, this message translates to:
  /// **'Keep right'**
  String get navigationKeepRight;

  /// No description provided for @navigationUTurn.
  ///
  /// In en, this message translates to:
  /// **'Turn around'**
  String get navigationUTurn;

  /// No description provided for @navigationRoundabout.
  ///
  /// In en, this message translates to:
  /// **'Enter the roundabout'**
  String get navigationRoundabout;

  /// No description provided for @navigationRoundaboutExit.
  ///
  /// In en, this message translates to:
  /// **'Take exit {exit} at the roundabout'**
  String navigationRoundaboutExit(int exit);

  /// No description provided for @navigationExitLeft.
  ///
  /// In en, this message translates to:
  /// **'Take the exit on the left'**
  String get navigationExitLeft;

  /// No description provided for @navigationExitRight.
  ///
  /// In en, this message translates to:
  /// **'Take the exit on the right'**
  String get navigationExitRight;

  /// No description provided for @navigationRideLift.
  ///
  /// In en, this message translates to:
  /// **'Take the lift'**
  String get navigationRideLift;

  /// No description provided for @navigationRideFerry.
  ///
  /// In en, this message translates to:
  /// **'Take the ferry'**
  String get navigationRideFerry;

  /// No description provided for @navigationRide.
  ///
  /// In en, this message translates to:
  /// **'Take {name}'**
  String navigationRide(String name);

  /// No description provided for @navigationDescend.
  ///
  /// In en, this message translates to:
  /// **'Ski down'**
  String get navigationDescend;

  /// No description provided for @navigationDescendNamed.
  ///
  /// In en, this message translates to:
  /// **'Ski down {name}'**
  String navigationDescendNamed(String name);

  /// No description provided for @navigationArrive.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get navigationArrive;

  /// No description provided for @navigationNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get navigationNow;

  /// No description provided for @navigationInaccurate.
  ///
  /// In en, this message translates to:
  /// **'Position too inaccurate'**
  String get navigationInaccurate;

  /// No description provided for @navigationWrongWay.
  ///
  /// In en, this message translates to:
  /// **'Wrong way'**
  String get navigationWrongWay;

  /// Not shown: the ISO 639-1 code of the language the spoken cues are in, which the voice is picked by. Set it to this file's language only once every navigation… text here is translated; left out, the cues are spoken in English.
  ///
  /// In en, this message translates to:
  /// **'en'**
  String get navigationVoiceLanguage;

  /// No description provided for @navigationVoiceOn.
  ///
  /// In en, this message translates to:
  /// **'Turn voice on'**
  String get navigationVoiceOn;

  /// No description provided for @navigationVoiceOff.
  ///
  /// In en, this message translates to:
  /// **'Turn voice off'**
  String get navigationVoiceOff;

  /// No description provided for @navigationVoiceNoEngine.
  ///
  /// In en, this message translates to:
  /// **'No text-to-speech app available. Install one, such as SherpaTTS or eSpeak, and choose it in the settings.'**
  String get navigationVoiceNoEngine;

  /// No description provided for @navigationVoiceNoVoice.
  ///
  /// In en, this message translates to:
  /// **'Your text-to-speech app has no offline voice for English. Install one in the settings.'**
  String get navigationVoiceNoVoice;

  /// Spoken, not shown: a cue ahead, as in: In 300 meters, Turn left.
  ///
  /// In en, this message translates to:
  /// **'In {meters} meters, {cue}'**
  String navigationSpokenAhead(int meters, String cue);

  /// Spoken, not shown: two cues right after each other, as in: Turn left, then Turn right.
  ///
  /// In en, this message translates to:
  /// **'{cue}, then {next}'**
  String navigationSpokenThen(String cue, String next);

  /// Spoken, not shown.
  ///
  /// In en, this message translates to:
  /// **'In {meters} meters, you will reach your destination'**
  String navigationSpokenArriveAhead(int meters);

  /// Spoken, not shown.
  ///
  /// In en, this message translates to:
  /// **'You have reached your destination'**
  String get navigationSpokenArrive;

  /// Accessibility label of the vehicle icon placed on a journey's line and map, estimated from its timetable and last known delays.
  ///
  /// In en, this message translates to:
  /// **'Estimated position of the vehicle'**
  String get journeyVehicleEstimated;

  /// Tooltip of the map button that keeps a running vehicle in view on the journey screen.
  ///
  /// In en, this message translates to:
  /// **'Follow the vehicle'**
  String get journeyFollowVehicle;

  /// No description provided for @liveTimesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Update live times'**
  String get liveTimesRefresh;

  /// No description provided for @liveTimesNone.
  ///
  /// In en, this message translates to:
  /// **'No live times to update'**
  String get liveTimesNone;

  /// No description provided for @liveTimesCancelled.
  ///
  /// In en, this message translates to:
  /// **'This service has been canceled'**
  String get liveTimesCancelled;

  /// No description provided for @liveTimesError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t fetch live times'**
  String get liveTimesError;

  /// No description provided for @tripKindTrip.
  ///
  /// In en, this message translates to:
  /// **'Trip'**
  String get tripKindTrip;

  /// No description provided for @tripKindRoutine.
  ///
  /// In en, this message translates to:
  /// **'Routine'**
  String get tripKindRoutine;

  /// No description provided for @tripKindTripBody.
  ///
  /// In en, this message translates to:
  /// **'A trip on the calendar — one day or many.'**
  String get tripKindTripBody;

  /// No description provided for @tripKindRoutineBody.
  ///
  /// In en, this message translates to:
  /// **'A reusable plan with no dates. Stamp a real trip out of it whenever you take it.'**
  String get tripKindRoutineBody;

  /// No description provided for @newRoutine.
  ///
  /// In en, this message translates to:
  /// **'New routine'**
  String get newRoutine;

  /// No description provided for @editRoutine.
  ///
  /// In en, this message translates to:
  /// **'Edit routine'**
  String get editRoutine;

  /// No description provided for @routinesTitle.
  ///
  /// In en, this message translates to:
  /// **'Routines'**
  String get routinesTitle;

  /// No description provided for @noRoutinesTitle.
  ///
  /// In en, this message translates to:
  /// **'No routines yet'**
  String get noRoutinesTitle;

  /// No description provided for @noRoutinesBody.
  ///
  /// In en, this message translates to:
  /// **'A routine is a plan you take again and again — the commute, the Saturday ride. Make one, then stamp a trip out of it whenever you travel it.'**
  String get noRoutinesBody;

  /// No description provided for @noRoutinesFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching routines'**
  String get noRoutinesFoundTitle;

  /// No description provided for @noRoutinesFoundBody.
  ///
  /// In en, this message translates to:
  /// **'No routines match “{query}”.'**
  String noRoutinesFoundBody(String query);

  /// No description provided for @searchRoutines.
  ///
  /// In en, this message translates to:
  /// **'Search routines'**
  String get searchRoutines;

  /// No description provided for @searchRoutinesHint.
  ///
  /// In en, this message translates to:
  /// **'Title, destination or notes'**
  String get searchRoutinesHint;

  /// No description provided for @filterRoutines.
  ///
  /// In en, this message translates to:
  /// **'Filter and sort'**
  String get filterRoutines;

  /// No description provided for @routineNoDates.
  ///
  /// In en, this message translates to:
  /// **'No dates'**
  String get routineNoDates;

  /// No description provided for @routineFromRoutine.
  ///
  /// In en, this message translates to:
  /// **'From routine…'**
  String get routineFromRoutine;

  /// No description provided for @routineCreateTrip.
  ///
  /// In en, this message translates to:
  /// **'Create trip'**
  String get routineCreateTrip;

  /// No description provided for @routineCreateTripFor.
  ///
  /// In en, this message translates to:
  /// **'Create trip for'**
  String get routineCreateTripFor;

  /// No description provided for @routineStartDate.
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get routineStartDate;

  /// No description provided for @routineLookUpConnections.
  ///
  /// In en, this message translates to:
  /// **'Look up current connections'**
  String get routineLookUpConnections;

  /// No description provided for @routineLookUpConnectionsBody.
  ///
  /// In en, this message translates to:
  /// **'Search for the journeys in this plan on the chosen dates, so their live times can be refreshed.'**
  String get routineLookUpConnectionsBody;

  /// No description provided for @routineCreated.
  ///
  /// In en, this message translates to:
  /// **'Trip created.'**
  String get routineCreated;

  /// No description provided for @routineCreatedOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get routineCreatedOpen;

  /// No description provided for @routineDuplicateReversed.
  ///
  /// In en, this message translates to:
  /// **'Duplicate reversed'**
  String get routineDuplicateReversed;

  /// No description provided for @duplicateTrip.
  ///
  /// In en, this message translates to:
  /// **'Duplicate trip…'**
  String get duplicateTrip;

  /// No description provided for @duplicateTripHeading.
  ///
  /// In en, this message translates to:
  /// **'Duplicate trip'**
  String get duplicateTripHeading;

  /// No description provided for @duplicateTripConfirm.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicateTripConfirm;

  /// No description provided for @moveEntriesTitle.
  ///
  /// In en, this message translates to:
  /// **'Move the entries too?'**
  String get moveEntriesTitle;

  /// No description provided for @moveEntriesLater.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Every entry moves one day later.} other{Every entry moves {days} days later.}}'**
  String moveEntriesLater(int days);

  /// No description provided for @moveEntriesEarlier.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Every entry moves one day earlier.} other{Every entry moves {days} days earlier.}}'**
  String moveEntriesEarlier(int days);

  /// No description provided for @moveEntriesClearsActualTimes.
  ///
  /// In en, this message translates to:
  /// **'The actual times recorded so far are removed.'**
  String get moveEntriesClearsActualTimes;

  /// No description provided for @moveEntriesConfirm.
  ///
  /// In en, this message translates to:
  /// **'Move entries'**
  String get moveEntriesConfirm;

  /// No description provided for @moveEntriesDatesOnly.
  ///
  /// In en, this message translates to:
  /// **'Dates only'**
  String get moveEntriesDatesOnly;

  /// No description provided for @routineReversedSuffix.
  ///
  /// In en, this message translates to:
  /// **'{title} (return)'**
  String routineReversedSuffix(String title);

  /// No description provided for @routineAlreadyRecordedTitle.
  ///
  /// In en, this message translates to:
  /// **'Already recorded'**
  String get routineAlreadyRecordedTitle;

  /// No description provided for @routineAlreadyRecordedBody.
  ///
  /// In en, this message translates to:
  /// **'“{title}” already has a trip starting on {date}. Create another?'**
  String routineAlreadyRecordedBody(String title, String date);

  /// No description provided for @routineCreateAnyway.
  ///
  /// In en, this message translates to:
  /// **'Create anyway'**
  String get routineCreateAnyway;

  /// No description provided for @routineNewDay.
  ///
  /// In en, this message translates to:
  /// **'Day {number} (new)'**
  String routineNewDay(int number);

  /// No description provided for @routineAddDay.
  ///
  /// In en, this message translates to:
  /// **'Add day'**
  String get routineAddDay;

  /// No description provided for @routineDayNumber.
  ///
  /// In en, this message translates to:
  /// **'Day {number}'**
  String routineDayNumber(int number);

  /// No description provided for @connectionsNotTaken.
  ///
  /// In en, this message translates to:
  /// **'A connection couldn\'t be taken over — the plan was kept.'**
  String get connectionsNotTaken;

  /// No description provided for @connectionsOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the routing service. The plan was copied as it stands.'**
  String get connectionsOffline;

  /// No description provided for @connectionsNoTimetable.
  ///
  /// In en, this message translates to:
  /// **'The routing service has no timetable for this date. The plan was copied as it stands.'**
  String get connectionsNoTimetable;

  /// No description provided for @connectionsServiceFailed.
  ///
  /// In en, this message translates to:
  /// **'The routing service answered with an error. The plan was copied as it stands.'**
  String get connectionsServiceFailed;

  /// No description provided for @connectionsUnknownPlaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Place not found'**
  String get connectionsUnknownPlaceTitle;

  /// No description provided for @connectionsUnknownPlaceBody.
  ///
  /// In en, this message translates to:
  /// **'The routing service doesn\'t know one of the places of {route}. The plan stays as it was copied.'**
  String connectionsUnknownPlaceBody(String route);

  /// No description provided for @connectionsKeepPlan.
  ///
  /// In en, this message translates to:
  /// **'Keep the plan'**
  String get connectionsKeepPlan;

  /// No description provided for @connectionsUseThis.
  ///
  /// In en, this message translates to:
  /// **'Use this'**
  String get connectionsUseThis;

  /// No description provided for @connectionsSearching.
  ///
  /// In en, this message translates to:
  /// **'Looking up connections…'**
  String get connectionsSearching;

  /// No description provided for @connectionsFindForLeg.
  ///
  /// In en, this message translates to:
  /// **'Find connection'**
  String get connectionsFindForLeg;

  /// No description provided for @connectionsNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'No connection found'**
  String get connectionsNotFoundTitle;

  /// No description provided for @connectionsNotFoundBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing was found for {route} on {when}. The plan stays as it was copied.'**
  String connectionsNotFoundBody(String route, String when);

  /// No description provided for @connectionsAdjustSearch.
  ///
  /// In en, this message translates to:
  /// **'Adjust search…'**
  String get connectionsAdjustSearch;

  /// No description provided for @filterRoutineLabel.
  ///
  /// In en, this message translates to:
  /// **'From routine'**
  String get filterRoutineLabel;

  /// No description provided for @filterRoutineAny.
  ///
  /// In en, this message translates to:
  /// **'Any routine'**
  String get filterRoutineAny;

  /// No description provided for @tagsLabel.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tagsLabel;

  /// No description provided for @tagsManage.
  ///
  /// In en, this message translates to:
  /// **'Manage tags'**
  String get tagsManage;

  /// No description provided for @tagsNone.
  ///
  /// In en, this message translates to:
  /// **'No tags yet'**
  String get tagsNone;

  /// No description provided for @tagsAddHint.
  ///
  /// In en, this message translates to:
  /// **'New tag'**
  String get tagsAddHint;

  /// No description provided for @tagsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add tag'**
  String get tagsAdd;

  /// No description provided for @tagsFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Tagged'**
  String get tagsFilterLabel;

  /// No description provided for @tagsAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get tagsAll;

  /// No description provided for @tagDeleteQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this tag?'**
  String get tagDeleteQuestion;

  /// No description provided for @tagDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'It will be removed from every trip carrying it. The trips themselves are untouched.'**
  String get tagDeleteBody;

  /// No description provided for @tagRename.
  ///
  /// In en, this message translates to:
  /// **'Rename tag'**
  String get tagRename;

  /// No description provided for @tagNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get tagNameLabel;

  /// No description provided for @tagDuplicate.
  ///
  /// In en, this message translates to:
  /// **'A tag with that name already exists.'**
  String get tagDuplicate;

  /// No description provided for @aboutSection.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutSection;

  /// No description provided for @aboutCiBuild.
  ///
  /// In en, this message translates to:
  /// **'CI test build'**
  String get aboutCiBuild;

  /// No description provided for @aboutCiBuildSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Runs beside the released app with a database of its own. Not for real trips.'**
  String get aboutCiBuildSubtitle;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get aboutVersion;

  /// No description provided for @aboutVersionCopied.
  ///
  /// In en, this message translates to:
  /// **'Version copied'**
  String get aboutVersionCopied;

  /// No description provided for @aboutSourceCode.
  ///
  /// In en, this message translates to:
  /// **'Source code'**
  String get aboutSourceCode;

  /// No description provided for @aboutReportIssue.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get aboutReportIssue;

  /// No description provided for @aboutWebsite.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get aboutWebsite;

  /// No description provided for @aboutImprint.
  ///
  /// In en, this message translates to:
  /// **'Imprint'**
  String get aboutImprint;

  /// No description provided for @aboutPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get aboutPrivacy;

  /// No description provided for @aboutContact.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get aboutContact;

  /// No description provided for @aboutLicenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get aboutLicenses;

  /// No description provided for @aboutLicensesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The libraries and fonts this app is built from'**
  String get aboutLicensesSubtitle;

  /// No description provided for @attachmentsLabel.
  ///
  /// In en, this message translates to:
  /// **'Attachments'**
  String get attachmentsLabel;

  /// No description provided for @attachmentsAddPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get attachmentsAddPhoto;

  /// No description provided for @attachmentsTakePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get attachmentsTakePhoto;

  /// No description provided for @attachmentsNoCamera.
  ///
  /// In en, this message translates to:
  /// **'No camera app could be opened on this device.'**
  String get attachmentsNoCamera;

  /// No description provided for @attachmentsAddFile.
  ///
  /// In en, this message translates to:
  /// **'Add file'**
  String get attachmentsAddFile;

  /// No description provided for @attachmentsAdding.
  ///
  /// In en, this message translates to:
  /// **'Reading the file…'**
  String get attachmentsAdding;

  /// No description provided for @attachmentsAddedOne.
  ///
  /// In en, this message translates to:
  /// **'Attached.'**
  String get attachmentsAddedOne;

  /// No description provided for @attachmentsAddedMany.
  ///
  /// In en, this message translates to:
  /// **'{count} files attached.'**
  String attachmentsAddedMany(int count);

  /// No description provided for @attachmentsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 attachment} other{{count} attachments}}'**
  String attachmentsCount(int count);

  /// No description provided for @attachmentTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That file is {size} — the limit is {limit}. The whole database is copied when a trip is exported, so a large file can make it impossible to move.'**
  String attachmentTooLarge(String size, String limit);

  /// No description provided for @attachmentUnreadableImage.
  ///
  /// In en, this message translates to:
  /// **'This picture format ({format}) can\'t be read here. Save it as JPEG or PNG first.'**
  String attachmentUnreadableImage(String format);

  /// Shown after adding photos whose EXIF coordinates the system removed before the app saw them. Android does this to apps without ACCESS_MEDIA_LOCATION, and it is worth saying because the alternative is a photo that attaches itself with no place and no reason given.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Android withheld where this photo was taken. You can set the position by hand.} other{Android withheld where these photos were taken. You can set the positions by hand.}}'**
  String attachmentLocationRedacted(int count);

  /// No description provided for @attachmentUnreadable.
  ///
  /// In en, this message translates to:
  /// **'That file could not be read.'**
  String get attachmentUnreadable;

  /// No description provided for @attachmentRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get attachmentRename;

  /// No description provided for @attachmentNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get attachmentNameLabel;

  /// No description provided for @attachmentOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get attachmentOpen;

  /// No description provided for @attachmentOpenNoApp.
  ///
  /// In en, this message translates to:
  /// **'Nothing on this device opened this file. You can still share it with an app that can.'**
  String get attachmentOpenNoApp;

  /// No description provided for @attachmentMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get attachmentMore;

  /// No description provided for @attachmentShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get attachmentShare;

  /// No description provided for @attachmentDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get attachmentDelete;

  /// No description provided for @attachmentDeleteQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this attachment?'**
  String get attachmentDeleteQuestion;

  /// No description provided for @attachmentDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'The file is stored in this database and nowhere else. Deleting it here removes it for good.'**
  String get attachmentDeleteBody;

  /// No description provided for @attachmentPositionExif.
  ///
  /// In en, this message translates to:
  /// **'Position taken from the photo'**
  String get attachmentPositionExif;

  /// No description provided for @attachmentPositionPicked.
  ///
  /// In en, this message translates to:
  /// **'Position chosen on the map'**
  String get attachmentPositionPicked;

  /// No description provided for @attachmentPositionDevice.
  ///
  /// In en, this message translates to:
  /// **'Your position when the photo was taken'**
  String get attachmentPositionDevice;

  /// No description provided for @attachmentPositionNotFound.
  ///
  /// In en, this message translates to:
  /// **'Your position could not be determined accurately enough for this photo. You can set it by hand.'**
  String get attachmentPositionNotFound;

  /// No description provided for @attachmentPositionNone.
  ///
  /// In en, this message translates to:
  /// **'No position'**
  String get attachmentPositionNone;

  /// No description provided for @attachmentPositionSet.
  ///
  /// In en, this message translates to:
  /// **'Place on map'**
  String get attachmentPositionSet;

  /// No description provided for @attachmentPositionClear.
  ///
  /// In en, this message translates to:
  /// **'Remove position'**
  String get attachmentPositionClear;

  /// No description provided for @photosSection.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get photosSection;

  /// No description provided for @photoLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'Read where a photo was taken'**
  String get photoLocationTitle;

  /// Subtitle of the ACCESS_MEDIA_LOCATION switch in settings. The second half is not belt and braces: a granted permission cannot be handed back from inside an app, so with the switch off the position still arrives and the app drops it.
  ///
  /// In en, this message translates to:
  /// **'Android hides where a photo was taken unless you allow it. Turning this on asks for that permission; with it off, a photo you choose is attached without its place even where Android would hand it over. A photo taken with “Take photo” gets its place from your location instead.'**
  String get photoLocationSubtitle;

  /// Shown when the switch is turned off while the Android permission is still granted — an app cannot revoke its own, so the system screen is the only way, and it is offered beside this.
  ///
  /// In en, this message translates to:
  /// **'Photos will be attached without their place. Android keeps the permission until you revoke it in the system settings.'**
  String get photoLocationStillGranted;

  /// No description provided for @photoLocationDenied.
  ///
  /// In en, this message translates to:
  /// **'Android did not allow it. Photos are attached with no place, and you can set the position by hand.'**
  String get photoLocationDenied;

  /// No description provided for @photoLocationBlocked.
  ///
  /// In en, this message translates to:
  /// **'Android will not ask again. It can still be allowed on this app\'s page in the system settings.'**
  String get photoLocationBlocked;

  /// No description provided for @photoLocationOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get photoLocationOpenSettings;

  /// No description provided for @attachmentPhotoOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'That file could not be opened.'**
  String get attachmentPhotoOpenFailed;

  /// No description provided for @pdfSectionPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get pdfSectionPhotos;

  /// No description provided for @pdfPhotos.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String pdfPhotos(int count);

  /// No description provided for @pdfPhotoUnnamed.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get pdfPhotoUnnamed;

  /// No description provided for @attachmentSaved.
  ///
  /// In en, this message translates to:
  /// **'File saved.'**
  String get attachmentSaved;

  /// No description provided for @attachmentsTripTitle.
  ///
  /// In en, this message translates to:
  /// **'Trip documents'**
  String get attachmentsTripTitle;

  /// No description provided for @attachmentsTripAdd.
  ///
  /// In en, this message translates to:
  /// **'Add trip document'**
  String get attachmentsTripAdd;

  /// No description provided for @galleryTitle.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get galleryTitle;

  /// No description provided for @galleryPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous photo'**
  String get galleryPrevious;

  /// No description provided for @galleryNext.
  ///
  /// In en, this message translates to:
  /// **'Next photo'**
  String get galleryNext;

  /// No description provided for @coverSet.
  ///
  /// In en, this message translates to:
  /// **'Use as trip cover'**
  String get coverSet;

  /// No description provided for @coverRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove as trip cover'**
  String get coverRemove;

  /// No description provided for @photosCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String photosCount(int count);

  /// No description provided for @documentsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 document} other{{count} documents}}'**
  String documentsCount(int count);

  /// No description provided for @documentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get documentsTitle;

  /// No description provided for @photosTitle.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get photosTitle;

  /// No description provided for @routePlanTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan route'**
  String get routePlanTitle;

  /// No description provided for @routePlanHintStart.
  ///
  /// In en, this message translates to:
  /// **'Tap the map to set the start.'**
  String get routePlanHintStart;

  /// No description provided for @routePlanHintNext.
  ///
  /// In en, this message translates to:
  /// **'Tap the map to set the next point.'**
  String get routePlanHintNext;

  /// Asks for an end of an entry being given its route, by the name the entry has for it.
  ///
  /// In en, this message translates to:
  /// **'Tap the map where {name} is.'**
  String routePlanHintEnd(String name);

  /// No description provided for @routePlanStraightHint.
  ///
  /// In en, this message translates to:
  /// **'Drawn as a straight line between your points.'**
  String get routePlanStraightHint;

  /// No description provided for @routePlanRouting.
  ///
  /// In en, this message translates to:
  /// **'Finding the route…'**
  String get routePlanRouting;

  /// After a route's duration, when it leaves out a ferry whose crossing time is not known: 1 h 35 min + ferry
  ///
  /// In en, this message translates to:
  /// **'+ ferry'**
  String get routePlanPlusFerry;

  /// No description provided for @routePlanStartTime.
  ///
  /// In en, this message translates to:
  /// **'Start time'**
  String get routePlanStartTime;

  /// No description provided for @routePlanStartsAt.
  ///
  /// In en, this message translates to:
  /// **'Start {time}'**
  String routePlanStartsAt(String time);

  /// No description provided for @routeProfileFoot.
  ///
  /// In en, this message translates to:
  /// **'On foot'**
  String get routeProfileFoot;

  /// No description provided for @routeProfileBike.
  ///
  /// In en, this message translates to:
  /// **'Bike'**
  String get routeProfileBike;

  /// No description provided for @routeProfileRoadBike.
  ///
  /// In en, this message translates to:
  /// **'Road bike'**
  String get routeProfileRoadBike;

  /// No description provided for @routeProfileGravelBike.
  ///
  /// In en, this message translates to:
  /// **'Gravel bike'**
  String get routeProfileGravelBike;

  /// No description provided for @routeProfileMountainBike.
  ///
  /// In en, this message translates to:
  /// **'Mountain bike'**
  String get routeProfileMountainBike;

  /// No description provided for @routeProfileCar.
  ///
  /// In en, this message translates to:
  /// **'Car'**
  String get routeProfileCar;

  /// No description provided for @routeModeSki.
  ///
  /// In en, this message translates to:
  /// **'Ski'**
  String get routeModeSki;

  /// No description provided for @routeModeStraight.
  ///
  /// In en, this message translates to:
  /// **'Straight line'**
  String get routeModeStraight;

  /// No description provided for @routePlanLoadingPistes.
  ///
  /// In en, this message translates to:
  /// **'Loading pistes and lifts…'**
  String get routePlanLoadingPistes;

  /// No description provided for @routePace.
  ///
  /// In en, this message translates to:
  /// **'Pace:'**
  String get routePace;

  /// No description provided for @routePaceLeisurely.
  ///
  /// In en, this message translates to:
  /// **'leisurely'**
  String get routePaceLeisurely;

  /// No description provided for @routePaceEasy.
  ///
  /// In en, this message translates to:
  /// **'easy'**
  String get routePaceEasy;

  /// No description provided for @routePaceAverage.
  ///
  /// In en, this message translates to:
  /// **'average'**
  String get routePaceAverage;

  /// No description provided for @routePaceBrisk.
  ///
  /// In en, this message translates to:
  /// **'brisk'**
  String get routePaceBrisk;

  /// No description provided for @routePaceFast.
  ///
  /// In en, this message translates to:
  /// **'fast'**
  String get routePaceFast;

  /// What a pace means on foot: the walking speed on the flat and the meters climbed an hour.
  ///
  /// In en, this message translates to:
  /// **'{speed} km/h, {ascent} m up an hour'**
  String routePaceFoot(String speed, int ascent);

  /// No description provided for @routePaceSki.
  ///
  /// In en, this message translates to:
  /// **'descents at {speed} km/h'**
  String routePaceSki(String speed);

  /// What a pace means on a bike: the share of the speed the router estimates.
  ///
  /// In en, this message translates to:
  /// **'{percent} % of the estimated speed'**
  String routePaceShare(int percent);

  /// No description provided for @routeProfileRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get routeProfileRun;

  /// No description provided for @routePaceKmh.
  ///
  /// In en, this message translates to:
  /// **'{speed} km/h'**
  String routePaceKmh(String speed);

  /// A running pace, minutes and seconds a kilometer, e.g. 5:30 min/km.
  ///
  /// In en, this message translates to:
  /// **'{pace} min/km'**
  String routePaceMinPerKm(String pace);

  /// No description provided for @routePacePercent.
  ///
  /// In en, this message translates to:
  /// **'{percent} %'**
  String routePacePercent(int percent);

  /// No description provided for @routePaceOwn.
  ///
  /// In en, this message translates to:
  /// **'Own pace…'**
  String get routePaceOwn;

  /// No description provided for @routePaceOwnFoot.
  ///
  /// In en, this message translates to:
  /// **'Walking speed on the flat'**
  String get routePaceOwnFoot;

  /// No description provided for @routePaceOwnRun.
  ///
  /// In en, this message translates to:
  /// **'Pace on the flat'**
  String get routePaceOwnRun;

  /// No description provided for @routePaceOwnSki.
  ///
  /// In en, this message translates to:
  /// **'Speed on descents'**
  String get routePaceOwnSki;

  /// No description provided for @routePaceOwnShare.
  ///
  /// In en, this message translates to:
  /// **'Share of the estimated speed'**
  String get routePaceOwnShare;

  /// No description provided for @routePaceOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Choose a pace between {low} and {high}.'**
  String routePaceOutOfRange(String low, String high);

  /// No description provided for @routeSkiDifficulty.
  ///
  /// In en, this message translates to:
  /// **'Pistes:'**
  String get routeSkiDifficulty;

  /// No description provided for @routeSkiUpToEasy.
  ///
  /// In en, this message translates to:
  /// **'easy only'**
  String get routeSkiUpToEasy;

  /// No description provided for @routeSkiUpToIntermediate.
  ///
  /// In en, this message translates to:
  /// **'up to intermediate'**
  String get routeSkiUpToIntermediate;

  /// No description provided for @routeSkiUpToAdvanced.
  ///
  /// In en, this message translates to:
  /// **'up to difficult'**
  String get routeSkiUpToAdvanced;

  /// No description provided for @routeSkiAllPistes.
  ///
  /// In en, this message translates to:
  /// **'all'**
  String get routeSkiAllPistes;

  /// No description provided for @routeSkiWithFreeride.
  ///
  /// In en, this message translates to:
  /// **'all, and freeride routes'**
  String get routeSkiWithFreeride;

  /// No description provided for @routeSkiReload.
  ///
  /// In en, this message translates to:
  /// **'Reload pistes and lifts'**
  String get routeSkiReload;

  /// No description provided for @routePisteGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get routePisteGreen;

  /// A piste's color as the trail map shows it, written into a descent's notes alone or after the piste's name ("Kandahar: Red").
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get routePisteBlue;

  /// No description provided for @routePisteRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get routePisteRed;

  /// No description provided for @routePisteBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get routePisteBlack;

  /// No description provided for @routePisteYellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get routePisteYellow;

  /// No description provided for @routePisteExtreme.
  ///
  /// In en, this message translates to:
  /// **'Extreme'**
  String get routePisteExtreme;

  /// No description provided for @routeFailureUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the routing service.'**
  String get routeFailureUnreachable;

  /// No description provided for @routeFailureNoRoute.
  ///
  /// In en, this message translates to:
  /// **'No route found between these points.'**
  String get routeFailureNoRoute;

  /// No description provided for @routeFailureGaveUp.
  ///
  /// In en, this message translates to:
  /// **'The routing service gave up because the search took too long. Add a waypoint in between or try again later.'**
  String get routeFailureGaveUp;

  /// No description provided for @routeFailureFailed.
  ///
  /// In en, this message translates to:
  /// **'The routing service answered with an error.'**
  String get routeFailureFailed;

  /// No description provided for @routeFailureBusy.
  ///
  /// In en, this message translates to:
  /// **'The service is busy. Try again in a few minutes.'**
  String get routeFailureBusy;

  /// No description provided for @routeFailureTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This ski section spans too large an area. Name a waypoint along it to split it.'**
  String get routeFailureTooLarge;

  /// No description provided for @routeWaypointTitle.
  ///
  /// In en, this message translates to:
  /// **'Waypoint'**
  String get routeWaypointTitle;

  /// No description provided for @routeWaypointName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get routeWaypointName;

  /// No description provided for @routeWaypointAsPlace.
  ///
  /// In en, this message translates to:
  /// **'Add to the plan as a place'**
  String get routeWaypointAsPlace;

  /// No description provided for @routeWaypointStay.
  ///
  /// In en, this message translates to:
  /// **'Stay'**
  String get routeWaypointStay;

  /// No description provided for @routeWaypointStayHours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get routeWaypointStayHours;

  /// No description provided for @routeWaypointStayMinutes.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get routeWaypointStayMinutes;

  /// In the planner's list of points, after how a point is reached: how long the route stays there, e.g. "45 min stay".
  ///
  /// In en, this message translates to:
  /// **'{duration} stay'**
  String routePointStay(String duration);

  /// No description provided for @routeWaypointRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove point'**
  String get routeWaypointRemove;

  /// No description provided for @routeWaypointMove.
  ///
  /// In en, this message translates to:
  /// **'Move point'**
  String get routeWaypointMove;

  /// No description provided for @routePlanMoveHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the map where the point should go.'**
  String get routePlanMoveHint;

  /// No description provided for @routeSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Section'**
  String get routeSectionTitle;

  /// No description provided for @routeSectionAddPoint.
  ///
  /// In en, this message translates to:
  /// **'Add a point here'**
  String get routeSectionAddPoint;

  /// No description provided for @routePlanPoints.
  ///
  /// In en, this message translates to:
  /// **'Points'**
  String get routePlanPoints;

  /// No description provided for @routePlanPointsHint.
  ///
  /// In en, this message translates to:
  /// **'Drag a point to change the order.'**
  String get routePlanPointsHint;

  /// No description provided for @routePointStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get routePointStart;

  /// No description provided for @routeEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit route'**
  String get routeEdit;

  /// No description provided for @elevationProfile.
  ///
  /// In en, this message translates to:
  /// **'Elevation profile'**
  String get elevationProfile;

  /// No description provided for @routeEditUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This route can\'t be opened in the planner. It may have been planned with a newer version of the app.'**
  String get routeEditUnavailable;

  /// No description provided for @routeEditWhich.
  ///
  /// In en, this message translates to:
  /// **'This group holds more than one route. Pick the one to edit.'**
  String get routeEditWhich;

  /// No description provided for @trackSourceDrawn.
  ///
  /// In en, this message translates to:
  /// **'Drawn by hand'**
  String get trackSourceDrawn;

  /// No description provided for @attributionBrouter.
  ///
  /// In en, this message translates to:
  /// **'Routes by BRouter'**
  String get attributionBrouter;

  /// No description provided for @attributionOverpass.
  ///
  /// In en, this message translates to:
  /// **'Pistes and lifts via the Overpass API'**
  String get attributionOverpass;

  /// Credit for the terrain data ski runs take their heights from; links to the list of its sources.
  ///
  /// In en, this message translates to:
  /// **'Heights from Mapterhorn'**
  String get attributionMapterhorn;

  /// Link to OpenStreetMap's page for reporting a wrong piste, lift or anything else in the map data.
  ///
  /// In en, this message translates to:
  /// **'Report a map error'**
  String get attributionFixTheMap;

  /// Heading of the settings section for the maps.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get mapSection;

  /// Settings row for a map tile server the user sets; once set, it appears as one more map style.
  ///
  /// In en, this message translates to:
  /// **'Own tile server'**
  String get tileServer;

  /// No description provided for @tileServerNone.
  ///
  /// In en, this message translates to:
  /// **'None. A server set here becomes one more map style.'**
  String get tileServerNone;

  /// Hint in the address field for the user's own tile server.
  ///
  /// In en, this message translates to:
  /// **'A tile address, e.g. {example}'**
  String tileServerHint(String example);

  /// No description provided for @tileServerInvalid.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t a tile address. It starts with https:// or http:// and names the tile like {example}.'**
  String tileServerInvalid(String example);

  /// No description provided for @tileServerRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove the tile server'**
  String get tileServerRemove;

  /// No description provided for @connectionSearchSection.
  ///
  /// In en, this message translates to:
  /// **'Connection search'**
  String get connectionSearchSection;

  /// No description provided for @transitServer.
  ///
  /// In en, this message translates to:
  /// **'Connection server'**
  String get transitServer;

  /// No description provided for @transitServerHint.
  ///
  /// In en, this message translates to:
  /// **'A MOTIS server, e.g. https://motis.example.org'**
  String get transitServerHint;

  /// No description provided for @serverOffLimits.
  ///
  /// In en, this message translates to:
  /// **'Its operator doesn\'t allow apps to use that server.'**
  String get serverOffLimits;

  /// No description provided for @routePlannerSection.
  ///
  /// In en, this message translates to:
  /// **'Route planner'**
  String get routePlannerSection;

  /// No description provided for @routingServer.
  ///
  /// In en, this message translates to:
  /// **'Routing server'**
  String get routingServer;

  /// No description provided for @routingServerAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get routingServerAddress;

  /// No description provided for @routingServerHint.
  ///
  /// In en, this message translates to:
  /// **'A BRouter server, e.g. https://brouter.example.org/brouter'**
  String get routingServerHint;

  /// No description provided for @routingServerDefault.
  ///
  /// In en, this message translates to:
  /// **'{url} (default)'**
  String routingServerDefault(String url);

  /// No description provided for @routingServerInvalid.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t the address of a server. It starts with https:// or http://.'**
  String get routingServerInvalid;

  /// No description provided for @routingServerReset.
  ///
  /// In en, this message translates to:
  /// **'Use the default server'**
  String get routingServerReset;

  /// No description provided for @overpassServer.
  ///
  /// In en, this message translates to:
  /// **'Piste and lift data'**
  String get overpassServer;

  /// No description provided for @overpassServerHint.
  ///
  /// In en, this message translates to:
  /// **'An Overpass API server, e.g. https://overpass.example.org/api/interpreter'**
  String get overpassServerHint;

  /// No description provided for @terrainServer.
  ///
  /// In en, this message translates to:
  /// **'Height data'**
  String get terrainServer;

  /// No description provided for @terrainServerHint.
  ///
  /// In en, this message translates to:
  /// **'A server with terrain tiles laid out like Mapterhorn\'s, e.g. https://tiles.example.org'**
  String get terrainServerHint;

  /// No description provided for @routePlanUseMyLocation.
  ///
  /// In en, this message translates to:
  /// **'Next point at my position'**
  String get routePlanUseMyLocation;

  /// No description provided for @modeGondola.
  ///
  /// In en, this message translates to:
  /// **'Gondola / cable car'**
  String get modeGondola;

  /// No description provided for @modeChairLift.
  ///
  /// In en, this message translates to:
  /// **'Chairlift'**
  String get modeChairLift;

  /// No description provided for @modeDragLift.
  ///
  /// In en, this message translates to:
  /// **'Drag lift'**
  String get modeDragLift;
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
      <String>['de', 'en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
