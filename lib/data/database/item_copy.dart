import 'package:drift/drift.dart';

import '../../core/format/civil_date.dart';
import '../../features/itinerary/entry_times.dart';
import 'app_database.dart';
import 'stopovers.dart';

/// The **plan** an itinerary item carries, as a companion ready to insert a
/// copy: its title, times, notes, location, route and mode — everything that
/// describes what the entry *is*.
///
/// Deliberately not its identity, and not its **costs**: a cost records a
/// payment that happened once, so duplicating it would invent money inside a
/// trip whose totals and settle-up depend on it. Grouping is dropped too unless
/// [groupId] is given — the caller decides where the copy lands ([date],
/// [alternativeId], [groupId], [sortOrder]).
///
/// Its **provenance** only while it stays on its day: `sourceTripId` names one
/// dated run of one service at the routing provider, so a copy on another day
/// would refresh its live times from a train it is not, while a copy on the
/// same day (a duplicated option, a group copied into a decision) *is* that
/// train and stays refreshable. What the routing service told us *about the
/// plan* — the day the entry ends on, the endpoint coordinates, the stops
/// passed through — is part of what the entry is and does travel.
///
/// Shared by every duplicate in the app (an item, a group, a whole option) so
/// they all carry exactly the same fields — a new column added here reaches all
/// of them at once.
ItineraryItemsCompanion copyItemPlan(
  ItineraryItem item, {
  required DateTime date,
  int? alternativeId,
  int? groupId,
  required int sortOrder,
}) => ItineraryItemsCompanion.insert(
  tripId: item.tripId,
  date: date,
  kind: item.kind,
  sortOrder: Value(sortOrder),
  alternativeId: Value(alternativeId),
  groupId: Value(groupId),
  title: Value(item.title),
  startMinutes: Value(item.startMinutes),
  endMinutes: Value(item.endMinutes),
  actualStartMinutes: Value(item.actualStartMinutes),
  actualEndMinutes: Value(item.actualEndMinutes),
  endDayOffset: Value(item.endDayOffset),
  notes: Value(item.notes),
  location: Value(item.location),
  // Where the place is, beside what it is called. A copy lands on another day,
  // never in another town, so the position travels exactly as the name does.
  lat: Value(item.lat),
  lon: Value(item.lon),
  // How it is drawn on the map. Part of what the entry *is* as much as its
  // title is: a commute the user drew in green is still that commute on the day
  // it is copied onto, and a copy that reverted to the trip's accent would have
  // to be re-colored every time.
  colorValue: Value(item.colorValue),
  // Whether the segment between the ends is drawn: a statement about the same
  // two ends the copy carries, so it goes where they go.
  chordDisplay: Value(item.chordDisplay),
  mode: Value(item.mode),
  fromLocation: Value(item.fromLocation),
  toLocation: Value(item.toLocation),
  fromLat: Value(item.fromLat),
  fromLon: Value(item.fromLon),
  toLat: Value(item.toLat),
  toLon: Value(item.toLon),
  // How the router addresses the ends — not *when* the service ran, unlike
  // `sourceTripId`, which is why these travel to any day and it does not. They
  // are what lets a copied journey be looked up again for its new day.
  fromPlaceId: Value(item.fromPlaceId),
  toPlaceId: Value(item.toPlaceId),
  // The run the leg was imported from, while the copy is on the run's day.
  sourceTripId: Value(
    daysBetween(item.date, date) == 0 ? item.sourceTripId : null,
  ),
  stopovers: Value(item.stopovers),
  runStops: Value(item.runStops),
  // What the route planner made the entry from. Plan like the rest: the copy
  // is the same route on another day, and can be opened in the planner too.
  routePlan: Value(item.routePlan),
  // Which clocks the times are read on, which another day does not change.
  fromTimeZone: Value(item.fromTimeZone),
  toTimeZone: Value(item.toTimeZone),
);

/// What putting [item] onto [day] writes, besides its place in a list.
///
/// On its own day nothing but the date. Onto another day it also drops what
/// belongs to the run it was travelled on: `sourceTripId` (a refresh would read
/// the old day's train onto the new one), the actual times and the delays at
/// the stops. Every move of an entry between days goes through this, a trip's
/// included, so a moved leg never shows another day's live times.
ItineraryItemsCompanion movedOnto(ItineraryItem item, DateTime day) =>
    daysBetween(item.date, day) == 0
    ? ItineraryItemsCompanion(date: Value(day))
    : ItineraryItemsCompanion(
        date: Value(day),
        sourceTripId: const Value(null),
        actualStartMinutes: const Value(null),
        actualEndMinutes: const Value(null),
        stopovers: Value(stopoversWithoutLive(item.stopovers)),
        runStops: Value(runStopsWithoutLive(item.runStops)),
      );

/// The days an entry about to be written spans: from its date through the day
/// its end falls on. What `TripDao.widenToCover` is handed for a leg, since an
/// overnight connection searched for a trip's last evening arrives on a day the
/// trip does not yet cover — its *departure* day is inside the range, the
/// morning it arrives in is not.
Iterable<DateTime> companionDays(ItineraryItemsCompanion entry) => daysCovered(
  entry.date.value,
  entry.endDayOffset.present ? entry.endDayOffset.value : 0,
);
