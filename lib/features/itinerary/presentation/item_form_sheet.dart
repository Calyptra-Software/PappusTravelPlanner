import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/date_format.dart';
import '../../../core/format/money_format.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/note_field.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/tables.dart';
import '../../../data/repositories/trip_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../../attachments/attachment_flow.dart';
import '../../attachments/camera_flow.dart';
import '../../attachments/widgets/attachments_field.dart';
import '../../map/map_features.dart';
import '../../map/track_import_flow.dart';
import '../../map/widgets/item_color_field.dart';
import '../../map/widgets/track_field.dart';
import '../../map/presentation/map_picker_screen.dart';
import '../../route_planner/domain/tour.dart';
import '../../route_planner/presentation/saved_route.dart';
import '../../trips/planned_journey.dart';
import '../../trips/widgets/routine_day_field.dart';
import '../../costs/application/cost_providers.dart';
import '../../costs/application/currency_providers.dart';
import '../../costs/presentation/cost_chip.dart';
import '../../costs/presentation/cost_form_sheet.dart';
import '../../transport_search/presentation/connection_search_sheet.dart';
import '../../transport_search/presentation/journey_destination.dart';
import '../../transport_search/presentation/search_seed.dart';
import '../application/item_clipboard.dart';
import '../application/itinerary_providers.dart';
import '../application/transport_mode_providers.dart';
import '../entry_times.dart';
import '../leg_clocks.dart';
import '../live_items.dart';
import '../time_zone_catalog.dart';
import '../widgets/transport_mode.dart';
import 'leg_time_zones_sheet.dart';

/// Opens the add/edit sheet for an itinerary item and persists on save.
Future<void> showItemFormSheet(
  BuildContext context, {
  required int tripId,
  required ItemKind kind,
  DateTime? day,
  ItineraryItem? existing,
  String? defaultFromLocation,
  int? latestTime,
  int? alternativeId,
  bool intoRoutine = false,
}) {
  return showAppSheet<void>(
    context,
    builder: (context) => ItemFormSheet(
      tripId: tripId,
      kind: existing?.kind ?? kind,
      day: day,
      existing: existing,
      defaultFromLocation: defaultFromLocation,
      latestTime: latestTime,
      alternativeId: alternativeId,
      intoRoutine: intoRoutine,
    ),
  );
}

class ItemFormSheet extends ConsumerStatefulWidget {
  const ItemFormSheet({
    super.key,
    required this.tripId,
    required this.kind,
    this.day,
    this.existing,
    this.defaultFromLocation,
    this.latestTime,
    this.alternativeId,
    this.intoRoutine = false,
  });

  final int tripId;
  final ItemKind kind;
  final DateTime? day;

  /// Whether this entry is being added to a routine. Only the connection search
  /// cares: a timetable exists on real dates, and a routine's day is not one —
  /// see `ConnectionSearchSheet.intoRoutine`.
  final bool intoRoutine;
  final ItineraryItem? existing;

  /// When set, a new entry is planned inside this option of a decision rather
  /// than directly on the day. Ignored when editing (an item's option is changed
  /// from the decision's card, not here).
  final int? alternativeId;

  /// Pre-fills the "from" field when adding a new transport leg, so the day's
  /// current location isn't typed again. Ignored when editing.
  final String? defaultFromLocation;

  /// Where the day (or the option) leaves off, in minutes ([lastTimeOfDay]):
  /// an empty planned time is picked from there, and a connection searched
  /// before one is set departs from there. Ignored when editing.
  final int? latestTime;

  @override
  ConsumerState<ItemFormSheet> createState() => _ItemFormSheetState();
}

