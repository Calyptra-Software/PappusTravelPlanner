import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/run_slots.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/sharing/trip_bundle.dart';

import 'currency_fixture.dart';

/// Covers decisions inside a run (`AlternativeSets.groupId`): a stretch of a
/// run with variants, while the run keeps its one ticket. One level only: the
/// run sits on its day, and the decision's options hold no groups.
void main() {
  late AppDatabase db;

  final day = DateTime(2026, 2, 10);
  final nextDay = DateTime(2026, 2, 11);

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> makeTrip() =>
      db.tripDao.createTrip(TripsCompanion.insert(title: 'Ski week'));

  Future<int> makeItem(
    int tripId,
    String title,
    int sortOrder, {
    int? alternativeId,
  }) => db.itineraryDao.addItem(
    ItineraryItemsCompanion.insert(
      tripId: tripId,
      date: day,
      kind: ItemKind.transport,
      title: Value(title),
      sortOrder: Value(sortOrder),
      alternativeId: Value(alternativeId),
    ),
  );

  /// A ski day of four legs in one run, holding a 50 € pass, the second leg
  /// paying 5 € of its own. Returns the trip, the run and the legs in order.
  Future<({int trip, int group, List<int> legs})> makeSkiDay() async {
    final trip = await makeTrip();
    final legs = [
      for (final (i, title) in ['Lift 1', 'Run 1', 'Lift 2', 'Run 2'].indexed)
        await makeItem(trip, title, i),
    ];
    var group = 0;
    for (final leg in legs.skip(1)) {
      group = await db.groupDao.groupItems(legs.first, leg);
    }
    await db.costDao.addCost(
      CostsCompanion.insert(
        groupId: Value(group),
        amountMinor: 5000,
        currency: eurId,
        reason: 'Ski pass',
      ),
    );
    await db.costDao.addCost(
      CostsCompanion.insert(
        itemId: Value(legs[1]),
        amountMinor: 500,
        currency: eurId,
        reason: 'Toll',
      ),
    );
    return (trip: trip, group: group, legs: legs);
  }

  Future<ItineraryItem> item(int id) =>
      (db.select(db.itineraryItems)..where((i) => i.id.equals(id))).getSingle();

  Future<List<ItineraryItem>> items(int tripId) =>
      db.itineraryDao.itemsFor(tripId);

  Future<AlternativeSet?> setRow(int id) => (db.select(
    db.alternativeSets,
  )..where((s) => s.id.equals(id))).getSingleOrNull();

  Future<List<Alternative>> branches(int setId) =>
      (db.select(db.alternatives)
            ..where((a) => a.setId.equals(setId))
            ..orderBy([(a) => OrderingTerm(expression: a.sortOrder)]))
          .get();

  Future<int> counted(int tripId) async => [
    for (final c in await db.costDao.watchCountedCostsForTrip(tripId).first)
      c.amountMinor,
  ].fold<int>(0, (a, b) => a + b);

  /// The run's slots as titles, a decision as `[label of its chosen option's
  /// entries]`.
  Future<List<String>> runReads(int groupId) async {
    final all = await db.select(db.itineraryItems).get();
    return [
      for (final slot in await db.groupDao.runSlots(groupId))
        switch (slot) {
          RunItemSlot(:final item) => item.title!,
          RunSetSlot(:final set) => [
            for (final b in await branches(set.id))
              if (b.chosen)
                for (final i in all.where((i) => i.alternativeId == b.id))
                  i.title!,
          ].toString(),
        },
    ];
  }

  group('createSetInRun', () {
    test('turns a stretch into a decision in its slot, the run keeping its '
        'ticket', () async {
      final ski = await makeSkiDay();

      final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);

      final set = (await setRow(setId))!;
      expect(set.groupId, ski.group);
      expect(set.date, day);
      expect(set.sortOrder, 1);
      final options = await branches(setId);
      expect(options.map((b) => b.chosen), [true, false]);
      final moved = await item(ski.legs[1]);
      expect(moved.alternativeId, options.first.id);
      expect(moved.groupId, isNull);
      expect(await runReads(ski.group), [
        'Lift 1',
        '[Run 1]',
        'Lift 2',
        'Run 2',
      ]);
      // The pass still counts, and so does the leg in the chosen option.
      expect(await counted(ski.trip), 5500);

      await db.alternativeDao.chooseAlternative(options.last.id);
      expect(await counted(ski.trip), 5000);
    });

    test('several stretches of one run each become a decision', () async {
      final ski = await makeSkiDay();

      await db.alternativeDao.createSetInRun([ski.legs[1]]);
      await db.alternativeDao.createSetInRun([ski.legs[3]]);

      expect(await runReads(ski.group), [
        'Lift 1',
        '[Run 1]',
        'Lift 2',
        '[Run 2]',
      ]);
    });

    test('moves a stretch of several entries in order', () async {
      final ski = await makeSkiDay();

      final setId = await db.alternativeDao.createSetInRun([
        ski.legs[1],
        ski.legs[2],
      ]);

      final chosen = (await branches(setId)).first;
      final inOption = [
        for (final i in await items(ski.trip))
          if (i.alternativeId == chosen.id) (i.title, i.sortOrder),
      ];
      expect(inOption, [('Run 1', 0), ('Lift 2', 1)]);
    });

    test('refuses what is not one stretch of a run on its day', () async {
      final ski = await makeSkiDay();
      final loose = await makeItem(ski.trip, 'Hotel', 9);

      // Not unbroken.
      await expectLater(
        db.alternativeDao.createSetInRun([ski.legs[1], ski.legs[3]]),
        throwsArgumentError,
      );
      // The whole run: no member would be left outside.
      await expectLater(
        db.alternativeDao.createSetInRun(ski.legs),
        throwsArgumentError,
      );
      // Not in a run.
      await expectLater(
        db.alternativeDao.createSetInRun([loose]),
        throwsArgumentError,
      );
      // Across a decision already in the run.
      await db.alternativeDao.createSetInRun([ski.legs[2]]);
      await expectLater(
        db.alternativeDao.createSetInRun([ski.legs[1], ski.legs[3]]),
        throwsArgumentError,
      );
    });

    test('refuses a run inside an option', () async {
      final trip = await makeTrip();
      final a = await makeItem(trip, 'A', 0);
      final b = await makeItem(trip, 'B', 1);
      final c = await makeItem(trip, 'C', 2);
      await db.groupDao.groupItems(a, b);
      await db.groupDao.groupItems(a, c);
      await db.alternativeDao.createSetFromItem(a);

      await expectLater(
        db.alternativeDao.createSetInRun([b]),
        throwsArgumentError,
      );
    });
  });

  test('a run holding a decision cannot itself become an option', () async {
    final ski = await makeSkiDay();
    await db.alternativeDao.createSetInRun([ski.legs[1]]);

    await expectLater(
      db.alternativeDao.createSetFromItem(ski.legs[0]),
      throwsArgumentError,
    );
  });

  group('an option of a decision in a run holds no groups', () {
    test('grouping in it is refused', () async {
      final ski = await makeSkiDay();
      final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);
      final variant = (await branches(setId)).last.id;
      final a = await makeItem(ski.trip, 'Black', 0, alternativeId: variant);
      final b = await makeItem(ski.trip, 'Lift 3', 1, alternativeId: variant);

      await expectLater(db.groupDao.groupItems(a, b), throwsArgumentError);
    });

    test('a journey planned into it is not bundled', () async {
      final ski = await makeSkiDay();
      final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);
      final variant = (await branches(setId)).last.id;
      final repo = TripRepository(db);

      final ids = await repo.insertJourney(ski.trip, [
        for (final title in ['Black', 'Lift 3'])
          ItineraryItemsCompanion.insert(
            tripId: ski.trip,
            date: day,
            kind: ItemKind.transport,
            title: Value(title),
          ),
      ], alternativeId: variant);

      for (final id in ids) {
        final leg = await item(id);
        expect(leg.alternativeId, variant);
        expect(leg.groupId, isNull);
      }
    });

    test('no run goes into it', () async {
      final ski = await makeSkiDay();
      final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);
      final variant = (await branches(setId)).last.id;
      final a = await makeItem(ski.trip, 'A', 10);
      final b = await makeItem(ski.trip, 'B', 11);
      final other = await db.groupDao.groupItems(a, b);

      await expectLater(
        db.groupDao.moveGroup(other, day: day, alternativeId: variant),
        throwsArgumentError,
      );
      await expectLater(
        db.groupDao.copyGroup(other, day: day, alternativeId: variant),
        throwsArgumentError,
      );
    });
  });

  group('settling the decision', () {
    test('keeping one option hands its entries back to the run', () async {
      final ski = await makeSkiDay();
      final setId = await db.alternativeDao.createSetInRun([
        ski.legs[1],
        ski.legs[2],
      ]);

      await db.alternativeDao.keepOnly((await branches(setId)).first.id);

      expect(await setRow(setId), isNull);
      expect(await runReads(ski.group), ['Lift 1', 'Run 1', 'Lift 2', 'Run 2']);
      expect((await item(ski.legs[1])).groupId, ski.group);
      expect(await counted(ski.trip), 5500);
    });

    test('deleting down to one option does the same', () async {
      final ski = await makeSkiDay();
      final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);

      await db.alternativeDao.deleteAlternative(
        (await branches(setId)).last.id,
      );

      expect(await runReads(ski.group), ['Lift 1', 'Run 1', 'Lift 2', 'Run 2']);
    });

    test(
      'deleting the decision leaves the run, or dissolves a run of one',
      () async {
        final trip = await makeTrip();
        final a = await makeItem(trip, 'A', 0);
        final b = await makeItem(trip, 'B', 1);
        final group = await db.groupDao.groupItems(a, b);
        await db.costDao.addCost(
          CostsCompanion.insert(
            groupId: Value(group),
            amountMinor: 3000,
            currency: eurId,
            reason: 'Pass',
          ),
        );
        final setId = await db.alternativeDao.createSetInRun([b]);

        await db.alternativeDao.deleteSet(setId);

        // A alone is no run: it is freed, the pass going with it.
        expect((await item(a)).groupId, isNull);
        expect(await counted(trip), 3000);
      },
    );
  });

  group('when members leave the run', () {
    test('the last member leaving puts the ticket on the trip and the '
        'decision on the day', () async {
      final trip = await makeTrip();
      final a = await makeItem(trip, 'A', 0);
      final b = await makeItem(trip, 'B', 1);
      final group = await db.groupDao.groupItems(a, b);
      await db.costDao.addCost(
        CostsCompanion.insert(
          groupId: Value(group),
          amountMinor: 3000,
          currency: eurId,
          reason: 'Pass',
        ),
      );
      final setId = await db.alternativeDao.createSetInRun([b]);

      await db.groupDao.deleteItem(a);

      expect((await setRow(setId))!.groupId, isNull);
      final pass = (await db.select(db.costs).get()).single;
      expect(pass.groupId, isNull);
      expect(pass.tripId, trip);
      // Counted whichever option is chosen, as the pass was before.
      expect(await counted(trip), 3000);
      await db.alternativeDao.chooseAlternative(
        (await branches(setId)).last.id,
      );
      expect(await counted(trip), 3000);
    });

    test('a member and a decision are still a run', () async {
      final ski = await makeSkiDay();
      await db.alternativeDao.createSetInRun([ski.legs[1]]);

      await db.groupDao.deleteItem(ski.legs[3]);
      await db.groupDao.removeFromGroup(ski.legs[2]);

      expect(await runReads(ski.group), ['Lift 1', '[Run 1]']);
      expect(await counted(ski.trip), 5500);
    });
  });

  test('dissolving the run leaves the decision in place on the day', () async {
    final ski = await makeSkiDay();
    final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);

    await db.groupDao.dissolveGroup(ski.group);

    final set = (await setRow(setId))!;
    expect(set.groupId, isNull);
    expect(set.sortOrder, 1);
    expect((await item(ski.legs[0])).groupId, isNull);
  });

  test('deleting the run deletes its decision with every option', () async {
    final ski = await makeSkiDay();
    final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);
    final variant = (await branches(setId)).last.id;
    await makeItem(ski.trip, 'Black', 0, alternativeId: variant);

    await db.groupDao.deleteGroup(ski.group);

    expect(await setRow(setId), isNull);
    expect(await items(ski.trip), isEmpty);
    expect(await counted(ski.trip), 0);
  });

  group('moving and copying a run', () {
    test('moving takes the decision along in its place', () async {
      final ski = await makeSkiDay();
      final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);

      await db.groupDao.moveGroup(ski.group, day: nextDay);

      final set = (await setRow(setId))!;
      expect(set.date, nextDay);
      expect(await runReads(ski.group), [
        'Lift 1',
        '[Run 1]',
        'Lift 2',
        'Run 2',
      ]);
      expect((await item(ski.legs[0])).date, nextDay);
      // The entries of its options go along to the decision's new day.
      final options = await branches(setId);
      final optionEntries = (await items(
        ski.trip,
      )).where((i) => options.any((o) => o.id == i.alternativeId));
      expect(optionEntries, isNotEmpty);
      expect(optionEntries.map((i) => i.date), everyElement(nextDay));
    });

    test('moving to another day drops the live times of every leg', () async {
      final ski = await makeSkiDay();
      final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);
      await (db.update(db.itineraryItems)).write(
        const ItineraryItemsCompanion(
          sourceTripId: Value('run'),
          actualStartMinutes: Value(612),
        ),
      );

      await db.groupDao.moveGroup(ski.group, day: nextDay);

      // A leg inside an option is a leg of the run as much as the others.
      final options = await branches(setId);
      expect(
        (await items(
          ski.trip,
        )).where((i) => options.any((o) => o.id == i.alternativeId)),
        isNotEmpty,
      );
      for (final leg in await items(ski.trip)) {
        expect(leg.sourceTripId, isNull, reason: leg.title);
        expect(leg.actualStartMinutes, isNull, reason: leg.title);
      }
    });

    test('a run holding a decision does not go into an option', () async {
      final ski = await makeSkiDay();
      await db.alternativeDao.createSetInRun([ski.legs[1]]);
      final hotel = await makeItem(ski.trip, 'Hotel', 20);
      final elsewhere = await db.alternativeDao.createSetFromItem(hotel);
      final option = (await branches(elsewhere)).last.id;

      await expectLater(
        db.groupDao.moveGroup(ski.group, day: day, alternativeId: option),
        throwsArgumentError,
      );
      await expectLater(
        db.groupDao.copyGroup(ski.group, day: day, alternativeId: option),
        throwsArgumentError,
      );
    });

    test(
      'copying copies the decision with its options, not the money',
      () async {
        final ski = await makeSkiDay();
        final setId = await db.alternativeDao.createSetInRun([ski.legs[1]]);
        final variant = (await branches(setId)).last.id;
        await makeItem(ski.trip, 'Black', 0, alternativeId: variant);
        await db.alternativeDao.chooseAlternative(variant);

        final copy = await db.groupDao.copyGroup(ski.group, day: nextDay);

        expect(await runReads(copy), ['Lift 1', '[Black]', 'Lift 2', 'Run 2']);
        final copiedSet = (await db.groupDao.setsInRun(copy)).single;
        expect(copiedSet.date, nextDay);
        final copiedOptions = await branches(copiedSet.id);
        expect(copiedOptions.map((b) => b.chosen), [false, true]);
        // The original's 50 € pass, and nothing of the copy.
        expect(await counted(ski.trip), 5000);
      },
    );
  });

  test('duplicating the trip keeps the decision in its run', () async {
    final ski = await makeSkiDay();
    await db.alternativeDao.createSetInRun([ski.legs[1]]);

    final copy = await db.tripPlanDao.duplicateTrip(
      ski.trip,
      title: 'Again',
      startDate: DateTime(2027, 2, 10),
    );

    final sets = await db.alternativeDao.setsForTrip(copy);
    final groupId = sets.values.single.groupId;
    expect(groupId, isNotNull);
    expect(await runReads(groupId!), ['Lift 1', '[Run 1]', 'Lift 2', 'Run 2']);
  });

  test('a shared trip keeps the decision in its run', () async {
    final ski = await makeSkiDay();
    await db.alternativeDao.createSetInRun([ski.legs[1]]);

    final bytes = (await db.sharingDao.exportTrip(ski.trip))!.encode();
    final imported = await db.sharingDao.importTrip(TripBundle.decode(bytes));

    final sets = await db.alternativeDao.setsForTrip(imported);
    final groupId = sets.values.single.groupId;
    expect(groupId, isNotNull);
    expect(await runReads(groupId!), ['Lift 1', '[Run 1]', 'Lift 2', 'Run 2']);
    expect(await counted(imported), 5500);
  });
}
