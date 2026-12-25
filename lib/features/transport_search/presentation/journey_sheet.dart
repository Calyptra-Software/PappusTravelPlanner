import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../../../core/format/civil_date.dart';
import '../../../core/widgets/note_text.dart';
import '../../../data/database/app_database.dart'
    show ItineraryItem, TransportModeRow;
import '../../../l10n/app_localizations.dart';
import '../../itinerary/widgets/live_refresh_button.dart';
import '../journey_preview.dart';
import '../journey_view.dart';
import '../vehicle_progress.dart';
import 'journey_formats.dart';
import 'journey_timeline.dart';

/// A journey read leg by leg: board here, ride this, change there.
///
/// One sheet for both of the app's journeys — the connection just found, which
/// this lets a traveller judge before owning it, and the one the trip already
/// holds, which it lets them read again while travelling. Both arrive as a
/// [JourneyView], so the walking transfer the router puts between two trains is
/// folded into *the change* in either case: a leg list of five rows that is
/// really "board, change, board" reads as three either side of the import.
class JourneySheet extends StatelessWidget {
  const JourneySheet({
    super.key,
    required this.view,
    this.title,
    this.modesById = const {},
    this.itemsById = const {},
    this.confirmLabel,
    this.cancelLabel,
    this.onConfirm,
    this.onCancel,
    this.onAdjustSearch,
    this.onFindConnection,
    this.onFindLegConnection,
    this.onReplanFrom,
  });

  final JourneyView view;

  /// A line above the times naming this journey — the group's label, on one the
  /// trip holds. The connection preview has nothing to say here yet.
  final String? title;

  /// The user's transport modes, needed to draw a stored leg's icon and label.
  /// Empty for a routed journey, which names its own modes.
  final Map<int, TransportModeRow> modesById;

  /// The itinerary rows behind the legs, keyed by id — what lets each stored leg
  /// offer its own live-times refresh. Empty for a routed journey (there is
  /// nothing to refresh into yet).
  final Map<int, ItineraryItem> itemsById;

  final String? confirmLabel;

  /// Names the way *out* of the sheet when declining is a real choice rather
  /// than a dismissal — "keep the plan", when the alternative to taking this
  /// connection is the one already in the trip. Absent, the sheet is simply
  /// swiped away.
  final String? cancelLabel;

  final VoidCallback? onConfirm;

  /// What the [cancelLabel] button does. Absent, it closes the sheet answering
  /// `false`, which is what a preview asked for a yes or a no wants.
  final VoidCallback? onCancel;

  /// Offered beside the confirm pair when the preview is a *proposal* for a run
  /// the trip already holds — the connection a routine's lookup found — and the
  /// right answer may be neither taking it nor keeping the plan, but asking a
  /// slightly different question: the next train, a later hour, a via stop. The
  /// search form it leads to is the caller's to open.
  final VoidCallback? onAdjustSearch;

  /// Asks the timetable about **this** run again, offered only on a journey the
  /// trip already holds: what it finds replaces these legs, so a plan copied
  /// from a routine, or a service that has since been cancelled, can be brought
  /// up to date from the sheet that shows it is out of date. Null on a preview
  /// (there is nothing to replace yet), and on a run whose ends can no longer be
  /// addressed to the router.
  final VoidCallback? onFindConnection;

  /// Asks the timetable about **one leg** of the run, offered on the leg's own
  /// card. The whole-journey button above answers "is there a better way to make
  /// this trip"; this one answers the question a journey in progress actually
  /// raises — the train in was late and the connection is gone, or the change is
  /// twenty minutes when it needed to be forty. Only that leg is replaced; the
  /// rest of the run, its bundle and its ticket stay as they are.
  ///
  /// Null on a preview, on a routine, and on a run of one leg — where the
  /// journey's own button already is the leg's.
  final ValueChanged<ItineraryItem>? onFindLegConnection;

