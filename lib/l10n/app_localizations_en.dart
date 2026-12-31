// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Pappus Travel Planner';

  @override
  String get tripsTitle => 'My Trips';

  @override
  String get newTrip => 'New trip';

  @override
  String get noTripsTitle => 'No trips yet';

  @override
  String get noTripsBody => 'Tap “New trip” to plan your first adventure.';

  @override
  String get searchTrips => 'Search trips';

  @override
  String get searchTripsHint => 'Title, destination or notes';

  @override
  String get filterTrips => 'Filter and sort';

  @override
  String get filterTitle => 'Filter';

  @override
  String get filterAndSort => 'Filter & sort';

  @override
  String get clearFilters => 'Clear';

  @override
  String tripsMatching(int shown, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$shown of $total trips',
      one: '$shown of 1 trip',
    );
    return '$_temp0';
  }

  @override
  String routinesMatching(int shown, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$shown of $total routines',
      one: '$shown of 1 routine',
    );
    return '$_temp0';
  }

  @override
  String get statusLabel => 'Status';

  @override
  String get tripStatusUpcoming => 'Upcoming';

  @override
  String get tripStatusOngoing => 'Ongoing';

  @override
  String get tripStatusPast => 'Past';

  @override
  String get tripStatusUndated => 'No dates';

  @override
  String get sortLabel => 'Sort';

  @override
  String get sortDateAsc => 'Date (soonest)';

  @override
  String get sortDateDesc => 'Date (latest)';

  @override
  String get sortNameAsc => 'Name (A–Z)';

  @override
  String get sortCreatedDesc => 'Recently added';

  @override
  String get sortExpenseDesc => 'Expenses (highest)';

  @override
  String get sortExpenseAsc => 'Expenses (lowest)';

  @override
  String get anyDate => 'Any';

  @override
  String get noTripsFoundTitle => 'No matching trips';

  @override
  String noTripsFoundBody(String query) {
    return 'No trips match “$query”.';
  }

  @override
  String genericError(String error) {
    return 'Something went wrong:\n$error';
  }

  @override
  String days(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String entries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries',
      one: '1 entry',
    );
    return '$_temp0';
  }

  @override
  String get datesNotSet => 'Dates not set';

  @override
  String until(String date) {
    return 'Until $date';
  }

  @override
  String get editTrip => 'Edit trip';

  @override
  String get shareTrip => 'Share trip';

  @override
  String get shareTripSaved => 'Trip file saved.';

  @override
  String get shareTripFailed => 'Could not share this trip.';

  @override
  String get exportPdf => 'Export as PDF';

  @override
  String get exportPdfFailed => 'Could not export this trip as PDF.';

  @override
  String get exportGpx => 'Export lines (GPX)…';

  @override
  String get exportGpxEmpty => 'This trip has no lines to export';

  @override
  String get exportGpxFailed => 'Could not export the lines';

  @override
  String get exportIcs => 'Export to calendar';

  @override
  String get exportIcsFailed => 'Could not export this trip to a calendar.';

  @override
  String get exportAction => 'Export';

  @override
  String get pdfSectionsTitle => 'What goes into the PDF';

  @override
  String get pdfSectionsSubtitle =>
      'The trip\'s name, dates and participants are always included.';

  @override
  String get pdfSectionEmpty => 'Nothing recorded';

  @override
  String get pdfInclSettlements => 'Settlements included';

  @override
  String pdfLists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lists',
      one: '1 list',
    );
    return '$_temp0';
  }

  @override
  String pdfItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String pdfOtherOptions(String options) {
    return 'Other options: $options';
  }

  @override
  String pdfExportedOn(String date) {
    return 'Exported $date';
  }

  @override
  String get importTrip => 'Import trip';

  @override
  String get importTripSuccess => 'Trip imported.';

  @override
  String get importTripInvalid => 'This file isn\'t a valid shared trip.';

  @override
  String get importTripTooNew =>
      'This trip was shared from a newer version of the app. Please update to import it.';

  @override
  String get importTripFailed => 'Could not import this trip.';

  @override
  String get mergeTripTitle => 'Merge trips';

  @override
  String mergeTripMessage(String title) {
    return '“$title” is already here. Merging brings the changes from the file into it.';
  }

  @override
  String mergeConflictsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count details were changed on both sides',
      one: '1 detail was changed on both sides',
    );
    return '$_temp0';
  }

  @override
  String get mergeKeepMine => 'My version';

  @override
  String get mergeKeepTheirs => 'The version from the file';

  @override
  String get mergeKeepAllMine => 'All mine';

  @override
  String get mergeKeepAllTheirs => 'All from the file';

  @override
  String get mergeChangesTitle => 'Changes from the file';

  @override
  String get mergeRefuseHint =>
      'What you leave out is also undone for the others once you send them the trip.';

  @override
  String get mergeTakeAll => 'Take all';

  @override
  String get mergeTakeNone => 'Take none';

  @override
  String get mergeKeptTitle => 'Kept although deleted';

  @override
  String get mergeKeptDeletedHere => 'Deleted here, but changed in the file';

  @override
  String get mergeKeptDeletedThere => 'Deleted in the file, but changed here';

  @override
  String get mergeAdded => 'New';

  @override
  String get mergeDeleted => 'Will be deleted';

  @override
  String get mergeEmpty => 'Empty';

  @override
  String get mergeYes => 'Yes';

  @override
  String get mergeNo => 'No';

  @override
  String get mergeTypeEntry => 'Entry';

  @override
  String get mergeTypeGroup => 'Group';

  @override
  String get mergeTypeOption => 'Option';

  @override
  String get mergeTypeCost => 'Expense';

  @override
  String get mergeTypeAttachment => 'Attachment';

  @override
  String get mergeTypeChecklistItem => 'Checklist item';

  @override
  String get mergeTypeTrack => 'Line on the map';

  @override
  String get mergeTypeParticipant => 'Participant';

  @override
  String get mergeFieldName => 'Name';

  @override
  String get mergeFieldColor => 'Color';

  @override
  String get mergeFieldCover => 'Cover photo';

  @override
  String get mergeFieldTimes => 'Times';

  @override
  String get mergeFieldRoute => 'Route';

  @override
  String get mergeFieldDisplay => 'Display on the map';

  @override
  String get mergeFieldSplit => 'Split';

  @override
  String get mergeFieldPosition => 'Position';

  @override
  String get mergeFieldAssignment => 'Belongs to';

  @override
  String get mergeFieldDone => 'Ticked off';

  @override
  String get mergeTripAsCopy => 'Import as a copy';

  @override
  String get mergeTripAction => 'Merge';

  @override
  String get mergeTripSuccess => 'Trip merged.';

  @override
  String get mergeTripUnchanged =>
      'All changes in this file have already been taken into account.';

  @override
  String get undo => 'Undo';

  @override
  String mergeFolderMessage(String title) {
    return 'Others have changed “$title”.';
  }

  @override
  String get mergeFolderRefuseHint =>
      'What you leave out is also undone for the others.';

  @override
  String get sharedFolder => 'Shared folder';

  @override
  String get sharedFolderIntro =>
      'Keep this trip up to date with others through a folder you all have access to, for example with Syncthing. The others open the trip from that folder.';

  @override
  String get sharedFolderPrivacy =>
      'The files in it are not encrypted. Anyone with access to the folder can read the whole trip, including photos and expenses.';

  @override
  String get sharedFolderPick => 'Choose folder…';

  @override
  String get sharedFolderCheck => 'Check now';

  @override
  String get sharedFolderStop => 'Disconnect';

  @override
  String get sharedFolderStopNote =>
      'If you disconnect, the files in the folder stay there.';

  @override
  String get sharedFolderUnavailable => 'The shared folder cannot be reached.';

  @override
  String get sharedFolderTooNew =>
      'A file in the shared folder needs a newer version of the app.';

  @override
  String get sharedFolderFailed =>
      'The shared folder could not be read or written.';

  @override
  String get sharedFolderChanges => 'There are changes from others.';

  @override
  String get sharedFolderReview => 'View';

  @override
  String get sharedFolderOpen => 'Open trip from folder';

  @override
  String get sharedFolderEmpty => 'There is no trip in this folder yet.';

  @override
  String get sharedFolderChoose => 'Which trip?';

  @override
  String get sharedFolderHere => 'Already here';

  @override
  String sharedFolderChecked(String time) {
    return 'Last checked: $time';
  }

  @override
  String get undoMerge => 'Undo merge';

  @override
  String get undoMergeQuestion => 'Undo the merge?';

  @override
  String get undoMergeBody =>
      'You have edited the trip since then. Those changes will be lost too.';

  @override
  String get undoMergeDone => 'Merge undone.';

  @override
  String get undoMergeFailed => 'Could not undo the merge.';

  @override
  String get fieldTitle => 'Title';

  @override
  String get titleHint => 'e.g. Summer in Italy';

  @override
  String get titleValidator => 'Enter a title';

  @override
  String get fieldDestination => 'Destination';

  @override
  String get destinationHint => 'e.g. Rome, Florence';

  @override
  String get fieldDates => 'Dates';

  @override
  String get fieldNotes => 'Notes';

  @override
  String get accentColour => 'Accent color';

  @override
  String get customColour => 'Custom color';

  @override
  String get pickColour => 'Pick a color';

  @override
  String get hexColour => 'Hex';

  @override
  String get invalidHexColour => 'Enter a valid hex color, e.g. 1565C0';

  @override
  String get createTrip => 'Create trip';

  @override
  String get saveChanges => 'Save changes';

  @override
  String get itineraryTitle => 'Itinerary';

  @override
  String get deleteTrip => 'Delete trip';

  @override
  String get deleteTripQuestion => 'Delete trip?';

  @override
  String get deleteTripBody =>
      'This will permanently remove the trip and its whole itinerary.';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get nothingPlanned => 'Nothing planned yet.';

  @override
  String get now => 'Now';

  @override
  String get today => 'Today';

  @override
  String get addPlace => 'Add place';

  @override
  String addArrival(String place) {
    return 'Add $place';
  }

  @override
  String get addTransport => 'Add transport';

  @override
  String get hideEntries => 'Hide entries';

  @override
  String get showEntries => 'Show entries';

  @override
  String get editPlace => 'Edit place';

  @override
  String get editTransport => 'Edit transport';

  @override
  String get fieldMode => 'Mode';

  @override
  String get fieldFrom => 'From';

  @override
  String get fieldTo => 'To';

  @override
  String get fieldPlace => 'Place';

  @override
  String get placeHint => 'e.g. Colosseum';

  @override
  String get transportLabelOptional => 'Label (optional)';

  @override
  String get noteTitleOptional => 'Note title (optional)';

  @override
  String get fieldDay => 'Day';

  @override
  String get timeDeparts => 'Departs';

  @override
  String get timeArrives => 'Arrives';

  @override
  String get timeStart => 'Start';

  @override
  String get timeEnd => 'End';

  @override
  String get setTime => 'Set time';

  @override
  String get plannedTimes => 'Planned';

  @override
  String get actualTimes => 'Actual';

  @override
  String get actualTimesHint =>
      'What really happened. The timeline shows how late or early it ran.';

  @override
  String get endDayArrives => 'Arrives';

  @override
  String get endDayEnds => 'Ends';

  @override
  String get endDaySame => 'Same day';

  @override
  String get endDayBefore => 'Previous day';

  @override
  String endDayLater(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days later',
      one: 'Next day',
    );
    return '$_temp0';
  }

  @override
  String get endDayEarlier => 'One day earlier';

  @override
  String get endDayLaterButton => 'One day later';

  @override
  String get timeZones => 'Time zones';

  @override
  String get timeZoneFrom => 'Time zone at departure';

  @override
  String get timeZoneTo => 'Time zone at the destination';

  @override
  String get timeZoneHint => 'Different time zone at the destination?';

  @override
  String get timeZoneSearch => 'City or country';

  @override
  String get timeZoneNoMatch => 'No matches. Try the country or a larger city.';

  @override
  String get timeZonesUsed => 'Already used';

  @override
  String get timeZonesApply => 'Apply';

  @override
  String get timeZonesRemove => 'Remove time zones';

  @override
  String get endBeforeStart =>
      'The end is before the start. Is it on a later day?';

  @override
  String continuationArrives(String time) {
    return 'Arrives $time';
  }

  @override
  String continuationUntil(String time) {
    return 'Until $time';
  }

  @override
  String get continuationEnds => 'Ends this day';

  @override
  String get continuationAllDay => 'Continues all day';

  @override
  String get continuationStarted => 'Continued from an earlier day';

  @override
  String get notesOptional => 'Notes (optional)';

  @override
  String get noteFormatBold => 'Bold';

  @override
  String get noteFormatItalic => 'Italic';

  @override
  String get noteFormatStruck => 'Strikethrough';

  @override
  String get noteFormatHeading => 'Heading';

  @override
  String get noteFormatBullets => 'List';

  @override
  String get noteFormatNumbers => 'Numbered list';

  @override
  String get noteFormatLink => 'Link';

  @override
  String get noteFormatAddress => 'Web or e-mail address';

  @override
  String get noteFormatHelp => 'Formatting notes';

  @override
  String get noteFormatIntro =>
      'Notes are formatted with Markdown. The buttons below the field set the signs for you, and the formatting shows once the note is saved.';

  @override
  String get save => 'Save';

  @override
  String get add => 'Add';

  @override
  String get search => 'Search';

  @override
  String get searchNoMatches => 'No matches';

  @override
  String searchAdd(String query) {
    return 'Add “$query”';
  }

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System default';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageGerman => 'German';

  @override
  String get languageChinese => 'Chinese';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System default';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get databaseSection => 'Database';

  @override
  String get currentDatabase => 'Current database';

  @override
  String get dbOpen => 'Open database…';

  @override
  String get dbOpenSubtitle => 'Point the app at an existing .sqlite file';

  @override
  String get dbNew => 'New database…';

  @override
  String get dbNewSubtitle => 'Create an empty database at a chosen location';

  @override
  String get dbNewEmpty => 'New empty database';

  @override
  String get dbNewEmptySubtitle => 'Start over with no trips';

  @override
  String get dbNewEmptyConfirmTitle => 'Start a new database?';

  @override
  String get dbNewEmptyConfirmBody =>
      'This deletes all current trips and starts from an empty database. It can\'t be undone — export a copy first if you want to keep the data.';

  @override
  String get dbNewEmptyAction => 'Start new';

  @override
  String get dbNewEmptyDone => 'Started a new empty database';

  @override
  String get dbImport => 'Import database…';

  @override
  String get dbImportSubtitle => 'Replace the current data with a .sqlite file';

  @override
  String get dbExport => 'Export database…';

  @override
  String get dbExportSubtitle => 'Save a copy of the current database';

  @override
  String get dbReset => 'Reset to default';

  @override
  String get dbResetSubtitle => 'Use the app\'s default database location';

  @override
  String get dbImportConfirmTitle => 'Import database?';

  @override
  String get dbImportConfirmBody =>
      'This replaces all current trips with the contents of the selected file. It can\'t be undone.';

  @override
  String get dbImportAction => 'Import';

  @override
  String get dbOpened => 'Database opened';

  @override
  String get dbCreated => 'New database created';

  @override
  String get dbImported => 'Database imported';

  @override
  String get dbExported => 'Database exported';

  @override
  String get dbResetDone => 'Switched to the default database';

  @override
  String dbError(String error) {
    return 'Couldn\'t complete the operation: $error';
  }

  @override
  String get modeWalk => 'Walk';

  @override
  String get modeBike => 'Bike';

  @override
  String get modeCar => 'Car';

  @override
  String get modeTaxi => 'Taxi';

  @override
  String get modeBus => 'Bus';

  @override
  String get modeTrain => 'Train';

  @override
  String get modeTram => 'Tram';

  @override
  String get modeSubway => 'Subway';

  @override
  String get modeFerry => 'Ferry';

  @override
  String get modeFlight => 'Flight';

  @override
  String get modeOther => 'Other';

  @override
  String get modeSki => 'Ski';

  @override
  String get widgetNoTripsTitle => 'No trips yet';

  @override
  String get widgetNoTripsBody => 'Tap to plan your next adventure';

  @override
  String widgetInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count days',
      one: 'in 1 day',
    );
    return '$_temp0';
  }

  @override
  String get widgetTomorrow => 'Starts tomorrow';

  @override
  String get widgetEndedYesterday => 'Ended yesterday';

  @override
  String widgetEndedDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ended $count days ago',
      one: 'Ended 1 day ago',
    );
    return '$_temp0';
  }

  @override
  String widgetDayXofY(int current, int total) {
    return 'Day $current of $total';
  }

  @override
  String get widgetTodayHeader => 'Today';

  @override
  String widgetMoreItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count more',
      one: '+1 more',
    );
    return '$_temp0';
  }

  @override
  String get addCost => 'Add expense';

  @override
  String get editCost => 'Edit expense';

  @override
  String get costAmount => 'Amount';

  @override
  String get costCurrency => 'Currency';

  @override
  String get costReason => 'Category';

  @override
  String get costReasonHint => 'e.g. Hotel, Dinner, Train ticket';

  @override
  String get costReasonLabel => 'Category name';

  @override
  String get costAmountInvalid => 'Enter a valid amount';

  @override
  String get costReasonRequired => 'Enter a category';

  @override
  String get costsTotal => 'Total';

  @override
  String get costs => 'Expenses';

  @override
  String get generalCosts => 'General expenses';

  @override
  String get costReasonsSection => 'Expense categories';

  @override
  String get costReasonDisplay => 'Show on expense chips';

  @override
  String get costReasonDisplayIcon => 'Icon';

  @override
  String get costReasonDisplayText => 'Text';

  @override
  String get costReasonDisplayBoth => 'Both';

  @override
  String get costReasonDisplayHelp =>
      'How categories appear on expense chips — Icon: only the symbol; Text: only the name; Both: symbol and name. The amount is always shown.';

  @override
  String get costReasonAdd => 'Add category';

  @override
  String get costReasonAddTitle => 'New category';

  @override
  String get costReasonRenameTitle => 'Rename category';

  @override
  String get costReasonChooseIcon => 'Choose an icon';

  @override
  String get costReasonDeleteConfirmTitle => 'Delete category?';

  @override
  String costReasonDeleteConfirmBody(String reason) {
    return '\"$reason\" will be removed from the category list. Existing expenses keep their text.';
  }

  @override
  String get noCostReasons => 'No saved categories yet';

  @override
  String get transportModesSection => 'Transport modes';

  @override
  String get transportModeAdd => 'Add mode';

  @override
  String get transportModeAddTitle => 'New transport mode';

  @override
  String get transportModeRenameTitle => 'Rename mode';

  @override
  String get transportModeLabel => 'Name';

  @override
  String get transportModeHint => 'e.g. Gondola';

  @override
  String get transportModeChooseIcon => 'Choose an icon';

  @override
  String get transportModeDeleteConfirmTitle => 'Delete mode?';

  @override
  String transportModeDeleteConfirmBody(String mode) {
    return '\"$mode\" will be removed from the mode list. Existing transport legs that used it keep their route but lose their mode.';
  }

  @override
  String get noTransportModes => 'No transport modes yet';

  @override
  String get costPaidBy => 'Paid by';

  @override
  String get costPaid => 'Already paid';

  @override
  String get costPaidFor => 'Paid for';

  @override
  String get costInvited => 'Invited';

  @override
  String costInvitedBy(String payer) {
    return 'Invited by $payer';
  }

  @override
  String get costInvitedHint =>
      'Invited people pay nothing back. Tap a name above to invite only some.';

  @override
  String get costPaidByNone => 'Unassigned';

  @override
  String costPaidByName(String name) {
    return 'Paid by $name';
  }

  @override
  String get addTransfer => 'Record settlement';

  @override
  String get editTransfer => 'Edit settlement';

  @override
  String get transfer => 'Settlement';

  @override
  String get transfers => 'Settlements';

  @override
  String get transferFrom => 'From';

  @override
  String get transferTo => 'To';

  @override
  String get transferPersonRequired => 'Choose a person';

  @override
  String get transferSamePerson => 'Choose two different people';

  @override
  String get transferAmountPositive => 'Enter an amount above zero';

  @override
  String transferBetween(String from, String to) {
    return '$from → $to';
  }

  @override
  String get transferHint =>
      'Settlements move money between people. They change the balances only — never the trip\'s total.';

  @override
  String get reimbursement => 'Reimbursement';

  @override
  String get reimbursements => 'Reimbursements';

  @override
  String get transferReimbursement => 'Reimbursement from outside the group';

  @override
  String get transferReimbursementHint =>
      'For money that came from outside the trip, such as an employer\'s allowance. It changes nobody\'s balance and never the trip\'s total, but shows up in the statistics.';

  @override
  String get currenciesSection => 'Currencies';

  @override
  String get currencyAdd => 'Add currency';

  @override
  String get currencyAddTitle => 'New currency';

  @override
  String get currencyEditTitle => 'Edit currency';

  @override
  String get currencyCode => 'Code';

  @override
  String get currencyCodeSearchHint => 'A code or a name, e.g. JPY or yen';

  @override
  String currencyCatalogMatch(String name) {
    return '$name · rates can be fetched';
  }

  @override
  String get currencyCatalogNoMatch => 'Rates for this code cannot be fetched.';

  @override
  String get currencyCodeRequired => 'Enter a code';

  @override
  String get currencySymbol => 'Symbol';

  @override
  String get currencySymbolHint => 'e.g. ¥';

  @override
  String get currencyRate => 'Exchange rate';

  @override
  String get currencyRateInvalid => 'Enter a number above zero';

  @override
  String get currencyRateNone => 'No rate set';

  @override
  String currencyRateExplains(String code, String rate, String base) {
    return '1 $code = $rate $base';
  }

  @override
  String currencyRateHelp(String code, String base) {
    return 'What one $code is worth in $base. Leave empty if you would rather not convert.';
  }

  @override
  String get currencyBase => 'Base currency';

  @override
  String get currencyBaseHelp =>
      'Every rate is expressed in the base currency, and it is the one new expenses start in. Totals across several currencies are converted into it — beside the exact per-currency figures, never instead of them.';

  @override
  String get currencyMakeBase => 'Make base currency';

  @override
  String get currencyRebaseWarnTitle => 'Change the base currency?';

  @override
  String currencyRebaseWarnBody(String code) {
    return '\"$code\" has no exchange rate, so the other currencies\' rates cannot be re-expressed against it and will be cleared. You can enter them again afterwards.';
  }

  @override
  String currencyInUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses',
      one: '1 expense',
    );
    return 'Used by $_temp0';
  }

  @override
  String currencyRateAsOf(String date) {
    return 'As of $date';
  }

  @override
  String get currencyFetchRates => 'Update rates';

  @override
  String get currencyFetchRatesSource =>
      'Rates from Frankfurter (frankfurter.dev)';

  @override
  String currencyFetchRatesDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Updated $count rates.',
      one: 'Updated 1 rate.',
    );
    return '$_temp0';
  }

  @override
  String currencyFetchRatesMissing(String codes) {
    return 'No rate available for $codes.';
  }

  @override
  String get currencyFetchRatesOffline =>
      'Could not reach the exchange rate server.';

  @override
  String currencyFetchRatesUnknownBase(String code) {
    return 'The exchange rate server has no rates for $code. Choose another base currency to fetch rates.';
  }

  @override
  String get currencyFetchRatesFailed =>
      'The exchange rate server did not return any rates. Try again later.';

  @override
  String get exchangeRateServer => 'Exchange rate data';

  @override
  String get exchangeRateServerHint =>
      'A Frankfurter server, e.g. https://rates.example.org/v2';

  @override
  String get currencyDeleteConfirmTitle => 'Delete currency?';

  @override
  String currencyDeleteConfirmBody(String code) {
    return '\"$code\" will be removed from the currency list.';
  }

  @override
  String currencyDeleteBlockedInUse(String code, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses',
      one: '1 expense',
    );
    return '\"$code\" is still used by $_temp0. An amount cannot be left without a currency.';
  }

  @override
  String get currencyDeleteBlockedBase =>
      'The base currency cannot be deleted. Make another one the base first.';

  @override
  String get currencyCodeTaken => 'That code is already in the list';

  @override
  String get noCurrencies => 'No currencies yet';

  @override
  String get peopleSection => 'People';

  @override
  String get noPeople => 'No saved people yet';

  @override
  String get personAdd => 'Add person';

  @override
  String get personAddTitle => 'New person';

  @override
  String get personRenameTitle => 'Rename person';

  @override
  String get personLabel => 'Name';

  @override
  String get personHint => 'e.g. Alex';

  @override
  String get personDeleteConfirmTitle => 'Delete person?';

  @override
  String personDeleteConfirmBody(String name) {
    return '\"$name\" will be removed from the people list. Existing expenses keep their payer.';
  }

  @override
  String get personMarkAsMe => 'Mark as me';

  @override
  String get personIsMe => 'This is me';

  @override
  String get myCostsTotal => 'My expenses';

  @override
  String get expenseScopeAll => 'All';

  @override
  String get expenseScopeMine => 'Mine';

  @override
  String get participants => 'Participants';

  @override
  String get addParticipant => 'Add participant';

  @override
  String get statsTitle => 'Statistics';

  @override
  String get statsAllTripsTitle => 'Overall statistics';

  @override
  String get mapTitle => 'Map';

  @override
  String get mapOpen => 'Show on map';

  @override
  String mapTripsHere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count trips here',
      one: '1 trip here',
    );
    return '$_temp0';
  }

  @override
  String mapEntriesHere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries here',
      one: '1 entry here',
    );
    return '$_temp0';
  }

  @override
  String get mapColor => 'Color on the map';

  @override
  String get mapColorHint =>
      'Colors this entry\'s line or pin. Everything else about the trip is unaffected.';

  @override
  String get mapColorTrip => 'Trip color';

  @override
  String get trackSection => 'Lines on the map';

  @override
  String get trackImport => 'Import GPX…';

  @override
  String get trackOpen => 'Open in another app…';

  @override
  String get trackRemove => 'Remove';

  @override
  String get trackShow => 'Draw on the map';

  @override
  String get trackHide => 'Do not draw';

  @override
  String get trackRemoveAll => 'Remove all';

  @override
  String get trackSourceRecorded => 'Recorded';

  @override
  String get trackSourceImported => 'Imported';

  @override
  String get trackSourceRouted => 'Computed route';

  @override
  String get recordingNotificationTitle => 'Recording a track';

  @override
  String get recordingNotificationText =>
      'Pappus is recording your position. Stop it in the app.';

  @override
  String get recordingNotificationChannel => 'Track recording';

  @override
  String get mapRecordStart => 'Record a track';

  @override
  String get mapRecordStop => 'Stop recording';

  @override
  String mapRecordElsewhere(String trip) {
    return 'A recording from “$trip” has not been filed yet. File or discard it there first.';
  }

  @override
  String recordingRunning(String distance, String time) {
    return 'Recording · $distance · since $time';
  }

  @override
  String recordingStopped(String distance) {
    return 'Recording stopped · $distance';
  }

  @override
  String recordingInterrupted(String distance) {
    return 'Recording interrupted · $distance';
  }

  @override
  String get recordingContinue => 'Continue';

  @override
  String get recordingFile => 'Attach to entries…';

  @override
  String get recordingDiscard => 'Discard recording';

  @override
  String get recordingDiscardQuestion =>
      'Discard this recording? What was recorded is lost.';

  @override
  String get recordingEmpty => 'Nothing was recorded that could be drawn yet';

  @override
  String get trackRecordingZoneHintRecorded =>
      'The recording stores UTC. It is shown in the zone the phone was in when it started; pick another if the entries\' times are in a different one.';

  @override
  String get trackNotDrawable => 'Nothing to draw';

  @override
  String get trackNone =>
      'None — a leg is drawn once both of its ends have coordinates.';

  @override
  String get trackChord => 'Straight line';

  @override
  String trackCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
    );
    return '$_temp0';
  }

  @override
  String get trackImportTitle => 'Import a recorded line';

  @override
  String get trackPickEntries => 'Which entries does it cover?';

  @override
  String get trackPickEntriesHint =>
      'Pick a run of entries in one go — the line is divided between them.';

  @override
  String get trackPickOptionHint =>
      'Where the plan forks, pick the option the line followed.';

  @override
  String get trackPickOption => 'Which option did the line follow?';

  @override
  String get trackOptionNotChosen => 'Not the option the trip follows';

  @override
  String trackTapBoundary(String before, String after) {
    return 'Tap where “$before” hands over to “$after”';
  }

  @override
  String trackMoveBoundary(String before, String after) {
    return 'Tap to move where “$before” hands over to “$after”';
  }

  @override
  String trackHandoverChip(int number) {
    return 'Handover $number';
  }

  @override
  String get trackImportConfirm => 'Import';

  @override
  String trackImportSummary(int legs, int ends) {
    String _temp0 = intl.Intl.pluralLogic(
      legs,
      locale: localeName,
      other: '$legs entries',
      one: '1 entry',
    );
    String _temp1 = intl.Intl.pluralLogic(
      ends,
      locale: localeName,
      other: '$ends coordinates set',
      one: '1 coordinate set',
      zero: 'no coordinates set',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get trackNoLegsPicked => 'Pick at least one transport leg';

  @override
  String get trackImported => 'Line imported';

  @override
  String get trackNothingInFile => 'No line in that file';

  @override
  String get trackInvalidFile => 'That file is not readable GPX';

  @override
  String trackRecordedOtherDay(String recorded, String planned) {
    return 'Recorded on $recorded, but the entries are on $planned';
  }

  @override
  String trackActualTimesSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count actual times from the recording',
      one: '1 actual time from the recording',
      zero: 'No actual times from the recording',
    );
    return '$_temp0';
  }

  @override
  String get trackActualTimesTitle => 'Actual times from the recording';

  @override
  String trackRecordingSpan(String span) {
    return 'Recorded $span';
  }

  @override
  String get trackRecordingZone => 'Time zone';

  @override
  String get trackRecordingZoneHint =>
      'The file stores UTC. Pick the zone the entries\' times are in.';

  @override
  String trackActualDeparture(String entry) {
    return '$entry: departure';
  }

  @override
  String trackActualArrival(String entry) {
    return '$entry: arrival';
  }

  @override
  String trackActualStart(String entry) {
    return '$entry: start';
  }

  @override
  String trackActualEnd(String entry) {
    return '$entry: end';
  }

  @override
  String trackActualReplaces(String time, String existing) {
    return '$time, replaces $existing';
  }

  @override
  String get trackActualNone =>
      'Nothing to take over: the recording agrees with what is entered, or falls on other days.';

  @override
  String get mapZoomIn => 'Zoom in';

  @override
  String get mapZoomOut => 'Zoom out';

  @override
  String get mapStyle => 'Map style';

  @override
  String get mapStyleEveryday => 'The standard map';

  @override
  String get mapStyleTopographic => 'Hiking, with contour lines and relief';

  @override
  String get mapStyleCycling => 'Cycling, with bike routes and paths';

  @override
  String get mapStyleMuted => 'A calmer, more muted look';

  @override
  String get mapStylePublicTransport => 'Public transport, with line numbers';

  @override
  String get mapStyleOwnServer => 'Your own tile server';

  @override
  String get mapOverlays => 'Show on top';

  @override
  String get mapOverlaySkiSlopes => 'Ski slopes and lifts';

  @override
  String get mapOverlayRailways => 'Railways';

  @override
  String get mapOverlaySeamarks => 'Seamarks and lights';

  @override
  String get mapFullscreen => 'Fullscreen map';

  @override
  String get mapExitFullscreen => 'Leave fullscreen';

  @override
  String get mapMyLocationShow => 'Show my position';

  @override
  String get mapMyLocationCenter =>
      'Center on my position (long press to hide)';

  @override
  String get mapUseMyLocation => 'Use my position';

  @override
  String get mapLocationDenied => 'Location access was declined';

  @override
  String get mapLocationBlocked => 'Location access is blocked for this app';

  @override
  String get mapLocationServiceOff => 'Location is switched off on this device';

  @override
  String get mapLocationFailed => 'Could not determine your position';

  @override
  String get mapLocationOpenSettings => 'Settings';

  @override
  String get mapPickConfirm => 'Use this point';

  @override
  String get mapPickTitlePlace => 'Pick the place';

  @override
  String get mapPickTitleFrom => 'Pick the starting point';

  @override
  String get mapPickTitleTo => 'Pick the destination';

  @override
  String get coordinatesLabel => 'Coordinates';

  @override
  String get coordinatesFrom => 'Coordinates of the starting point';

  @override
  String get coordinatesTo => 'Coordinates of the destination';

  @override
  String get coordinatesNone => 'Not set';

  @override
  String get coordinatesPick => 'Choose on map';

  @override
  String get coordinatesClear => 'Remove position';

  @override
  String get mapPickHint => 'Tap the map to place a point';

  @override
  String get connectionUseMyPosition => 'Use my position';

  @override
  String get connectionPickOnMap => 'Choose on map';

  @override
  String get mapView => 'Map';

  @override
  String get statsOpen => 'Statistics';

  @override
  String get statsAllTripsOpen => 'Overall statistics';

  @override
  String get statsTabExpenses => 'Expenses';

  @override
  String countriesRatio(int visited, int total, int percent) {
    return '$visited of $total · $percent%';
  }

  @override
  String get countriesWorld => 'Worldwide';

  @override
  String get regionAfrica => 'Africa';

  @override
  String get regionAsia => 'Asia';

  @override
  String get regionEurope => 'Europe';

  @override
  String get regionNorthAmerica => 'North America';

  @override
  String get regionSouthAmerica => 'South America';

  @override
  String get regionOceania => 'Australia and Oceania';

  @override
  String get regionAntarctica => 'Antarctica';

  @override
  String get statsTabCountries => 'Countries';

  @override
  String countriesVisited(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count countries',
      one: '1 country',
      zero: 'No country yet',
    );
    return '$_temp0';
  }

  @override
  String get statsTabTransport => 'Transport';

  @override
  String get statsNoData => 'No expenses to analyze yet';

  @override
  String get statsDaysTitle => 'Days';

  @override
  String get statsAllDays => 'All days';

  @override
  String statsDaysMatching(int shown, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$shown of $total days',
      one: '$shown of 1 day',
    );
    return '$_temp0';
  }

  @override
  String statsTripCostsLeftOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Not counted: $count expenses for the whole trip',
      one: 'Not counted: 1 expense for the whole trip',
    );
    return '$_temp0';
  }

  @override
  String get statsNoTransport => 'No transport legs to analyze yet';

  @override
  String get statsByCategory => 'By category';

  @override
  String get statsByMode => 'By mode';

  @override
  String get statsScopeLegs => 'Legs';

  @override
  String get statsScopeTime => 'Time';

  @override
  String statsLegs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count legs',
      one: '1 leg',
    );
    return '$_temp0';
  }

  @override
  String statsTotalTime(String duration) {
    return '$duration total';
  }

  @override
  String get statsScopeDistance => 'Distance';

  @override
  String statsChordShare(String distance) {
    return '$distance of it as the crow flies';
  }

  @override
  String statsClimb(String ascent, String descent) {
    return '↑ $ascent  ↓ $descent';
  }

  @override
  String statsClimbCoverage(String covered, String total) {
    return 'heights for $covered of $total';
  }

  @override
  String statsUnmeasuredLegs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count legs with no measurable length',
      one: '1 leg with no measurable length',
    );
    return '$_temp0';
  }

  @override
  String get statsByPerson => 'By person';

  @override
  String get statsScopePaid => 'Paid';

  @override
  String get statsScopeShare => 'Share';

  @override
  String get statsScopeBalances => 'Balances';

  @override
  String get statsPaidShort => 'Paid';

  @override
  String get statsShareShort => 'Share';

  @override
  String get statsSettleUp => 'Settle up';

  @override
  String get statsSettledUp => 'Everyone\'s even — nothing to settle.';

  @override
  String get statsGetsBack => 'gets back';

  @override
  String get statsOwes => 'owes';

  @override
  String get statsEven => 'even';

  @override
  String statsExpenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expenses',
      one: '1 expense',
    );
    return '$_temp0';
  }

  @override
  String statsPaidAmount(String amount, int percent) {
    return '$amount paid ($percent%)';
  }

  @override
  String statsOpenAmount(String amount, int percent) {
    return '$amount open ($percent%)';
  }

  @override
  String statsTransfer(String from, String to) {
    return '$from pays $to';
  }

  @override
  String get statsRecordSettlement => 'Record';

  @override
  String statsSettlementSent(String amount) {
    return 'paid back $amount';
  }

  @override
  String statsSettlementReceived(String amount) {
    return 'received $amount';
  }

  @override
  String statsInvitedTo(String amount) {
    return 'invited to $amount';
  }

  @override
  String statsInvitedOthers(String amount) {
    return 'invited others to $amount';
  }

  @override
  String statsReimbursedAmount(String amount) {
    return '$amount reimbursed';
  }

  @override
  String get statsReimbursedBy => 'Reimbursed by';

  @override
  String get statsNoSource => 'No source';

  @override
  String statsReimbursementLine(String share, String reimbursed, String own) {
    return 'share $share · reimbursed $reimbursed · own cost $own';
  }

  @override
  String get checklist => 'Checklist';

  @override
  String get checklistAddHint => 'Add an item…';

  @override
  String get checklistEditTitle => 'Edit item';

  @override
  String get checklistRenameTitle => 'Rename checklist';

  @override
  String get checklistNewTitle => 'New checklist';

  @override
  String get checklistAdd => 'Add checklist';

  @override
  String get checklistDeleteTitle => 'Delete checklist?';

  @override
  String checklistDeleteBody(String name) {
    return '\"$name\" and all its items will be removed.';
  }

  @override
  String get checklistActions => 'Checklist actions';

  @override
  String get checklistDelete => 'Delete checklist';

  @override
  String get checklistDuplicate => 'Duplicate';

  @override
  String checklistCopyTitle(String name) {
    return '$name (copy)';
  }

  @override
  String get checklistCopyToTrip => 'Copy to trip…';

  @override
  String get checklistMoveToTrip => 'Move to trip…';

  @override
  String get tripPickerTitle => 'Which trip?';

  @override
  String get checklistNoOtherTrips =>
      'There is no other trip to put it in yet.';

  @override
  String checklistCopiedTo(String trip) {
    return 'Copied to “$trip”. Ticks aren\'t copied — a list is only reusable empty.';
  }

  @override
  String checklistMovedTo(String trip) {
    return 'Moved to “$trip”.';
  }

  @override
  String get moveOrCopy => 'Move or copy';

  @override
  String get moveOrCopyHint =>
      'Pick this entry up, then choose where to put it down — another day, or one option of a choice.';

  @override
  String get moveToDots => 'Move to…';

  @override
  String get copyToDots => 'Copy to…';

  @override
  String get duplicateEntry => 'Duplicate';

  @override
  String get moveHere => 'Move here';

  @override
  String get copyHere => 'Copy here';

  @override
  String holdingMove(String entry) {
    return 'Moving: $entry';
  }

  @override
  String holdingCopy(String entry) {
    return 'Copying: $entry';
  }

  @override
  String get holdingHint =>
      'Tap “Move here” or “Copy here” on any day or option.';

  @override
  String get untitledEntry => 'Untitled entry';

  @override
  String get copiedWithoutCosts =>
      'Copied. Expenses aren\'t copied — a payment happened only once.';

  @override
  String putIntoUnchosenOption(String option) {
    return 'Put into $option — it won\'t count toward the trip while another option is chosen.';
  }

  @override
  String get alternatives => 'Alternatives';

  @override
  String get planAlternatives => 'Plan alternatives';

  @override
  String get planAlternativesHint =>
      'Turn this entry into a choice: plan several options and pick the one you go with.';

  @override
  String get itemInOptionHint =>
      'Part of an option — it counts toward the trip only while that option is chosen.';

  @override
  String get decisionDefaultLabel => 'Choice';

  @override
  String get decisionActions => 'Decision actions';

  @override
  String get decisionRename => 'Rename choice';

  @override
  String get decisionNameLabel => 'Choice name (optional)';

  @override
  String get decisionNameHint => 'e.g. Saturday afternoon';

  @override
  String get decisionDelete => 'Delete choice';

  @override
  String get decisionDeleteQuestion => 'Delete this choice?';

  @override
  String get decisionDeleteBody =>
      'Every option and all their entries and expenses are deleted.';

  @override
  String optionLetter(String letter) {
    return 'Option $letter';
  }

  @override
  String get optionChosen => 'Chosen';

  @override
  String get optionChoose => 'Use this option';

  @override
  String get optionEmpty => 'Nothing planned in this option yet.';

  @override
  String get optionAdd => 'Add option';

  @override
  String get optionDuplicate => 'Duplicate option';

  @override
  String get optionRename => 'Rename option';

  @override
  String get optionNameLabel => 'Option name (optional)';

  @override
  String get optionNameHint => 'e.g. Museum day';

  @override
  String get optionDelete => 'Delete option';

  @override
  String get optionDeleteQuestion => 'Delete this option?';

  @override
  String get optionDeleteBody =>
      'Its entries and their expenses are deleted with it. The other options are kept.';

  @override
  String get optionKeepOnly => 'Keep only this option';

  @override
  String get optionKeepOnlyQuestion => 'Keep only this option?';

  @override
  String get optionKeepOnlyBody =>
      'Its entries move back into the day and the other options are deleted.';

  @override
  String get optionPrevious => 'Previous option';

  @override
  String get optionNext => 'Next option';

  @override
  String get grouping => 'Grouping';

  @override
  String get groupActions => 'Group actions';

  @override
  String get groupWithNext => 'Group with next item';

  @override
  String get groupRename => 'Rename group';

  @override
  String get groupMapColor => 'Color on the map…';

  @override
  String get groupMapColorHint =>
      'Colors the lines and pins of all entries in this group. Each one can still be given its own color.';

  @override
  String get groupMapColorMixed => 'Right now they have different colors.';

  @override
  String get groupMoveTo => 'Move group to…';

  @override
  String get groupCopyTo => 'Copy group to…';

  @override
  String get groupStretchAlternatives => 'Alternatives for a stretch…';

  @override
  String get stretchSheetTitle => 'Alternatives for a stretch';

  @override
  String get stretchSheetHint =>
      'Tap the first and the last entry of the stretch. It becomes option A of a choice inside the group, and the group keeps its shared expenses.';

  @override
  String get stretchAcrossChoice => 'A stretch can\'t run across a choice.';

  @override
  String get stretchWholeGroup =>
      'At least one entry has to stay outside the stretch.';

  @override
  String get stretchAcrossDays => 'A stretch has to lie on one day.';

  @override
  String get planAlternativesForGroup => 'For the whole group';

  @override
  String get planAlternativesForEntry => 'Only for this entry';

  @override
  String get planAlternativesInGroupHint =>
      'Turn this entry into a choice: for the whole group, or only for this entry, which keeps the group and its shared expenses.';

  @override
  String get groupRemoveItem => 'Remove from group';

  @override
  String get groupUngroup => 'Ungroup';

  @override
  String get groupDelete => 'Delete group';

  @override
  String get groupDeleteQuestion => 'Delete this group?';

  @override
  String get groupDeleteBody =>
      'Its entries and all their expenses are deleted with it, including the shared ones. To keep the entries, ungroup instead.';

  @override
  String get groupNameLabel => 'Group name (optional)';

  @override
  String get groupNameHint => 'e.g. Train to Rome';

  @override
  String get groupDefaultLabel => 'Grouped';

  @override
  String get groupSharedExpenses => 'Shared expenses';

  @override
  String get groupMemberHint =>
      'Part of a group — shared expenses apply to all its items.';

  @override
  String get calendarView => 'Calendar view';

  @override
  String get listView => 'List view';

  @override
  String get calendarToday => 'Today';

  @override
  String get calendarPreviousMonth => 'Previous month';

  @override
  String get calendarNextMonth => 'Next month';

  @override
  String get calendarUndatedTitle => 'Undated trips';

  @override
  String get calendarUndatedTooltip => 'Show undated trips';

  @override
  String get connectionSearch => 'Search connection';

  @override
  String get connectionSearchOnline => 'Search online';

  @override
  String get connectionFrom => 'From';

  @override
  String get connectionTo => 'To';

  @override
  String get connectionVia => 'Via stop';

  @override
  String get connectionViaAdd => 'Add via stop';

  @override
  String get connectionViaRemove => 'Remove via stop';

  @override
  String get connectionViaHint => 'Only stations can be a via stop.';

  @override
  String get connectionViaStay => 'Stay at least';

  @override
  String get connectionViaStayNone => 'No minimum';

  @override
  String connectionSummaryVia(String stops) {
    return 'via $stops';
  }

  @override
  String get connectionEditSearch => 'Edit search';

  @override
  String get connectionPickPlace => 'Search station or place';

  @override
  String get connectionPickStop => 'Search station';

  @override
  String get connectionDepart => 'Depart at';

  @override
  String get connectionArrive => 'Arrive by';

  @override
  String get connectionBudgetsTitle => 'Time to and from stops';

  @override
  String get connectionBudgetsHint =>
      'The first and last stretch only apply when you search from an address rather than a station.';

  @override
  String get connectionBudgetAuto => 'Auto';

  @override
  String get connectionBudgetPre => 'To the first stop';

  @override
  String get connectionBudgetPost => 'From the last stop';

  @override
  String get connectionBudgetDirect => 'Whole way without public transport';

  @override
  String connectionSummaryToStop(int minutes) {
    return '≤$minutes min to stop';
  }

  @override
  String connectionSummaryFromStop(int minutes) {
    return '≤$minutes min from stop';
  }

  @override
  String connectionSummaryOwnWay(int minutes) {
    return '≤$minutes min on your own';
  }

  @override
  String get connectionReplanFromHere => 'Replan from here';

  @override
  String get connectionRoutedTransfers => 'Time changes by the actual walk';

  @override
  String get connectionRoutedTransfersHint =>
      'Work out each change from the actual path between the stops on OpenStreetMap, instead of precomputed standard times. Finds tight cross-platform changes; only as accurate as the map.';

  @override
  String get connectionRoutedTransfersImplied =>
      'Always on for step-free travel.';

  @override
  String get connectionSummaryRoutedTransfers => 'changes timed by walk';

  @override
  String get connectionWheelchair => 'Wheelchair accessible';

  @override
  String get connectionWheelchairHint =>
      'Step-free walking and changes, and only services marked as accessible. Many networks publish nothing about this, and then little or nothing is found.';

  @override
  String get connectionNoAccessibleConnections =>
      'No step-free connections found';

  @override
  String get connectionByBike => 'Traveling by bike';

  @override
  String get connectionByBikeHint =>
      'Cycle the whole way, or to the first stop.';

  @override
  String get connectionBikeOnBoard => 'Bike comes along';

  @override
  String get connectionBikeOnBoardHint =>
      'Only services that carry bikes. Many networks publish nothing about this, and then nothing is found.';

  @override
  String get connectionCyclingSpeed => 'Cycling speed';

  @override
  String get connectionCyclingSpeedHint =>
      'Used for the parts of the journey you ride.';

  @override
  String get connectionNoBikeConnections => 'No connections that take bikes';

  @override
  String get connectionCancelled => 'Canceled';

  @override
  String get connectionWithoutTransit => 'Without public transport';

  @override
  String get connectionSearchNoResults => 'No connections found';

  @override
  String get connectionEarlier => 'Earlier';

  @override
  String get connectionLater => 'Later';

  @override
  String get connectionSearchError => 'Couldn\'t reach the connection service';

  @override
  String get connectionSearchNoTimetable =>
      'The connection service has no timetable for this date';

  @override
  String get connectionSearchUnknownPlace =>
      'The connection service doesn\'t know one of the places';

  @override
  String get connectionSearchFailed =>
      'The connection service answered with an error';

  @override
  String get connectionRetry => 'Retry';

  @override
  String connectionChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
      zero: 'Direct',
    );
    return '$_temp0';
  }

  @override
  String connectionChangeIn(int minutes, String place) {
    return '$minutes min change in $place';
  }

  @override
  String connectionChangeBetween(int minutes, String from, String to) {
    return '$minutes min change: $from → $to';
  }

  @override
  String connectionChangeNow(int minutes) {
    return 'now $minutes min';
  }

  @override
  String get connectionOptionsTitle => 'Search options';

  @override
  String get connectionOptionsReset => 'Reset';

  @override
  String get connectionMinTransfer => 'Shortest change';

  @override
  String get connectionMinTransferHint =>
      'No connection with less time than this between arriving and departing again.';

  @override
  String get connectionMinTransferAny => 'Any';

  @override
  String connectionMinutesShort(int minutes) {
    return '$minutes min';
  }

  @override
  String connectionHoursShort(int hours) {
    return '$hours h';
  }

  @override
  String connectionHoursMinutesShort(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get connectionWalkingSpeed => 'Walking speed';

  @override
  String get connectionWalkingSpeedHint =>
      'Used for walking to, from and between stops.';

  @override
  String connectionSpeedValue(String speed) {
    return '$speed km/h';
  }

  @override
  String get connectionSpeedNormal => 'normal';

  @override
  String get connectionMaxTransfers => 'Most changes';

  @override
  String get connectionMaxTransfersAny => 'Any';

  @override
  String get connectionMaxTransfersDirect => 'Direct';

  @override
  String connectionMaxTransfersAtMost(int count) {
    return '≤$count';
  }

  @override
  String connectionSummaryMinTransfer(int minutes) {
    return 'changes ≥ $minutes min';
  }

  @override
  String connectionSummaryMaxChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'max $count changes',
      one: 'max 1 change',
      zero: 'direct only',
    );
    return '$_temp0';
  }

  @override
  String get connectionModesTitle => 'Means of transport';

  @override
  String get connectionModesSubtitle =>
      'Only these are used when planning the connection.';

  @override
  String get connectionModesAll => 'All means of transport';

  @override
  String get connectionModesNone => 'No means of transport';

  @override
  String get connectionModeLongDistance => 'Long-distance trains';

  @override
  String get connectionModeRegional => 'Regional trains';

  @override
  String get connectionModeCity => 'Underground & tram';

  @override
  String get connectionModeBus => 'Bus & coach';

  @override
  String get connectionModeFerry => 'Ferry';

  @override
  String get connectionModeAir => 'Flights';

  @override
  String get connectionModeOther => 'Cable car & other';

  @override
  String get connectionAddToDay => 'Add to day';

  @override
  String get connectionAdded => 'Connection added';

  @override
  String get connectionSaveToTrip => 'Save to trip…';

  @override
  String connectionSavedTo(String trip) {
    return 'Added to “$trip”';
  }

  @override
  String get attributionOsm => '© OpenStreetMap contributors';

  @override
  String get attributionTransitous => 'Timetable data via Transitous';

  @override
  String get dataSourcesSection => 'Data sources';

  @override
  String get dataSourcesNote =>
      'Connection search and route planning use openly licensed timetable and map data:';

  @override
  String linkOpenFailed(String url) {
    return 'Could not open $url';
  }

  @override
  String get transportModeRestoreBuiltin => 'Restore built-in';

  @override
  String platformShort(String track) {
    return 'Pl. $track';
  }

  @override
  String platformFromShort(String track) {
    return 'from Pl. $track';
  }

  @override
  String platformToShort(String track) {
    return 'to Pl. $track';
  }

  @override
  String directionTo(String destination) {
    return 'to $destination';
  }

  @override
  String connectionStops(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops',
      one: '1 stop',
    );
    return '$_temp0';
  }

  @override
  String connectionStopsCancelled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stops canceled',
      one: '1 stop canceled',
    );
    return '$_temp0';
  }

  @override
  String connectionStopsBefore(String origin, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count earlier stops',
      one: '1 earlier stop',
    );
    return 'From $origin · $_temp0';
  }

  @override
  String connectionStopsAfter(String terminus, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more stops',
      one: '1 more stop',
    );
    return 'To $terminus · $_temp0';
  }

  @override
  String get connectionShowRun => 'Show the whole route';

  @override
  String get connectionHideRun => 'Hide the whole route';

  @override
  String get connectionRunShapeUnavailable =>
      'The route\'s path can\'t be loaded right now';

  @override
  String get connectionRunNotFound =>
      'This service is no longer in the current timetable';

  @override
  String get connectionRunError => 'Couldn\'t load the route';

  @override
  String connectionChangePlace(String place) {
    return 'Change in $place';
  }

  @override
  String connectionChangePlaces(String from, String to) {
    return 'Change: $from → $to';
  }

  @override
  String get journeyDetails => 'Show journey';

  @override
  String get journeyTitle => 'Journey';

  @override
  String get journeyGone => 'This journey is no longer in the trip.';

  @override
  String journeyVehicleComing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'On its way, $count stops away',
      one: 'On its way, 1 stop away',
    );
    return '$_temp0';
  }

  @override
  String get journeyPlanPosition => 'Where the plan has you now';

  @override
  String get routeProgressOnPlan => 'On plan';

  @override
  String routeProgressAhead(String duration) {
    return '$duration ahead of the plan';
  }

  @override
  String routeProgressBehind(String duration) {
    return '$duration behind the plan';
  }

  @override
  String routeProgressArrival(String status, String time) {
    return '$status · arriving about $time';
  }

  @override
  String get routeProgressOffRoute => 'Not on the planned route';

  @override
  String get routeProgressNoLocation =>
      'Switch on your location on the map to see whether you\'re on plan.';

  @override
  String get navigationTitle => 'Navigation';

  @override
  String get navigationStart => 'Navigate';

  @override
  String get navigationWaiting => 'Waiting for your position…';

  @override
  String get navigationWayBack => 'Way back';

  @override
  String get navigationOnWayBack => 'On the way back to the route';

  @override
  String get navigationFollow => 'Follow my position';

  @override
  String navigationRemaining(String distance) {
    return '$distance to go';
  }

  @override
  String get navigationNoTurns =>
      'Part of this route was saved without turns. Open it with Edit route and save it again to get them.';

  @override
  String get navigationStraight => 'Go straight on';

  @override
  String get navigationLeft => 'Turn left';

  @override
  String get navigationSlightLeft => 'Bear left';

  @override
  String get navigationSharpLeft => 'Turn sharp left';

  @override
  String get navigationRight => 'Turn right';

  @override
  String get navigationSlightRight => 'Bear right';

  @override
  String get navigationSharpRight => 'Turn sharp right';

  @override
  String get navigationKeepLeft => 'Keep left';

  @override
  String get navigationKeepRight => 'Keep right';

  @override
  String get navigationUTurn => 'Turn around';

  @override
  String get navigationRoundabout => 'Enter the roundabout';

  @override
  String navigationRoundaboutExit(int exit) {
    return 'Take exit $exit at the roundabout';
  }

  @override
  String get navigationExitLeft => 'Take the exit on the left';

  @override
  String get navigationExitRight => 'Take the exit on the right';

  @override
  String get navigationRideLift => 'Take the lift';

  @override
  String get navigationRideFerry => 'Take the ferry';

  @override
  String navigationRide(String name) {
    return 'Take $name';
  }

  @override
  String get navigationDescend => 'Ski down';

  @override
  String navigationDescendNamed(String name) {
    return 'Ski down $name';
  }

  @override
  String get navigationArrive => 'Destination';

  @override
  String get navigationNow => 'Now';

  @override
  String get navigationInaccurate => 'Position too inaccurate';

  @override
  String get navigationWrongWay => 'Wrong way';

  @override
  String get navigationVoiceLanguage => 'en';

  @override
  String get navigationVoiceOn => 'Turn voice on';

  @override
  String get navigationVoiceOff => 'Turn voice off';

  @override
  String get navigationVoiceNoEngine =>
      'No text-to-speech app available. Install one, such as SherpaTTS or eSpeak, and choose it in the settings.';

  @override
  String get navigationVoiceNoVoice =>
      'Your text-to-speech app has no offline voice for English. Install one in the settings.';

  @override
  String navigationSpokenAhead(int meters, String cue) {
    return 'In $meters meters, $cue';
  }

  @override
  String navigationSpokenThen(String cue, String next) {
    return '$cue, then $next';
  }

  @override
  String navigationSpokenArriveAhead(int meters) {
    return 'In $meters meters, you will reach your destination';
  }

  @override
  String get navigationSpokenArrive => 'You have reached your destination';

  @override
  String get journeyVehicleEstimated => 'Estimated position of the vehicle';

  @override
  String get journeyFollowVehicle => 'Follow the vehicle';

  @override
  String get liveTimesRefresh => 'Update live times';

  @override
  String get liveTimesNone => 'No live times to update';

  @override
  String get liveTimesCancelled => 'This service has been canceled';

  @override
  String get liveTimesError => 'Couldn\'t fetch live times';

  @override
  String get tripKindTrip => 'Trip';

  @override
  String get tripKindRoutine => 'Routine';

  @override
  String get tripKindTripBody => 'A trip on the calendar — one day or many.';

  @override
  String get tripKindRoutineBody =>
      'A reusable plan with no dates. Stamp a real trip out of it whenever you take it.';

  @override
  String get newRoutine => 'New routine';

  @override
  String get editRoutine => 'Edit routine';

  @override
  String get routinesTitle => 'Routines';

  @override
  String get noRoutinesTitle => 'No routines yet';

  @override
  String get noRoutinesBody =>
      'A routine is a plan you take again and again — the commute, the Saturday ride. Make one, then stamp a trip out of it whenever you travel it.';

  @override
  String get noRoutinesFoundTitle => 'No matching routines';

  @override
  String noRoutinesFoundBody(String query) {
    return 'No routines match “$query”.';
  }

  @override
  String get searchRoutines => 'Search routines';

  @override
  String get searchRoutinesHint => 'Title, destination or notes';

  @override
  String get filterRoutines => 'Filter and sort';

  @override
  String get routineNoDates => 'No dates';

  @override
  String get routineFromRoutine => 'From routine…';

  @override
  String get routineCreateTrip => 'Create trip';

  @override
  String get routineCreateTripFor => 'Create trip for';

  @override
  String get routineStartDate => 'Start date';

  @override
  String get routineLookUpConnections => 'Look up current connections';

  @override
  String get routineLookUpConnectionsBody =>
      'Search for the journeys in this plan on the chosen dates, so their live times can be refreshed.';

  @override
  String get routineCreated => 'Trip created.';

  @override
  String get routineCreatedOpen => 'Open';

  @override
  String get routineDuplicateReversed => 'Duplicate reversed';

  @override
  String get duplicateTrip => 'Duplicate trip…';

  @override
  String get duplicateTripHeading => 'Duplicate trip';

  @override
  String get duplicateTripConfirm => 'Duplicate';

  @override
  String get moveEntriesTitle => 'Move the entries too?';

  @override
  String moveEntriesLater(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Every entry moves $days days later.',
      one: 'Every entry moves one day later.',
    );
    return '$_temp0';
  }

  @override
  String moveEntriesEarlier(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Every entry moves $days days earlier.',
      one: 'Every entry moves one day earlier.',
    );
    return '$_temp0';
  }

  @override
  String get moveEntriesClearsActualTimes =>
      'The actual times recorded so far are removed.';

  @override
  String get moveEntriesConfirm => 'Move entries';

  @override
  String get moveEntriesDatesOnly => 'Dates only';

  @override
  String routineReversedSuffix(String title) {
    return '$title (return)';
  }

  @override
  String get routineAlreadyRecordedTitle => 'Already recorded';

  @override
  String routineAlreadyRecordedBody(String title, String date) {
    return '“$title” already has a trip starting on $date. Create another?';
  }

  @override
  String get routineCreateAnyway => 'Create anyway';

  @override
  String routineNewDay(int number) {
    return 'Day $number (new)';
  }

  @override
  String get routineAddDay => 'Add day';

  @override
  String routineDayNumber(int number) {
    return 'Day $number';
  }

  @override
  String get connectionsNotTaken =>
      'A connection couldn\'t be taken over — the plan was kept.';

  @override
  String get connectionsOffline =>
      'Couldn\'t reach the routing service. The plan was copied as it stands.';

  @override
  String get connectionsNoTimetable =>
      'The routing service has no timetable for this date. The plan was copied as it stands.';

  @override
  String get connectionsServiceFailed =>
      'The routing service answered with an error. The plan was copied as it stands.';

  @override
  String get connectionsUnknownPlaceTitle => 'Place not found';

  @override
  String connectionsUnknownPlaceBody(String route) {
    return 'The routing service doesn\'t know one of the places of $route. The plan stays as it was copied.';
  }

  @override
  String get connectionsKeepPlan => 'Keep the plan';

  @override
  String get connectionsUseThis => 'Use this';

  @override
  String get connectionsSearching => 'Looking up connections…';

  @override
  String get connectionsFindForLeg => 'Find connection';

  @override
  String get connectionsNotFoundTitle => 'No connection found';

  @override
  String connectionsNotFoundBody(String route, String when) {
    return 'Nothing was found for $route on $when. The plan stays as it was copied.';
  }

  @override
  String get connectionsAdjustSearch => 'Adjust search…';

  @override
  String get filterRoutineLabel => 'From routine';

  @override
  String get filterRoutineAny => 'Any routine';

  @override
  String get tagsLabel => 'Tags';

  @override
  String get tagsManage => 'Manage tags';

  @override
  String get tagsNone => 'No tags yet';

  @override
  String get tagsAddHint => 'New tag';

  @override
  String get tagsAdd => 'Add tag';

  @override
  String get tagsFilterLabel => 'Tagged';

  @override
  String get tagsAll => 'All';

  @override
  String get tagDeleteQuestion => 'Delete this tag?';

  @override
  String get tagDeleteBody =>
      'It will be removed from every trip carrying it. The trips themselves are untouched.';

  @override
  String get tagRename => 'Rename tag';

  @override
  String get tagNameLabel => 'Name';

  @override
  String get tagDuplicate => 'A tag with that name already exists.';

  @override
  String get aboutSection => 'About';

  @override
  String get aboutCiBuild => 'CI test build';

  @override
  String get aboutCiBuildSubtitle =>
      'Runs beside the released app with a database of its own. Not for real trips.';

  @override
  String get aboutVersion => 'Version';

  @override
  String get aboutVersionCopied => 'Version copied';

  @override
  String get aboutSourceCode => 'Source code';

  @override
  String get aboutReportIssue => 'Report a problem';

  @override
  String get aboutWebsite => 'Website';

  @override
  String get aboutImprint => 'Imprint';

  @override
  String get aboutPrivacy => 'Privacy policy';

  @override
  String get aboutContact => 'Contact';

  @override
  String get aboutLicenses => 'Open-source licenses';

  @override
  String get aboutLicensesSubtitle =>
      'The libraries and fonts this app is built from';

  @override
  String get attachmentsLabel => 'Attachments';

  @override
  String get attachmentsAddPhoto => 'Add photo';

  @override
  String get attachmentsTakePhoto => 'Take photo';

  @override
  String get attachmentsNoCamera =>
      'No camera app could be opened on this device.';

  @override
  String get attachmentsAddFile => 'Add file';

  @override
  String get attachmentsAdding => 'Reading the file…';

  @override
  String get attachmentsAddedOne => 'Attached.';

  @override
  String attachmentsAddedMany(int count) {
    return '$count files attached.';
  }

  @override
  String attachmentsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attachments',
      one: '1 attachment',
    );
    return '$_temp0';
  }

  @override
  String attachmentTooLarge(String size, String limit) {
    return 'That file is $size — the limit is $limit. The whole database is copied when a trip is exported, so a large file can make it impossible to move.';
  }

  @override
  String attachmentUnreadableImage(String format) {
    return 'This picture format ($format) can\'t be read here. Save it as JPEG or PNG first.';
  }

  @override
  String attachmentLocationRedacted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Android withheld where these photos were taken. You can set the positions by hand.',
      one:
          'Android withheld where this photo was taken. You can set the position by hand.',
    );
    return '$_temp0';
  }

  @override
  String get attachmentUnreadable => 'That file could not be read.';

  @override
  String get attachmentRename => 'Rename';

  @override
  String get attachmentNameLabel => 'Name';

  @override
  String get attachmentOpen => 'Open';

  @override
  String get attachmentOpenNoApp =>
      'Nothing on this device opened this file. You can still share it with an app that can.';

  @override
  String get attachmentMore => 'More';

  @override
  String get attachmentShare => 'Share';

  @override
  String get attachmentDelete => 'Delete';

  @override
  String get attachmentDeleteQuestion => 'Delete this attachment?';

  @override
  String get attachmentDeleteBody =>
      'The file is stored in this database and nowhere else. Deleting it here removes it for good.';

  @override
  String get attachmentPositionExif => 'Position taken from the photo';

  @override
  String get attachmentPositionPicked => 'Position chosen on the map';

  @override
  String get attachmentPositionDevice =>
      'Your position when the photo was taken';

  @override
  String get attachmentPositionNotFound =>
      'Your position could not be determined accurately enough for this photo. You can set it by hand.';

  @override
  String get attachmentPositionNone => 'No position';

  @override
  String get attachmentPositionSet => 'Place on map';

  @override
  String get attachmentPositionClear => 'Remove position';

  @override
  String get photosSection => 'Photos';

  @override
  String get photoLocationTitle => 'Read where a photo was taken';

  @override
  String get photoLocationSubtitle =>
      'Android hides where a photo was taken unless you allow it. Turning this on asks for that permission; with it off, a photo you choose is attached without its place even where Android would hand it over. A photo taken with “Take photo” gets its place from your location instead.';

  @override
  String get photoLocationStillGranted =>
      'Photos will be attached without their place. Android keeps the permission until you revoke it in the system settings.';

  @override
  String get photoLocationDenied =>
      'Android did not allow it. Photos are attached with no place, and you can set the position by hand.';

  @override
  String get photoLocationBlocked =>
      'Android will not ask again. It can still be allowed on this app\'s page in the system settings.';

  @override
  String get photoLocationOpenSettings => 'Open settings';

  @override
  String get attachmentPhotoOpenFailed => 'That file could not be opened.';

  @override
  String get pdfSectionPhotos => 'Photos';

  @override
  String pdfPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String get pdfPhotoUnnamed => 'Photo';

  @override
  String get attachmentSaved => 'File saved.';

  @override
  String get attachmentsTripTitle => 'Trip documents';

  @override
  String get attachmentsTripAdd => 'Add trip document';

  @override
  String get galleryTitle => 'Photos';

  @override
  String get galleryPrevious => 'Previous photo';

  @override
  String get galleryNext => 'Next photo';

  @override
  String get coverSet => 'Use as trip cover';

  @override
  String get coverRemove => 'Remove as trip cover';

  @override
  String photosCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String documentsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
    );
    return '$_temp0';
  }

  @override
  String get documentsTitle => 'Documents';

  @override
  String get photosTitle => 'Photos';

  @override
  String get routePlanTitle => 'Plan route';

  @override
  String get routePlanHintStart => 'Tap the map to set the start.';

  @override
  String get routePlanHintNext => 'Tap the map to set the next point.';

  @override
  String routePlanHintEnd(String name) {
    return 'Tap the map where $name is.';
  }

  @override
  String get routePlanStraightHint =>
      'Drawn as a straight line between your points.';

  @override
  String get routePlanRouting => 'Finding the route…';

  @override
  String get routePlanPlusFerry => '+ ferry';

  @override
  String get routePlanStartTime => 'Start time';

  @override
  String routePlanStartsAt(String time) {
    return 'Start $time';
  }

  @override
  String get routeProfileFoot => 'On foot';

  @override
  String get routeProfileBike => 'Bike';

  @override
  String get routeProfileRoadBike => 'Road bike';

  @override
  String get routeProfileGravelBike => 'Gravel bike';

  @override
  String get routeProfileMountainBike => 'Mountain bike';

  @override
  String get routeProfileCar => 'Car';

  @override
  String get routeModeSki => 'Ski';

  @override
  String get routeModeStraight => 'Straight line';

  @override
  String get routePlanLoadingPistes => 'Loading pistes and lifts…';

  @override
  String get routePace => 'Pace:';

  @override
  String get routePaceLeisurely => 'leisurely';

  @override
  String get routePaceEasy => 'easy';

  @override
  String get routePaceAverage => 'average';

  @override
  String get routePaceBrisk => 'brisk';

  @override
  String get routePaceFast => 'fast';

  @override
  String routePaceFoot(String speed, int ascent) {
    return '$speed km/h, $ascent m up an hour';
  }

  @override
  String routePaceSki(String speed) {
    return 'descents at $speed km/h';
  }

  @override
  String routePaceShare(int percent) {
    return '$percent % of the estimated speed';
  }

  @override
  String get routeProfileRun => 'Run';

  @override
  String routePaceKmh(String speed) {
    return '$speed km/h';
  }

  @override
  String routePaceMinPerKm(String pace) {
    return '$pace min/km';
  }

  @override
  String routePacePercent(int percent) {
    return '$percent %';
  }

  @override
  String get routePaceOwn => 'Own pace…';

  @override
  String get routePaceOwnFoot => 'Walking speed on the flat';

  @override
  String get routePaceOwnRun => 'Pace on the flat';

  @override
  String get routePaceOwnSki => 'Speed on descents';

  @override
  String get routePaceOwnShare => 'Share of the estimated speed';

  @override
  String routePaceOutOfRange(String low, String high) {
    return 'Choose a pace between $low and $high.';
  }

  @override
  String get routeSkiDifficulty => 'Pistes:';

  @override
  String get routeSkiUpToEasy => 'easy only';

  @override
  String get routeSkiUpToIntermediate => 'up to intermediate';

  @override
  String get routeSkiUpToAdvanced => 'up to difficult';

  @override
  String get routeSkiAllPistes => 'all';

  @override
  String get routeSkiWithFreeride => 'all, and freeride routes';

  @override
  String get routeSkiReload => 'Reload pistes and lifts';

  @override
  String get routePisteGreen => 'Green';

  @override
  String get routePisteBlue => 'Blue';

  @override
  String get routePisteRed => 'Red';

  @override
  String get routePisteBlack => 'Black';

  @override
  String get routePisteYellow => 'Yellow';

  @override
  String get routePisteExtreme => 'Extreme';

  @override
  String get routeFailureUnreachable => 'Couldn\'t reach the routing service.';

  @override
  String get routeFailureNoRoute => 'No route found between these points.';

  @override
  String get routeFailureGaveUp =>
      'The routing service gave up because the search took too long. Add a waypoint in between or try again later.';

  @override
  String get routeFailureFailed =>
      'The routing service answered with an error.';

  @override
  String get routeFailureBusy =>
      'The service is busy. Try again in a few minutes.';

  @override
  String get routeFailureTooLarge =>
      'This ski section spans too large an area. Name a waypoint along it to split it.';

  @override
  String get routeWaypointTitle => 'Waypoint';

  @override
  String get routeWaypointName => 'Name';

  @override
  String get routeWaypointAsPlace => 'Add to the plan as a place';

  @override
  String get routeWaypointStay => 'Stay';

  @override
  String get routeWaypointStayHours => 'Hours';

  @override
  String get routeWaypointStayMinutes => 'Minutes';

  @override
  String routePointStay(String duration) {
    return '$duration stay';
  }

  @override
  String get routeWaypointRemove => 'Remove point';

  @override
  String get routeWaypointMove => 'Move point';

  @override
  String get routePlanMoveHint => 'Tap the map where the point should go.';

  @override
  String get routeSectionTitle => 'Section';

  @override
  String get routeSectionAddPoint => 'Add a point here';

  @override
  String get routePlanPoints => 'Points';

  @override
  String get routePlanPointsHint => 'Drag a point to change the order.';

  @override
  String get routePointStart => 'Start';

  @override
  String get routeEdit => 'Edit route';

  @override
  String get elevationProfile => 'Elevation profile';

  @override
  String get routeEditUnavailable =>
      'This route can\'t be opened in the planner. It may have been planned with a newer version of the app.';

  @override
  String get routeEditWhich =>
      'This group holds more than one route. Pick the one to edit.';

  @override
  String get trackSourceDrawn => 'Drawn by hand';

  @override
  String get attributionBrouter => 'Routes by BRouter';

  @override
  String get attributionOverpass => 'Pistes and lifts via the Overpass API';

  @override
  String get attributionMapterhorn => 'Heights from Mapterhorn';

  @override
  String get attributionFixTheMap => 'Report a map error';

  @override
  String get mapSection => 'Map';

  @override
  String get tileServer => 'Own tile server';

  @override
  String get tileServerNone =>
      'None. A server set here becomes one more map style.';

  @override
  String tileServerHint(String example) {
    return 'A tile address, e.g. $example';
  }

  @override
  String tileServerInvalid(String example) {
    return 'That isn\'t a tile address. It starts with https:// or http:// and names the tile like $example.';
  }

  @override
  String get tileServerRemove => 'Remove the tile server';

  @override
  String get connectionSearchSection => 'Connection search';

  @override
  String get transitServer => 'Connection server';

  @override
  String get transitServerHint =>
      'A MOTIS server, e.g. https://motis.example.org';

  @override
  String get serverOffLimits =>
      'Its operator doesn\'t allow apps to use that server.';

  @override
  String get routePlannerSection => 'Route planner';

  @override
  String get routingServer => 'Routing server';

  @override
  String get routingServerAddress => 'Address';

  @override
  String get routingServerHint =>
      'A BRouter server, e.g. https://brouter.example.org/brouter';

  @override
  String routingServerDefault(String url) {
    return '$url (default)';
  }

  @override
  String get routingServerInvalid =>
      'That isn\'t the address of a server. It starts with https:// or http://.';

  @override
  String get routingServerReset => 'Use the default server';

  @override
  String get overpassServer => 'Piste and lift data';

  @override
  String get overpassServerHint =>
      'An Overpass API server, e.g. https://overpass.example.org/api/interpreter';

  @override
  String get terrainServer => 'Height data';

  @override
  String get terrainServerHint =>
      'A server with terrain tiles laid out like Mapterhorn\'s, e.g. https://tiles.example.org';

  @override
  String get routePlanUseMyLocation => 'Next point at my position';

  @override
  String get modeGondola => 'Gondola / cable car';

  @override
  String get modeChairLift => 'Chairlift';

  @override
  String get modeDragLift => 'Drag lift';
}
