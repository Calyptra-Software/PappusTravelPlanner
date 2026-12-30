import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/daos/trip_merge_dao.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/sharing/merge/trip_changes.dart';
import 'package:travelplanner/features/sharing/merge/trip_entries.dart';
import 'package:travelplanner/features/sharing/merge/trip_merge.dart';
import 'package:travelplanner/features/sharing/merge/trip_refusals.dart';
import 'package:travelplanner/features/sharing/merge/trip_tidy.dart';
import 'package:travelplanner/features/sharing/trip_bundle.dart';

import 'currency_fixture.dart';
import 'support/shared_trip.dart';

/// Merging a shared file into the copy of the trip that is here already
/// (`docs/design/merging.md`).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late _Device a, b;
  setUp(() async {
    a = _Device();
    b = _Device();
    a.trip = await createSharedTrip(a.db);
    b.trip = await b.db.sharingDao.importTrip(await a.share());
  });
  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  /// Merges both ways and checks that the two are the same then.
  Future<void> exchange() async {
    await b.receive(await a.share());
    await a.receive(await b.share());
    await _expectSameTrip([a, b]);
  }

  test('a trip that is not here is not offered', () async {
    final other = _Device();
    addTearDown(other.db.close);
    expect(await other.db.tripMergeDao.offerFor(await a.share()), isNull);
    final plain = (await a.db.sharingDao.exportTrip(a.trip))!;
    expect(await b.db.tripMergeDao.offerFor(plain), isNull);
  });

  test('the offer names the trip here and changes nothing', () async {
    await a.edit('Colosseum', const ItineraryItemsCompanion(notes: Value('A')));
    await b.edit('Colosseum', const ItineraryItemsCompanion(notes: Value('B')));
    final before = await b.db.select(b.db.tripHistories).getSingle();
    final offer = (await b.db.tripMergeDao.offerFor(await a.share()))!;
    expect((offer.tripId, offer.title), (b.trip, 'Rome'));
    expect(offer.conflicts.single.field, 'notes');
    expect(offer.changes, isEmpty);
    expect(await b.db.select(b.db.tripHistories).getSingle(), before);
    expect((await b.item('Colosseum')).notes, 'B');
  });

  test('a file with nothing new changes nothing', () async {
    final file = await a.share();
    expect(await b.receive(file), isFalse);
    await b.db.tripDao.addParticipant(b.trip, 'Carol');
    expect(await b.receive(file), isFalse);
    expect(await b.db.select(b.db.tripParticipants).get(), hasLength(3));
  });

  test('changes of every kind arrive in the rows that are there', () async {
    final before = await b.item('Colosseum');
    await a.edit(
      'Colosseum',
      const ItineraryItemsCompanion(
        title: Value('Forum'),
        startMinutes: Value(660),
        notes: Value('Bring water'),
      ),
    );
    final db = a.db;
    await db.update(db.trips).write(const TripsCompanion(title: Value('Roma')));
    await db.update(db.tracks).write(const TracksCompanion(points: Value('?')));
    await db
        .update(db.checklistItems)
        .write(const ChecklistItemsCompanion(done: Value(true)));
    await (db.update(db.costs)..where((c) => c.reason.equals('Tickets'))).write(
      const CostsCompanion(amountMinor: Value(1800), paidBy: Value('Dora')),
    );
    await (db.delete(db.costs)..where((c) => c.reason.equals('Train'))).go();
    expect(await b.receive(await a.share()), isTrue);

    final after = await b.item('Forum');
    expect(after.id, before.id);
    expect((after.startMinutes, after.notes), (660, 'Bring water'));
    expect((await b.db.select(b.db.trips).getSingle()).title, 'Roma');
    expect((await b.db.select(b.db.tracks).getSingle()).points, '?');
    expect((await b.db.select(b.db.checklistItems).getSingle()).done, isTrue);
    final cost = await b.db.select(b.db.costs).getSingle();
    expect((cost.amountMinor, cost.paidBy), (1800, 'Dora'));
    await exchange();
  });

  test('new entries bring everything that hangs on them', () async {
    final day = DateTime(2026, 5, 2);
    final id = await a.db.itineraryDao.addItem(
      ItineraryItemsCompanion.insert(
        tripId: a.trip,
        date: day,
        kind: ItemKind.transport,
        title: const Value('Bus'),
        mode: Value(
          await a.db
              .into(a.db.transportModes)
              .insert(
                TransportModesCompanion.insert(name: const Value('Rikscha')),
              ),
        ),
      ),
    );
    await a.db
        .into(a.db.tracks)
        .insert(TracksCompanion.insert(itemId: id, points: '_p~iF~ps|U'));
    await a.photo([7, 8]);
    final created = DateTime(2026, 3, 4, 5);
    await a.db.costDao.addCost(
      CostsCompanion.insert(
        itemId: Value(id),
        amountMinor: 300,
        currency: await a.db
            .into(a.db.currencies)
            .insert(CurrenciesCompanion.insert(code: 'XTS', symbol: 'T')),
        reason: 'Fare',
        createdAt: Value(created),
      ),
    );
    await b.receive(await a.share());

    final bus = await b.item('Bus');
    expect(bus.date, day);
    final mode = await (b.db.select(
      b.db.transportModes,
    )..where((m) => m.id.equals(bus.mode!))).getSingle();
    expect(mode.name, 'Rikscha');
    expect(await b.db.trackDao.tracksOfItems([bus.id]), hasLength(1));
    final cost = await (b.db.select(
      b.db.costs,
    )..where((c) => c.itemId.equals(bus.id))).getSingle();
    expect((cost.reason, cost.createdAt), ('Fare', created));
    final blobs = await b.db.select(b.db.attachmentBlobs).get();
    expect(blobs.last.bytes, [7, 8]);
    final row = (await b.db.select(b.db.attachments).get()).last;
    expect((row.byteSize, row.tripId), (2, b.trip));
    await exchange();
  });

  for (final (side, notes) in [
    (MergeSide.local, 'B'),
    (MergeSide.remote, 'A'),
  ]) {
    test('of a conflict the $side version is kept on both sides', () async {
      await a.edit(
        'Colosseum',
        const ItineraryItemsCompanion(notes: Value('A')),
      );
      await b.edit(
        'Colosseum',
        const ItineraryItemsCompanion(notes: Value('B')),
      );
      await b.receive(await a.share(), side);
      expect((await b.item('Colosseum')).notes, notes);
      final file = await b.share();
      expect((await a.db.tripMergeDao.offerFor(file))!.conflicts, isEmpty);
      await a.receive(file);
      expect((await a.item('Colosseum')).notes, notes);
    });
  }

  test('another choice and a smaller split arrive', () async {
    await a.choose('Museum');
    final db = a.db;
    final cost = await (db.select(
      db.costs,
    )..where((c) => c.reason.equals('Tickets'))).getSingle();
    await db.costDao.setBeneficiaries(cost.id, ['Alice']);
    await b.receive(await a.share());
    expect(await b.chosen(), ['Museum']);
    expect(await b.db.select(b.db.costBeneficiaries).get(), hasLength(1));
  });

  test('what is private stays as it is', () async {
    final db = b.db;
    await db
        .into(db.tripTags)
        .insert(
          TripTagsCompanion.insert(
            tripId: b.trip,
            tagId: await db.tagDao.ensureTag('Family'),
          ),
        );
    await db.itineraryDao.setDayCollapsed(b.trip, DateTime(2026, 5, 1), true);
    await db.groupDao.setGroupCollapsed(
      (await db.select(db.itemGroups).getSingle()).id,
      true,
    );
    await (a.db.update(
      a.db.itemGroups,
    )).write(const ItemGroupsCompanion(label: Value('Morning')));
    await b.receive(await a.share());
    expect(await db.select(db.tripTags).get(), hasLength(1));
    expect(await db.select(db.collapsedDays).get(), hasLength(1));
    final group = await db.select(db.itemGroups).getSingle();
    expect((group.label, group.collapsed), ('Morning', true));
  });

  test('a leg keeps its run for the live times only while it is it', () async {
    const run = ItineraryItemsCompanion(sourceTripId: Value('run'));
    await b.edit('Train', run);
    await a.edit('Train', const ItineraryItemsCompanion(notes: Value('Seat')));
    await b.receive(await a.share());
    expect((await b.item('Train')).sourceTripId, 'run');
    await a.edit(
      'Train',
      const ItineraryItemsCompanion(startMinutes: Value(615)),
    );
    await b.receive(await a.share());
    expect((await b.item('Train')).sourceTripId, isNull);
  });

  test('other trips are left alone', () async {
    final other = await createSharedTrip(b.db);
    final before = (await b.db.sharingDao.exportTrip(other))!.encode();
    await a.db.groupDao.deleteItem((await a.item('Train')).id);
    await b.receive(await a.share());
    expect((await b.db.sharingDao.exportTrip(other))!.encode(), before);
  });

  test('a photo that cannot be read is left out, not deleted', () async {
    await a.photo([7, 8]);
    final json = (await a.share()).toJson();
    for (final photo in json['attachments'] as List) {
      (photo as Map)['bytes'] = '%';
    }
    await b.receive(TripBundle.fromJson(json));
    // The one that was here is.
    expect(await b.db.select(b.db.attachments).get(), hasLength(1));
    await a.receive(await b.share());
    expect(await a.db.select(a.db.attachments).get(), hasLength(2));
  });

  test('a merge that fails changes nothing', () async {
    await a.edit('Colosseum', const ItineraryItemsCompanion(notes: Value('A')));
    await a.db
        .update(a.db.tracks)
        .write(const TracksCompanion(points: Value('_p~iF~ps|U')));
    final json = (await a.share()).toJson();
    final history = json['history'] as Map<String, dynamic>;
    // A line only the history speaks of.
    final track = (history['records'] as Map).values.firstWhere(
      (r) => (r as Map)['type'] == 'track',
    );
    final line = ((track as Map)['fields'] as Map)['line'] as List;
    line.add({'source': 'recorded', 'hash': 'nowhere'});
    final before = (await b.db.sharingDao.exportTrip(b.trip))!.encode();
    await expectLater(
      b.receive(TripBundle.fromJson(json)),
      throwsFormatException,
    );
    expect((await b.db.sharingDao.exportTrip(b.trip))!.encode(), before);
  });

  test('of several conflicts each is settled on its own', () async {
    for (final (device, name) in [(a, 'A'), (b, 'B')]) {
      await device.edit(
        'Colosseum',
        ItineraryItemsCompanion(notes: Value(name), location: Value(name)),
      );
    }
    final file = await a.share();
    final offer = (await b.db.tripMergeDao.offerFor(file))!;
    expect(offer.conflicts, hasLength(2));
    final notes = offer.conflicts.firstWhere((c) => c.field == 'notes');
    await b.db.tripMergeDao.mergeTrip(
      file,
      theirs: {(recordId: notes.recordId, field: 'notes')},
    );
    final item = await b.item('Colosseum');
    expect((item.notes, item.location), ('A', 'B'));
  });

  group('the overview', () {
    Future<List<String>> overview() async {
      final offer = (await b.db.tripMergeDao.offerFor(await a.share()))!;
      return [
        for (final c in offer.changes)
          '${c.kind.name} ${c.type} ${c.fields.join(',')}'.trim(),
      ];
    }

    test('lists what is new, changed and deleted', () async {
      await a.db
          .update(a.db.trips)
          .write(const TripsCompanion(title: Value('Roma')));
      await a.edit(
        'Colosseum',
        const ItineraryItemsCompanion(notes: Value('A')),
      );
      await a.add('Dinner');
      await a.deleteTicket();
      await a.db.tripDao.addParticipant(a.trip, 'Carol');
      expect(await overview(), [
        'changed trip title',
        'added participant',
        'changed item notes',
        'added item',
        'deleted cost',
      ]);
    });

    test('leaves out the order and what goes with its owner', () async {
      final train = await a.item('Train');
      await a.edit('Train', const ItineraryItemsCompanion(sortOrder: Value(9)));
      expect(await overview(), isEmpty);
      await a.db.groupDao.removeFromGroup(train.id);
      await a.db.groupDao.deleteItem(train.id);
      expect(await overview(), isNot(contains('deleted track')));
      expect(await overview(), contains('deleted item'));
    });

    test('says what stays although it was deleted', () async {
      await a.db.groupDao.deleteItem((await a.item('Museum')).id);
      await b.edit('Museum', const ItineraryItemsCompanion(notes: Value('B')));
      final offer = (await b.db.tripMergeDao.offerFor(await a.share()))!;
      expect(offer.kept.single.deletedBy, MergeSide.remote);
      expect(offer.changes, isEmpty);
    });
  });

  group('refusing a change', () {
    /// Merges what a shares without what [isRefused] picks by the kind, the
    /// type and the field of a change, and returns everything refused with it.
    Future<Set<String>> refuse(bool Function(String change) isRefused) async {
      final file = await a.share();
      final offer = (await b.db.tripMergeDao.offerFor(file))!;
      final names = {
        for (final c in offer.changes)
          for (final field
              in c.kind == TripChangeKind.changed ? c.fields : const {null})
            (
              recordId: c.recordId,
              field: field,
            ): '${c.kind.name} ${c.type} ${field ?? offer.entries[c.recordId]!.fields['title'] ?? ''}'
                .trim(),
      };
      final refused = offer.refusals.withLinked([
        for (final MapEntry(:key, :value) in names.entries)
          if (isRefused(value)) key,
      ]);
      expect(refused, isNotEmpty);
      final merge = await b.db.tripMergeDao.mergeTrip(file, refused: refused);
      expect(merge.changed, isTrue);
      b.undo = merge.before;
      await b._expectSound();
      return {for (final key in refused) ?names[key]};
    }

    test('keeps the old value on both sides, and only that', () async {
      await a.edit(
        'Colosseum',
        const ItineraryItemsCompanion(
          notes: Value('A'),
          startMinutes: Value(660),
        ),
      );
      final file = await a.share();
      expect(await refuse((c) => c.endsWith('notes')), {'changed item notes'});
      expect((await b.item('Colosseum')).notes, isNull);
      expect((await b.item('Colosseum')).startMinutes, 660);
      // Decided, so the same file does not ask again.
      expect((await b.db.tripMergeDao.offerFor(file))!.changes, isEmpty);
      final back = (await a.db.tripMergeDao.offerFor(await b.share()))!;
      expect(back.conflicts, isEmpty);
      await exchange();
      expect((await a.item('Colosseum')).notes, isNull);
    });

    test('brings a deleted entry back with its lines and costs', () async {
      final before = await b.dump();
      await a.db.groupDao.deleteItem((await a.item('Colosseum')).id);
      await refuse((c) => c.startsWith('deleted'));
      expect(await b.dump(), before);
      await exchange();
      expect((await a.item('Colosseum')).groupId, isNotNull);
      final tickets = await (a.db.select(
        a.db.costs,
      )..where((c) => c.reason.equals('Tickets'))).get();
      expect(tickets, hasLength(1));
    });

    test('keeps a photo, file and all', () async {
      await a.db.delete(a.db.attachments).go();
      await refuse((c) => c == 'deleted attachment');
      expect(await b.db.select(b.db.attachmentBlobs).get(), hasLength(1));
      await exchange();
      final blob = await a.db.select(a.db.attachmentBlobs).getSingle();
      expect(blob.bytes, [1, 2, 3]);
      expect(
        (await a.db.select(a.db.trips).getSingle()).coverAttachmentId,
        blob.attachmentId,
      );
    });

    test('leaves out a new entry with its cost, or only the cost', () async {
      Future<void> dinner(String title) async => a.db.costDao.addCost(
        CostsCompanion.insert(
          itemId: Value(await a.add(title)),
          amountMinor: 300,
          currency: eurId,
          reason: title,
        ),
      );
      await dinner('Dinner');
      expect(await refuse((c) => c == 'added item Dinner'), {
        'added item Dinner',
        'added cost',
      });
      expect(await b.db.select(b.db.costs).get(), hasLength(2));
      await exchange();
      await dinner('Lunch');
      expect(await refuse((c) => c == 'added cost'), {'added cost'});
      expect((await b.item('Lunch')).title, 'Lunch');
      expect(await b.db.select(b.db.costs).get(), hasLength(2));
      await exchange();
    });

    test('of a new decision leaves its entries where they were', () async {
      final walk = await a.add('Walk');
      await exchange();
      await a.db.alternativeDao.createSetFromItem(walk);
      final before = await b.dump();
      await refuse((c) => c == 'added decision');
      expect(await b.dump(), before);
      await exchange();
    });

    test('brings a decision back with its options and entries', () async {
      final before = await b.dump();
      await a.db.alternativeDao.keepOnly(
        (await a.db.select(a.db.alternatives).get()).first.id,
      );
      await refuse((c) => c == 'deleted decision');
      expect(await b.dump(), before);
      expect(await b.chosen(), ['Beach']);
      await exchange();
    });

    test('brings a dissolved run back with its members', () async {
      final before = await b.dump();
      await a.db.groupDao.dissolveGroup((await a.item('Train')).groupId!);
      await refuse((c) => c == 'deleted group');
      expect(await b.dump(), before);
      await exchange();
    });

    test('of a deleted cost brings back the entry it is for', () async {
      await a.db.groupDao.deleteItem((await a.item('Colosseum')).id);
      expect(
        await refuse((c) => c == 'deleted cost'),
        containsAll(['deleted cost', 'deleted item Colosseum']),
      );
      expect((await b.item('Colosseum')).title, 'Colosseum');
      await exchange();
    });

    test('of a new run takes its new entries without it', () async {
      final bus = await a.add('Bus');
      await a.db.groupDao.groupItems(bus, await a.add('Walk'));
      expect(await refuse((c) => c == 'added group'), {'added group'});
      expect((await b.item('Bus')).groupId, isNull);
      expect((await b.item('Walk')).groupId, isNull);
      await exchange();
    });

    test('of one entry of a run keeps the run out of an option', () async {
      final before = await b.dump();
      final beach = (await a.item('Beach')).alternativeId!;
      await a.db.groupDao.moveGroup(
        (await a.item('Train')).groupId!,
        day: DateTime(2026, 5, 1),
        alternativeId: beach,
      );
      var first = true;
      await refuse((c) {
        final hit = first && c == 'changed item place';
        if (hit) first = false;
        return hit;
      });
      expect(await b.dump(), before);
      await exchange();
    });

    test('of a day moves a decision back as a whole', () async {
      final day = Value(DateTime(2026, 5, 3));
      await a.db
          .update(a.db.alternativeSets)
          .write(AlternativeSetsCompanion(date: day));
      for (final title in ['Museum', 'Beach']) {
        await a.edit(title, ItineraryItemsCompanion(date: day));
      }
      // The entries in it are not listed one by one.
      expect(await refuse((_) => true), {'changed decision place'});
      expect((await b.item('Beach')).date, DateTime(2026, 5, 1));
      await exchange();
    });

    test('can be undone, even if nothing was left', () async {
      await a.add('Dinner');
      final file = await a.share();
      final before = await b.dump();
      await refuse((_) => true);
      expect(await b.dump(), before);
      await b.db.tripMergeDao.undoMerge(b.undo);
      expect((await b.db.tripMergeDao.offerFor(file))!.changes, isNotEmpty);
    });

    test('allowing one again allows what it needs', () async {
      await a.db.costDao.addCost(
        CostsCompanion.insert(
          itemId: Value(await a.add('Dinner')),
          amountMinor: 300,
          currency: eurId,
          reason: 'Dinner',
        ),
      );
      final offer = (await b.db.tripMergeDao.offerFor(await a.share()))!;
      ChangeKey key(String type) => (
        recordId: offer.changes.firstWhere((c) => c.type == type).recordId,
        field: null,
      );
      final all = offer.refusals.withLinked([key('item')]);
      expect(all, {key('item'), key('cost')});
      expect(offer.refusals.allow(all, key('cost')), isEmpty);
      expect(offer.refusals.allow(all, key('item')), {key('cost')});
    });
  });

  group('undoing a merge', () {
    test('brings back what it deleted, files included', () async {
      await a.db.delete(a.db.attachments).go();
      await a.db.groupDao.deleteGroup((await a.item('Train')).groupId!);
      await a.db.tripDao.addParticipant(a.trip, 'Carol');
      await a.db.checklistDao.deleteChecklist(
        (await a.db.select(a.db.checklists).getSingle()).id,
      );
      await b.edit(
        'Train',
        const ItineraryItemsCompanion(sourceTripId: Value('run')),
      );
      final before = await b.dump();
      final file = await a.share();
      await b.receive(file, MergeSide.remote);
      expect(await b.dump(), isNot(before));
      await b.db.tripMergeDao.undoMerge(b.undo);
      expect(await b.dump(), before);
      expect((await b.item('Train')).sourceTripId, 'run');
      // As if the file had never come.
      final offer = await b.db.tripMergeDao.offerFor(file);
      expect(offer!.changes, isNotEmpty);
      await exchange();
    });

    test('does not undo it for the others', () async {
      await a.edit(
        'Colosseum',
        const ItineraryItemsCompanion(notes: Value('A')),
      );
      await b.receive(await a.share());
      await b.db.tripMergeDao.undoMerge(b.undo);
      await a.receive(await b.share());
      expect((await a.item('Colosseum')).notes, 'A');
    });

    test('an edit after it is not taken for one it dropped', () async {
      Future<void> note(String notes) =>
          b.edit('Colosseum', ItineraryItemsCompanion(notes: Value(notes)));
      await a.add('Dinner');
      await b.receive(await a.share());
      await note('Dropped');
      final sent = await b.share();
      await b.db.tripMergeDao.undoMerge(b.undo);
      await note('Meant');
      await a.receive(sent);
      final offer = (await a.db.tripMergeDao.offerFor(await b.share()))!;
      expect(offer.conflicts.single.remote, 'Meant');
    });

    test('is told when the trip was edited since', () async {
      await a.add('Dinner');
      await b.receive(await a.share());
      expect(await b.db.tripMergeDao.editedSince(b.undo), isFalse);
      await b.share();
      expect(await b.db.tripMergeDao.editedSince(b.undo), isFalse);
      await b.add('Lunch');
      expect(await b.db.tripMergeDao.editedSince(b.undo), isTrue);
    });
  });

  group('edits that do not fit together', () {
    test('a run both took a leg out of keeps its ticket', () async {
      final group = (await a.item('Train')).groupId!;
      final walk = await a.add('Walk');
      await a.db.groupDao.groupItems((await a.item('Train')).id, walk);
      expect((await a.item('Walk')).groupId, group);
      await exchange();
      await a.db.groupDao.removeFromGroup((await a.item('Walk')).id);
      await b.db.groupDao.removeFromGroup((await b.item('Colosseum')).id);
      await exchange();
      for (final device in [a, b]) {
        expect(await device.db.select(device.db.itemGroups).get(), isEmpty);
        final ticket = await (device.db.select(
          device.db.costs,
        )..where((c) => c.reason.equals('Train'))).getSingle();
        expect(ticket.itemId, (await device.item('Train')).id);
      }
    });

    test('a leg added to a run follows it into an option', () async {
      final walk = await b.add('Walk');
      await b.db.groupDao.groupItems((await b.item('Train')).id, walk);
      await a.db.alternativeDao.createSetFromItem((await a.item('Train')).id);
      await exchange();
      final option = (await a.item('Train')).alternativeId;
      expect(option, isNotNull);
      expect((await a.item('Walk')).alternativeId, option);
    });

    test('entries added to the same day get a slot each', () async {
      await a.add('Dinner', start: 1140);
      await b.add('Lunch', start: 720);
      await exchange();
      final items = await a.db.itineraryDao.itemsFor(a.trip);
      expect(
        items.indexWhere((i) => i.title == 'Lunch'),
        lessThan(items.indexWhere((i) => i.title == 'Dinner')),
      );
    });

    test('different options deleted leave a plain day', () async {
      await a.deleteOption('Museum');
      await b.deleteOption('Beach');
      await exchange();
      expect(await a.db.select(a.db.alternativeSets).get(), isEmpty);
    });

    test('an option chosen here and deleted there leaves another', () async {
      final set = await a.db.select(a.db.alternativeSets).getSingle();
      await a.db.alternativeDao.addAlternative(set.id, label: 'Zoo');
      await exchange();
      await a.choose('Zoo');
      await b.deleteOption('Zoo');
      await exchange();
      expect(await a.chosen(), ['Museum']);
    });

    test('an option of a decision inside a run holds no run', () {
      MergeEntry entry(String type, Map<String, Object?> place) =>
          MergeEntry(type, {
            'order': 0,
            'place': {'day': '2026-05-01', ...place},
          });
      MergeEntry option() =>
          const MergeEntry('option', {'decision': 'd', 'order': 0});
      final tidy = tidyTrip({
        'run': const MergeEntry('group', {}),
        'inner': const MergeEntry('group', {}),
        'd': entry('decision', {'group': 'run'}),
        'o1': option(),
        'o2': option(),
        'leg': entry('item', {'group': 'run', 'option': null}),
        'x': entry('item', {'group': 'inner', 'option': 'o1'}),
        'y': entry('item', {'group': 'inner', 'option': 'o1'}),
      });
      expect(tidy.keys, isNot(contains('inner')));
      expect((tidy['x']!.fields['place']! as Map)['group'], isNull);
      expect((tidy['d']!.fields['place']! as Map)['group'], 'run');
    });
  });

  test('a plan in order is not touched by tidying', () async {
    final entries = (await a.db.sharingDao.currentCopy(a.trip))!.entries;
    final once = tidyTrip(entries);
    expect(_plain(tidyTrip(once)), _plain(once));
  });

  // Random edits through the DAOs, files exchanged in any order. Every merge
  // has to leave a plan the app itself could have written, and in the end all
  // have the same.
  group('random edits', () {
    const seeds = int.fromEnvironment('MERGE_SEEDS', defaultValue: 30);
    const first = int.fromEnvironment('MERGE_FIRST');
    for (var seed = first; seed < first + seeds; seed++) {
      test('seed $seed', () async {
        final random = Random(seed);
        final c = _Device();
        addTearDown(c.db.close);
        c.trip = await c.db.sharingDao.importTrip(await a.share());
        final devices = [a, b, c];
        final sent = <TripBundle>[];
        for (var step = 0; step < 25; step++) {
          final device = devices[random.nextInt(3)];
          switch (random.nextInt(10)) {
            case < 7:
              await device.editAtRandom(random, step);
            case 7:
              sent.add(await device.share());
            default:
              if (sent.isEmpty) continue;
              final before = await device.dump();
              await device.receive(
                sent[random.nextInt(sent.length)],
                MergeSide.local,
                random,
              );
              if (random.nextInt(3) == 0) {
                // Edited, and even shared, before it is undone.
                if (random.nextBool()) {
                  await device.editAtRandom(random, step);
                  sent.add(await device.share());
                }
                await device.db.tripMergeDao.undoMerge(device.undo);
                expect(await device.dump(), before);
              }
          }
        }
        for (var round = 0; round < 3; round++) {
          for (final from in devices) {
            for (final to in devices) {
              if (from != to) await to.receive(await from.share());
            }
          }
        }
        await _expectSameTrip(devices);
      });
    }
  });
}

