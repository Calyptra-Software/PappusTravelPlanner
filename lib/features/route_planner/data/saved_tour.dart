import 'package:latlong2/latlong.dart';

import '../../../core/format/civil_date.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/route_plan.dart';
import '../../../data/database/tables.dart';
import '../../../data/database/track_points.dart';
import '../../itinerary/entry_times.dart';
import '../../itinerary/leg_clocks.dart';
import '../../map/map_features.dart';
import '../domain/pace.dart';
import '../domain/piste_difficulty.dart';
import '../domain/route_turn.dart';
import '../domain/route_profile.dart';
import '../domain/routed_path.dart';
import '../domain/tour.dart';
import '../tour_entries.dart';
import 'tour_mapper.dart';

/// A tour the planner saved, read back from the entries it was saved as.
class SavedTour {
  const SavedTour({
    required this.tourId,
    required this.itemIds,
    required this.groupId,
    required this.tour,
    required this.paths,
    this.startMinutes,
    this.legItems = const {},
    this.placeItems = const {},
    this.namedByTitle = const {},
    this.runParts = const {},
    this.ferryItems = const [],
    this.paces = const {},
    this.adoptedEnds,
    this.nextMode,
  });

  /// For an entry typed in by hand and given its route now
  /// ([entryAsSavedTour]): the names of its two ends. The points set first
  /// take the first missing of keys 0 and 1 and that end's name, so the leg
  /// between them is the entry and keeps its row. Null for a tour the planner
  /// saved.
  final ({String? from, String? to})? adoptedEnds;

  /// How the first section is traveled while the tour has none yet.
  final SectionMode? nextMode;

  /// The pace each way of travel in the tour was timed at, by `paceKeyOf`:
  /// [Pace.average] where a leg's plan names none, so the tour opens with the
  /// times it was saved with, whatever pace was set since.
  final Map<String, Pace> paces;

  /// The legs a run was laid out as, where it was several (a ski run, a way
  /// over a ferry), in order, by the keys of the run's two ends: what each leg
  /// is ([RoutePlan.part]), what it was called, and its entry. What saving the
  /// tour again keeps of such a run.
  final Map<(int, int), List<({String? part, String? title, int id})>> runParts;

  /// The entry of each ferry, with the two piers it runs between.
  final List<({LatLng from, LatLng to, int id})> ferryItems;

  /// The leg entry that runs between two of [tour]'s waypoints, by their
  /// `TourWaypoint.key`s, and the place entry that stands at one. What saving
  /// the tour again keeps (`keptEntryIds`).
  final Map<(int, int), int> legItems;
  final Map<int, int> placeItems;

  /// The places among the entries whose name stands in their title, as the
  /// planner once wrote it: saving again moves it to where a place is named.
  final Set<int> namedByTitle;

  /// What marks the entries as one tour; kept when the tour is saved again.
  final String tourId;

  /// The entries the tour is saved as, in plan order: what saving it again
  /// takes out. Empty for a tour that is new and only opens on its first
  /// points ([newTourBetween]).
  final List<int> itemIds;

  /// Whether the tour has no entries yet, so that saving it adds them rather
  /// than writing over any.
  bool get isNew => itemIds.isEmpty;

  /// The group the entries share, when they share one.
  final int? groupId;

  final Tour tour;

  /// The router's answers the entries still hold, by `runKey`: each leg's
  /// stored line with its heights. Opening a tour therefore asks the router
  /// nothing, except about a leg whose line was removed since. A line drawn by
  /// hand is here by `lineRunKey` where it was saved with heights.
  final Map<String, RoutedPath> paths;

  /// When the first entry starts, if it was given a time.
  final int? startMinutes;
}

/// The entry [itemId], typed in by hand, as a tour of its one leg to be
/// planned, so that saving the route keeps the entry (`keptEntryIds`).
///
/// Its ends are the tour's first waypoints, keyed 0 and 1, where they have a
/// position: the end alone where the start has none would be a start. An end
/// without one is set on the map by the user, who is told its name
/// ([SavedTour.adoptedEnds]); it is never looked up by the name.
SavedTour entryAsSavedTour({
  required int itemId,
  required int? groupId,
  required String tourId,
  required SectionMode mode,
  LatLng? from,
  String? fromName,
  LatLng? to,
  String? toName,
  int? startMinutes,
}) {
  final waypoints = [
    if (from != null) ...[
      TourWaypoint(from, name: fromName, key: 0),
      if (to != null) TourWaypoint(to, name: toName, key: 1),
    ],
  ];
  return SavedTour(
    tourId: tourId,
    itemIds: [itemId],
    groupId: groupId,
    tour: Tour(waypoints: waypoints, modes: [if (waypoints.length == 2) mode]),
    paths: const {},
    startMinutes: startMinutes,
    legItems: {(0, 1): itemId},
    adoptedEnds: (from: fromName, to: toName),
    nextMode: mode,
  );
}