  /// Asks the timetable about **the rest of the journey** from a change, offered
  /// on the change itself and handed the leg that arrives there. This is the
  /// question a missed connection raises: the next leg alone would leave every
  /// leg after it standing whether it still fits or not, and the whole run would
  /// search again from where the journey started.
  ///
  /// Null wherever [onFindLegConnection] is, and for the same reasons.
  final ValueChanged<ItineraryItem>? onReplanFrom;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final media = MediaQuery.of(context);
    final confirm = onConfirm;
    final find = onFindConnection;
    final adjust = confirm == null ? null : onAdjustSearch;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          JourneyHeader(view: view, title: title),
          const Divider(height: 1),
          Flexible(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              children: [
                JourneyRows(
                  view: view,
                  modesById: modesById,
                  itemsById: itemsById,
                  onFindLegConnection: onFindLegConnection,
                  onReplanFrom: onReplanFrom,
                ),
              ],
            ),
          ),
          if (confirm != null || find != null) ...[
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                12 + media.padding.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Above the pair rather than in its row: three buttons do not
                  // fit a phone's width with labels anyone can read.
                  if (adjust != null) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.tune),
                      label: Text(l10n.connectionsAdjustSearch),
                      onPressed: adjust,
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      // Never beside the confirm pair: one sheet previews a
                      // connection, the other reads the one that was taken.
                      if (find != null)
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.travel_explore),
                            label: Text(l10n.connectionsFindForLeg),
                            onPressed: find,
                          ),
                        ),
                      if (confirm != null) ...[
                        if (cancelLabel != null) ...[
                          Expanded(
                            child: OutlinedButton(
                              onPressed:
                                  onCancel ??
                                  () => Navigator.of(context).pop(false),
                              child: Text(cancelLabel!),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.add),
                            label: Text(
                              confirmLabel ?? l10n.connectionAddToDay,
                            ),
                            onPressed: confirm,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ] else
            SizedBox(height: media.padding.bottom),
        ],
      ),
    );
  }
}

/// The journey in one look: what it is called, when it leaves and arrives,
/// how long it takes and how often it changes.
///
/// Shared by the sheet that previews a connection and the screen that reads one
/// the trip holds, so the two cannot come to say it differently.
class JourneyHeader extends StatelessWidget {
  const JourneyHeader({super.key, required this.view, this.title});

  final JourneyView view;

  /// See [JourneySheet.title].
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final legs = view.legs;
    final dep = legs.firstOrNull?.from;
    final arr = legs.lastOrNull?.to;
    final nextDay = dep != null && arr != null && arr.date.isAfter(dep.date);
    // The router plans around cancellations, so a cancelled result is all but
    // unreachable — which is why the sheet must show one plainly if it ever
    // is reached, rather than letting it in as an ordinary connection.
    final cancelled = legs.any((leg) => leg.cancelled);
    final duration = view.duration;
    final title = this.title;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null && title.isNotEmpty)
            Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (dep != null && arr != null)
            Text.rich(
              TextSpan(
                children: [
                  ...pointTimeSpans(context, dep),
                  const TextSpan(text: ' – '),
                  ...pointTimeSpans(context, arr),
                  if (nextDay)
                    TextSpan(
                      text: ' +1',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                ],
              ),
              style: theme.textTheme.titleLarge,
            ),
          Text(
            [
              if (duration != null) formatJourneyDuration(duration),
              l10n.connectionChanges(view.transfers),
            ].join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (cancelled)
            Text(
              l10n.connectionCancelled,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

/// The journey leg by leg, with the changes between them: the body of both the
/// preview sheet and the journey screen. A column, not a list, so each can put
/// it in the scrolling container it has.
class JourneyRows extends StatelessWidget {
  const JourneyRows({
    super.key,
    required this.view,
    this.modesById = const {},
    this.itemsById = const {},
    this.onFindLegConnection,
    this.onReplanFrom,
    this.shownRuns = const {},
    this.runControl,
    this.clock,
    this.happeningItemId,
    this.accent,
  });

  final JourneyView view;

  /// The legs (by item id) whose run outside them is shown: the stops before
  /// boarding and after getting off are listed for these and folded away for
  /// no other, however many of them are stored.
  final Set<int> shownRuns;

  /// The control that shows and puts away a stored leg's run, built by the
  /// screen that owns that state; null on a preview, whose legs have no run.
  final Widget Function(ItineraryItem item)? runControl;

  /// See [JourneySheet.modesById].
  final Map<int, TransportModeRow> modesById;

  /// See [JourneySheet.itemsById].
  final Map<int, ItineraryItem> itemsById;

  /// See [JourneySheet.onFindLegConnection].
  final ValueChanged<ItineraryItem>? onFindLegConnection;

  /// See [JourneySheet.onReplanFrom].
  final ValueChanged<ItineraryItem>? onReplanFrom;

  /// The time each stored leg's vehicle is placed at on its line, ticking
  /// while the journey is on screen; null where no vehicle is placed (a
  /// preview, a routine).
  final ValueListenable<DateTime?>? clock;

  /// The leg under way, whose vehicle is the one the traveler sits in: drawn
  /// in the red reserved for it.
  final int? happeningItemId;

  /// The color of the legs' lines: the trip's, as on its map. The theme's
  /// primary where none is given.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final shifts = routeShifts([
      for (final leg in view.legs) ?itemsById[leg.itemId],
    ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in journeyPreview(view))
          switch (row) {
            LegRow(:final leg) => _LegCard(
              leg: leg,
              modesById: modesById,
              item: itemsById[leg.itemId],
              shift: shifts[leg.itemId] ?? 0,
              onFindConnection: onFindLegConnection,
              runShown: shownRuns.contains(leg.itemId),
              runControl: runControl,
              clock: clock,
              happening: leg.itemId != null && leg.itemId == happeningItemId,
              accent: accent,
            ),
            ChangeRow(:final arriving) => _ChangeTile(
              change: row,
              modesById: modesById,
              arrivingItem: itemsById[arriving.itemId],
              onReplan: onReplanFrom,
            ),
          },
      ],
    );
  }
}