Map<String, Object?> _plain(Map<String, MergeEntry> entries) => {
  for (final id in entries.keys.toList()..sort()) id: entries[id]!.fields,
};

Future<void> _expectSameTrip(List<_Device> devices) async {
  final trips = [
    for (final d in devices)
      _plain((await d.db.sharingDao.currentCopy(d.trip))!.entries),
  ];
  for (final other in trips.skip(1)) {
    expect(other, trips.first);
  }
}

class _Device {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  late int trip;

  Future<TripBundle> share() async =>
      TripBundle.decode((await db.sharingDao.shareTrip(trip))!.encode());

  /// What undoes the last [receive].
  late TripBeforeMerge undo;

  /// Merges [file], with [prefer]'s version of every conflict, or one picked at
  /// [random] for each.
  Future<bool> receive(
    TripBundle file, [
    MergeSide prefer = MergeSide.local,
    Random? random,
  ]) async {
    final offer = (await db.tripMergeDao.offerFor(file))!;
    final changes = [
      for (final c in offer.changes)
        if (c.kind == TripChangeKind.changed)
          for (final field in c.fields) (recordId: c.recordId, field: field)
        else
          (recordId: c.recordId, field: null),
    ];
    if (random != null) await _expectRefusable(file, offer, changes, random);
    final refusing = random?.nextInt(3) == 0;
    final (:before, :changed) = await db.tripMergeDao.mergeTrip(
      file,
      theirs: {
        for (final c in offer.conflicts)
          if (random?.nextBool() ?? prefer == MergeSide.remote)
            (recordId: c.recordId, field: c.field),
      },
      refused: offer.refusals.withLinked([
        for (final change in changes)
          if (refusing && random!.nextInt(3) == 0) change,
      ]),
    );
    undo = before;
    expect(before.tripId, trip);
    await _expectSound();
    return changed;
  }