class _ItemFormSheetState extends ConsumerState<ItemFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _fromController = TextEditingController();
  final _toController = TextEditingController();
  final _notesController = TextEditingController();

  late DateTime _date;
  final _times = <_TimeSlot, int?>{};

  /// How many days after [_date] the entry ends — see
  /// `ItineraryItems.endDayOffset`. Suggested as 1 the moment the times say the
  /// end comes before the start, and changed by hand beyond that.
  int _endDayOffset = 0;

  /// Whether [_endDayOffset] is the form's own suggestion rather than the
  /// user's word, so that time zones which explain the times may take it back.
  bool _endDaySuggested = false;

  /// The time zones set in this form, once [_zonesEdited]: null after they were
  /// removed. Until then the entry's own stand — see [_zones].
  LegZones? _editedZones;
  bool _zonesEdited = false;

  /// Whether the times are being entered or changed, not merely looked at: when
  /// the form asks about another time zone at the destination.
  late bool _timesTouched = widget.existing == null;

  /// Whether a save was refused because the end comes before the start on the
  /// day given — said under the end-day field, which is where it is corrected.
  bool _endBeforeStart = false;

  /// The selected transport mode's row id, or null before the modes have loaded
  /// (a default is filled in once they do) or when there are somehow none.
  int? _mode;

  /// Where this entry is, as the form currently holds it: one position for a
  /// place, two for a leg. Null means "not known", which is the honest state for
  /// anything the user has not pointed at and the router never told us about.
  ///
  /// The app never derives these from the names beside them — which Rahlstedt was
  /// meant is the user's answer, not a guess this form should make.
  _Coordinates? _position;
  _Coordinates? _fromPosition;
  _Coordinates? _toPosition;

  /// The color this entry is drawn in on the map, or null for the trip's own
  /// accent — which is what an entry nobody has colored means. The only field
  /// here that is about how the entry is *drawn* rather than what it is.
  int? _colorValue;

  /// Whether the map draws the straight segment between a leg's ends. Written
  /// the moment its eye is pressed, as a stored line's is — the two sit in one
  /// list and must not behave differently — and held here as well, so a save
  /// cannot put back the value the form opened with.
  TrackDisplay _chordDisplay = TrackDisplay.auto;

  /// The entry this form edits: the one it was opened on, or the one it has
  /// since added — see [_addAndStay]. Null while a new entry is still only a
  /// form.
  ItineraryItem? _existing;

  /// Whether [_addAndStay] is under way, so a second tap cannot add the entry
  /// twice.
  bool _adding = false;

  bool get _isTransport => widget.kind == ItemKind.transport;
  bool get _isEditing => _existing != null;

  /// Whether the leg being edited can be **replaced** by a searched connection —
  /// which is how a hand-entered leg, carrying only station names, becomes a real
  /// one: the form's search opens on those names and the user picks the stations.
  ///
  /// Only a leg standing on its own. A grouped leg is one leg of a run, and a run
  /// is looked up whole, from the journey sheet on its label — replacing one leg
  /// of a shared-ticket journey from inside an edit form would be a different
  /// (and unasked-for) operation.
  ///
  /// A routine's leg included: `intoRoutine` rides along to the search, which then
  /// asks a real date and lays the answer back onto the plan day, exactly as
  /// adding a connection to a routine does.
  bool get _canReplaceLeg =>
      _isEditing && _isTransport && _existing!.groupId == null;

  @override
  void initState() {
    super.initState();
    final existing = _existing = widget.existing;
    _date = normalizeDay(existing?.date ?? widget.day ?? DateTime.now());
    if (existing != null) {
      _titleController.text = existing.title ?? '';
      _locationController.text = existing.location ?? '';
      _fromController.text = existing.fromLocation ?? '';
      _toController.text = existing.toLocation ?? '';
      _notesController.text = existing.notes ?? '';
      _times[_TimeSlot.plannedStart] = existing.startMinutes;
      _times[_TimeSlot.plannedEnd] = existing.endMinutes;
      _times[_TimeSlot.actualStart] = existing.actualStartMinutes;
      _times[_TimeSlot.actualEnd] = existing.actualEndMinutes;
      _endDayOffset = existing.endDayOffset;
      _mode = existing.mode;
      _position = _Coordinates.of(existing.lat, existing.lon);
      _fromPosition = _Coordinates.of(existing.fromLat, existing.fromLon);
      _toPosition = _Coordinates.of(existing.toLat, existing.toLon);
      _colorValue = existing.colorValue;
      _chordDisplay = existing.chordDisplay;
    } else if (_isTransport) {
      _fromController.text = widget.defaultFromLocation ?? '';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _fromController.dispose();
    _toController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 5),
      lastDate: DateTime(_date.year + 10),
    );
    if (picked != null) setState(() => _date = normalizeDay(picked));
  }

  /// Where the day leaves off, for a form opened on a new entry only (one
  /// saved by `_addAndStay` keeps it).
  int? get _latestTime => widget.existing == null ? widget.latestTime : null;

  Future<void> _pickTime(_TimeSlot slot) async {
    // An empty time starts from its counterpart on the other axis: an actual
    // time from the plan it is being corrected against, a planned one from what
    // was recorded (a plan filled in after an imported recording) — either way
    // usually only minutes away, where the current time is any distance off.
    // A planned time with neither goes on from where the day leaves off, as
    // the route planner's start does; an actual one is most often entered as
    // it happens, so it opens on the current time.
    final current =
        _times[slot] ??
        _times[slot.counterpart] ??
        (slot.isPlanned ? _latestTime : null);
    final initial = current != null
        ? TimeOfDay(hour: current ~/ 60, minute: current % 60)
        : TimeOfDay.now();
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() {
        _times[slot] = picked.hour * 60 + picked.minute;
        // 22:14 to 07:12 is a night train, not a typo: an end before its start
        // on the same day has one reading that is not an error, so it is
        // offered — visibly, in the end-day field, where it can be taken back.
        // Never the other way round: a later end may be meant for a later day
        // all the same (a 25-hour journey), and only the user knows that.
        if (_endDayOffset == 0 && endsBeforeStart(_elapsedTimes)) {
          _endDayOffset = 1;
          _endDaySuggested = true;
        }
        _timesTouched = true;
        _endBeforeStart = false;
      });
    }
  }

  /// The form's times on the entry's minute line, as they would be saved.
  EntryTimes get _entryTimes => _entryTimesEnding(_endDayOffset);

  EntryTimes _entryTimesEnding(int endDayOffset) => entryTimes(
    startMinutes: _times[_TimeSlot.plannedStart],
    endMinutes: _times[_TimeSlot.plannedEnd],
    endDayOffset: endDayOffset,
    actualStartMinutes: _times[_TimeSlot.actualStart],
    actualEndMinutes: _times[_TimeSlot.actualEnd],
  );

  /// The clocks of the leg's ends, where it was given time zones that still
  /// hold.
  LegClocks? get _clocks => _clocksOf(_zones);

  LegClocks? _clocksOf(LegZones? zones) => LegClocks.of(
    date: _date,
    fromTimeZone: zones?.from,
    toTimeZone: zones?.to,
  );

  /// The time zones of the leg's ends as the form holds them: the ones set
  /// here, else the entry's own for as long as they still hold.
  LegZones? get _zones {
    if (!_isTransport) return null;
    if (_zonesEdited) return _editedZones;
    final base = _current;
    final (from, to) = (base?.fromTimeZone, base?.toTimeZone);
    return !_keepsZones || from == null || to == null
        ? null
        : (from: from, to: to);
  }

  /// The end day once the leg's clocks are [clocks]: the form's own "next day"
  /// is taken back where they explain the times, and suggested where they no
  /// longer do. A day the user set stays, but for the day before, which only a
  /// leg with two clocks can end on.
  int _endDayWith(LegClocks? clocks) {
    if (!_hasEnd) return _endDayOffset;
    var offset = _endDaySuggested && _endDayOffset == 1 ? 0 : _endDayOffset;
    if (clocks == null && offset < 0) offset = 0;
    return offset == 0 &&
            endsBeforeStart(elapsedTimes(_entryTimesEnding(0), clocks))
        ? 1
        : offset;
  }

  void _setZones(LegZones? zones) => setState(() {
    _zonesEdited = true;
    _editedZones = zones;
    final offset = _endDayWith(_clocks);
    _endDaySuggested =
        offset == 1 && (_endDaySuggested || _endDayOffset != offset);
    _endDayOffset = offset;
    _endBeforeStart = false;
  });

  /// How long the leg is planned to take with the clocks [clocks], ending
  /// [endDayOffset] days on, or null while that cannot be said.
  int? _plannedDuration(LegClocks? clocks, int endDayOffset) {
    final times = elapsedTimes(_entryTimesEnding(endDayOffset), clocks);
    final (start, end) = (times.plannedStart, times.plannedEnd);
    return start == null || end == null || end < start ? null : end - start;
  }

  /// Opens the time zones of the leg's ends. [destinationFirst] starts with the
  /// question the hint asks, and shows both ends once it is answered.
  Future<void> _editZones({bool destinationFirst = false}) async {
    final l10n = AppLocalizations.of(context);
    String? named(String? text) =>
        text == null || text.trim().isEmpty ? null : text.trim();

    final items = await ref.read(repositoryProvider).itemsFor(widget.tripId);
    if (!mounted) return;
    final others = [
      for (final item in items)
        if (item.id != _existing?.id) item,
    ];
    final used = {
      for (final item in others) ...[?item.fromTimeZone, ?item.toTimeZone],
    };
    final device =
        deviceTimeZone(
          preferred: used,
          countryCodes: [
            for (final locale
                in WidgetsBinding.instance.platformDispatcher.locales)
              ?locale.countryCode,
          ],
        ) ??
        'UTC';

    final current = _zones;
    LegZones zones;
    String? fromName;
    String? toName;
    if (current != null) {
      zones = current;
      // Zones chosen here are the user's own words; the entry's may be the
      // router's, which name another city.
      if (!_zonesEdited) {
        fromName = named(_fromController.text);
        toName = named(_toController.text);
      }
    } else {
      final branch = _current?.alternativeId ?? widget.alternativeId;
      final last = lastZonedLegBefore(
        liveItems(others, {
          ...ref.read(chosenBranchIdsProvider(widget.tripId)),
          ?branch,
        }),
        _date,
        _times[_TimeSlot.plannedStart],
      );
      final from = last?.toTimeZone ?? device;
      zones = (from: from, to: from);
      fromName = toName = named(last?.toLocation);
    }

    // Read with some clock even for a zone this build does not know.
    DateTime departure(LegZones zones) =>
        (_clocksOf(zones) ?? _clocksOf((from: 'UTC', to: 'UTC'))!).departure(
          _times[_TimeSlot.plannedStart] ?? kMinutesPerDay ~/ 2,
        );
    final usedZones = {...used, device}.toList();

    if (destinationFirst) {
      final to = await pickTimeZone(
        context,
        title: l10n.timeZoneTo,
        at: departure(zones),
        selected: zones.to,
        usedZones: usedZones,
      );
      if (to == null || !mounted) return;
      if (to != zones.to) toName = null;
      zones = (from: zones.from, to: to);
    }
    final picked = await showLegTimeZonesSheet(
      context,
      initial: zones,
      fromName: fromName,
      toName: toName,
      usedZones: usedZones,
      departure: departure,
      preview: (zones) {
        final clocks = _clocksOf(zones);
        final endDay = _endDayWith(clocks);
        final minutes = _plannedDuration(clocks, endDay);
        if (minutes == null) return null;
        final range = formatTimeRange(
          _times[_TimeSlot.plannedStart],
          _times[_TimeSlot.plannedEnd],
          endDayOffset: endDay,
        );
        return '$range · ${formatDurationHm(minutes)}';
      },
    );
    if (picked == null || !mounted || picked == current) return;
    // One zone at both ends says nothing the leg does not say without it.
    _setZones(picked.from == picked.to ? null : picked);
  }

  /// Whether to ask about another time zone at the destination: for a flight,
  /// and for an arrival earlier in the day than the departure, which may be
  /// either a night on the way or another clock.
  bool _asksForZones(List<TransportModeRow> modes) {
    if (!_isTransport || !_timesTouched || _zones != null) return false;
    final mode = modes.where((m) => m.id == _mode).firstOrNull;
    if (mode?.builtinKey == TransportMode.flight.name) return true;
    final start = _times[_TimeSlot.plannedStart];
    final end = _times[_TimeSlot.plannedEnd];
    return start != null && end != null && end < start && _endDayOffset <= 1;
  }

  /// The zones the leg was given, or the question whether it has any. Null for
  /// a leg that stays on one clock, which has nothing to say about it.
  Widget? _zoneLine(AppLocalizations l10n) {
    final zones = _zones;
    if (zones == null) {
      final modes = ref.watch(transportModesProvider).value ?? const [];
      if (!_asksForZones(modes)) return null;
      return TextButton.icon(
        onPressed: () => _editZones(destinationFirst: true),
        icon: const Icon(Icons.public),
        label: Text(l10n.timeZoneHint),
      );
    }
    // How far the clock is put forward or back on the way.
    final ahead = -(_clocks?.shift(start: _times[_TimeSlot.plannedStart]) ?? 0);
    if (ahead == 0 && !_zonesEdited) return null;

    final language = Localizations.localeOf(context).languageCode;
    String name(TextEditingController end, String zone) {
      final text = end.text.trim();
      return text.isEmpty ? timeZoneCity(zone, language) : text;
    }

    final change = ahead == 0
        ? ''
        : ' (${ahead > 0 ? '+' : '\u2212'}${formatDurationHm(ahead.abs())})';
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: _editZones,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.public, size: 18),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: Listenable.merge([
                        _fromController,
                        _toController,
                      ]),
                      builder: (context, _) => Text(
                        '${name(_fromController, zones.from)} → '
                        '${name(_toController, zones.to)}$change',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: l10n.timeZonesRemove,
          icon: const Icon(Icons.close),
          onPressed: () => _setZones(null),
        ),
      ],
    );
  }

  /// The heading of the planned times. A leg's says how long it takes, which
  /// is where a wrong time zone shows, and opens its time zones.
  Widget _plannedHeading(AppLocalizations l10n) {
    final style = Theme.of(context).textTheme.labelLarge;
    if (!_isTransport) return Text(l10n.plannedTimes, style: style);
    final minutes = _plannedDuration(_clocks, _endDayOffset);
    return Row(
      children: [
        Expanded(
          child: Text(
            [
              l10n.plannedTimes,
              if (minutes != null) formatDurationHm(minutes),
            ].join(' · '),
            style: style,
          ),
        ),
        IconButton(
          tooltip: l10n.timeZones,
          icon: const Icon(Icons.public),
          onPressed: _editZones,
        ),
      ],
    );
  }

  /// [_entryTimes] on one clock, on which an end before its start is one.
  EntryTimes get _elapsedTimes => elapsedTimes(_entryTimes, _clocks);

  /// Whether the entry has an end for the end day to qualify, or already has a
  /// day set — the only cases in which the field says anything.
  bool get _hasEnd =>
      _endDayOffset != 0 ||
      _times[_TimeSlot.plannedEnd] != null ||
      _times[_TimeSlot.actualEnd] != null;

  /// Which day the entry ends on, as a count from its own day with two steps.
  ///
  /// A count and not a date picker, because it is one: a routine has no dates
  /// to pick from, and a night train is "the next day" whatever the calendar
  /// says. The date is spelled out beside it where there is one, so the count
  /// never has to be worked out in anyone's head.
  Widget _endDayField(AppLocalizations l10n, String localeName) {
    final theme = Theme.of(context);
    final count = _endDayOffset == 0
        ? l10n.endDaySame
        : _endDayOffset < 0
        ? l10n.endDayBefore
        : l10n.endDayLater(_endDayOffset);
    final text = widget.intoRoutine || _endDayOffset == 0
        ? count
        : '$count · ${formatDay(addDays(_date, _endDayOffset), localeName)}';
    return InputDecorator(
      decoration: InputDecoration(
        labelText: _isTransport ? l10n.endDayArrives : l10n.endDayEnds,
        prefixIcon: const Icon(Icons.event_available, size: 18),
        errorText: _endBeforeStart ? l10n.endBeforeStart : null,
        errorMaxLines: 2,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Row(
        children: [
          Expanded(child: Text(text)),
          IconButton(
            tooltip: l10n.endDayEarlier,
            icon: const Icon(Icons.remove),
            // The day before only for a leg with two clocks: over the date line
            // an arrival can fall there.
            onPressed: _endDayOffset <= (_clocks == null ? 0 : -1)
                ? null
                : () => setState(() {
                    _endDayOffset--;
                    _endDaySuggested = false;
                    _endBeforeStart = false;
                  }),
          ),
          IconButton(
            tooltip: l10n.endDayLaterButton,
            icon: const Icon(Icons.add),
            color: theme.colorScheme.primary,
            onPressed: () => setState(() {
              _endDayOffset++;
              _endDaySuggested = false;
              _endBeforeStart = false;
            }),
          ),
        ],
      ),
    );
  }

  /// The two time fields of one row — planned or actual. Both rows carry the
  /// same pair of labels (a leg departs and arrives, a place starts and ends);
  /// the heading above them says whether they are the plan or what happened.
  Widget _timeRow(AppLocalizations l10n, _TimeSlot start, _TimeSlot end) {
    Widget field(_TimeSlot slot, String label) => Expanded(
      child: _TimeField(
        label: label,
        emptyLabel: l10n.setTime,
        minutes: _times[slot],
        onTap: () => _pickTime(slot),
        onClear: _times[slot] == null
            ? null
            : () => setState(() {
                _times[slot] = null;
                _timesTouched = true;
                _endBeforeStart = false;
                // The last end gone takes its day with it, rather than leaving
                // "next day" standing over an entry that no longer says when
                // it ends.
                if (_times[_TimeSlot.plannedEnd] == null &&
                    _times[_TimeSlot.actualEnd] == null) {
                  _endDayOffset = 0;
                }
              }),
      ),
    );

    return Row(
      children: [
        field(start, _isTransport ? l10n.timeDeparts : l10n.timeStart),
        const SizedBox(width: 12),
        field(end, _isTransport ? l10n.timeArrives : l10n.timeEnd),
      ],
    );
  }

  /// Opens the connection search: to *add* a run when a new leg is being planned,
  /// and to **replace** this one when an existing leg is open.
  ///
  /// Either way the search opens on what the form holds **now**, saved or not:
  /// the ends (an end with a position or a still-valid id filled in, one with
  /// only a name offered as the picker's opening query) and the planned
  /// departure. Typing "Rahlstedt" and then pressing the button is the ordinary
  /// way in, and reading the stored row instead dropped all of it.
  ///
  /// Either way the form behind it has nothing left to do afterwards — a new leg
  /// would be an empty duplicate of what the search wrote, and an edited one no
  /// longer exists — so it closes with the search.
  Future<void> _searchOnline() async {
    final navigator = Navigator.of(context);
    final existing = _existing;
    final replacing = _canReplaceLeg ? plannedJourneyOf([existing!]) : null;
    String? named(TextEditingController c) {
      final text = c.text.trim();
      return text.isEmpty ? null : text;
    }

    final seed = SearchSeed.ofLeg(
      fromName: named(_fromController),
      fromPlaceId: _fromPlaceId,
      fromLat: _fromPosition?.lat,
      fromLon: _fromPosition?.lon,
      toName: named(_toController),
      toPlaceId: _toPlaceId,
      toLat: _toPosition?.lat,
      toLon: _toPosition?.lon,
      departMinutes: _times[_TimeSlot.plannedStart] ?? _latestTime,
    );
    final done = await showConnectionSearchSheet(
      context,
      seed: seed,
      destination: replacing == null
          ? AddToDay(
              tripId: widget.tripId,
              day: _date,
              intoRoutine: widget.intoRoutine,
              // A new leg goes where this form would have put it, which is the
              // option the add button belongs to when it has one. Editing
              // carries none: the leg being replaced keeps its own place, in an
              // option or on the day.
              alternativeId: _isEditing ? null : widget.alternativeId,
            )
          : ReplaceRun(
              tripId: widget.tripId,
              // The day as the *form* holds it, which is where this leg is
              // headed — the field may have been edited since it was opened, and
              // the search should answer for the day the user is now planning.
              day: _date,
              journey: replacing,
              intoRoutine: widget.intoRoutine,
            ),
    );
    if (done && mounted) navigator.pop();
  }

  /// How the route planner would route this entry, when it offers to: an
  /// entry already saved, typed in by hand rather than planned, of a way of
  /// travel the planner knows ([plannerModeForEntry]). A mode the user made
  /// is walked, as no mode is.
  SectionMode? _routeModeAmong(List<TransportModeRow> modes) {
    final existing = _existing;
    if (!_isEditing || !_isTransport || isPlannedLeg(existing!)) return null;
    final key = modes.where((m) => m.id == _mode).firstOrNull?.builtinKey;
    return plannerModeForEntry(
      key == null ? null : TransportMode.values.asNameMap()[key],
    );
  }

  /// Gives this entry its route in the planner, and closes the form once the
  /// route is saved: the entry it shows has been rewritten, as after a
  /// connection was searched for it.
  ///
  /// What the form holds is saved first, so a note typed a moment ago is
  /// kept with the entry the route keeps, and the planner starts from the
  /// entry as edited: its ends, its start time, its day. A field the form
  /// refuses stops it there, as it stops saving.
  Future<void> _planRoute() async {
    final mode = _routeModeAmong(
      ref.read(transportModesProvider).value ?? const [],
    );
    if (mode == null) return;
    final navigator = Navigator.of(context);
    final repo = ref.read(repositoryProvider);
    final id = await _write();
    if (id == null) return;
    final entry = (await repo.itemsFor(
      widget.tripId,
    )).where((item) => item.id == id).firstOrNull;
    if (entry == null || !mounted) return;
    LatLng? at(double? lat, double? lon) =>
        lat == null || lon == null ? null : LatLng(lat, lon);

    final saved = await planRouteForEntry(
      context,
      ref,
      item: entry,
      mode: mode,
      fromName: entry.fromLocation,
      from: at(entry.fromLat, entry.fromLon),
      toName: entry.toLocation,
      to: at(entry.toLat, entry.toLon),
      startMinutes: entry.startMinutes,
    );
    if (saved && mounted) navigator.pop();
  }

  /// Re-reads this entry's coordinates after an import wrote them.
  ///
  /// The import has to write straight to the row — it places the *other*
  /// entries' ends in the same transaction — so for the one entry whose form is
  /// open there are briefly two writers. Without this the form would still hold
  /// the values from before and put them back on save, which is how an import
  /// across two legs left the one it was started from with no coordinates at
  /// all while the other was correct.
  Future<void> _reloadPositions() async {
    final fresh = await _stored(_existing!.id);
    if (fresh == null || !mounted) return;
    setState(() {
      _position = _Coordinates.of(fresh.lat, fresh.lon);
      _fromPosition = _Coordinates.of(fresh.fromLat, fresh.fromLon);
      _toPosition = _Coordinates.of(fresh.toLat, fresh.toLon);
    });
  }

  Future<void> _save() async {
    if (await _write() != null && mounted) Navigator.of(context).pop();
  }

  /// Adds the new entry and keeps the form open on it, now as its edit form,
  /// and answers its id: null when a field refused, or while an earlier call is
  /// still adding it.
  ///
  /// What the sections below the note do hangs off the entry's row (an
  /// expense, a file, a track, a decision), and a new entry has none until it
  /// is added. So a new entry's form offers their buttons all the same, and
  /// the first one pressed adds the entry before doing what it says, as
  /// planning a route saves the form first. From then on the form is the one
  /// the entry would have been reopened in: *Save* instead of *Add*, the
  /// delete button, and the sections themselves.
  Future<int?> _addAndStay() async {
    if (_adding) return null;
    _adding = true;
    try {
      final id = await _write();
      if (id == null) return null;
      final added = await _stored(id);
      if (added == null || !mounted) return null;
      setState(() => _existing = added);
      return id;
    } finally {
      _adding = false;
    }
  }

  /// Writes what the form holds, and answers the entry's id, or null while a
  /// field is refused.
  Future<int?> _write() async {
    if (!_formKey.currentState!.validate()) return null;
    // An end before its start is refused rather than saved: everything that
    // measures the entry would read it as a moment at its start, which is how a
    // night train used to vanish from "you are here" the minute it left.
    if (endsBeforeStart(_elapsedTimes)) {
      setState(() => _endBeforeStart = true);
      return null;
    }
    // No end, no end day: a count of days after nothing would say the entry
    // ends on a day without saying when, and it would still widen the plan.
    final hasEndTime =
        _times[_TimeSlot.plannedEnd] != null ||
        _times[_TimeSlot.actualEnd] != null;
    final endDayOffset = hasEndTime ? _endDayOffset : 0;
    final repo = ref.read(repositoryProvider);
    final title = _titleController.text.trim();
    final location = _locationController.text.trim();
    final from = _fromController.text.trim();
    final to = _toController.text.trim();
    final notes = _notesController.text.trim();

    String? nullIfEmpty(String v) => v.isEmpty ? null : v;

    if (_isEditing) {
      // Saving is a **full-row** replace (`ItineraryDao.updateItem`), so every
      // column the form does not show still has to be written back. The row is
      // therefore edited with `copyWith` from the row as it stands rather than
      // listed field by field: a column nobody remembers to name is then kept,
      // where naming them all wrote null for the one that was forgotten — which
      // is how editing an imported leg used to silently drop the stops it calls
      // at and the ids its journey was searched by.
      //
      // The row as stored, not as the live list last showed it: an act from
      // the sections below the note may have changed it a moment ago (made
      // it one side of a decision, say), and a replace from a list the stream
      // has not refreshed yet would undo it.
      final base = await _stored(_existing!.id) ?? _current!;
      await repo.updateItem(
        base.copyWith(
          date: _date,
          kind: widget.kind,
          title: Value(nullIfEmpty(title)),
          startMinutes: Value(_times[_TimeSlot.plannedStart]),
          endMinutes: Value(_times[_TimeSlot.plannedEnd]),
          actualStartMinutes: Value(_times[_TimeSlot.actualStart]),
          actualEndMinutes: Value(_times[_TimeSlot.actualEnd]),
          endDayOffset: endDayOffset,
          notes: Value(nullIfEmpty(notes)),
          location: Value(_isTransport ? null : nullIfEmpty(location)),
          mode: Value(_isTransport ? _mode : null),
          fromLocation: Value(_isTransport ? nullIfEmpty(from) : null),
          toLocation: Value(_isTransport ? nullIfEmpty(to) : null),
          // The positions the form *does* edit now, one per end of a leg and
          // one for a place.
          lat: Value(_isTransport ? null : _position?.lat),
          lon: Value(_isTransport ? null : _position?.lon),
          fromLat: Value(_isTransport ? _fromPosition?.lat : null),
          fromLon: Value(_isTransport ? _fromPosition?.lon : null),
          toLat: Value(_isTransport ? _toPosition?.lat : null),
          toLon: Value(_isTransport ? _toPosition?.lon : null),
          // How the entry is drawn on the map. Not cleared for either kind: a
          // place and a leg are both drawn there, so both keep their color.
          colorValue: Value(_colorValue),
          chordDisplay: _isTransport ? _chordDisplay : TrackDisplay.auto,
          // Everything else a leg carries but the form does not edit — the
          // source trip id the live-times refresh needs, the stops in between —
          // rides along untouched, and is cleared only on an
          // entry that is no longer a leg. Direction/platform live in notes,
          // which the form does edit.
          //
          // The endpoint **ids** are the exception: they say how the router
          // addresses that end, so an end the user has just moved somewhere else
          // no longer has one. Keeping it would be worse than dropping it — the
          // id wins over the coordinates in `PlannedJourney`, so a re-search
          // would quietly set off from the old station. Dropped only when the
          // position actually changed; saving a leg without touching its map
          // keeps everything it arrived with.
          sourceTripId: Value(_isTransport ? base.sourceTripId : null),
          fromPlaceId: Value(_isTransport ? _fromPlaceId : null),
          toPlaceId: Value(_isTransport ? _toPlaceId : null),
          // Moved to another place, an end may be in another zone.
          // Zones set in this form hold wherever its ends are now.
          fromTimeZone: Value(
            _zonesEdited
                ? _editedZones?.from
                : _keepsZones
                ? base.fromTimeZone
                : null,
          ),
          toTimeZone: Value(
            _zonesEdited
                ? _editedZones?.to
                : _keepsZones
                ? base.toTimeZone
                : null,
          ),
          stopovers: Value(_isTransport ? base.stopovers : null),
          runStops: Value(_isTransport ? base.runStops : null),
        ),
      );
      return base.id;
    } else {
      // An entry planned inside an option is ordered within that option; one on
      // the day is ordered among the day's blocks.
      final alternativeId = widget.alternativeId;
      final sortOrder = alternativeId != null
          ? await repo.nextSortOrderInAlternative(alternativeId)
          : await repo.nextSortOrder(widget.tripId, _date);
      return repo.addItem(
        ItineraryItemsCompanion.insert(
          tripId: widget.tripId,
          date: _date,
          kind: widget.kind,
          sortOrder: Value(sortOrder),
          alternativeId: Value(alternativeId),
          title: Value(nullIfEmpty(title)),
          startMinutes: Value(_times[_TimeSlot.plannedStart]),
          endMinutes: Value(_times[_TimeSlot.plannedEnd]),
          actualStartMinutes: Value(_times[_TimeSlot.actualStart]),
          actualEndMinutes: Value(_times[_TimeSlot.actualEnd]),
          endDayOffset: Value(endDayOffset),
          notes: Value(nullIfEmpty(notes)),
          location: Value(_isTransport ? null : nullIfEmpty(location)),
          mode: Value(_isTransport ? _mode : null),
          fromLocation: Value(_isTransport ? nullIfEmpty(from) : null),
          toLocation: Value(_isTransport ? nullIfEmpty(to) : null),
          lat: Value(_isTransport ? null : _position?.lat),
          lon: Value(_isTransport ? null : _position?.lon),
          fromLat: Value(_isTransport ? _fromPosition?.lat : null),
          fromLon: Value(_isTransport ? _fromPosition?.lon : null),
          toLat: Value(_isTransport ? _toPosition?.lat : null),
          toLon: Value(_isTransport ? _toPosition?.lon : null),
          fromTimeZone: Value(_zones?.from),
          toTimeZone: Value(_zones?.to),
          colorValue: Value(_colorValue),
        ),
      );
    }
  }

  /// Opens the map on [current] (or, failing that, near whatever else this trip
  /// already knows the position of) and stores what comes back.
  Future<void> _pickPosition({
    required String title,
    required _Coordinates? current,
    required void Function(_Coordinates?) onPicked,
  }) async {
    final picked = await pickPointOnMap(
      context,
      title: title,
      initial: current?.toLatLng(),
      nearby: _tripPoints(),
    );
    if (picked != null) {
      setState(() => onPicked(_Coordinates(picked.latitude, picked.longitude)));
    }
  }

  /// The positions this trip already holds, so the picker opens in the right
  /// part of the world rather than on the null island.
  List<LatLng> _tripPoints() => itemPositions(
    ref.read(itineraryProvider(widget.tripId)).value ?? const [],
    excludingId: _existing?.id,
  );

  /// One position, as a row: what it is, a button to set it on the map, and —
  /// once there is one — a button to take it away again.
  Widget _positionField(
    AppLocalizations l10n, {
    required String label,
    required String pickerTitle,
    required _Coordinates? value,
    required void Function(_Coordinates?) onChanged,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        const Icon(Icons.my_location, size: 18),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodySmall),
              Text(
                value == null
                    ? l10n.coordinatesNone
                    : formatCoordinates(value.toLatLng()),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: value == null
                      ? theme.colorScheme.onSurfaceVariant
                      : null,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: l10n.coordinatesPick,
          icon: const Icon(Icons.map_outlined),
          onPressed: () => _pickPosition(
            title: pickerTitle,
            current: value,
            onPicked: onChanged,
          ),
        ),
        if (value != null)
          IconButton(
            tooltip: l10n.coordinatesClear,
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => onChanged(null)),
          ),
      ],
    );
  }

  /// Whether the position of an end has been changed in this form — the test
  /// that decides whether that end's router id still describes it.
  static bool _moved(double? lat, double? lon, _Coordinates? now) =>
      lat != now?.lat || lon != now?.lon;

  /// The entry being edited as it is *now*, or null for a new one.
  ///
  /// Not [_existing] — that is a snapshot from when the sheet opened or added
  /// the entry, and the item may since have been grouped, turned into a
  /// decision, reordered, or had its live times (and with them its stopovers)
  /// refreshed. Only when it is not (or not yet) in the trip's items does the
  /// snapshot stand in.
  ItineraryItem? get _current {
    final existing = _existing;
    if (existing == null) return null;
    final live = ref.read(itineraryProvider(widget.tripId)).value;
    return live == null
        ? existing
        : live.firstWhere((it) => it.id == existing.id, orElse: () => existing);
  }

  /// The ids the router addressed this leg's ends by, for as long as they still
  /// describe them: an end the form has moved has none (see the save), and a
  /// new leg has none yet. Read by the save and by the search alike, so a
  /// search from an unsaved form addresses each end exactly as saving it would.
  String? get _fromPlaceId {
    final base = _current;
    return base == null || _moved(base.fromLat, base.fromLon, _fromPosition)
        ? null
        : base.fromPlaceId;
  }

  String? get _toPlaceId {
    final base = _current;
    return base == null || _moved(base.toLat, base.toLon, _toPosition)
        ? null
        : base.toPlaceId;
  }

  /// Whether the zones the leg was given still describe its ends: neither has
  /// been moved in this form from where it was.
  bool get _keepsZones {
    final base = _current;
    if (base == null || !_isTransport) return false;
    return (base.fromLat == null ||
            !_moved(base.fromLat, base.fromLon, _fromPosition)) &&
        (base.toLat == null || !_moved(base.toLat, base.toLon, _toPosition));
  }

  /// The entry [id] as the database holds it now, or null once it is gone.
  Future<ItineraryItem?> _stored(int id) async {
    final items = await ref.read(repositoryProvider).itemsFor(widget.tripId);
    return items.where((item) => item.id == id).firstOrNull;
  }

  /// Does [act] on this entry, adding it first while it is new.
  Future<void> _onEntry(Future<void> Function(int id) act) async {
    final id = _existing?.id ?? await _addAndStay();
    if (id == null || !mounted) return;
    await act(id);
  }

  /// What a new entry's form offers below the note: the buttons of the
  /// sections an existing entry shows there, each adding the entry before it
  /// does what it says ([_onEntry]). The sections themselves take over once it
  /// is added.
  ///
  /// Not grouping, moving or copying: a new entry is added at the end of its
  /// list, so there is no next entry to group it with, and the others are acts
  /// on an entry that is already in the plan.
  Widget _newEntrySections(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final hintStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget addFiles(AttachmentKind kind) => TextButton.icon(
      onPressed: () => _onEntry(
        (id) => addAttachments(context, ref, itemId: id, kind: kind),
      ),
      icon: Icon(
        kind == AttachmentKind.photo
            ? Icons.add_photo_alternate_outlined
            : Icons.attach_file,
      ),
      label: Text(
        kind == AttachmentKind.photo
            ? l10n.attachmentsAddPhoto
            : l10n.attachmentsAddFile,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // An entry planned inside an option is already one side of a decision.
        if (widget.alternativeId == null) ...[
          Text(l10n.alternatives, style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Text(l10n.planAlternativesHint, style: hintStyle),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.alt_route, size: 18),
            label: Text(l10n.planAlternatives),
            onPressed: () => _onEntry(
              ref.read(repositoryProvider).createAlternativeSetFromItem,
            ),
          ),
          const SizedBox(height: 20),
        ],
        Text(l10n.costs, style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        ActionChip(
          avatar: const Icon(Icons.add, size: 16),
          label: Text(l10n.addCost),
          visualDensity: VisualDensity.compact,
          onPressed: () =>
              _onEntry((id) => showCostFormSheet(context, itemId: id)),
        ),
        const SizedBox(height: 20),
        Text(l10n.photosTitle, style: theme.textTheme.labelLarge),
        Wrap(
          children: [
            addFiles(AttachmentKind.photo),
            TakePhotoButton(
              onPressed: () =>
                  _onEntry((id) => takePhoto(context, ref, itemId: id)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(l10n.documentsTitle, style: theme.textTheme.labelLarge),
        addFiles(AttachmentKind.document),
      ],
    );
  }

  Future<void> _delete() async {
    await ref.read(repositoryProvider).deleteItem(_existing!.id);
    if (mounted) Navigator.of(context).pop();
  }

  /// The mode dropdown, populated from the user-managed modes.
  ///
  /// A **new** leg opens on the "train" built-in (or the first mode there is),
  /// so it starts on something valid. An **existing** leg keeps whatever it has
  /// stored — including *no* mode, which is what a leg is left with when the
  /// mode it used was deleted (`ItineraryItems.mode` is set null). That state
  /// shows here exactly as the timeline shows it — the three-dots icon and
  /// "Other" — instead of silently pre-selecting a real mode that saving would
  /// then assign.
  Widget _buildModeDropdown(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final modes = ref.watch(transportModesProvider).value ?? const [];
    // A selection whose mode no longer exists (deleted while the sheet was open)
    // falls back to "no mode" rather than to some other row's id.
    if (_mode != null && modes.isNotEmpty && !modes.any((m) => m.id == _mode)) {
      _mode = null;
    }
    if (!_isEditing && _mode == null && modes.isNotEmpty) {
      _mode = modes
          .firstWhere(
            (m) => m.builtinKey == TransportMode.walk.name,
            orElse: () => modes.first,
          )
          .id;
    }
    return DropdownButtonFormField<int?>(
      initialValue: _mode,
      decoration: InputDecoration(labelText: l10n.fieldMode),
      // Shown while nothing is selected — a leg whose mode was deleted.
      hint: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            kDefaultTransportModeIcon,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Text(l10n.modeOther),
        ],
      ),
      items: [
        for (final mode in modes)
          DropdownMenuItem<int?>(
            value: mode.id,
            child: Row(
              children: [
                Icon(mode.icon, size: 18),
                const SizedBox(width: 8),
                Text(mode.label(l10n)),
              ],
            ),
          ),
      ],
      onChanged: (value) => setState(() => _mode = value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final localeName = Localizations.localeOf(context).languageCode;
    final routeMode = _routeModeAmong(
      ref.watch(transportModesProvider).value ?? const [],
    );
    final String heading;
    if (_isTransport) {
      heading = _isEditing ? l10n.editTransport : l10n.addTransport;
    } else {
      heading = _isEditing ? l10n.editPlace : l10n.addPlace;
    }

    final media = MediaQuery.of(context);
    return Padding(
      // Keyboard inset (viewInsets) plus the Android system navigation-bar
      // inset (padding.bottom), so the save button clears the nav buttons.
      // With the keyboard up, padding.bottom collapses to 0, so no double count.
      padding: EdgeInsets.only(
        bottom: media.viewInsets.bottom + media.padding.bottom,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(heading, style: theme.textTheme.titleLarge),
                if (_isTransport &&
                    (!_isEditing || _canReplaceLeg || routeMode != null)) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!_isEditing || _canReplaceLeg)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.travel_explore),
                          label: Text(l10n.connectionSearchOnline),
                          onPressed: _searchOnline,
                        ),
                      if (routeMode != null)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.route),
                          label: Text(l10n.routePlanTitle),
                          onPressed: _planRoute,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                if (_isTransport) ...[
                  _buildModeDropdown(l10n),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _fromController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l10n.fieldFrom,
                      prefixIcon: const Icon(Icons.trip_origin, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _toController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l10n.fieldTo,
                      prefixIcon: const Icon(Icons.place, size: 18),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _positionField(
                    l10n,
                    label: l10n.coordinatesFrom,
                    pickerTitle: l10n.mapPickTitleFrom,
                    value: _fromPosition,
                    onChanged: (v) => _fromPosition = v,
                  ),
                  _positionField(
                    l10n,
                    label: l10n.coordinatesTo,
                    pickerTitle: l10n.mapPickTitleTo,
                    value: _toPosition,
                    onChanged: (v) => _toPosition = v,
                  ),
                  // The line the leg actually followed, beside the two ends
                  // that only ever approximated it. A new leg is offered only
                  // the import, which adds the leg first (see `_addAndStay`).
                  if (_isEditing) ...[
                    const SizedBox(height: 12),
                    TrackField(
                      itemId: _existing!.id,
                      tripId: widget.tripId,
                      from: _fromPosition?.toLatLng(),
                      to: _toPosition?.toLatLng(),
                      chordDisplay: _chordDisplay,
                      onSetChordDisplay: (display) {
                        setState(() => _chordDisplay = display);
                        ref
                            .read(repositoryProvider)
                            .setChordDisplay(_existing!.id, display);
                      },
                      onImported: _reloadPositions,
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    Text(l10n.trackSection, style: theme.textTheme.labelLarge),
                    TextButton.icon(
                      onPressed: () => _onEntry((id) async {
                        final imported = await startTrackImport(
                          context,
                          ref,
                          tripId: widget.tripId,
                          preselected: [id],
                        );
                        if (imported) await _reloadPositions();
                      }),
                      icon: const Icon(Icons.timeline),
                      label: Text(l10n.trackImport),
                    ),
                  ],
                ] else ...[
                  TextFormField(
                    controller: _locationController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: l10n.fieldPlace,
                      hintText: l10n.placeHint,
                      prefixIcon: const Icon(Icons.place_outlined),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _positionField(
                    l10n,
                    label: l10n.coordinatesLabel,
                    pickerTitle: l10n.mapPickTitlePlace,
                    value: _position,
                    onChanged: (v) => _position = v,
                  ),
                ],
                // Beside the positions and the recorded line, because it is the
                // third thing about this entry that is only about the map — and
                // the only one that changes nothing but how it looks.
                const SizedBox(height: 16),
                ItemColorField(
                  tripId: widget.tripId,
                  value: _colorValue,
                  onChanged: (value) => setState(() => _colorValue = value),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _titleController,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: _isTransport
                        ? l10n.transportLabelOptional
                        : l10n.noteTitleOptional,
                    prefixIcon: const Icon(Icons.label_outline),
                  ),
                ),
                const SizedBox(height: 12),
                // A routine has no dates: its days are positions in a plan, so
                // they are chosen as such. Offering a calendar here is what made
                // "day two" mean typing 2 January 1970.
                if (widget.intoRoutine)
                  RoutineDayField(
                    tripId: widget.tripId,
                    value: _date,
                    onChanged: (day) => setState(() => _date = day),
                  )
                else
                  InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(4),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: l10n.fieldDay,
                        prefixIcon: const Icon(Icons.event),
                      ),
                      child: Text(formatDay(_date, localeName)),
                    ),
                  ),
                const SizedBox(height: 16),
                _plannedHeading(l10n),
                const SizedBox(height: 8),
                _timeRow(l10n, _TimeSlot.plannedStart, _TimeSlot.plannedEnd),
                // Beside the planned end, which it dates; an actual end with no
                // plan is dated by it too, which is why it is shown for either.
                if (_hasEnd) ...[
                  const SizedBox(height: 12),
                  _endDayField(l10n, localeName),
                ],
                ?_zoneLine(l10n),
                const SizedBox(height: 16),
                Text(l10n.actualTimes, style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                Text(
                  l10n.actualTimesHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                _timeRow(l10n, _TimeSlot.actualStart, _TimeSlot.actualEnd),
                const SizedBox(height: 16),
                NoteField(
                  controller: _notesController,
                  decoration: InputDecoration(
                    labelText: l10n.notesOptional,
                    prefixIcon: const Icon(Icons.notes),
                  ),
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 20),
                  _GroupingAndCosts(
                    tripId: widget.tripId,
                    itemId: _existing!.id,
                    localeName: localeName,
                  ),
                  // Last, below the money: the fields above are the plan and
                  // what it cost, which is what this form is opened to change.
                  // Files are what has accumulated *around* the entry, and two
                  // headed sections of them between the note and the expenses
                  // pushed the latter off the screen.
                  const SizedBox(height: 20),
                  AttachmentsField(
                    itemId: _existing!.id,
                    // So the gallery opened from here can offer the cover star:
                    // an entry knows its trip, the field does not.
                    coverTripId: widget.tripId,
                  ),
                ] else ...[
                  const SizedBox(height: 20),
                  _newEntrySections(l10n),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (_isEditing) ...[
                      IconButton(
                        onPressed: _delete,
                        icon: const Icon(Icons.delete_outline),
                        color: theme.colorScheme.error,
                        tooltip: l10n.delete,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _save,
                        icon: const Icon(Icons.check),
                        label: Text(_isEditing ? l10n.save : l10n.add),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Grouping controls plus the cost list for the item being edited. Grouping
/// bundles adjacent items so a single expense (e.g. a train ticket) covers them
/// all; when the item belongs to a group, the cost list manages that shared
/// group expense instead of a per-item one.
class _GroupingAndCosts extends ConsumerWidget {
  const _GroupingAndCosts({
    required this.tripId,
    required this.itemId,
    required this.localeName,
  });

  final int tripId;
  final int itemId;
  final String localeName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(repositoryProvider);
    final items = ref.watch(itineraryProvider(tripId)).value ?? const [];

    // Resolve the item from live data so its group membership stays current
    // after grouping without closing the sheet.
    ItineraryItem? current;
    for (final it in items) {
      if (it.id == itemId) {
        current = it;
        break;
      }
    }
    final groupId = current?.groupId;
    final alternativeId = current?.alternativeId;

    // Decisions nest one level deep: an option of a decision inside a run holds
    // no groups, and a run holding a decision cannot become an option whole.
    final sets = ref.watch(alternativeSetsProvider(tripId)).value ?? const {};
    final branches =
        ref.watch(alternativeBranchesProvider(tripId)).value ?? const {};
    final inRunOption =
        alternativeId != null &&
        branches.entries.any(
          (e) =>
              sets[e.key]?.groupId != null &&
              e.value.any((b) => b.id == alternativeId),
        );
    final runHoldsDecision =
        groupId != null && sets.values.any((s) => s.groupId == groupId);
    // A decision for this entry alone, inside its run, needs a member to stay
    // outside it.
    final canStretch =
        groupId != null &&
        items.where((it) => it.groupId == groupId).length > 1;

    // The next item in the same list — the "group with next" target. That list is
    // the day for a loose item, and the option itself for an item inside one, so
    // a group can never straddle two options.
    ItineraryItem? next;
    if (current != null) {
      final siblings = alternativeId != null
          ? items.where((it) => it.alternativeId == alternativeId).toList()
          : items
                .where(
                  (it) =>
                      it.alternativeId == null &&
                      normalizeDay(it.date) == normalizeDay(current!.date),
                )
                .toList();
      final index = siblings.indexWhere((it) => it.id == itemId);
      if (index >= 0 && index + 1 < siblings.length) next = siblings[index + 1];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.moveOrCopy, style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        Text(
          l10n.moveOrCopyHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            // Picking up closes the sheet: the second half of the act happens out
            // in the timeline, and a sheet covering it would hide the very thing
            // being chosen.
            OutlinedButton.icon(
              icon: const Icon(Icons.drive_file_move_outline, size: 18),
              label: Text(l10n.moveToDots),
              onPressed: () => _hold(context, ref, itemId, HoldMode.move),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.content_copy, size: 18),
              label: Text(l10n.copyToDots),
              onPressed: () => _hold(context, ref, itemId, HoldMode.copy),
            ),
            // The common copy needs no journey: right here, just below.
            TextButton.icon(
              icon: const Icon(Icons.control_point_duplicate, size: 18),
              label: Text(l10n.duplicateEntry),
              onPressed: current == null
                  ? null
                  : () => _duplicateInPlace(context, repo, current!),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(l10n.alternatives, style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        if (alternativeId != null)
          Text(
            l10n.itemInOptionHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else if (groupId == null) ...[
          Text(
            l10n.planAlternativesHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.alt_route, size: 18),
              label: Text(l10n.planAlternatives),
              onPressed: () => repo.createAlternativeSetFromItem(itemId),
            ),
          ),
        ] else ...[
          // In a run, the choice is for the whole run (which becomes an option,
          // its ticket with it), or for this entry alone, which stays a stretch
          // of the run while the run keeps its ticket. The first is gone once
          // the run holds a decision.
          Text(
            runHoldsDecision
                ? l10n.planAlternativesHint
                : l10n.planAlternativesInGroupHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (canStretch)
                OutlinedButton.icon(
                  icon: const Icon(Icons.alt_route, size: 18),
                  label: Text(
                    runHoldsDecision
                        ? l10n.planAlternatives
                        : l10n.planAlternativesForEntry,
                  ),
                  onPressed: () => repo.createAlternativeSetInRun([itemId]),
                ),
              if (!runHoldsDecision)
                TextButton.icon(
                  icon: const Icon(Icons.alt_route, size: 18),
                  label: Text(l10n.planAlternativesForGroup),
                  onPressed: () => repo.createAlternativeSetFromItem(itemId),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        Text(l10n.grouping, style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        if (groupId == null) ...[
          if (next != null && !inRunOption)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.link, size: 18),
                label: Text(l10n.groupWithNext),
                onPressed: () => repo.groupItems(itemId, next!.id),
              ),
            ),
        ] else ...[
          Text(
            l10n.groupMemberHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (next != null && next.groupId != groupId)
                OutlinedButton.icon(
                  icon: const Icon(Icons.link, size: 18),
                  label: Text(l10n.groupWithNext),
                  onPressed: () => repo.groupItems(itemId, next!.id),
                ),
              // Only this entry's own membership lives here. The run's name,
              // where it goes, and whether it survives are acts on the run, and
              // are offered on the run's label — see `_GroupMenu`.
              TextButton.icon(
                icon: const Icon(Icons.link_off, size: 18),
                label: Text(l10n.groupRemoveItem),
                onPressed: () => repo.removeFromGroup(itemId),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        // The item always has its own expenses; a grouped item additionally has
        // the group's shared expenses. Both are managed here, independently.
        _CostsEditor(
          tripId: tripId,
          itemId: itemId,
          groupId: null,
          localeName: localeName,
        ),
        if (groupId != null) ...[
          const SizedBox(height: 20),
          _CostsEditor(
            tripId: tripId,
            itemId: null,
            groupId: groupId,
            localeName: localeName,
          ),
        ],
      ],
    );
  }

  /// Picks the entry up and gets out of the way, so the destination — a day, or
  /// one option of a decision — can be chosen where it is visible.
  void _hold(BuildContext context, WidgetRef ref, int itemId, HoldMode mode) {
    ref
        .read(itemClipboardProvider.notifier)
        .hold(HeldItem(tripId: tripId, itemId: itemId, mode: mode));
    Navigator.of(context).pop();
  }

  /// Copies the entry to the end of the list it is already in — the same day, or
  /// the same option. No journey, because the destination is where we are.
  Future<void> _duplicateInPlace(
    BuildContext context,
    TripRepository repo,
    ItineraryItem item,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await repo.duplicateItem(
      item.id,
      day: item.date,
      alternativeId: item.alternativeId,
    );
    navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text(l10n.copiedWithoutCosts)));
  }
}

/// Cost list for the item or group being edited: existing costs as tappable
/// chips plus an "add cost" action. Managing costs lives here, in the detail
/// sheet, rather than on the trip overview. Attaches to a single item ([itemId])
/// or, when the item is grouped, to the shared group expense ([groupId]).
class _CostsEditor extends ConsumerWidget {
  const _CostsEditor({
    required this.tripId,
    required this.itemId,
    required this.groupId,
    required this.localeName,
  });

  final int tripId;
  final int? itemId;
  final int? groupId;
  final String localeName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final tripCosts = ref.watch(costsForTripProvider(tripId)).value;
    final costs =
        (groupId != null
            ? tripCosts?.byGroup[groupId]
            : tripCosts?.byItem[itemId]) ??
        const [];
    final book = ref.watch(currencyBookProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          groupId != null ? l10n.groupSharedExpenses : l10n.costs,
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final cost in costs)
              CostChip(
                cost: cost,
                onTap: () => showCostFormSheet(context, existing: cost),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 16),
              label: Text(l10n.addCost),
              visualDensity: VisualDensity.compact,
              onPressed: () =>
                  showCostFormSheet(context, itemId: itemId, groupId: groupId),
            ),
          ],
        ),
        if (costs.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${l10n.costsTotal}: '
              '${formatTotals(sumByCurrency(costs, book), book, localeName)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

/// The four times an entry can carry: the plan, and what actually happened.
enum _TimeSlot {
  plannedStart,
  plannedEnd,
  actualStart,
  actualEnd;

  /// The same end on the other axis: the planned time an actual one is measured
  /// against, and the actual time a planned one was measured by.
  _TimeSlot get counterpart => switch (this) {
    _TimeSlot.plannedStart => _TimeSlot.actualStart,
    _TimeSlot.plannedEnd => _TimeSlot.actualEnd,
    _TimeSlot.actualStart => _TimeSlot.plannedStart,
    _TimeSlot.actualEnd => _TimeSlot.plannedEnd,
  };

  /// Whether this is a time of the plan rather than a recorded one.
  bool get isPlanned => this == plannedStart || this == plannedEnd;
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.emptyLabel,
    required this.minutes,
    required this.onTap,
    required this.onClear,
  });

  final String label;
  final String emptyLabel;
  final int? minutes;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.schedule, size: 18),
          suffixIcon: onClear != null
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: onClear,
                )
              : null,
        ),
        child: Text(minutes == null ? emptyLabel : formatMinutes(minutes)),
      ),
    );
  }
}

/// A position as the form holds it: both halves or neither.
///
/// A latitude without a longitude is not half a place, it is no place — keeping
/// the pair in one value is what stops the two drifting apart across a form that
/// can also clear them.
class _Coordinates {
  const _Coordinates(this.lat, this.lon);

  static _Coordinates? of(double? lat, double? lon) =>
      lat == null || lon == null ? null : _Coordinates(lat, lon);

  final double lat;
  final double lon;

  LatLng toLatLng() => LatLng(lat, lon);
}
