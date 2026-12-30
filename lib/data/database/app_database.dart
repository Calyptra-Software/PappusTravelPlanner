import 'package:drift/drift.dart';

import '../../core/database/database_location.dart';
import '../../features/sharing/merge/trip_history.dart';
import 'civil_day.dart';
import 'daos/alternative_dao.dart';
import 'daos/attachment_dao.dart';
import 'daos/checklist_dao.dart';
import 'daos/cost_dao.dart';
import 'daos/currency_dao.dart';
import 'daos/group_dao.dart';
import 'daos/itinerary_dao.dart';
import 'daos/recording_dao.dart';
import 'daos/routine_dao.dart';
import 'daos/sharing_dao.dart';
import 'daos/tag_dao.dart';
import 'daos/track_dao.dart';
import 'daos/visited_country_dao.dart';
import 'daos/transport_mode_dao.dart';
import 'daos/trip_dao.dart';
import 'daos/trip_merge_dao.dart';
import 'daos/trip_plan_dao.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Marks a file as a Pappus database. SQLite keeps this 32-bit value in the
/// file header (bytes 68-71), so the file says what it is without anything
/// having to open a table — `file(1)`, a backup tool, or a later validation
/// check can tell one of our databases from any other `.sqlite` a picker
/// happened to hand back.
///
/// The value is ASCII `TRPL` and stays that way through the rename: it is
/// stamped into every database already written, and changing it would make the
/// app disown its own files. What the four bytes spell is not the point — that
/// they are the same four everywhere is.
const int kApplicationId = 0x5452504C;