  /// What is refused does not happen, and refusing everything changes nothing.
  Future<void> _expectRefusable(
    TripBundle file,
    TripMergeOffer offer,
    List<ChangeKey> changes,
    Random random,
  ) async {
    final refusals = offer.refusals;
    final before = refusals.before;
    Map<String, MergeEntry> without(Iterable<ChangeKey> refused) =>
        tidyTrip(refusals.apply(refusals.withLinked(refused)));
    // A new order alone is not listed, so it stays.
    Map<String, Object?> unordered(Map<String, MergeEntry> plan) => {
      for (final MapEntry(:key, :value) in plan.entries)
        key: {...value.fields}..remove('order'),
    };
    expect(unordered(without(changes)), unordered(before));

    for (final (:recordId, :field) in changes) {
      final plan = without([(recordId: recordId, field: field)]);
      if (field == null) {
        expect(plan.containsKey(recordId), before.containsKey(recordId));
      } else {
        expect(plan[recordId]!.fields[field], before[recordId]!.fields[field]);
      }
    }
  }

  /// Everything a merge can touch, rows and all.
  Future<List<int>> dump() async =>
      (await db.sharingDao.exportTrip(trip))!.encode();

  Future<ItineraryItem> item(String title) => (db.select(
    db.itineraryItems,
  )..where((i) => i.tripId.equals(trip) & i.title.equals(title))).getSingle();