/// One leg to be travelled: board here, ride this, get off there.
///
/// The two ends bracket the service rather than sitting beside it, so the card
/// reads top-to-bottom in the order the leg is lived — and a platform sits on
/// the line of the stop it belongs to, which is the only place it means
/// anything.
///
/// Down its left side runs the leg's line ([JourneyTimeline]), with a dot for
/// every stop listed and, on a stored leg whose vehicle is on its way, the
/// vehicle where its timetable puts it. It is placed between the stops the
/// card shows: with the stops between the ends folded away, it moves from the
/// one end to the other in proportion to the time, and once they are opened
/// it sits between the two it really is between. The run before boarding and
/// after getting off carries it only while that run is shown.
class _LegCard extends StatefulWidget {
  const _LegCard({
    required this.leg,
    required this.modesById,
    this.item,
    this.shift = 0,
    this.onFindConnection,
    this.runShown = false,
    this.runControl,
    this.clock,
    this.happening = false,
    this.accent,
  });

  /// Whether the run outside this leg is to be listed — see
  /// [JourneyRows.shownRuns].
  final bool runShown;

  /// See [JourneyRows.runControl].
  final Widget Function(ItineraryItem item)? runControl;

  final ViewLeg leg;
  final Map<int, TransportModeRow> modesById;

  /// The itinerary row this leg is, when the trip holds it.
  final ItineraryItem? item;

  /// How early or late the planned route has this leg (`routeShifts`).
  final int shift;

  /// Searches the timetable for this leg alone — see
  /// [JourneySheet.onFindLegConnection].
  final ValueChanged<ItineraryItem>? onFindConnection;

  /// See [JourneyRows.clock].
  final ValueListenable<DateTime?>? clock;

  /// Whether this leg is the one under way — see [JourneyRows.happeningItemId].
  final bool happening;

  /// See [JourneyRows.accent].
  final Color? accent;

  @override
  State<_LegCard> createState() => _LegCardState();
}

class _LegCardState extends State<_LegCard> {
  bool _beforeOpen = false;
  bool _throughOpen = false;
  bool _afterOpen = false;

  /// The calls of the leg's vehicle, read once per version of its row rather
  /// than on every tick of the clock.
  List<RunCall> _calls = const [];

  @override
  void initState() {
    super.initState();
    _calls = _callsOf(widget.item);
  }