@DriftDatabase(
  tables: [
    Trips,
    ItemGroups,
    AlternativeSets,
    Alternatives,
    ItineraryItems,
    Costs,
    CostReasons,
    Currencies,
    TransportModes,
    Tags,
    TripTags,
    People,
    TripParticipants,
    CostBeneficiaries,
    Checklists,
    ChecklistItems,
    CollapsedDays,
    Tracks,
    VisitedCountries,
    Attachments,
    AttachmentBlobs,
    Recordings,
    RecordingFixes,
    TripHistories,
  ],
  daos: [
    TripDao,
    ItineraryDao,
    CostDao,
    ChecklistDao,
    GroupDao,
    AlternativeDao,
    RoutineDao,
    TagDao,
    TrackDao,
    RecordingDao,
    AttachmentDao,
    VisitedCountryDao,
    SharingDao,
    TripMergeDao,
    TransportModeDao,
    CurrencyDao,
    TripPlanDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens (or creates) the database file at [path].
  AppDatabase.atPath(String path) : super(openExecutor(path));

  /// Constructs a database over a caller-provided executor. Used by tests to
  /// run against an in-memory database.
  AppDatabase.forTesting(super.executor);

  /// Names this connection in the history of a shared trip.
  ///
  /// New on every open rather than stored: a database file can be copied,
  /// restored or replaced without the app noticing, and two copies editing
  /// under one name would lose edits when their trips are merged.
  String get replicaId => _replicaId;
  String _replicaId = newUid();

  /// Goes on under a new name. For going back to an earlier state of a trip:
  /// edits made since may have been shared, and what is edited next must not be
  /// stamped like them.
  void renewReplicaId() => _replicaId = newUid();

  @override
  int get schemaVersion => 50;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      // A fresh database starts with the built-in transport modes so a leg has
      // something to pick from; the user manages the list from there. Same for
      // the currencies an expense can be recorded in.
      await transportModeDao.seedBuiltinModes();
      await currencyDao.seedBuiltinCurrencies();
    },
    onUpgrade: (m, from, to) async {
      // v2 introduced costs attached to itinerary items.
      if (from < 2) {
        await m.createTable(costs);
        await m.createTable(costReasons);
      }
      // v3 relaxed costs.itemId to nullable and added costs.tripId so a
      // cost can be attached to the whole trip instead of a single item.
      if (from < 3) {
        await m.alterTable(TableMigration(costs, newColumns: [costs.tripId]));
      }
      // v4 added an optional icon to each saved cost reason.
      if (from < 4) {
        await m.addColumn(costReasons, costReasons.iconId);
      }
      // Checklists. v5 introduced a single per-trip checklist (items keyed
      // by trip_id) and v6 added an optional custom heading on the trip.
      // v7 replaced that with any number of named checklists per trip.
      if (from < 5) {
        // No prior checklist data: create straight to the current schema.
        await m.createTable(checklists);
        await m.createTable(checklistItems);
      } else if (from < 7) {
        // Fold each trip's items (and its custom title, if set) into one
        // named checklist, repointing items from trip_id to checklist_id.
        if (from < 6) {
          // v6's column never existed on this DB; add it so the migration
          // below can read it uniformly. It is abandoned afterwards.
          await customStatement(
            'ALTER TABLE trips ADD COLUMN checklist_title TEXT',
          );
        }
        await m.createTable(checklists);
        await customStatement('''
              INSERT INTO checklists (trip_id, title, sort_order, created_at)
              SELECT t.id, COALESCE(t.checklist_title, ''), 0,
                     CAST(strftime('%s', 'now') AS INTEGER)
              FROM trips t
              WHERE (t.checklist_title IS NOT NULL AND t.checklist_title != '')
                 OR EXISTS (
                   SELECT 1 FROM checklist_items ci WHERE ci.trip_id = t.id)
            ''');
        await customStatement(
          'ALTER TABLE checklist_items RENAME TO _checklist_items_old',
        );
        await m.createTable(checklistItems);
        await customStatement('''
              INSERT INTO checklist_items
                (id, checklist_id, label, done, sort_order, created_at)
              SELECT o.id,
                     (SELECT c.id FROM checklists c WHERE c.trip_id = o.trip_id),
                     o.label, o.done, o.sort_order, o.created_at
              FROM _checklist_items_old o
            ''');
        await customStatement('DROP TABLE _checklist_items_old');
      }
      // v8 added a reusable list of people and an optional payer on each
      // cost (costs.paid_by), so an expense can record who paid it.
      if (from < 8) {
        await m.createTable(people);
        await m.addColumn(costs, costs.paidBy);
      }
      // v9 added trip participants: a many-to-many linking people to trips.
      if (from < 9) {
        await m.createTable(tripParticipants);
      }
      // v10 added cost beneficiaries: the people a cost was paid *for*.
      if (from < 10) {
        await m.createTable(costBeneficiaries);
      }
      // v11 added people.is_me: marks which person the user is, for the
      // "my expenses" view. Only add it when the people table predates this
      // version; a from-scratch createTable above (from < 8) already
      // includes the column.
      if (from >= 8 && from < 11) {
        await m.addColumn(people, people.isMe);
      }
      // v12 added checklists.collapsed to persist each card's collapse
      // state. Only add it when the checklists table predates this version;
      // a from-scratch createTable above (from < 7) already includes it.
      if (from >= 7 && from < 12) {
        await m.addColumn(checklists, checklists.collapsed);
      }
      // v13 added a table recording which itinerary days are collapsed in
      // the trip overview.
      if (from < 13) {
        await m.createTable(collapsedDays);
      }
      // v14 added item groups: several adjacent itinerary items sharing one
      // expense (e.g. a train ticket). Create the group table first, then
      // the nullable foreign keys pointing at it on items and costs.
      if (from < 14) {
        await m.createTable(itemGroups);
        await m.addColumn(itineraryItems, itineraryItems.groupId);
        await m.addColumn(costs, costs.groupId);
      }
      // v15 cleans up orphaned groups: a group left with no members (e.g.
      // after deleting all its items in an earlier build that didn't tidy
      // the group) still carried its shared costs, which were counted in the
      // trip total but shown nowhere. Drop those costs, then the empty
      // groups. Foreign keys may be off during migration, so delete the
      // costs explicitly rather than relying on the cascade.
      if (from < 15) {
        await customStatement('''
              DELETE FROM costs WHERE group_id IS NOT NULL AND group_id IN (
                SELECT g.id FROM item_groups g
                WHERE NOT EXISTS (
                  SELECT 1 FROM itinerary_items i WHERE i.group_id = g.id))
            ''');
        await customStatement('''
              DELETE FROM item_groups WHERE NOT EXISTS (
                SELECT 1 FROM itinerary_items i WHERE i.group_id = item_groups.id)
            ''');
      }
      // v16 added a "paid" flag on costs marking an expense as already
      // settled.
      if (from < 16) {
        await m.addColumn(costs, costs.paid);
      }
      // v17 added alternatives: competing versions of one stretch of a day,
      // one of which is chosen. Create the two tables, then the nullable
      // foreign key on items pointing at a branch. Nothing to backfill —
      // every existing item stays loose (alternative_id NULL).
      if (from < 17) {
        await m.createTable(alternativeSets);
        await m.createTable(alternatives);
        await m.addColumn(itineraryItems, itineraryItems.alternativeId);
      }
      // v18 dropped alternative_sets.decided, a flag marking the chosen
      // branch as the one actually taken. It was redundant: the chosen branch
      // is already what the trip counts, so after the fact you just point it
      // at what happened. Only reachable from v17, which shipped the column.
      if (from == 17) {
        // The rebuild is to the current schema, so v46's run link is created
        // here rather than copied.
        await m.alterTable(
          TableMigration(
            alternativeSets,
            newColumns: [alternativeSets.groupId],
          ),
        );
      }
      // v19 added the actual start/end times of an itinerary entry beside
      // the planned ones it already had. Nothing to backfill: an existing
      // entry has a plan and no record of how it really went.
      if (from < 19) {
        await m.addColumn(itineraryItems, itineraryItems.actualStartMinutes);
        await m.addColumn(itineraryItems, itineraryItems.actualEndMinutes);
      }
      // v20 turned the fixed TransportMode enum into a user-managed table:
      // built-ins are now seeded rows the user can extend, rename, re-icon,
      // reorder or delete. Create and seed the table (the built-ins go in in
      // enum order, so each gets id = its old enum index + 1), then repoint
      // every leg's `mode` from that old index onto its new row and recreate
      // the table so its foreign key to transport_modes takes effect.
      if (from < 20) {
        await _seedTransportModesAndRepointLegs(m);
      }
      // v21 self-heals a database that reached v20 without the transport-modes
      // table — an intermediate build bumped the version before the migration
      // above shipped, so `onUpgrade` never ran it and the table is missing
      // (every leg then reads as "Other"). If the table is absent, run the v20
      // steps now; if it's already there, v20 did its job and this is a no-op.
      if (from < 21) {
        final hasTable = (await customSelect(
          "SELECT 1 FROM sqlite_master WHERE type = 'table' "
          "AND name = 'transport_modes'",
        ).get()).isNotEmpty;
        if (!hasTable) {
          await _seedTransportModesAndRepointLegs(m);
        }
      }
      // v22 added costs.is_transfer, marking a row as money handed from one
      // person to another instead of money spent. Nothing to backfill: every
      // existing row is an expense.
      if (from < 22) {
        await m.addColumn(costs, costs.isTransfer);
      }
      // v23 turned the fixed Currency enum into a user-managed table, the way
      // v20 did for transport modes: the built-ins are now seeded rows the user
      // can extend, re-code, reorder or delete, one of them is the base, and the
      // others carry an exchange rate against it. Create and seed the table (the
      // built-ins go in in enum order, so each gets id = its old enum index + 1),
      // then repoint every cost's `currency` from that old index onto its new
      // row and recreate the table so its foreign key to `currencies` takes
      // effect.
      //
      // The recreation builds the table from the *current* schema and copies
      // every column by name, so a column added to costs later (v37's
      // is_reimbursement) is listed as new here — the old table has no such
      // column to copy — and its own step below skips a database that came
      // through this one.
      if (from < 23) {
        await m.createTable(currencies);
        await currencyDao.seedBuiltinCurrencies();
        await m.alterTable(
          TableMigration(
            costs,
            columnTransformer: {
              costs.currency: costs.currency + const Constant(1),
            },
            newColumns: [costs.isReimbursement],
          ),
        );
      }
      // v24 prepares the itinerary for the connection-search feature: a flag
      // marking an entry whose end falls on the day after its date (an overnight
      // leg — a night train arriving next morning), and the coordinates of a
      // transport leg's endpoints (stored for a future map). All nullable/
      // defaulted, so there is nothing to backfill on existing rows.
      //
      // The flag is no longer added here: v40 turned it into a day count, and
      // the schema no longer names the old column. A database coming through
      // this branch simply gets the count from the v40 branch below.
      //
      // Add each only if it isn't already there: a database coming from below v20
      // is recreated by `_seedTransportModesAndRepointLegs` above, whose
      // TableMigration builds the table from the *current* schema and so already
      // carries these columns (listed in its `newColumns`). Adding them a second
      // time would fail. Coming from v20-v23 the recreation didn't run and the
      // columns are genuinely missing, so they are added here.
      if (from < 24) {
        await _addItineraryColumnsIfMissing(m, [
          itineraryItems.fromLat,
          itineraryItems.fromLon,
          itineraryItems.toLat,
          itineraryItems.toLon,
        ]);
      }
      // v25 keeps the routing provider's trip id on an imported leg, so the
      // live-times refresh can re-query it. Nullable, nothing to backfill; added
      // only when a recreation above hasn't already (as v24).
      if (from < 25) {
        await _addItineraryColumnsIfMissing(m, [itineraryItems.sourceTripId]);
      }
      // v26 keeps an imported leg's intermediate stops, so the journey it came
      // from can be read back — with the times it calls at each stop — offline
      // and long after the search that found it. Nullable, nothing to backfill:
      // legs imported before this simply have none.
      if (from < 26) {
        await _addItineraryColumnsIfMissing(m, [itineraryItems.stopovers]);
      }
      // v27 brings the everyday trip: user-defined tags to file trips under,
      // and routines — reusable plans a real trip is stamped out of. Nothing is
      // backfilled and nothing changes meaning: kind 0 is TripKind.trip, which
      // is what every existing row already is, and every new column is either
      // nullable or defaulted. The tags start empty, since only the user can
      // say what their trips should be filed under.
      if (from < 27) {
        await m.createTable(tags);
        await m.createTable(tripTags);
        await m.addColumn(trips, trips.kind);
        await m.addColumn(trips, trips.fromRoutineId);
        // How the router addresses a leg's endpoints, so a leg can be searched
        // again for another date. Legs imported before this have none, and are
        // copied as a plan rather than re-searched.
        await _addItineraryColumnsIfMissing(m, [
          itineraryItems.fromPlaceId,
          itineraryItems.toPlaceId,
        ]);
      }
      // v28 gives a *place* the coordinates a transport leg's ends have carried
      // since v24, so a map can draw a whole day rather than only its journeys.
      // Nullable, and nothing is backfilled: a place recorded before this was
      // only ever named, and the app does not turn a name into a position by
      // itself. Added only when a recreation above hasn't already, as v24 does.
      if (from < 28) {
        await _addItineraryColumnsIfMissing(m, [
          itineraryItems.lat,
          itineraryItems.lon,
        ]);
      }
      // v29 gives an entry the line it actually followed, beside the straight
      // segment the map draws between its ends. A new table and nothing else:
      // no existing row changes meaning, and a trip recorded before this simply
      // has no tracks — the app has never had a line to store, so there is
      // nothing to backfill from.
      if (from < 29) {
        await m.createTable(tracks);
      }
      // v30 lets an entry be drawn on the map in a color of its own. Nullable
      // and nothing is backfilled: null means "the trip's accent", which is
      // exactly what every existing row means and how it has always been drawn.
      // Added only when a recreation above hasn't already, as v24 and v28 do.
      if (from < 30) {
        await _addItineraryColumnsIfMissing(m, [itineraryItems.colorValue]);
      }
      // v31 records a country the user says they have been to without a trip
      // here to show for it. A new table and nothing else: every visit the app
      // had derived so far it still derives, and there is nothing to backfill —
      // a statement is the one thing that cannot be reconstructed from the
      // data, which is why it needed somewhere to live.
      if (from < 31) {
        await m.createTable(visitedCountries);
      }
      // v32 lets a file hang on part of the plan: a photo of the place, the
      // ticket for the run, a booking confirmation. Two new tables and nothing
      // else — the payload is separated from what a list needs to read, see
      // [AttachmentBlobs] — and nothing to backfill: the app has never had a
      // file to store, so there is nothing an existing row could be holding.
      if (from < 32) {
        await m.createTable(attachments);
        await m.createTable(attachmentBlobs);
      }
      // v33 lets a file belong to the whole trip rather than to one part of it:
      // the insurance, the passport scan, a routine's season ticket. Nullable
      // and nothing to backfill — every row written so far hangs on an entry or
      // a run, which is still exactly what it means. Skipped when the table was
      // created above, since it is built from the current schema and already
      // has the column.
      if (from < 33 && from >= 32) {
        await m.addColumn(attachments, attachments.tripId);
      }
      // v34 remembers whether a trip's strip of photographs is collapsed, the
      // way a checklist and a day already remember theirs. Defaulted to false,
      // which is what every existing trip has been showing all along.
      if (from < 34) {
        await m.addColumn(trips, trips.photosCollapsed);
      }
      // v35 lets a trip carry the photograph its overview card shows, and lets
      // it say it wants none. Both nullable/defaulted: every existing trip has
      // chosen nothing, which is what null and false mean.
      if (from < 35) {
        await m.addColumn(trips, trips.coverAttachmentId);
        await m.addColumn(trips, trips.coverHidden);
      }
      // v36 lets the user say whether a stored line is drawn — the recording
      // that a tunnel broke, put away without being deleted, so the computed
      // route beside it can be seen. Defaulted to `auto`, which is the rule the
      // map has always followed and therefore what every existing line means.
      // Skipped when the table was created above, since it is built from the
      // current schema and already has the column — the same guard v33 needs.
      if (from < 36 && from >= 29) {
        await m.addColumn(tracks, tracks.display);
      }
      // v37 lets a settlement say it is a reimbursement from outside the group,
      // which moves no balance. Nothing to backfill: every existing settlement
      // was recorded as one between travelers, and that is what false means.
      // Skipped below v23, whose recreation of the table already added it.
      if (from < 37 && from >= 23) {
        await m.addColumn(costs, costs.isReimbursement);
      }
      // v38 lets an expense's payer invite some of the people it was for, who
      // then owe nothing for it. Nothing to backfill: every existing split was
      // one to be repaid, which is what false means. Skipped below v10, whose
      // creation of the table above already has the column.
      if (from < 38 && from >= 10) {
        await m.addColumn(costBeneficiaries, costBeneficiaries.invited);
      }
      // v39 lets the user say whether the straight segment between a leg's ends
      // is drawn, so a leg can keep its coordinates without a line across the
      // map. Defaulted to `auto`, which is the rule the map has always followed
      // and therefore what every existing entry means.
      // Through the if-missing helper like v30's color, since a database from
      // below v20 has the table rebuilt from the current schema and already has
      // it.
      if (from < 39) {
        await _addItineraryColumnsIfMissing(m, [itineraryItems.chordDisplay]);
      }
      // v40 turns "ends on the next day" into "ends this many days later", so a
      // journey can run through more than one night.
      if (from < 40) {
        await _replaceSpansNextDay(m);
      }
      // v41 lets the app record a track itself. Two new tables and nothing
      // else: a recording is a buffer the import empties into `tracks`, so no
      // existing row changes meaning, and there is nothing to backfill — the
      // app has never recorded anything.
      if (from < 41) {
        await m.createTable(recordings);
        await m.createTable(recordingFixes);
      }
      // v42 keeps the rest of a vehicle's run around a leg: the stops before
      // boarding and after getting off. Null on every existing leg, which is
      // what "never asked for" means. Through the if-missing helper, since a
      // database from below v20 has the table rebuilt with it already.
      if (from < 42) {
        await _addItineraryColumnsIfMissing(m, [itineraryItems.runStops]);
      }
      // v43 keeps a line's heights and what the route planner made an entry
      // from. Both null on every existing row: no line was stored with heights
      // (a GPX file's were dropped on the way in), and no entry came from the
      // planner. The track column is skipped below v29, where the table was
      // created above from the current schema; the item column goes through
      // the if-missing helper for the reason v30's does.
      if (from < 43) {
        if (from >= 29) await m.addColumn(tracks, tracks.elevations);
        await _addItineraryColumnsIfMissing(m, [itineraryItems.routePlan]);
      }
      // v44 keeps the height of each recorded fix, so a recording is filed
      // with its heights. Null on every fix already recorded, which is what
      // "none reported" means. Skipped below v41, where the table was created
      // above from the current schema.
      if (from < 44 && from >= 41) {
        await m.addColumn(recordingFixes, recordingFixes.altitude);
      }
      // v45 adds three built-in modes for lifts. A custom mode the user made
      // for one, recognized by the lift glyph it wears, becomes that built-in
      // and keeps its legs, its name and its icon; the others are appended.
      // Below v20 the modes table is created and seeded above, with these
      // three already in it.
      if (from < 45 && from >= 20 && await _hasTable('transport_modes')) {
        await transportModeDao.adoptOrAddBuiltins(kLiftModeIconIds);
      }
      // v46 lets a decision be a stretch of a run (`alternative_sets.group_id`).
      // Null on every existing decision, which sits on its day. Skipped below
      // v18, where the table was created or rebuilt above from the current
      // schema, and wherever the column is there already, for the reason
      // [_addItineraryColumnsIfMissing] gives.
      if (from < 46 && from >= 18 && await _hasTable('alternative_sets')) {
        final existing = (await customSelect(
          'PRAGMA table_info(alternative_sets)',
        ).get()).map((r) => r.read<String>('name')).toSet();
        if (!existing.contains(alternativeSets.groupId.name)) {
          await m.addColumn(alternativeSets, alternativeSets.groupId);
        }
      }
      // v47 stores a currency's rate as a float instead of an integer in
      // millionths of the base, which left a currency worth a small fraction
      // of the base with one or two significant digits, and adds the day a
      // fetched rate was published. Every stored rate comes across as the same
      // number; none was fetched, so every date is null. Skipped below v23,
      // where the table was created above from the current schema, and each
      // part only where it is still to do, so a table that already has its
      // current shape is left as it is.
      if (from < 47 && from >= 23 && await _hasTable('currencies')) {
        final existing = (await customSelect(
          'PRAGMA table_info(currencies)',
        ).get()).map((r) => r.read<String>('name')).toSet();
        if (!existing.contains(currencies.rate.name)) {
          await m.addColumn(currencies, currencies.rate);
        }
        if (!existing.contains(currencies.rateDate.name)) {
          await m.addColumn(currencies, currencies.rateDate);
        }
        if (existing.contains('rate_micros')) {
          await customStatement(
            'UPDATE currencies SET rate = rate_micros / 1000000.0 '
            'WHERE rate_micros IS NOT NULL',
          );
          await customStatement(
            'ALTER TABLE currencies DROP COLUMN rate_micros',
          );
        }
      }
      // v48 remembers the history of shared trips. A trip shared before has
      // none, and the copies already sent cannot be recognized.
      if (from < 48) {
        await m.createTable(tripHistories);
      }
      // v49 stores a day as a day instead of as the instant of its midnight,
      // which moved when the device changed its time zone.
      if (from < 49) {
        await _storeDaysWithoutZone();
      }
      // v50 lets a leg say which time zones its two ends are in. Nothing is
      // backfilled: a leg imported before this learns them when its live times
      // are refreshed.
      if (from < 50) {
        await _addItineraryColumnsIfMissing(m, [
          itineraryItems.fromTimeZone,
          itineraryItems.toTimeZone,
        ]);
      }
    },
    beforeOpen: (details) async {
      // Enforce ON DELETE CASCADE for itinerary items and costs.
      await customStatement('PRAGMA foreign_keys = ON');
      await _stampApplicationId();
      await _enableAutoVacuum();
    },
  );

  /// Rewrites every day still stored as the instant of a midnight as the day it
  /// stands for (see [CivilDayConverter]). The columns are integers either way,
  /// so no table is rebuilt.
  Future<void> _storeDaysWithoutZone() => transaction(() async {
    const columns = [
      ('trips', 'start_date'),
      ('trips', 'end_date'),
      ('itinerary_items', 'date'),
      ('alternative_sets', 'date'),
      ('collapsed_days', 'day'),
      ('currencies', 'rate_date'),
    ];
    for (final (table, column) in columns) {
      if (!await _hasTable(table)) continue;
      final stored = await customSelect(
        'SELECT DISTINCT $column AS v FROM $table WHERE $column IS NOT NULL',
      ).get();
      for (final row in stored) {
        final old = row.read<int>('v');
        if (isStoredDay(old)) continue;
        // OR REPLACE for collapsed_days, whose key holds the day: one day
        // collapsed in two time zones was two rows and is now one.
        await customStatement(
          'UPDATE OR REPLACE $table SET $column = ? WHERE $column = ?',
          [const CivilDayConverter().toSql(dayOfStoredMidnight(old)), old],
        );
      }
    }
  });

  /// Has every watched query run again, so that the days in memory are made
  /// anew: a [DateTime] read before the device changed its time zone is no
  /// longer midnight after.
  void rereadDays() => markTablesUpdated(allTables);

  /// Writes [kApplicationId] into the file header unless something already
  /// claimed it.
  ///
  /// This runs on every open rather than from a migration branch because the
  /// header is not part of the schema: every database already at the current
  /// [schemaVersion] — which is every existing user's — would never reach an
  /// `onUpgrade` branch, and bumping the version for a 4-byte header field
  /// would mean shipping an otherwise empty migration. A file that carries
  /// *another* application's id is left untouched: that id is the one piece of
  /// evidence it isn't ours, and overwriting it would destroy it.
  Future<void> _stampApplicationId() async {
    final row = await customSelect('PRAGMA application_id').getSingleOrNull();
    if (row == null || row.read<int>('application_id') != 0) return;
    // Pragma values can't be bound as parameters; the id is a compile-time
    // constant, so interpolating it is safe.
    await customStatement('PRAGMA application_id = $kApplicationId');
  }

  /// Switches the file to `auto_vacuum = FULL`, once, if it is not already.
  ///
  /// SQLite does **not** return deleted pages to the file system by default: it
  /// keeps them on a free list and reuses them. That is the right trade for a
  /// database of text, and the wrong one the moment a row can be a photograph —
  /// delete a 15 MB attachment and the file stays 15 MB larger for good, which
  /// then travels into every export and every backup. Measured: 10 MB of blobs
  /// deleted leaves a 10 MB file with the default setting and a 12 KB file with
  /// this one.
  ///
  /// `FULL` and not `INCREMENTAL` because `FULL` needs no *call site*. An
  /// attachment dies in half a dozen places — its own delete, its entry's, its
  /// group's, its trip's, a journey being replaced — and `incremental_vacuum`
  /// would have to be remembered at each of them, which is the shape of rule
  /// this codebase has already watched rot once (see `copyItemTracks`). The
  /// usual objection to `FULL` is its cost per commit; at this app's write
  /// volume it does not appear — 6000 small writes against a file with 16 MB of
  /// blobs in it measured 5.6 s with `FULL` and 6.1 s without, which is the
  /// `fsync` and not the page moving.
  ///
  /// It runs here, on every open, rather than from an `onUpgrade` branch, for
  /// exactly the reason [_stampApplicationId] does: the setting lives in the
  /// file header and not in the schema, so every database already at the
  /// current [schemaVersion] — which is every existing user's — would never
  /// reach a migration. One path serves both cases: a database being created is
  /// empty, so the `VACUUM` costs nothing, and one that already exists is
  /// rewritten once and answers 1 from the next launch on.
  ///
  /// The `VACUUM` is what makes it stick — the pragma alone is silently ignored
  /// once the file has tables. It rewrites the whole file, which is why this is
  /// worth doing *now*: no released database can hold an attachment yet, so
  /// every one of them is small (measured: 14 ms at 1 MB, 51 ms at 10 MB,
  /// 554 ms at 100 MB). It cannot run inside a transaction, which is another
  /// reason it is here and not in a migration.
  Future<void> _enableAutoVacuum() async {
    final row = await customSelect('PRAGMA auto_vacuum').getSingleOrNull();
    if (row == null || row.read<int>('auto_vacuum') != 0) return;
    await customStatement('PRAGMA auto_vacuum = FULL');
    await customStatement('VACUUM');
  }

  /// The v20 transport-modes setup, shared by the v20 branch and the v21
  /// self-heal: create and seed the table (built-ins go in in enum order, so
  /// each gets id = its old enum index + 1), then repoint every leg's `mode`
  /// from that old index onto its new row and recreate the table so its foreign
  /// key to `transport_modes` takes effect.
  /// Whether this database has a table called [name]: a test database built by
  /// hand for one version, or one the v21 self-heal has yet to repair, may not.
  Future<bool> _hasTable(String name) async => (await customSelect(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    variables: [Variable.withString(name)],
  ).get()).isNotEmpty;

  /// Adds each of [columns] to itinerary_items unless it is already there.
  /// A database coming from below v20 is recreated by the transport-modes
  /// migration, whose TableMigration builds the table from the *current* schema
  /// and so already carries later columns (listed in its `newColumns`); adding
  /// one a second time would fail, while a database from v20 onward is missing
  /// them and needs them added.
  Future<void> _addItineraryColumnsIfMissing(
    Migrator m,
    List<GeneratedColumn> columns,
  ) async {
    final existing = (await customSelect(
      'PRAGMA table_info(itinerary_items)',
    ).get()).map((r) => r.read<String>('name')).toSet();
    for (final column in columns) {
      if (!existing.contains(column.name)) {
        await m.addColumn(itineraryItems, column);
      }
    }
  }

  /// The v40 step: `spans_next_day` (a boolean) becomes `end_day_offset` (a
  /// count of days), carried over as 1 where the flag was set.
  ///
  /// The new column is added only where it is missing, for the reason
  /// [_addItineraryColumnsIfMissing] gives — a database from below v20 had the
  /// table rebuilt from the current schema and already has it, with no old flag
  /// beside it. The old column is dropped rather than left behind: two columns
  /// saying when an entry ends is exactly one too many, and nothing reads it
  /// any more. `DROP COLUMN` is allowed on it because its only constraint is
  /// its own `CHECK (… IN (0, 1))`.
  ///
  /// It also settles the entries the flag could not describe: a **hand-entered**
  /// night train (departs 22:00, arrives 07:00) was saved with the flag unset,
  /// since the form never offered it, and so read as ending before it began.
  /// The transport statistics already read such a pair as ending the next day,
  /// while the timeline and the calendar export read it as broken; that was
  /// one fact with two answers, and the only reading of an end before its start
  /// that is not an error is the next morning. The rule is `endsBeforeStart` in
  /// `entry_times.dart`, which the form applies to every new entry: the planned
  /// end decides, and the actual end only where there is no planned one. (A
  /// comparison with NULL is never true in SQL, so a missing time decides
  /// nothing here either.)
  Future<void> _replaceSpansNextDay(Migrator m) async {
    final existing = (await customSelect(
      'PRAGMA table_info(itinerary_items)',
    ).get()).map((r) => r.read<String>('name')).toSet();
    if (!existing.contains('end_day_offset')) {
      await m.addColumn(itineraryItems, itineraryItems.endDayOffset);
    }
    if (existing.contains('spans_next_day')) {
      await customStatement(
        'UPDATE itinerary_items SET end_day_offset = 1 '
        'WHERE spans_next_day = 1',
      );
      await customStatement(
        'ALTER TABLE itinerary_items DROP COLUMN spans_next_day',
      );
    }
    await customStatement(
      'UPDATE itinerary_items SET end_day_offset = 1 '
      'WHERE end_day_offset = 0 AND ('
      'end_minutes < COALESCE(start_minutes, actual_start_minutes) '
      'OR (end_minutes IS NULL AND actual_end_minutes < '
      'COALESCE(actual_start_minutes, start_minutes)))',
    );
  }

  Future<void> _seedTransportModesAndRepointLegs(Migrator m) async {
    await m.createTable(transportModes);
    await transportModeDao.seedBuiltinModes();
    await m.alterTable(
      TableMigration(
        itineraryItems,
        columnTransformer: {
          itineraryItems.mode: itineraryItems.mode + const Constant(1),
        },
        // This recreates itinerary_items from the *current* schema, so any
        // column added to the table *after* v20 must be declared new here —
        // otherwise the copy step selects a column the old table lacks. The v24
        // through v50 additions; extend this list when a later version adds more.
        newColumns: [
          itineraryItems.endDayOffset,
          itineraryItems.fromLat,
          itineraryItems.fromLon,
          itineraryItems.toLat,
          itineraryItems.toLon,
          itineraryItems.sourceTripId,
          itineraryItems.stopovers,
          itineraryItems.fromPlaceId,
          itineraryItems.toPlaceId,
          itineraryItems.lat,
          itineraryItems.lon,
          itineraryItems.colorValue,
          itineraryItems.chordDisplay,
          itineraryItems.runStops,
          itineraryItems.routePlan,
          itineraryItems.fromTimeZone,
          itineraryItems.toTimeZone,
        ],
      ),
    );
  }

  /// Flushes the write-ahead log into the main database file so it is complete
  /// and safe to copy/export as a single file.
  Future<void> checkpoint() =>
      customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
}
