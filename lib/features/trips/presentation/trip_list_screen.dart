import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/money_format.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../data/database/app_database.dart';
import '../../../l10n/app_localizations.dart';
import '../../costs/application/currency_providers.dart';
import '../../sharing/folder/folder_store.dart' show sharedFoldersSupported;
import '../../sharing/presentation/shared_folder_sheet.dart';
import '../../sharing/presentation/trip_import.dart';
import '../../transport_search/presentation/connection_search_sheet.dart';
import '../../transport_search/presentation/journey_destination.dart';
import '../../map/presentation/all_trips_map.dart';
import '../application/trip_providers.dart';
import '../application/trip_view_provider.dart';
import '../application/trip_query_provider.dart';
import 'create_trip_from_routine.dart';
import '../trip_filter.dart';
import '../widgets/trip_calendar.dart';
import '../widgets/query_result_line.dart';
import '../widgets/trip_filter_sheet.dart';
import '../widgets/tag_filter_bar.dart';
import '../../attachments/application/cover_providers.dart';
import '../widgets/trip_card.dart';

/// Actions folded into the overview app bar's overflow menu to keep the title
/// from being crowded out on narrow screens.
enum _OverflowAction {
  connections,
  routines,
  stats,
  import,
  sharedFolder,
  settings,
}

/// What the overview's "+" offers: a trip, a routine, or a trip made from one.
enum _NewAction { trip, routine, fromRoutine }

/// Width from which the overview app bar has room for every action as its own
/// icon. Below it the navigation actions collapse into an overflow menu; the
/// value is Material's compact/medium window breakpoint, i.e. phone vs. tablet.
const double _wideAppBarBreakpoint = 600;

/// Overview screen: the list of all planned trips.
class TripListScreen extends ConsumerStatefulWidget {
  const TripListScreen({super.key});

  @override
  ConsumerState<TripListScreen> createState() => _TripListScreenState();
}

class _TripListScreenState extends ConsumerState<TripListScreen> {
  final _searchController = TextEditingController();
  bool _searching = false;

  /// The routines, kept from the last build so the "+" menu can offer to stamp
  /// one out without re-reading a provider that may have been disposed.
  List<Trip> _routines = const [];

