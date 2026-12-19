import 'dart:convert';

/// One waypoint of a planned route, as an entry keeps it.
class RoutePlanPoint {
  const RoutePlanPoint({
    required this.lat,
    required this.lon,
    this.name,
    this.isPlace = false,
    this.byRouter = false,
  });

  final double lat;
  final double lon;

  /// Whether the router chose the point rather than the user: where a run is
  /// laid out as several legs, the lift station or ferry pier one leg ends and
  /// the next begins at. Not a waypoint of the tour, so opening it again leaves it out.
  final bool byRouter;

  /// What the point was called, when it was given a name.
  final String? name;

  /// Whether the point is an entry of its own in the plan.
  final bool isPlace;
}

/// What the route planner made an entry from, kept in
/// `ItineraryItems.routePlan`.
///
/// A column of JSON and not a table, for the reason the stopovers are one: it
/// belongs to exactly one entry, is written once when a tour is saved and read
/// only when that tour is opened again.
///
/// Every entry of one saved tour carries the same [tour], which is how they
/// are found again as a tour: the legs, and the places between them. A leg
/// also keeps the [waypoints] it was led through, ends included, and how it
/// was traveled, which is what the router was asked with; a place keeps only
/// [tour] and [stayMinutes], its position being the entry's own.
///
/// The way of travel is kept as plain names ([profile], [straightMode]), read
/// back by the planner, so this file knows nothing about the planner's types
/// and the copies that carry the column need not either.
class RoutePlan {
  const RoutePlan({
    required this.tour,
    this.profile,
    this.straight = false,
    this.straightMode,
    this.waypoints = const [],
    this.seconds,
    this.meters,
    this.ski,
    this.ferry,
    this.part,
    this.pace,
    this.turns = const [],
    this.turnsAsked = false,
    this.stayMinutes,
  });

  /// Shared by the entries one tour was saved as.
  final String tour;

  /// The routing profile's name, for a leg the router found.
  final String? profile;

  /// Whether the leg is a line drawn by hand, with [straightMode] the built-in
  /// transport mode it was given, if any.
  final bool straight;
  final String? straightMode;

  /// The leg's waypoints in travel order, ends included. Empty on a place.
  final List<RoutePlanPoint> waypoints;

  /// What the router said the leg takes and how long it is, kept so that
  /// opening the tour again shows what it showed without asking again. The
  /// router's estimate, not the leg's time at [pace], so that opening it
  /// applies the pace once.
  final int? seconds;
  final double? meters;

  /// For a leg of a ski run, the name of the hardest piste grade the run was
  /// routed with; null on every other leg.
  final String? ski;

  /// For a ferry on a routed run, the name of the routing profile the run was
  /// routed with; null on every other leg. [profile] is then null: an app from
  /// before ferries were told apart would read the crossing as a road and open
  /// the run with the wrong line, where a leg without a way of travel it knows
  /// keeps it from opening the route at all.
  final String? ferry;

  /// For a leg of a run laid out as several, which part of it this is. On a
  /// ski run: `descent`, `walk`, or the name of the lift's transport mode
  /// (`gondola`, `chairLift`, `dragLift`, or `train` for a funicular). On a
  /// routed run over a ferry: `ferry`, or `routed` for the way to and from it.
  final String? part;

  /// Whether the leg is one of several its run was laid out as.
  bool get isPart => ski != null || part != null;

  /// The factor of the pace the tour timed the leg's way of travel at, where
  /// it was not the average one (`Pace` in the route planner). An older app
  /// ignores it.
  final double? pace;

  /// Where the router said to turn along the leg's stored line, by point of
  /// that line, with the kind of turn by name (`TurnKind` in the route
  /// planner) and a roundabout's exit. Empty where it said nothing.
  final List<RoutePlanTurn> turns;

  /// Whether the router was asked for the leg's [turns], which may then be
  /// none at all; false on a leg saved before they were asked for, whose line
  /// the planner asks for again when the tour is opened.
  final bool turnsAsked;

  /// On a place, how long the tour stays there, where it does. Kept beside the
  /// entry's times because a tour without a start time has none. An older app
  /// ignores it.
  final int? stayMinutes;

  bool get isLeg => waypoints.length >= 2;

