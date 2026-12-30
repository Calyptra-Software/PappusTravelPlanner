import 'package:drift/drift.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';

import '../currency_fixture.dart';

/// A trip holding at least one of everything that is merged.
Future<int> createSharedTrip(AppDatabase db) async {
  final day = DateTime(2026, 5, 1);
  final tripId = await db.tripDao.createTrip(
    TripsCompanion.insert(
      title: 'Rome',
      destination: const Value('Italy'),
      startDate: Value(day),
      endDate: Value(DateTime(2026, 5, 7)),
    ),
  );
  Future<int> item(
    String title, {
    ItemKind kind = ItemKind.place,
    int? option,
    int order = 0,
  }) => db
      .into(db.itineraryItems)
      .insert(
        ItineraryItemsCompanion.insert(
          tripId: tripId,
          date: day,
          kind: kind,
          title: Value(title),
          alternativeId: Value(option),
          sortOrder: Value(order),
          lat: const Value(41.89),
          lon: const Value(12.0),
          startMinutes: const Value(600),
        ),
      );
  final place = await item('Colosseum');
  final leg = await item('Train', kind: ItemKind.transport, order: 1);
  final groupId = await db.groupDao.groupItems(place, leg);

  final set = await db
      .into(db.alternativeSets)
      .insert(
        AlternativeSetsCompanion.insert(
          tripId: tripId,
          date: day,
          sortOrder: const Value(2),
        ),
      );
  for (final (i, label) in ['Museum', 'Beach'].indexed) {
    final option = await db
        .into(db.alternatives)
        .insert(
          AlternativesCompanion.insert(
            setId: set,
            label: Value(label),
            sortOrder: Value(i),
            chosen: Value(i == 1),
          ),
        );
    await item(label, option: option);
  }

  await db
      .into(db.tracks)
      .insert(
        TracksCompanion.insert(
          itemId: leg,
          points: '_p~iF~ps|U_ulLnnqC',
          source: const Value(TrackSource.recorded),
        ),
      );
  final photo = await db
      .into(db.attachments)
      .insert(
        AttachmentsCompanion.insert(
          tripId: Value(tripId),
          kind: AttachmentKind.photo,
          mimeType: 'image/jpeg',
          byteSize: 3,
        ),
      );
  await db
      .into(db.attachmentBlobs)
      .insert(
        AttachmentBlobsCompanion.insert(
          attachmentId: Value(photo),
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
      );
  await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
    TripsCompanion(coverAttachmentId: Value(photo)),
  );

  await db.tripDao.addParticipant(tripId, 'Bob');
  await db.tripDao.addParticipant(tripId, 'Alice');
  final cost = await db.costDao.addCost(
    CostsCompanion.insert(
      itemId: Value(place),
      amountMinor: 1600,
      currency: eurId,
      reason: 'Tickets',
      paidBy: const Value('Alice'),
    ),
  );
  await db.costDao.setBeneficiaries(cost, ['Bob', 'Alice']);
  await db.costDao.addCost(
    CostsCompanion.insert(
      groupId: Value(groupId),
      amountMinor: 8000,
      currency: usdId,
      reason: 'Train',
    ),
  );
  final checklist = await db.checklistDao.addChecklist(
    ChecklistsCompanion.insert(tripId: tripId, title: const Value('Packing')),
  );
  await db.checklistDao.addItem(
    ChecklistItemsCompanion.insert(checklistId: checklist, label: 'Passport'),
  );
  return tripId;
}