/// A new tour planned between [before] and [after], the entries around the
/// option of a decision inside a run it is planned into: it starts where
/// [before] leaves you and runs to where [after] begins, as [before] or else
/// [after] was planned to be traveled (on foot when neither was). An end
/// without a position is left for the map, and with no start there is no tour
/// to open on (null): an end alone would be taken for a start.
///
/// The tour is new ([SavedTour.isNew]): saving it adds its entries into the
/// option, as saving a tour planned there from nothing does.
SavedTour? newTourBetween({
  required ItineraryItem? before,
  required ItineraryItem? after,
  required String tourId,
}) {
  final from = before == null ? null : _leavesAt(before);
  if (from == null) return null;
  final to = after == null ? null : _reachedAt(after);
  final mode =
      _plannedModeOf(before) ??
      _plannedModeOf(after) ??
      const RoutedMode(RouteProfile.foot);
  return SavedTour(
    tourId: tourId,
    itemIds: const [],
    groupId: null,
    tour: Tour(waypoints: [from, ?to], modes: [if (to != null) mode]),
    paths: const {},
    nextMode: mode,
  );
}

/// Where [item] leaves you, as a point to plan from: a place where it stands,
/// a leg where it arrives. Null without a position.
TourWaypoint? _leavesAt(ItineraryItem item) => switch (item.kind) {
  ItemKind.place => _pointAt(item.lat, item.lon, item.location),
  ItemKind.transport => _pointAt(item.toLat, item.toLon, item.toLocation),
};

/// Where [item] begins, as a point to plan to: a place where it stands, a leg
/// where it departs. Null without a position.
TourWaypoint? _reachedAt(ItineraryItem item) => switch (item.kind) {
  ItemKind.place => _pointAt(item.lat, item.lon, item.location),
  ItemKind.transport => _pointAt(item.fromLat, item.fromLon, item.fromLocation),
};

TourWaypoint? _pointAt(double? lat, double? lon, String? name) =>
    lat == null || lon == null
    ? null
    : TourWaypoint(
        LatLng(lat, lon),
        name: (name?.trim().isEmpty ?? true) ? null : name!.trim(),
      );

/// How the leg [item] was planned to be traveled, or null for an entry the
/// planner did not make, a place, or a way this version does not know.
SectionMode? _plannedModeOf(ItineraryItem? item) {
  final plan = decodeRoutePlan(item?.routePlan);
  return plan != null && plan.isLeg ? _modeOf(plan) : null;
}