  /// The plan of the same leg traveled the other way. Without its [turns],
  /// and as if they were never asked for: a left one way is no right the
  /// other at the same junction.
  RoutePlan get reversed => RoutePlan(
    tour: tour,
    profile: profile,
    straight: straight,
    straightMode: straightMode,
    waypoints: waypoints.reversed.toList(),
    seconds: seconds,
    meters: meters,
    ski: ski,
    ferry: ferry,
    part: part,
    pace: pace,
    stayMinutes: stayMinutes,
  );
}

String encodeRoutePlan(RoutePlan plan) => jsonEncode({
  'tour': plan.tour,
  'profile': ?plan.profile,
  if (plan.straight) 'straight': true,
  'mode': ?plan.straightMode,
  if (plan.waypoints.isNotEmpty)
    'points': [
      for (final point in plan.waypoints)
        {
          'lat': point.lat,
          'lon': point.lon,
          'name': ?point.name,
          if (point.isPlace) 'place': true,
          if (point.byRouter) 'router': true,
        },
    ],
  'seconds': ?plan.seconds,
  'meters': ?plan.meters,
  'ski': ?plan.ski,
  'ferry': ?plan.ferry,
  'part': ?plan.part,
  'pace': ?plan.pace,
  'stay': ?plan.stayMinutes,
  if (plan.turnsAsked || plan.turns.isNotEmpty)
    'turns': [
      for (final turn in plan.turns)
        [turn.index, turn.kind, if (turn.exit != 0) turn.exit],
    ],
});

/// Reads back what [encodeRoutePlan] wrote, or null for anything else: an
/// entry the planner did not make, or a string from a shared bundle that is
/// not one of ours. A waypoint without both coordinates makes the whole plan
/// unreadable, since a tour reopened with a point missing is another tour.
RoutePlan? decodeRoutePlan(String? encoded) {
  if (encoded == null || encoded.isEmpty) return null;
  final Object? json;
  try {
    json = jsonDecode(encoded);
  } on FormatException {
    return null;
  }
  if (json is! Map) return null;
  final tour = json['tour'];
  if (tour is! String || tour.isEmpty) return null;
  final waypoints = <RoutePlanPoint>[];
  final points = json['points'];
  if (points is List) {
    for (final point in points) {
      if (point is! Map) return null;
      final lat = point['lat'];
      final lon = point['lon'];
      if (lat is! num || lon is! num) return null;
      if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;
      final name = point['name'];
      waypoints.add(
        RoutePlanPoint(
          lat: lat.toDouble(),
          lon: lon.toDouble(),
          name: name is String ? name : null,
          isPlace: point['place'] == true,
          byRouter: point['router'] == true,
        ),
      );
    }
  }
  final profile = json['profile'];
  final mode = json['mode'];
  final seconds = json['seconds'];
  final meters = json['meters'];
  final ski = json['ski'];
  final ferry = json['ferry'];
  final part = json['part'];
  final pace = json['pace'];
  final turns = json['turns'];
  final stay = json['stay'];
  return RoutePlan(
    tour: tour,
    profile: profile is String ? profile : null,
    straight: json['straight'] == true,
    straightMode: mode is String ? mode : null,
    waypoints: waypoints,
    seconds: seconds is num ? seconds.round() : null,
    meters: meters is num ? meters.toDouble() : null,
    ski: ski is String ? ski : null,
    ferry: ferry is String ? ferry : null,
    part: part is String ? part : null,
    pace: pace is num ? pace.toDouble() : null,
    turns: [
      if (turns is List)
        for (final turn in turns)
          if (turn is List && turn.length >= 2)
            if ((turn[0], turn[1]) case (final int index, final String kind))
              (
                index: index,
                kind: kind,
                exit: turn.length > 2 && turn[2] is int ? turn[2] as int : 0,
              ),
    ],
    turnsAsked: turns is List,
    stayMinutes: stay is int && stay > 0 ? stay : null,
  );
}

/// A turn as a leg's plan keeps it ([RoutePlan.turns]).
typedef RoutePlanTurn = ({int index, String kind, int exit});

/// [encoded] with its leg traveled the other way, for a copy that runs back
/// along the same way. Unreadable or absent stays as it is.
String? reversedRoutePlan(String? encoded) {
  final plan = decodeRoutePlan(encoded);
  return plan == null ? encoded : encodeRoutePlan(plan.reversed);
}