  @override
  void didUpdateWidget(_LegCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item != widget.item || oldWidget.shift != widget.shift) {
      _calls = _callsOf(widget.item);
    }
  }

  /// A vehicle to place: a stored leg ridden rather than walked, and running.
  List<RunCall> _callsOf(ItineraryItem? item) =>
      item == null || widget.leg.ownSteam || widget.leg.cancelled
      ? const []
      : legCalls(item, shift: widget.shift);

  @override
  Widget build(BuildContext context) {
    final clock = widget.clock;
    if (clock == null || _calls.isEmpty) return _card(context, null);
    return ValueListenableBuilder<DateTime?>(
      valueListenable: clock,
      builder: (context, now, _) => _card(context, now),
    );
  }

  Widget _card(BuildContext context, DateTime? now) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final leg = widget.leg;
    final item = widget.item;
    final headsign = leg.headsign;
    final notes = leg.notes;
    // A walking or cycling stretch has no line to name, so it is named by what
    // it is; a service falls back to its mode only when the feed gave no line.
    final modeLabel = viewModeLabel(leg.mode, l10n, widget.modesById);
    final service = leg.line ?? modeLabel ?? '';
    final duration = leg.duration;
    final refreshable = item != null && item.sourceTripId != null;
    final run = widget.runShown ? leg.run : null;
    // Only a vehicle has a run, and only a stored one with its trip id and
    // times can be found in it. Offered whether or not it was loaded before,
    // since the same button shows it and puts it away.
    final control = widget.runControl;
    final hasRun =
        control != null &&
        refreshable &&
        !leg.ownSteam &&
        item.startMinutes != null &&
        item.endMinutes != null;
    final accent = widget.accent ?? theme.colorScheme.primary;
    final outside = theme.colorScheme.outline;
    final surface = leg.cancelled
        ? theme.colorScheme.errorContainer
        : theme.colorScheme.surfaceContainerHighest;
    final modeIcon = viewModeIcon(leg.mode, widget.modesById);

    // The calls the card shows a dot for, in the order it shows them: what
    // the vehicle is placed between. A folded run is one dot, where the run
    // starts or ends, since that is what its fold names.
    final calls = _calls;
    final board = calls.indexWhere((call) => call.part == CallPart.board);
    final alight = calls.indexWhere((call) => call.part == CallPart.alight);
    final shown = <int>[
      if (run != null && board > 0)
        if (_beforeOpen) ...[for (var i = 0; i < board; i++) i] else 0,
      if (board >= 0) board,
      if (_throughOpen)
        for (var i = board + 1; i < alight; i++) i,
      if (alight >= 0) alight,
      if (run != null && alight >= 0 && alight + 1 < calls.length)
        if (_afterOpen) ...[
          for (var i = alight + 1; i < calls.length; i++) i,
        ] else
          calls.length - 1,
    ];
    TimelineSpot? spot;
    Color? vehicleColor;
    int? coming;
    if (now != null && calls.isNotEmpty) {
      final progress = progressAt(calls, now, include: shown.contains);
      if (progress != null) {
        spot = switch (progress) {
          AtCall(:final index) => TimelineSpot.at(shown.indexOf(index)),
          BetweenCalls(:final from, :final to, :final fraction) => TimelineSpot(
            shown.indexOf(from),
            shown.indexOf(to),
            fraction,
          ),
        };
        final onLeg = progressOnLeg(calls, progress);
        vehicleColor = !onLeg
            ? outside
            : widget.happening
            ? theme.colorScheme.error
            : accent;
      }
      // With the run before boarding put away, the vehicle on it is not
      // placed, but how far off it is can still be said.
      if (run == null) {
        final whole = progressAt(calls, now);
        if (whole != null) coming = stopsUntilBoarding(calls, whole);
      }
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: surface,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 12, 10),
        child: JourneyTimeline(
          color: accent,
          outsideColor: outside,
          surface: surface,
          vehicle: spot,
          children: [
            // Where the vehicle has been before the traveler boards, above
            // the stop they board at, as the run is read.
            if (run != null && run.before.isNotEmpty) ...[
              TimelineRow(
                dot: _beforeOpen ? TimelineDot.none : TimelineDot.stop,
                outside: true,
                child: _FoldLabel(
                  label: l10n.connectionStopsBefore(
                    run.before.first.name,
                    run.before.length,
                  ),
                  open: _beforeOpen,
                  stops: run.before,
                  onTap: () => setState(() => _beforeOpen = !_beforeOpen),
                ),
              ),
              if (_beforeOpen)
                for (final stop in run.before) _stopRow(stop, outside: true),
            ],
            if (coming != null)
              TimelineRow(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    l10n.journeyVehicleComing(coming),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            TimelineRow(
              dot: TimelineDot.end,
              child: _EndLine(end: leg.from),
            ),
            TimelineRow(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(modeIcon, size: 18, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        [
                          if (service.isNotEmpty) service,
                          if (headsign != null &&
                              headsign.isNotEmpty &&
                              headsign != leg.to.name)
                            l10n.directionTo(headsign),
                        ].join(' · '),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (duration != null)
                      Text(
                        formatJourneyDuration(duration),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    // The leg's own live times, asked for from the leg they
                    // belong to. Only a stored leg has anything to refresh
                    // into.
                    if (refreshable) LiveRefreshButton(item: item),
                    // …and its own search, for when it is this leg that has
                    // to change rather than the whole journey.
                    if (item != null && widget.onFindConnection != null)
                      IconButton(
                        icon: const Icon(Icons.travel_explore),
                        tooltip: l10n.connectionsFindForLeg,
                        onPressed: () => widget.onFindConnection!(item),
                      ),
                  ],
                ),
              ),
            ),
            // What the import wrote into the leg (direction, platforms) and
            // whatever the user has added since — the only place a stored
            // leg's platform survives, since the trip keeps no column for one.
            if (notes != null && notes.isNotEmpty)
              TimelineRow(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: NoteText(
                    notes,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            if (leg.cancelled)
              TimelineRow(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    l10n.connectionCancelled,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            if (leg.stops.isNotEmpty) ...[
              TimelineRow(
                child: _FoldLabel(
                  label: l10n.connectionStops(leg.stops.length),
                  open: _throughOpen,
                  stops: leg.stops,
                  onTap: () => setState(() => _throughOpen = !_throughOpen),
                ),
              ),
              if (_throughOpen)
                for (final stop in leg.stops) _stopRow(stop),
            ],
            TimelineRow(
              dot: TimelineDot.end,
              child: _EndLine(
                end: leg.to,
                // Calendar days, not 24-hour spans: across the spring change a
                // night is 23 hours, and `difference().inDays` read it as none.
                dayOffset: daysBetween(leg.from.date, leg.to.date),
              ),
            ),
            if (run != null && run.after.isNotEmpty) ...[
              TimelineRow(
                dot: _afterOpen ? TimelineDot.none : TimelineDot.stop,
                outside: true,
                child: _FoldLabel(
                  label: l10n.connectionStopsAfter(
                    run.after.last.name,
                    run.after.length,
                  ),
                  open: _afterOpen,
                  stops: run.after,
                  onTap: () => setState(() => _afterOpen = !_afterOpen),
                ),
              ),
              if (_afterOpen)
                for (final stop in run.after) _stopRow(stop, outside: true),
            ],
            if (hasRun) TimelineRow(child: control(item)),
            if (spot != null && vehicleColor != null)
              TimelineVehicle(
                child: Semantics(
                  label: l10n.journeyVehicleEstimated,
                  child: VehicleBadge(
                    icon: modeIcon,
                    color: vehicleColor,
                    size: 20,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  TimelineRow _stopRow(ViewStop stop, {bool outside = false}) => TimelineRow(
    dot: stop.cancelled ? TimelineDot.skipped : TimelineDot.stop,
    outside: outside,
    child: _StopLine(stop: stop, outside: outside),
  );
}

/// The label a run of stops is folded away behind: the ones between a leg's
/// ends, or, outside the leg, the ones its vehicle calls at before boarding or
/// after getting off.
///
/// Folded by default and on purpose: a regional train calls at thirty places
/// and the two that matter are the ones already on the card. Opened, it answers
/// the question a stop list is actually for — *does it stop at mine, and when
/// am I there?* — and, outside the leg, *where is this train coming from, and
/// where does it go on to?*
class _FoldLabel extends StatelessWidget {
  const _FoldLabel({
    required this.label,
    required this.open,
    required this.stops,
    required this.onTap,
  });

  final String label;
  final bool open;
  final List<ViewStop> stops;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final cancelled = stops.where((stop) => stop.cancelled).length;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              open ? Icons.expand_less : Icons.expand_more,
              size: 18,
              color: muted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
            // The list is folded away by default, so the one thing that
            // cannot wait to be opened is said on the fold itself.
            if (cancelled > 0) ...[
              const SizedBox(width: 8),
              Text(
                l10n.connectionStopsCancelled(cancelled),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One stop passed through: when the service leaves it, how late that is, and
/// where it is.
///
/// A stop the service **skips** is struck through and named as cancelled rather
/// than removed from the list — the timetable still says the train comes past at
/// this minute, and a stop that quietly vanished would leave someone standing on
/// its platform. It shows no time-keeping either: a partially cancelled service
/// goes on reporting the planned departure for the stops it is dropping, and
/// printing that as a punctual "(+0)" is the one thing a stop list must not say.
class _StopLine extends StatelessWidget {
  const _StopLine({required this.stop, this.outside = false});

  final ViewStop stop;

  /// Whether the stop lies outside the leg, on the run before boarding or
  /// after getting off: drawn fainter than the ones the traveler passes.
  final bool outside;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final colour = stop.cancelled
        ? theme.colorScheme.error
        : outside
        ? theme.colorScheme.outline
        : theme.colorScheme.onSurfaceVariant;
    final struck = stop.cancelled ? TextDecoration.lineThrough : null;

    // Room enough between two stops' dots for the vehicle to sit between
    // them without covering either.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: timeSpans(
                context,
                minutes: stop.minutes,
                delay: stop.delay,
              ),
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colour,
              decoration: struck,
              decorationColor: colour,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          // Before boarding, a night train may have called the day before.
          if (stop.dayOffset != 0)
            Text(
              stop.dayOffset > 0 ? ' +${stop.dayOffset}' : ' ${stop.dayOffset}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              stop.name,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colour,
                decoration: struck,
                decorationColor: colour,
              ),
            ),
          ),
          if (stop.cancelled)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                l10n.connectionCancelled,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// An end of a leg as one line: when, where, and from which platform.
class _EndLine extends StatelessWidget {
  const _EndLine({required this.end, this.dayOffset = 0});

  final ViewPoint end;

  /// How many days after the leg's departure this end falls — an overnight leg's
  /// arrival, marked "+1".
  final int dayOffset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final track = end.track;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(children: pointTimeSpans(context, end)),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (dayOffset > 0)
          Text(
            ' +$dayOffset',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        const SizedBox(width: 12),
        Expanded(child: Text(end.name, style: theme.textTheme.bodyMedium)),
        if (track != null && track.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(
              l10n.platformShort(track),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// A change between two services: how long there is, where, and how much of it
/// is spent walking to the next platform.
class _ChangeTile extends StatelessWidget {
  const _ChangeTile({
    required this.change,
    required this.modesById,
    this.arrivingItem,
    this.onReplan,
  });

  final ChangeRow change;
  final Map<int, TransportModeRow> modesById;

  /// The itinerary row of the leg arriving at this change, when the trip holds
  /// it.
  final ItineraryItem? arrivingItem;

  /// Replans the rest of the journey from here — see
  /// [JourneySheet.onReplanFrom].
  final ValueChanged<ItineraryItem>? onReplan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final toPlace = change.toPlace;
    final minutes = change.minutes;
    final actual = change.actualMinutes;
    final ownSteam = change.ownSteamMinutes;
    final arriving = arrivingItem;
    final replan = onReplan;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.swap_vert,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  // A change between two legs nobody timed still happens; it
                  // just cannot be measured, so it is named without a figure
                  // rather than given one.
                  switch ((minutes, toPlace)) {
                    (final int m, null) => l10n.connectionChangeIn(
                      m,
                      change.place,
                    ),
                    (final int m, final String to) =>
                      l10n.connectionChangeBetween(m, change.place, to),
                    (null, null) => l10n.connectionChangePlace(change.place),
                    (null, final String to) => l10n.connectionChangePlaces(
                      change.place,
                      to,
                    ),
                  },
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                // What a delay actually threatens. Shown only when it differs
                // from the plan, and coloured as a warning only when the change
                // has grown *shorter* — a change that got longer is a wait, not
                // a risk, so the red the delay marks use would misread here.
                if (actual != null)
                  Text(
                    l10n.connectionChangeNow(actual),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: (minutes != null && actual < minutes)
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (ownSteam != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        Icon(
                          viewModeIcon(change.ownSteamMode, modesById),
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l10n.connectionMinutesShort(ownSteam),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                // Worded rather than an icon beside the leg's own search: the
                // two look alike and replace different things, so this one says
                // what it covers.
                if (arriving != null && replan != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.alt_route, size: 18),
                      label: Text(l10n.connectionReplanFromHere),
                      onPressed: () => replan(arriving),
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