  Future<void> edit(String title, ItineraryItemsCompanion change) => (db.update(
    db.itineraryItems,
  )..where((i) => i.title.equals(title))).write(change);

  Future<int> add(String title, {int? start}) async {
    final day = DateTime(2026, 5, 1);
    return db.itineraryDao.addItem(
      ItineraryItemsCompanion.insert(
        tripId: trip,
        date: day,
        kind: ItemKind.place,
        title: Value(title),
        startMinutes: Value(start),
        sortOrder: Value(await db.itineraryDao.nextSortOrder(trip, day)),
      ),
    );
  }

  Future<Alternative> _option(String label) => (db.select(
    db.alternatives,
  )..where((o) => o.label.equals(label))).getSingle();

  Future<void> choose(String label) async =>
      db.alternativeDao.chooseAlternative((await _option(label)).id);

  Future<void> deleteOption(String label) async =>
      db.alternativeDao.deleteAlternative((await _option(label)).id);

  /// The labels of the options the plan follows.
  Future<List<String?>> chosen() async => [
    for (final o in await db.select(db.alternatives).get())
      if (o.chosen) o.label,
  ];

  Future<void> deleteTicket() =>
      (db.delete(db.costs)..where((c) => c.reason.equals('Tickets'))).go();

  Future<void> photo(List<int> bytes) async {
    final id = await db
        .into(db.attachments)
        .insert(
          AttachmentsCompanion.insert(
            tripId: Value(trip),
            kind: AttachmentKind.photo,
            mimeType: 'image/jpeg',
            byteSize: bytes.length,
            sortOrder: const Value(1),
          ),
        );
    await db
        .into(db.attachmentBlobs)
        .insert(
          AttachmentBlobsCompanion.insert(
            attachmentId: Value(id),
            bytes: Uint8List.fromList(bytes),
          ),
        );
  }