/// The entries of the tour [opened] belongs to, in plan order, or empty when
/// it does not belong to one.
///
/// A tour's entries carry one tour id, but an id alone is not a tour: a copy
/// of an entry carries it too. So the entries are also on [opened]'s day, in
/// its group and option, and **connected**: each leg starts where the one
/// before it ended. That is the stretch around [opened] the planner could have
/// written in one go, which is the only thing it can honestly open.
///
/// A decision among [sets] that stands between two of them in their slot (on
/// the day, or among a run's members) ends the stretch there too, however
/// well the two ends meet: the planner cannot write the decision, and a
/// stretch around it would be saved back over it (`RoutineDao.rewriteRoute`
/// numbers the entries it writes one after the other).
///
/// Two legs with no place between them also part where the planner would not
/// end a leg by itself ([_meetAsLegs]): opened together they would be one leg,
/// and saving would delete the second's entry.
List<ItineraryItem> tourItemsAround(
  List<ItineraryItem> items,
  ItineraryItem opened, {
  List<AlternativeSet> sets = const [],
}) {
  final tourId = decodeRoutePlan(opened.routePlan)?.tour;
  if (tourId == null) return const [];
  final candidates = [
    for (final item in items)
      if (normalizeDay(item.date) == normalizeDay(opened.date) &&
          item.groupId == opened.groupId &&
          item.alternativeId == opened.alternativeId &&
          decodeRoutePlan(item.routePlan)?.tour == tourId)
        item,
  ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  // An option holds no decision, so only a stretch on the day or in a run
  // can have one in between.
  final between = opened.alternativeId != null
      ? const <int>[]
      : [
          for (final set in sets)
            if (normalizeDay(set.date) == normalizeDay(opened.date) &&
                set.groupId == opened.groupId)
              set.sortOrder,
        ];

  final chains = <List<ItineraryItem>>[];
  RoutePlanPoint? end;
  int? previous;
  ItineraryItem? before;
  for (final item in candidates) {
    final plan = decodeRoutePlan(item.routePlan)!;
    // A tie counts as between: the stretch is only ever cut shorter for it.
    final decided =
        previous != null &&
        between.any((order) => order >= previous! && order <= item.sortOrder);
    previous = item.sortOrder;
    final bool connected;
    if (plan.isLeg) {
      connected =
          !decided &&
          end != null &&
          _same(end, plan.waypoints.first) &&
          (before?.kind != ItemKind.transport || _meetAsLegs(before!, item));
      end = plan.waypoints.last;
    } else {
      // A place stands at the end of the leg that reaches it; one standing
      // anywhere else opens the stretch that leaves it.
      connected =
          !decided &&
          end != null &&
          item.lat != null &&
          item.lon != null &&
          _at(end, item.lat!, item.lon!);
      if (!connected && item.lat != null && item.lon != null) {
        end = RoutePlanPoint(lat: item.lat!, lon: item.lon!);
      }
    }
    before = item;
    if (connected) {
      chains.last.add(item);
    } else {
      chains.add([item]);
    }
  }
  // [opened] is among the candidates (it shares its own day, group, option
  // and tour), so one chain holds it.
  return chains.firstWhere(
    (chain) => chain.any((item) => item.id == opened.id),
  );
}

/// Whether the legs [before] and [after], which meet with no place between
/// them, stay two legs when opened as one tour (`tourRuns`): the way of travel
/// changes, or the point they meet at has a name. The legs a run was laid out
/// as meet wherever the router had them meet and are read back as they are.
bool _meetAsLegs(ItineraryItem before, ItineraryItem after) {
  final from = decodeRoutePlan(before.routePlan)!;
  final to = decodeRoutePlan(after.routePlan)!;
  final mode = _modeOf(from);
  return from.isPart && to.isPart ||
      mode == null ||
      mode != _modeOf(to) ||
      _nonEmpty(from.waypoints.last.name) != null ||
      _nonEmpty(before.toLocation) != null ||
      _nonEmpty(after.fromLocation) != null;
}

/// The saved routes among [items], the entries of one run, each as the
/// stretch the planner opens it as ([tourItemsAround]), in the run's order.
/// [sets] are the run's decisions, each ending a stretch.
///
/// More than one when the run holds two routes, or one a decision cuts in
/// two: what *Edit route* on the run's label asks to choose from.
List<List<ItineraryItem>> routeStretches(
  List<ItineraryItem> items, {
  List<AlternativeSet> sets = const [],
}) {
  final stretches = <List<ItineraryItem>>[];
  final taken = <int>{};
  for (final item in items) {
    if (taken.contains(item.id)) continue;
    if (!(decodeRoutePlan(item.routePlan)?.isLeg ?? false)) continue;
    final stretch = tourItemsAround(items, item, sets: sets);
    taken.addAll(stretch.map((i) => i.id));
    stretches.add(stretch);
  }
  return stretches;
}

/// Reads [members], the entries of one tour in plan order, back into the tour
/// they were saved from. [tracksOf] gives an entry's stored lines.
///
/// Null when there is no leg among them, or a leg was planned with a profile
/// this version does not know: a tour opened with a section it cannot name
/// would be saved back as another tour.
///
/// A waypoint is a place only when the place's entry is among [members],
/// whatever the legs' plans say of it. A route opened without a place it runs
/// through (taken out of the group, or turned into a decision) would otherwise
/// add that place a second time when it is saved.
SavedTour? savedTourOf(
  List<ItineraryItem> members,
  List<Track> Function(int itemId) tracksOf,
) {
  final legs = [
    for (final item in members)
      if (decodeRoutePlan(item.routePlan) case final plan? when plan.isLeg)
        (item: item, plan: plan),
  ];
  if (legs.isEmpty) return null;

  final waypoints = <TourWaypoint>[];
  final modes = <SectionMode>[];
  final paces = <String, Pace>{};
  // The waypoint indices each leg runs between, to find its run again. One of
  // several legs of a run may start or end at a point the router chose, which
  // is no waypoint: it is placed at the waypoint before it, and only its start
  // counts.
  final spans = <({int first, int last})>[];
  // Where each leg's ends stand in [waypoints], where they are waypoints.
  final ends = <({int? from, int? to})>[];
  // Where the stretch begins and ends is a waypoint even where the router
  // chose it: a part of a run a decision cut off (a lift or a ferry moved into
  // an option, say) begins and ends at stations, and would have no tour without
  // them.
  final start = legs.first.plan.waypoints.first;
  final finish = legs.last.plan.waypoints.last;
  bool isWaypoint(RoutePlanPoint point) =>
      !point.byRouter || identical(point, start) || identical(point, finish);
  for (final (item: _, :plan) in legs) {
    final mode = _modeOf(plan);
    if (mode == null) return null;
    if (paceKeyOf(mode) case final key?) {
      paces[key] = Pace.of(plan.pace ?? 1) ?? Pace.average;
    }
    final first = waypoints.isEmpty ? 0 : waypoints.length - 1;
    // The leg's first waypoint is the one the leg before it ended on.
    final points = waypoints.isEmpty ? plan.waypoints : plan.waypoints.skip(1);
    for (final point in points) {
      if (!isWaypoint(point)) continue;
      waypoints.add(_waypoint(point));
      if (waypoints.length > 1) modes.add(mode);
    }
    spans.add((first: first, last: waypoints.length - 1));
    ends.add((
      from: isWaypoint(plan.waypoints.first) ? first : null,
      to: isWaypoint(plan.waypoints.last) ? waypoints.length - 1 : null,
    ));
  }
  if (waypoints.length < 2) return null;
  // Each waypoint is keyed by where it stands in the tour as saved, and named
  // as the entries now name it: an end renamed in the entry's form since, or
  // a place retitled, is what the planner shows and saves back, rather than
  // the name the plan was written with.
  final names = <int, String>{};
  final legItems = <(int, int), int>{};
  for (final (index, (:item, :plan)) in legs.indexed) {
    final span = spans[index];
    if (!plan.isPart) legItems[(span.first, span.last)] = item.id;
    if (ends[index].from case final from?) {
      if (_nonEmpty(item.fromLocation) case final name?) names[from] = name;
    }
    if (ends[index].to case final to?) {
      if (_nonEmpty(item.toLocation) case final name?) names[to] = name;
    }
  }
  // A place stands where the leg before it ended, or at the start of the tour.
  final placeItems = <int, int>{};
  final stays = <int, int>{};
  final namedByTitle = <int>{};
  var at = 0;
  var leg = 0;
  for (final item in members) {
    if (item.kind == ItemKind.place) {
      if (placeItems.containsKey(at)) continue;
      placeItems[at] = item.id;
      stays[at] = _stayAt(item);
      if (_nonEmpty(item.location) case final name?) {
        names[at] = name;
      } else if (_nonEmpty(item.title) case final title?) {
        names[at] = title;
        namedByTitle.add(item.id);
      }
    } else if (leg < legs.length && legs[leg].item.id == item.id) {
      at = spans[leg].last;
      leg++;
    }
  }
  final keyed = [
    for (final (index, waypoint) in waypoints.indexed)
      TourWaypoint(
        waypoint.position,
        name: names[index] ?? waypoint.name,
        isPlace: placeItems.containsKey(index),
        stayMinutes: stays[index] ?? 0,
        key: index,
      ),
  ];

  final tour = Tour(waypoints: keyed, modes: modes);

  final paths = <String, RoutedPath>{};
  final runs = tourRuns(tour);
  // The legs of each run that is several, in order, by the run's index.
  final partLegs = <int, List<int>>{};
  for (final (index, (:item, :plan)) in legs.indexed) {
    final span = spans[index];
    if (plan.isPart) {
      final run = runs.indexWhere(
        (run) => run.first <= span.first && span.first < run.last,
      );
      if (run < 0) return null;
      (partLegs[run] ??= []).add(index);
      continue;
    }
    final run = runs
        .where((run) => run.first == span.first && run.last == span.last)
        .firstOrNull;
    final key = run == null ? null : runKey(tour, run) ?? lineRunKey(tour, run);
    if (key == null) continue;
    final path = _storedPath(tracksOf(item.id), plan);
    // A line drawn by hand is kept for its heights; without them the planner
    // draws it from its waypoints and asks for them. A routed line saved
    // before turns were asked for is asked for again, turns and all, so that
    // saving the tour again gives it what navigating it needs.
    if (path != null &&
        (plan.straight ? path.elevations != null : plan.turnsAsked)) {
      paths[key] = path;
    }
  }
  final runParts =
      <(int, int), List<({String? part, String? title, int id})>>{};
  for (final MapEntry(key: runIndex, value: legIndices) in partLegs.entries) {
    final run = runs[runIndex];
    final parts = [for (final index in legIndices) legs[index]];
    final path = _storedRun(
      parts,
      tracksOf,
      keyed.sublist(run.first, run.last + 1),
    );
    final key = runKey(tour, run);
    if (path != null && key != null) paths[key] = path;
    runParts[(run.first, run.last)] = [
      for (final (:item, :plan) in parts)
        (part: plan.part, title: _nonEmpty(item.title), id: item.id),
    ];
  }

  // By the ends of the line, not the waypoints: one the user set at a pier
  // stands where it was tapped, a few meters off.
  final ferryItems = [
    for (final (:item, :plan) in legs)
      if (plan.ferry != null)
        if (_storedPath(tracksOf(item.id), plan)?.points case final line?)
          (from: line.first, to: line.last, id: item.id),
  ];

  final groups = {for (final item in members) item.groupId};
  return SavedTour(
    tourId: legs.first.plan.tour,
    itemIds: [for (final item in members) item.id],
    groupId: groups.length == 1 ? groups.single : null,
    tour: tour,
    paths: paths,
    startMinutes: members.first.startMinutes,
    legItems: legItems,
    placeItems: placeItems,
    namedByTitle: namedByTitle,
    runParts: runParts,
    ferryItems: ferryItems,
    paces: paces,
  );
}

/// How long the tour stays at the place [item]: between its planned times where
/// it has both, so that an end changed in the entry's form since is what the
/// planner shows and saves back, else what its plan kept.
int _stayAt(ItineraryItem item) {
  final EntryTimes(:plannedStart, :plannedEnd) = item.times;
  if (plannedStart != null && plannedEnd != null && plannedEnd > plannedStart) {
    return plannedEnd - plannedStart;
  }
  return decodeRoutePlan(item.routePlan)?.stayMinutes ?? 0;
}

String? _nonEmpty(String? text) {
  final trimmed = text?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

/// Which of [entries], the tour about to be saved again, keep the entry they
/// were saved as: one id per entry, null where the entry is new.
///
/// An entry is the same entry for as long as the user can see it is: a place
/// while its waypoint stands, however moved, renamed or reordered; a leg while
/// it runs between the same two waypoints. A leg split at a point inside it
/// keeps its row for the first half, which starts where it did. Nothing is
/// matched by position or by order alone, which would hand one entry's notes
/// and photographs to another. Each row is kept at most once.
///
/// A ferry is the same entry while it runs between the same two piers,
/// wherever the waypoints around it went: the booking is for the crossing. The
/// road up to the first ferry counts as a leg split there, so that a route
/// saved before ferries were told apart keeps its entry too.
List<int?> keptEntryIds(List<TourEntry> entries, SavedTour saved) {
  final kept = List<int?>.filled(entries.length, null);
  final claimed = <int>{};
  int? claim(int? id) {
    if (id == null || !claimed.add(id)) return null;
    return id;
  }

  for (final (index, entry) in entries.indexed) {
    kept[index] = switch (entry) {
      TourPlace(:final waypoint) => claim(saved.placeItems[waypoint.key]),
      TourLeg(:final part?, :final path)
          when part.segment.kind == SegmentKind.ferry =>
        claim(_keptFerry(path.points.first, path.points.last, saved, claimed)),
      TourLeg(:final part?) => claim(_keptPart(part, saved)),
      TourLeg(:final from, :final to) when from.key != null && to.key != null =>
        claim(saved.legItems[(from.key!, to.key!)]),
      TourLeg() => null,
    };
  }
  // The first half of a split leg: it starts where an old leg started and
  // ends at a point that lay inside that leg (a key between its ends, the keys
  // being the saved order) or was set since. A leg that merely starts at the
  // same point after a reorder is not a half of anything.
  final startedAs = {
    ...saved.legItems,
    for (final MapEntry(:key, value: parts) in saved.runParts.entries)
      if (parts.first case (part: 'routed', title: _, :final id)) key: id,
  };
  for (final (index, entry) in entries.indexed) {
    if (kept[index] != null || entry is! TourLeg) continue;
    final part = entry.part;
    final startsRun =
        part == null ||
        (part.index == 0 && part.segment.kind == SegmentKind.routed);
    if (!startsRun) continue;
    final from = (part?.runFrom ?? entry.from).key;
    final to = (part?.runTo ?? entry.to).key;
    if (from == null) continue;
    for (final MapEntry(key: (first, last), value: id) in startedAs.entries) {
      final inside = to == null || (to > first && to <= last);
      if (first == from && inside && !claimed.contains(id)) {
        kept[index] = claim(id);
        break;
      }
    }
  }
  return kept;
}

/// The entry of the ferry from the pier at [from] to the one at [to], if the
/// tour had it: the first of them not yet [claimed], for a ferry taken twice.
int? _keptFerry(LatLng from, LatLng to, SavedTour saved, Set<int> claimed) {
  bool same(LatLng a, LatLng b) =>
      (a.latitude - b.latitude).abs() < 1e-5 &&
      (a.longitude - b.longitude).abs() < 1e-5;
  for (final ferry in saved.ferryItems) {
    if (same(ferry.from, from) &&
        same(ferry.to, to) &&
        !claimed.contains(ferry.id)) {
      return ferry.id;
    }
  }
  return null;
}

/// The entry a leg of a run laid out as several was saved as, if it is the
/// same entry: its run runs between the same two waypoints, and the leg is the
/// same ride or descent at the same place in it, by what it is and what it is
/// called. A road the router gave no name is told by its place alone, its
/// title being the user's.
int? _keptPart(TourLegPart part, SavedTour saved) {
  final from = part.runFrom.key;
  final to = part.runTo.key;
  if (from == null || to == null) return null;
  final old = saved.runParts[(from, to)];
  if (old == null || part.index >= old.length) return null;
  final same = old[part.index];
  final named = part.segment.kind != SegmentKind.routed;
  return same.part == routePlanPartOf(part.segment) &&
          (!named || same.title == part.title)
      ? same.id
      : null;
}

/// The line the router gave for a leg, as the leg still holds it: its routed
/// track, with the totals the plan kept beside it.
RoutedPath? _storedPath(List<Track> tracks, RoutePlan plan) {
  for (final track in tracks) {
    if (track.source != TrackSource.routed) continue;
    final List<LatLng> points;
    try {
      points = decodeTrackPoints(track.points);
    } on FormatException {
      continue;
    }
    if (points.length < 2) continue;
    final seconds = plan.seconds;
    return RoutedPath.measured(
      points: points,
      elevations: trackElevationsOrNull(track.elevations, points.length),
      lengthMeters: plan.meters ?? lineLength(points),
      duration: seconds == null ? null : Duration(seconds: seconds),
      // A turn named by a point the line does not have, or by a kind this
      // version does not know, is left out.
      turns: [
        for (final turn in plan.turns)
          if (turn.index >= 0 && turn.index < points.length)
            if (TurnKind.byName(turn.kind) case final kind?)
              RouteTurn(turn.index, kind, exit: turn.exit),
      ],
    );
  }
  return null;
}

SectionMode? _modeOf(RoutePlan plan) {
  if (plan.ski case final ski?) {
    final difficulty = PisteDifficulty.byName(ski);
    return difficulty == null ? null : SkiMode(difficulty);
  }
  if (plan.straight) {
    return StraightMode(
      TransportMode.values
          .where((mode) => mode.name == plan.straightMode)
          .firstOrNull,
    );
  }
  final profile = RouteProfile.byName(plan.profile ?? plan.ferry);
  return profile == null ? null : RoutedMode(profile);
}

/// The path of a run laid out as several legs as its legs [parts] still hold
/// it: their lines one after the other, each a segment, with what each plan
/// kept beside it. [waypoints] are the run's, placed where they lie along the
/// path again.
///
/// A leg of a ski run without a stored line was two points, its ends. On a
/// routed run the line was removed since, or is as old as a leg saved before
/// turns were asked for: null then, so that the router is asked again.
///
/// A ferry takes as long as its entry's planned times say, where the user gave
/// it both, which is the only way its time is known ([PathSegment.duration]).
RoutedPath? _storedRun(
  List<({ItineraryItem item, RoutePlan plan})> parts,
  List<Track> Function(int itemId) tracksOf,
  List<TourWaypoint> waypoints,
) {
  final points = <LatLng>[];
  // Heights only where every leg kept its own, as `RoutedPath.elevations`
  // is all or nothing.
  List<double>? elevations = [];
  final segments = <PathSegment>[];
  final turns = <RouteTurn>[];
  for (final (:item, :plan) in parts) {
    final kind = switch (plan.part) {
      'descent' => SegmentKind.descent,
      'walk' => SegmentKind.walk,
      'ferry' => SegmentKind.ferry,
      'routed' => SegmentKind.routed,
      _ => SegmentKind.lift,
    };
    final liftMode = kind == SegmentKind.lift
        ? TransportMode.values.where((m) => m.name == plan.part).firstOrNull
        : null;
    if (kind == SegmentKind.lift && liftMode == null) return null;
    final stored = _storedPath(tracksOf(item.id), plan);
    if (plan.ski == null && (stored == null || !plan.turnsAsked)) return null;
    final line =
        stored?.points ??
        [
          for (final point in [plan.waypoints.first, plan.waypoints.last])
            LatLng(point.lat, point.lon),
        ];
    final start = points.isEmpty ? 0 : points.length - 1;
    final heights = stored?.elevations;
    elevations = heights == null || elevations == null
        ? null
        : [...elevations, ...(points.isEmpty ? heights : heights.skip(1))];
    points.addAll(points.isEmpty ? line : line.skip(1));
    turns.addAll([
      for (final turn in stored?.turns ?? const <RouteTurn>[])
        turn.at(turn.index + start),
    ]);
    final seconds = kind == SegmentKind.ferry
        ? _crossingSeconds(item) ?? plan.seconds
        : plan.seconds;
    segments.add(
      PathSegment(
        start: start,
        end: points.length - 1,
        kind: kind,
        liftMode: liftMode,
        lengthMeters: plan.meters ?? lineLength(line),
        duration: seconds == null && plan.ski == null
            ? null
            : Duration(seconds: seconds ?? 0),
        // The router names no road and no ferry, so a title there is the
        // user's and not the line's.
        name: plan.ski == null ? null : _nonEmpty(item.title),
        fromName: _nonEmpty(item.fromLocation),
        toName: _nonEmpty(item.toLocation),
      ),
    );
  }
  if (points.length < 2) return null;
  // Each waypoint at the point nearest it, never before the one before it.
  final reached = <int>[];
  for (final (index, waypoint) in waypoints.indexed) {
    if (index == 0) {
      reached.add(0);
      continue;
    }
    if (index == waypoints.length - 1) {
      reached.add(points.length - 1);
      continue;
    }
    reached.add(
      nearestIndex(points, waypoint.position, reached.last, points.length - 1),
    );
  }
  return RoutedPath.measured(
    points: points,
    lengthMeters: segments.fold(0, (sum, s) => sum + s.lengthMeters),
    elevations: elevations,
    duration: segments.any((s) => s.duration == null)
        ? null
        : Duration(
            seconds: segments.fold(0, (sum, s) => sum + s.duration!.inSeconds),
          ),
    turns: turns,
  ).inSegments(segments, waypointIndices: reached);
}

/// How long the ferry [item] takes by its planned times, or null where it does
/// not have both. A crossing between two time zones is off by their difference
/// unless the entry says which they are.
int? _crossingSeconds(ItineraryItem item) {
  final EntryTimes(:plannedStart, :plannedEnd) = item.elapsed;
  return plannedStart != null && plannedEnd != null && plannedEnd > plannedStart
      ? (plannedEnd - plannedStart) * 60
      : null;
}

TourWaypoint _waypoint(RoutePlanPoint point) => TourWaypoint(
  LatLng(point.lat, point.lon),
  name: point.name,
  isPlace: point.isPlace,
);

bool _same(RoutePlanPoint a, RoutePlanPoint b) => _at(a, b.lat, b.lon);

/// Within about a decimeter: the same waypoint, written twice.
bool _at(RoutePlanPoint point, double lat, double lon) =>
    (point.lat - lat).abs() < 1e-6 && (point.lon - lon).abs() < 1e-6;