  @override
  void initState() {
    super.initState();
    // The search text outlives this screen (it lives in the query, which is a
    // root provider) but the bar showing it does not, so a text left behind by
    // an earlier visit would filter the list with nothing on screen saying so.
    // Opening the bar on it is the honest reading: the search is still running.
    final text = ref.read(tripQueryProvider).text;
    _searchController.text = text;
    _searching = text.isNotEmpty;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _startSearch() => setState(() => _searching = true);

  void _stopSearch() {
    setState(() => _searching = false);
    ref.read(tripQueryProvider.notifier).setText('');
    _searchController.clear();
  }

  Future<void> _openFilters(List<Person> people, List<Tag> tags) async {
    final updated = await showAppSheet<TripQuery>(
      context,
      builder: (_) => TripFilterSheet(
        query: ref.read(tripQueryProvider),
        people: people,
        tags: tags,
        routines: _routines,
      ),
    );
    if (updated != null) ref.read(tripQueryProvider.notifier).setQuery(updated);
  }

  /// Asks what is being made before opening anything.
  ///
  /// Three answers, not two: a trip, a routine, or a trip *out of* a routine —
  /// which is the one used most often, since a routine exists to be stamped
  /// out. It is offered here rather than only on the routine itself so that
  /// recording this morning's commute is one tap from the overview.
  Future<void> _pickNewTripKind() async {
    final l10n = AppLocalizations.of(context);
    final routines = _routines;
    final action = await showAppSheet<_NewAction>(
      context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.luggage_outlined),
              title: Text(l10n.tripKindTrip),
              subtitle: Text(l10n.tripKindTripBody),
              onTap: () => Navigator.of(context).pop(_NewAction.trip),
            ),
            ListTile(
              leading: const Icon(Icons.repeat),
              title: Text(l10n.tripKindRoutine),
              subtitle: Text(l10n.tripKindRoutineBody),
              onTap: () => Navigator.of(context).pop(_NewAction.routine),
            ),
            // Offered only when there is something to stamp out: an entry that
            // leads to an empty picker teaches nothing.
            if (routines.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.playlist_add_check),
                title: Text(l10n.routineFromRoutine),
                onTap: () => Navigator.of(context).pop(_NewAction.fromRoutine),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _NewAction.trip:
        context.push('/new');
      case _NewAction.routine:
        context.push('/new?kind=routine');
      case _NewAction.fromRoutine:
        await _runRoutine(routines);
    }
  }

  /// Picks a routine, then hands off to the run sheet (which asks for the date
  /// and whether to look the journeys up).
  Future<void> _runRoutine(List<Trip> routines) async {
    final routine = routines.length == 1
        ? routines.single
        : await showAppSheet<Trip>(
            context,
            builder: (context) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final routine in routines)
                    ListTile(
                      leading: CircleAvatar(
                        radius: 12,
                        backgroundColor: Color(routine.colorValue),
                      ),
                      title: Text(routine.title),
                      subtitle: routine.destination.isEmpty
                          ? null
                          : Text(routine.destination),
                      onTap: () => Navigator.of(context).pop(routine),
                    ),
                ],
              ),
            ),
          );
    if (routine == null || !mounted) return;
    final tripId = await createTripFromRoutine(context, ref, routine);
    if (tripId != null && mounted) context.push('/trip/$tripId');
  }

  /// The overview list proper — everything below the tag bar.
  Widget _buildList({
    required List<Trip> visible,
    required TripQuery query,
    required Map<int, Map<String, int>> totalsByTrip,
    required Map<int, List<Tag>> tagsByTrip,
    required Map<int, Uint8List> covers,
    required CurrencyBook book,
  }) {
    // Only the list explains an empty selection. The calendar and the map stay
    // what they are, empty, so the place to read them is not swapped out from
    // under the user by a filter that happens to match nothing; the count line
    // above already says "0 of n".
    switch (ref.watch(tripViewProvider)) {
      case TripView.calendar:
        return TripCalendar(
          trips: visible,
          totals: totalsByTrip,
          book: book,
          onOpenTrip: (trip) => context.push('/trip/${trip.id}'),
        );
      case TripView.map:
        // Handed the same list the other two draw, so the filter is inherited
        // rather than rebuilt — and the same totals and tags, so a trip tapped
        // on the map reads exactly as its card in the list does.
        return AllTripsMap(
          trips: visible,
          totalsByTrip: totalsByTrip,
          tagsByTrip: tagsByTrip,
          book: book,
          onOpenTrip: (trip) => context.push('/trip/${trip.id}'),
        );
      case TripView.list:
        break;
    }
    if (visible.isEmpty) {
      // "Nothing matches your search" and "you have not made one of these yet"
      // are different messages: only the first is a dead end the user should
      // back out of.
      final searching = query.text.trim().isNotEmpty || query.hasActiveFilters;
      if (searching) return _NoResults(query: query.text.trim());
      return const _EmptyState();
    }
    return ListView.separated(
      // Less at the top than at the sides: the count line above already
      // leaves room.
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: visible.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final trip = visible[index];
        return TripCard(
          trip: trip,
          book: book,
          totals: totalsByTrip[trip.id] ?? const {},
          tags: tagsByTrip[trip.id] ?? const [],
          cover: covers[trip.id],
          onTap: () => context.push('/trip/${trip.id}'),
        );
      },
    );
  }

  void _runOverflowAction(_OverflowAction action) {
    switch (action) {
      // The one question that is about no trip at all: "when is the next train?"
      // — asked before there is a plan to hang the answer on, and usually when
      // there never will be one. So it opens the ordinary search form with
      // nowhere to write to, and the journey is simply read.
      case _OverflowAction.connections:
        showConnectionSearchSheet(context, destination: const JourneyLookup());
      case _OverflowAction.routines:
        context.push('/routines');
      case _OverflowAction.stats:
        context.push('/stats');
      case _OverflowAction.import:
        pickAndImportTrip(context, ref);
      case _OverflowAction.sharedFolder:
        openTripFromFolder(context);
      case _OverflowAction.settings:
        context.push('/settings');
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(tripQueryProvider);
    final tripsAsync = ref.watch(tripListProvider);
    final participantsAsync = ref.watch(allParticipantsProvider);
    final totalsByTrip = ref.watch(tripTotalsProvider).value ?? const {};
    final tagsByTrip = ref.watch(tagsByTripProvider).value ?? const {};
    // One map for the whole list, like the totals beside it: a query per card
    // is what `watchPositionedItems` and `watchAllTracks` exist to avoid.
    final covers = ref.watch(tripCoversProvider).value ?? const {};
    final tagList = ref.watch(tagListProvider).value ?? const <Tag>[];
    // Watched, not read inside the button's callback: the provider is
    // autoDispose, so nothing keeps it alive unless the screen holds it, and a
    // read of a provider with no listener has no value yet — which quietly hid
    // "from routine…" from the one menu it matters most in.
    _routines = ref.watch(routineListProvider).value ?? const <Trip>[];
    final book = ref.watch(currencyBookProvider);
    final l10n = AppLocalizations.of(context);

    final participantsByTrip = participantsAsync.value ?? const {};
    // People who take part in at least one trip — the participant filter's
    // candidates, de-duplicated by id and kept alphabetical.
    final people = <int, Person>{};
    for (final list in participantsByTrip.values) {
      for (final person in list) {
        people[person.id] = person;
      }
    }
    final peopleList = people.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final filterCount = query.activeFilterCount;

    // The three navigation actions, defined once so the wide and compact app
    // bars stay in sync: shown as icons when there is room, folded into an
    // overflow menu when there is not.
    final overflowActions = <(_OverflowAction, IconData, String)>[
      (
        _OverflowAction.connections,
        Icons.directions_transit_outlined,
        l10n.connectionSearch,
      ),
      (_OverflowAction.routines, Icons.repeat, l10n.routinesTitle),
      (_OverflowAction.stats, Icons.bar_chart, l10n.statsAllTripsOpen),
      (_OverflowAction.import, Icons.file_download_outlined, l10n.importTrip),
      if (sharedFoldersSupported)
        (
          _OverflowAction.sharedFolder,
          Icons.folder_shared_outlined,
          l10n.sharedFolderOpen,
        ),
      (_OverflowAction.settings, Icons.settings_outlined, l10n.settingsTitle),
    ];
    // Seven icons crowd the title off a phone's app bar but fit comfortably on
    // a tablet or desktop window.
    final wide = MediaQuery.sizeOf(context).width >= _wideAppBarBreakpoint;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: l10n.searchTripsHint,
                ),
                onChanged: ref.read(tripQueryProvider.notifier).setText,
              )
            : Text(l10n.tripsTitle),
        actions: _searching
            ? [
                IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close),
                  onPressed: _stopSearch,
                ),
              ]
            : [
                _ViewMenu(l10n: l10n),
                IconButton(
                  tooltip: l10n.searchTrips,
                  icon: const Icon(Icons.search),
                  onPressed: _startSearch,
                ),
                IconButton(
                  tooltip: l10n.filterTrips,
                  icon: Badge.count(
                    count: filterCount,
                    isLabelVisible: filterCount > 0,
                    child: const Icon(Icons.tune),
                  ),
                  onPressed: () => _openFilters(peopleList, tagList),
                ),
                if (wide)
                  for (final (action, icon, label) in overflowActions)
                    IconButton(
                      tooltip: label,
                      icon: Icon(icon),
                      onPressed: () => _runOverflowAction(action),
                    )
                else
                  PopupMenuButton<_OverflowAction>(
                    tooltip: MaterialLocalizations.of(context).showMenuTooltip,
                    onSelected: _runOverflowAction,
                    itemBuilder: (context) => [
                      for (final (action, icon, label) in overflowActions)
                        PopupMenuItem(
                          value: action,
                          child: ListTile(
                            leading: Icon(icon),
                            title: Text(label),
                          ),
                        ),
                    ],
                  ),
              ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _pickNewTripKind,
        icon: const Icon(Icons.add),
        label: Text(l10n.newTrip),
      ),
      body: tripsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(l10n.genericError('$error'))),
        data: (trips) {
          // The welcome belongs to the list; the calendar and the map are
          // drawn empty below like any other empty selection.
          if (trips.isEmpty && ref.watch(tripViewProvider) == TripView.list) {
            return const _EmptyState();
          }
          final idsByTrip = {
            for (final entry in participantsByTrip.entries)
              entry.key: {for (final p in entry.value) p.id},
          };
          final today = DateTime.now();
          final visible = applyTripQuery(
            trips,
            query: query,
            participantsByTrip: idsByTrip,
            tagsByTrip: {
              for (final entry in tagsByTrip.entries)
                entry.key: {for (final tag in entry.value) tag.id},
            },
            today: today,
            totalsByTrip: totalsByTrip,
          );
          // The same function with nothing asked of it, not `trips.length`: the
          // stream holds the routines too, and "3 of 45" must not be counting
          // templates the list could never show.
          final total = applyTripQuery(
            trips,
            query: const TripQuery(),
            participantsByTrip: const {},
            today: today,
          ).length;
          return Column(
            children: [
              // The tags in the open, not buried in the filter sheet: filing is
              // only worth doing if reading it back is one tap, and this is the
              // control that keeps a hundred commutes off the holidays.
              TagFilterBar(
                selected: query.tagIds,
                onChanged: (ids) => ref
                    .read(tripQueryProvider.notifier)
                    .setQuery(query.copyWith(tagIds: ids)),
                onManage: () => context.push('/tags'),
              ),
              QueryResultLine(
                label: l10n.tripsMatching(visible.length, total),
                onClear: query.hasActiveFilters
                    ? () => ref
                          .read(tripQueryProvider.notifier)
                          .setQuery(query.clearedFilters())
                    : null,
              ),
              Expanded(
                child: _buildList(
                  visible: visible,
                  query: query,
                  totalsByTrip: totalsByTrip,
                  tagsByTrip: tagsByTrip,
                  covers: covers,
                  book: book,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.luggage_outlined,
              size: 72,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.noTripsTitle,
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.noTripsBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_outlined,
              size: 72,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(l10n.noTripsFoundTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              query.isEmpty ? l10n.noTripsBody : l10n.noTripsFoundBody(query),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The one control that chooses between list, calendar and map.
///
/// A menu, not a button that cycles. Cycling reads unambiguously with two
/// states — the icon can show the other one — but with three it can only show
/// *the next*, and getting from the list to the map becomes two taps with a stop
/// in between. The stop is the problem: the map fetches tiles, so a control the
/// map merely lies on spends somebody's mobile data on the way past.
class _ViewMenu extends ConsumerWidget {
  const _ViewMenu({required this.l10n});

  final AppLocalizations l10n;

  static IconData _icon(TripView view) => switch (view) {
    TripView.list => Icons.view_list_outlined,
    TripView.calendar => Icons.calendar_month_outlined,
    TripView.map => Icons.map_outlined,
  };

  String _label(TripView view) => switch (view) {
    TripView.list => l10n.listView,
    TripView.calendar => l10n.calendarView,
    TripView.map => l10n.mapView,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(tripViewProvider);
    return PopupMenuButton<TripView>(
      // The icon shows what is on screen, not what a tap would bring — the
      // question it answers is "which view is this", and the menu below says
      // what else there is.
      icon: Icon(_icon(current)),
      tooltip: _label(current),
      onSelected: (view) => ref.read(tripViewProvider.notifier).set(view),
      itemBuilder: (context) => [
        for (final view in TripView.values)
          CheckedPopupMenuItem(
            value: view,
            checked: view == current,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(_icon(view)),
              title: Text(_label(view)),
            ),
          ),
      ],
    );
  }
}
