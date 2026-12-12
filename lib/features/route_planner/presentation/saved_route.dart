import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../attachments/trip_gallery.dart' show itemLabel;
import '../../../l10n/app_localizations.dart';

import '../../../data/database/app_database.dart';
import '../../../data/database/route_plan.dart';
import '../../../data/repositories/trip_repository.dart';
import '../../../data/database/tables.dart';
import '../../map/map_features.dart' show itemPositions;
import '../application/tour_planner_controller.dart';
import '../data/saved_tour.dart';
import '../domain/route_profile.dart';
import '../domain/tour.dart';
import 'route_planner_screen.dart';

/// Whether [item] is a leg the route planner made, and so opens its route in
/// the planner. A place of a tour does not: the route is offered where it is
/// read as one, on the run's label or on a leg standing alone.
bool isPlannedLeg(ItineraryItem item) =>
    decodeRoutePlan(item.routePlan)?.isLeg ?? false;

/// Opens the planner on the saved route [item] belongs to. Saving there
/// replaces the route's entries.
///
/// With [alone] it opens on [item]'s own section only: the button on a leg
/// that stands loose, as the legs of an ungrouped route do, is about that leg.
///
/// When the route cannot be read back (a way of travel this version does not
/// know), the snack bar says so rather than the button doing nothing.
Future<void> editSavedRoute(
  BuildContext context,
  WidgetRef ref,
  ItineraryItem item, {
  bool alone = false,
}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final saved = await loadSavedRoute(
    ref.read(repositoryProvider),
    item,
    alone: alone,
  );
  if (!navigator.mounted) return;
  if (saved == null) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.routeEditUnavailable)));
    return;
  }
  await planRoute(
    navigator.context,
    tripId: item.tripId,
    day: item.date,
    color: saved.color,
    editing: saved.tour,
  );
}

/// *Edit route* on a run's label: opens the one route of the run's
/// [stretches] (`routeStretches`), or asks which when there are several, a
/// run holding two routes or one a decision cuts in two.
Future<void> editRunRoute(
  BuildContext context,
  WidgetRef ref,
  List<List<ItineraryItem>> stretches,
) async {
  if (stretches.length == 1) {
    return editSavedRoute(context, ref, _firstLeg(stretches.single));
  }
  final picked = await showAppSheet<List<ItineraryItem>>(
    context,
    builder: (_) => _RouteStretchPicker(stretches: stretches),
  );
  if (picked == null || !context.mounted) return;
  await editSavedRoute(context, ref, _firstLeg(picked));
}

ItineraryItem _firstLeg(List<ItineraryItem> stretch) =>
    stretch.firstWhere(isPlannedLeg, orElse: () => stretch.first);

/// Where [stretch] runs from and to, as its entries name their ends, or null
/// when they name neither.
String? stretchEndsLabel(List<ItineraryItem> stretch) {
  String? named(String? text) =>
      (text?.trim().isEmpty ?? true) ? null : text!.trim();
  final first = stretch.first;
  final last = stretch.last;
  final from = named(
    first.kind == ItemKind.place ? first.location : first.fromLocation,
  );
  final to = named(
    last.kind == ItemKind.place ? last.location : last.toLocation,
  );
  if (from == null && to == null) return null;
  return '${from ?? '?'} → ${to ?? '?'}';
}

class _RouteStretchPicker extends StatelessWidget {
  const _RouteStretchPicker({required this.stretches});

  final List<List<ItineraryItem>> stretches;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.routeEdit, style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            l10n.routeEditWhich,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final stretch in stretches)
                  ListTile(
                    key: ValueKey('route-stretch-${stretch.first.id}'),
                    leading: const Icon(Icons.polyline_outlined),
                    title: Text(
                      stretchEndsLabel(stretch) ??
                          itemLabel(stretch.first) ??
                          l10n.untitledEntry,
                    ),
                    // Which entries it is, as the band lists them.
                    subtitle: Text(
                      [
                        for (final item in stretch)
                          itemLabel(item) ?? l10n.untitledEntry,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.of(context).pop(stretch),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reads the tour [item] belongs to out of the trip as it stands now, with the
/// color its trip draws in; with [alone], [item]'s own section of it. Null when
/// there is none the planner can open.
///
/// Read once and not watched: it is asked on a press, and what it answers is
/// handed to a screen that keeps its own copy to edit.
Future<({SavedTour tour, Color color})?> loadSavedRoute(
  TripRepository repository,
  ItineraryItem item, {
  bool alone = false,
}) async {
  final items = await repository.itemsFor(item.tripId);
  // The row as it is now; the one handed in may be a snapshot.
  final current = items.where((entry) => entry.id == item.id).firstOrNull;
  if (current == null) return null;
  final List<ItineraryItem> members;
  if (alone) {
    members = [current];
  } else {
    final sets = await repository.alternativeSetsFor(item.tripId);
    members = tourItemsAround(items, current, sets: sets.values.toList());
  }
  if (members.isEmpty) return null;
  final tracks = await repository.tracksOfItems([
    for (final member in members) member.id,
  ]);
  final tour = savedTourOf(
    members,
    (itemId) => [
      for (final track in tracks)
        if (track.itemId == itemId) track,
    ],
  );
  final trip = await repository.findTrip(item.tripId);
  if (tour == null || trip == null) return null;
  return (tour: tour, color: Color(trip.colorValue));
}

/// How the planner routes an entry typed in by hand that has the built-in
/// mode [mode] (null for none), or null when it does not: a train, a bus or a
/// flight runs to a timetable, which the connection search asks, and a lift
/// is the ski router's to find within a ski day.
SectionMode? plannerModeForEntry(TransportMode? mode) => switch (mode) {
  null || TransportMode.walk => const RoutedMode(RouteProfile.foot),
  TransportMode.bike => const RoutedMode(RouteProfile.bike),
  TransportMode.car => const RoutedMode(RouteProfile.car),
  TransportMode.ski => const SkiMode(),
  _ => null,
};

/// Opens the planner to give the entry [item], typed in by hand, its route,
/// from what its form holds now: its ends (with positions where set), its
/// start time and its way of travel [mode]. Saving keeps the entry, its notes,
/// costs, files and actual times, as saving a route edited again does; a route
/// that grows into several legs puts them in a group with it. Answers whether
/// it was saved.
Future<bool> planRouteForEntry(
  BuildContext context,
  WidgetRef ref, {
  required ItineraryItem item,
  required SectionMode mode,
  String? fromName,
  LatLng? from,
  String? toName,
  LatLng? to,
  int? startMinutes,
}) async {
  final navigator = Navigator.of(context);
  final repository = ref.read(repositoryProvider);
  final trip = await repository.findTrip(item.tripId);
  // Where the trip is, for a map opened on an entry with no position yet.
  final nearby = itemPositions(await repository.itemsFor(item.tripId));
  if (trip == null || !navigator.mounted) return false;
  return planRoute(
    navigator.context,
    tripId: item.tripId,
    day: item.date,
    color: Color(trip.colorValue),
    nearby: nearby,
    editing: entryAsSavedTour(
      itemId: item.id,
      groupId: item.groupId,
      tourId: TourPlannerController.newTourId(),
      mode: mode,
      from: from,
      fromName: fromName,
      to: to,
      toName: toName,
      startMinutes: startMinutes,
    ),
  );
}