  /// The history says what the rows say, and the plan keeps the rules of
  /// `GroupDao` and `AlternativeDao`.
  Future<void> _expectSound() async {
    Future<Object?> stored() async {
      final row = await db.select(db.tripHistories).getSingle();
      return [jsonDecode(row.rowUids), jsonDecode(row.document)];
    }

    final before = await stored();
    final copy = (await db.sharingDao.currentCopy(trip))!;
    expect(
      _plain(copy.history.doc.liveEntries(tripMergeSchema)),
      _plain(copy.entries),
    );
    await db.sharingDao.shareTrip(trip);
    expect(await stored(), before);
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);

    final items = await db.itineraryDao.itemsFor(trip);
    final sets = await db.alternativeDao.setsForTrip(trip);
    final options = await db.alternativeDao.branchesForTrip(trip);
    final setOf = {
      for (final MapEntry(key: set, value: own) in options.entries)
        for (final o in own) o.id: sets[set]!,
    };
    for (final set in sets.keys) {
      expect(options[set]?.length ?? 0, greaterThan(1));
      expect(options[set]!.where((o) => o.chosen), hasLength(1));
    }
    for (final i in items) {
      if (i.alternativeId case final option?) {
        expect(i.date, setOf[option]!.date);
        if (setOf[option]!.groupId != null) expect(i.groupId, isNull);
      }
    }
    final groups = db.select(db.itemGroups)
      ..where((g) => g.tripId.equals(trip));
    for (final group in await groups.get()) {
      final members = items.where((i) => i.groupId == group.id).toList();
      final stretches = sets.values.where((s) => s.groupId == group.id);
      expect(members, isNotEmpty);
      expect(members.length + stretches.length, greaterThan(1));
      expect(members.map((i) => i.alternativeId).toSet(), hasLength(1));
      if (stretches.isNotEmpty) expect(members.first.alternativeId, isNull);
    }
    final slots = [
      for (final i in items)
        (i.alternativeId, i.alternativeId == null ? i.date : null, i.sortOrder),
      for (final s in sets.values) (null, s.date, s.sortOrder),
    ];
    expect(slots.toSet(), hasLength(slots.length));
  }

  /// One edit such as the app makes. A DAO that refuses it is right to.
  Future<void> editAtRandom(Random random, int step) async {
    T? pick<T>(List<T> from) =>
        from.isEmpty ? null : from[random.nextInt(from.length)];
    final items = await db.itineraryDao.itemsFor(trip);
    final item = pick(items);
    final other = pick(items);
    final group = pick(await db.select(db.itemGroups).get());
    final set = pick(await db.select(db.alternativeSets).get());
    final option = pick(await db.select(db.alternatives).get());
    final cost = pick(await db.select(db.costs).get());
    final day = DateTime(2026, 5, 1 + random.nextInt(2));
    final name = '$step-${random.nextInt(1000)}';
    final groups = db.groupDao;
    final alternatives = db.alternativeDao;
    try {
      await switch (random.nextInt(24)) {
        0 || 1 => add(name, start: random.nextInt(1440)),
        2 when item != null => groups.deleteItem(item.id),
        3 || 4 when item != null && item.id != other!.id => groups.groupItems(
          item.id,
          other.id,
        ),
        5 when item != null => groups.removeFromGroup(item.id),
        6 when group != null => groups.dissolveGroup(group.id),
        7 when group != null => groups.deleteGroup(group.id),
        8 when group != null => groups.moveGroup(
          group.id,
          day: option == null || random.nextBool() ? day : await _dayOf(option),
        ),
        9 when group != null && option != null => groups.moveGroup(
          group.id,
          day: await _dayOf(option),
          alternativeId: option.id,
        ),
        10 when item != null => alternatives.createSetFromItem(item.id),
        11 when item != null => alternatives.createSetInRun([item.id]),
        12 when set != null => alternatives.addAlternative(set.id, label: name),
        13 when option != null => alternatives.chooseAlternative(option.id),
        14 when option != null => alternatives.deleteAlternative(option.id),
        15 when option != null => alternatives.keepOnly(option.id),
        16 when set != null => alternatives.deleteSet(set.id),
        17 when item != null => db.itineraryDao.moveItem(item.id, day: day),
        18 when item != null && option != null => db.itineraryDao.moveItem(
          item.id,
          day: await _dayOf(option),
          alternativeId: option.id,
        ),
        19 when item != null =>
          (db.update(
            db.itineraryItems,
          )..where((i) => i.id.equals(item.id))).write(
            ItineraryItemsCompanion(
              notes: Value(name),
              sortOrder: Value(random.nextInt(6)),
            ),
          ),
        20 when item != null => db.costDao.addCost(
          CostsCompanion.insert(
            itemId: Value(group == null ? item.id : null),
            groupId: Value(group?.id),
            amountMinor: random.nextInt(900),
            currency: eurId,
            reason: name,
          ),
        ),
        21 when cost != null =>
          (db.update(db.costs)..where((c) => c.id.equals(cost.id))).write(
            CostsCompanion(amountMinor: Value(random.nextInt(900))),
          ),
        22 when item != null =>
          db
              .into(db.tracks)
              .insert(TracksCompanion.insert(itemId: item.id, points: name)),
        23 => db.tripDao.addParticipant(trip, 'P${random.nextInt(4)}'),
        _ => Future<void>.value(),
      };
    } on ArgumentError {
      // Not possible in the plan as it is.
    }
  }

  Future<DateTime> _dayOf(Alternative option) async => (await (db.select(
    db.alternativeSets,
  )..where((s) => s.id.equals(option.setId))).getSingle()).date;
}
