// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'trip_merge_dao.dart';

// ignore_for_file: type=lint
mixin _$TripMergeDaoMixin on DatabaseAccessor<AppDatabase> {
  $TripsTable get trips => attachedDatabase.trips;
  $ItemGroupsTable get itemGroups => attachedDatabase.itemGroups;
  $AlternativeSetsTable get alternativeSets => attachedDatabase.alternativeSets;
  $AlternativesTable get alternatives => attachedDatabase.alternatives;
  $TransportModesTable get transportModes => attachedDatabase.transportModes;
  $ItineraryItemsTable get itineraryItems => attachedDatabase.itineraryItems;
  $TracksTable get tracks => attachedDatabase.tracks;
  $CurrenciesTable get currencies => attachedDatabase.currencies;
  $CostsTable get costs => attachedDatabase.costs;
  $PeopleTable get people => attachedDatabase.people;
  $CostBeneficiariesTable get costBeneficiaries =>
      attachedDatabase.costBeneficiaries;
  $TripParticipantsTable get tripParticipants =>
      attachedDatabase.tripParticipants;
  $ChecklistsTable get checklists => attachedDatabase.checklists;
  $ChecklistItemsTable get checklistItems => attachedDatabase.checklistItems;
  $AttachmentsTable get attachments => attachedDatabase.attachments;
  $AttachmentBlobsTable get attachmentBlobs => attachedDatabase.attachmentBlobs;
  TripMergeDaoManager get managers => TripMergeDaoManager(this);
}

class TripMergeDaoManager {
  final _$TripMergeDaoMixin _db;
  TripMergeDaoManager(this._db);
  $$TripsTableTableManager get trips =>
      $$TripsTableTableManager(_db.attachedDatabase, _db.trips);
  $$ItemGroupsTableTableManager get itemGroups =>
      $$ItemGroupsTableTableManager(_db.attachedDatabase, _db.itemGroups);
  $$AlternativeSetsTableTableManager get alternativeSets =>
      $$AlternativeSetsTableTableManager(
        _db.attachedDatabase,
        _db.alternativeSets,
      );
  $$AlternativesTableTableManager get alternatives =>
      $$AlternativesTableTableManager(_db.attachedDatabase, _db.alternatives);
  $$TransportModesTableTableManager get transportModes =>
      $$TransportModesTableTableManager(
        _db.attachedDatabase,
        _db.transportModes,
      );
  $$ItineraryItemsTableTableManager get itineraryItems =>
      $$ItineraryItemsTableTableManager(
        _db.attachedDatabase,
        _db.itineraryItems,
      );
  $$TracksTableTableManager get tracks =>
      $$TracksTableTableManager(_db.attachedDatabase, _db.tracks);
  $$CurrenciesTableTableManager get currencies =>
      $$CurrenciesTableTableManager(_db.attachedDatabase, _db.currencies);
  $$CostsTableTableManager get costs =>
      $$CostsTableTableManager(_db.attachedDatabase, _db.costs);
  $$PeopleTableTableManager get people =>
      $$PeopleTableTableManager(_db.attachedDatabase, _db.people);
  $$CostBeneficiariesTableTableManager get costBeneficiaries =>
      $$CostBeneficiariesTableTableManager(
        _db.attachedDatabase,
        _db.costBeneficiaries,
      );
  $$TripParticipantsTableTableManager get tripParticipants =>
      $$TripParticipantsTableTableManager(
        _db.attachedDatabase,
        _db.tripParticipants,
      );
  $$ChecklistsTableTableManager get checklists =>
      $$ChecklistsTableTableManager(_db.attachedDatabase, _db.checklists);
  $$ChecklistItemsTableTableManager get checklistItems =>
      $$ChecklistItemsTableTableManager(
        _db.attachedDatabase,
        _db.checklistItems,
      );
  $$AttachmentsTableTableManager get attachments =>
      $$AttachmentsTableTableManager(_db.attachedDatabase, _db.attachments);
  $$AttachmentBlobsTableTableManager get attachmentBlobs =>
      $$AttachmentBlobsTableTableManager(
        _db.attachedDatabase,
        _db.attachmentBlobs,
      );
}
