import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/daos/trip_merge_dao.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/sharing/folder/folder_files.dart';
import 'package:travelplanner/features/sharing/folder/folder_store.dart';
import 'package:travelplanner/features/sharing/folder/folder_store_io.dart';
import 'package:travelplanner/features/sharing/folder/folder_sync.dart';
import 'package:travelplanner/features/sharing/trip_bundle.dart';

import 'support/shared_trip.dart';

/// Several devices with one folder between them, a real one.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory folder;
  late _Device a, b;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('shared');
    a = _Device(folder);
    a.trip = await createSharedTrip(a.db);
    a.connect((await a.repository.uidOfTrip(a.trip))!, 'Rome');
    await a.sync.write();
    b = await _Device.joining(folder);
  });
  tearDown(() async {
    await a.db.close();
    await b.db.close();
    if (folder.existsSync()) await folder.delete(recursive: true);
  });

  Set<String> files([String sub = '']) => {
    for (final f in Directory(p.join(folder.path, sub)).listSync())
      if (f is File) p.basename(f.path),
  };
  File fileOf(_Device device) =>
      File(p.join(folder.path, device.sync.fileName));

  test('a trip is found in the folder and joined with its photo', () async {
    expect(await a.entries(), await b.entries());
    final blob = await b.db.select(b.db.attachmentBlobs).getSingle();
    expect(blob.bytes, [1, 2, 3]);
    expect(files(), {a.sync.fileName, b.sync.fileName});
    // The photo is there once, and in no trip file.
    expect(files(kFolderPhotos), hasLength(1));
    expect(fileOf(a).readAsStringSync(), isNot(contains('"bytes"')));
  });

  test('what another device changed waits to be merged', () async {
    await a.note('Bring water');
    await a.sync.write();
    await b.sync.check();
    expect(b.sync.pending.single.offer.changes.single.fields, {'notes'});
    expect(await b.notes(), isNull);
    await b.merge();
    expect(await b.notes(), 'Bring water');
    await b.sync.check();
    expect(b.sync.pending, isEmpty);
  });

  test('nothing is written while nothing changes', () async {
    await a.note('Bring water');
    for (var round = 0; round < 3; round++) {
      await a.exchange();
      await b.exchange();
    }
    final before = {
      for (final d in [a, b]) fileOf(d).lastModifiedSync(),
    };
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (var round = 0; round < 3; round++) {
      await a.exchange();
      await b.exchange();
    }
    expect({
      for (final d in [a, b]) fileOf(d).lastModifiedSync(),
    }, before);
  });

  test('a new order arrives without asking', () async {
    await (a.db.update(a.db.itineraryItems)
          ..where((i) => i.title.equals('Train')))
        .write(const ItineraryItemsCompanion(sortOrder: Value(7)));
    await a.sync.write();
    await b.sync.check();
    expect(b.sync.pending, isEmpty);
    await b.sync.write();
    await a.sync.check();
    expect(a.sync.pending, isEmpty);
    expect(await b.entries(), await a.entries());
  });

  test('three devices end with the same trip', () async {
    final c = await _Device.joining(folder);
    addTearDown(c.db.close);
    await a.note('Bring water');
    await b.db
        .update(b.db.trips)
        .write(const TripsCompanion(title: Value('Roma')));
    await c.db.tripDao.addParticipant(c.trip, 'Carol');
    for (var round = 0; round < 3; round++) {
      for (final device in [a, b, c]) {
        await device.exchange();
      }
    }
    expect(await a.entries(), await b.entries());
    expect(await a.entries(), await c.entries());
    expect(await a.notes(), 'Bring water');
    expect((await a.db.select(a.db.trips).getSingle()).title, 'Roma');
  });

  test('two trips in one folder do not get in each other\'s way', () async {
    final (a2, b2) = (_Device(folder, a.db), _Device(folder, b.db));
    a2.trip = await createSharedTrip(a.db);
    final uid = (await a.repository.uidOfTrip(a2.trip))!;
    a2.connect(uid, 'Rome');
    await a2.sync.write();
    final trips = await tripsInFolder(DiskFolder(folder.path));
    expect({for (final trip in trips) trip.uid}, {a.sync.tripUid, uid});
    final found = trips.firstWhere((trip) => trip.uid == uid);
    b2.trip = await b.repository.importBundle(
      (await addFiles(DiskFolder(folder.path), found.bundle)).$1,
    );
    b2.connect(uid, 'Rome');
    await b2.exchange();
    expect(files(kFolderPhotos), hasLength(2));

    Future<void> rename(_Device device, String title) =>
        (device.db.update(device.db.trips)
              ..where((t) => t.id.equals(device.trip)))
            .write(TripsCompanion(title: Value(title)));
    await rename(a, 'Roma');
    await rename(b2, 'Rom');
    // A photo of one trip is not taken for a leftover of the other.
    await (a.db.delete(
      a.db.attachments,
    )..where((r) => r.tripId.equals(a.trip))).go();
    for (var round = 0; round < 3; round++) {
      for (final device in [a, a2, b, b2]) {
        await device.exchange();
      }
    }
    expect(await a.entries(), await b.entries());
    expect(await a2.entries(), await b2.entries());
    Future<String> title(_Device device) async =>
        (await device.repository.findTrip(device.trip))!.title;
    expect((await title(b), await title(a2)), ('Roma', 'Rom'));
    expect(files(), hasLength(4));
    expect(files(kFolderPhotos), hasLength(1));
  });

  test('a new photo arrives, and one deleted by all is cleared away', () async {
    final photo = await a.photo([7, 8], preview: [9]);
    await a.sync.write();
    expect(files(kFolderPhotos), hasLength(3));
    await b.exchange();
    final row = (await b.db.select(b.db.attachments).get()).last;
    expect(row.thumbnail, [9]);
    expect(await b.db.attachmentDao.readAttachmentBytes(row.id), [7, 8]);

    await (a.db.delete(
      a.db.attachments,
    )..where((r) => r.id.equals(photo))).go();
    await a.exchange();
    // The other device has it still.
    expect(files(kFolderPhotos), hasLength(3));
    await b.exchange();
    await a.exchange();
    expect(files(kFolderPhotos), hasLength(1));
    expect(await b.db.select(b.db.attachments).get(), hasLength(1));
  });

  test('a photo that is not there yet comes later, not deleted', () async {
    await a.photo([7, 8]);
    await a.sync.write();
    final uid = files(
      kFolderPhotos,
    ).difference(await b.repository.attachmentUids(b.trip)).single;
    final photo = File(p.join(folder.path, kFolderPhotos, uid));
    final bytes = photo.readAsBytesSync();
    photo.deleteSync();
    await b.exchange();
    expect(b.sync.pending, isEmpty);
    expect(await a.db.select(a.db.attachments).get(), hasLength(2));

    photo.writeAsBytesSync(bytes);
    await b.exchange();
    await a.exchange();
    expect(await b.db.select(b.db.attachments).get(), hasLength(2));
    expect(await a.db.select(a.db.attachments).get(), hasLength(2));
  });

  test('a file that is not there in full is looked at again', () async {
    await a.note('Bring water');
    await a.sync.write();
    final bytes = fileOf(a).readAsBytesSync();
    fileOf(a).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
    await b.sync.check();
    expect(b.sync.pending, isEmpty);
    fileOf(a).writeAsBytesSync(bytes);
    await b.sync.check();
    expect(b.sync.pending, hasLength(1));
  });

  test('a file from a newer app is reported, not read', () async {
    final json = jsonDecode(fileOf(a).readAsStringSync()) as Map;
    json['formatVersion'] = TripBundle.currentFormatVersion + 1;
    fileOf(a).writeAsStringSync(jsonEncode(json));
    await b.sync.check();
    expect(b.sync.tooNew, isTrue);
    expect(b.sync.pending, isEmpty);
  });

  test('after undoing a merge the changes are offered again', () async {
    await a.note('Bring water');
    await a.sync.write();
    await b.sync.check();
    final undo = await b.merge();
    await b.sync.write();
    await b.sync.check();
    await b.repository.undoMerge(undo);
    b.sync.reconsider();
    await b.sync.write();
    await b.sync.check();
    expect(b.sync.pending, hasLength(1));
    expect(await b.notes(), isNull);
    // Undone here only.
    await a.exchange();
    expect(await a.notes(), 'Bring water');
  });

  test('a database older than its own file gets the rest back', () async {
    final backup = (await a.repository.exportTrip(a.trip))!;
    await a.note('Bring water');
    await a.sync.write();
    final restored = _Device(folder);
    addTearDown(restored.db.close);
    restored.trip = await restored.repository.importTrip(backup);
    restored.sync = FolderSync(
      repository: restored.repository,
      store: DiskFolder(folder.path),
      tripUid: a.sync.tripUid,
      fileName: a.sync.fileName,
    );
    await restored.sync.check();
    expect(restored.sync.pending.single.file, a.sync.fileName);
    // Not overwritten before that is settled.
    final before = fileOf(a).readAsStringSync();
    await restored.sync.write();
    expect(fileOf(a).readAsStringSync(), before);
    await restored.merge();
    expect(await restored.notes(), 'Bring water');
  });

  test('ids from a foreign file never become a path', () async {
    final uid = files(kFolderPhotos).single;
    final evil = fileOf(a).readAsStringSync().replaceAll(uid, '../../evil');
    fileOf(a).writeAsStringSync(evil);
    final c = _Device(folder);
    addTearDown(c.db.close);
    final trips = await tripsInFolder(DiskFolder(folder.path));
    final found = TripBundle.decode(fileOf(a).readAsBytesSync());
    c.trip = await c.repository.importBundle(
      withFiles(found, {
        '../../evil': (bytes: Uint8List.fromList([6]), thumbnail: null),
      }),
    );
    expect(await c.db.select(c.db.attachments).get(), hasLength(1));
    c.connect(trips.single.uid, '../Rome');
    await c.sync.check();
    await c.sync.write();
    expect(c.sync.fileName, startsWith('Rome.'));
    expect(files(kFolderPhotos), {uid});
    expect(File(p.join(folder.parent.path, 'evil')).existsSync(), isFalse);
    expect(File(p.join(folder.path, 'evil')).existsSync(), isFalse);
  });

  test('files that are not ours are left alone', () async {
    File(p.join(folder.path, 'notes.txt')).writeAsStringSync('x');
    File(p.join(folder.path, 'Other.tpt')).writeAsStringSync('x');
    await b.exchange();
    expect(await tripsInFolder(DiskFolder(folder.path)), hasLength(1));
    expect(files(), containsAll(['notes.txt', 'Other.tpt']));
  });

  test('a copy a syncer put beside a file is read as well', () async {
    await a.note('Bring water');
    await a.sync.write();
    final name = a.sync.fileName.replaceAll(
      RegExp(r'\.tpt$'),
      '.sync-conflict-20261231-120000-ABCDEFG.tpt',
    );
    fileOf(a).renameSync(p.join(folder.path, name));
    await b.sync.check();
    expect(b.sync.pending.single.file, name);
  });

  test('a folder that is gone is reported and nothing is lost', () async {
    await folder.delete(recursive: true);
    await expectLater(
      a.sync.check(),
      throwsA(isA<FolderUnavailableException>()),
    );
    await expectLater(
      a.sync.write(),
      throwsA(isA<FolderUnavailableException>()),
    );
    expect(folder.existsSync(), isFalse);
    await folder.create();
    await a.exchange();
    expect(files(), {a.sync.fileName});
    expect(files(kFolderPhotos), hasLength(1));
  });

  test('a trip deleted here stays in the folder', () async {
    await b.db.tripDao.deleteTrip(b.trip);
    await b.sync.check();
    await b.sync.write();
    expect(files(), hasLength(2));
  });
}

class _Device {
  _Device(this.folder, [AppDatabase? db])
    : db = db ?? AppDatabase.forTesting(NativeDatabase.memory());

  /// A device whose user opens the trip in [folder].
  static Future<_Device> joining(Directory folder) async {
    final device = _Device(folder);
    final store = DiskFolder(folder.path);
    final found = (await tripsInFolder(store)).single;
    final (bundle, complete) = await addFiles(store, found.bundle);
    expect(complete, isTrue);
    device.trip = await device.repository.importBundle(bundle);
    device.connect(found.uid, found.title);
    await device.exchange();
    return device;
  }

  final Directory folder;
  final AppDatabase db;
  late final repository = TripRepository(db);
  late int trip;
  late FolderSync sync;

  void connect(String uid, String title) => sync = FolderSync(
    repository: repository,
    store: DiskFolder(folder.path),
    tripUid: uid,
    fileName: newTripFileName(title, uid),
  );

  /// Takes everything the others have changed.
  Future<void> exchange() async {
    await sync.check();
    while (sync.pending.isNotEmpty) {
      await merge();
    }
    await sync.write();
  }

  Future<TripBeforeMerge> merge() async {
    final next = sync.pending.first;
    final result = await repository.mergeTrip(next.bundle);
    sync.settled(next);
    return result.before;
  }

  Future<Map<String, Object?>> entries() async => {
    for (final e in (await db.sharingDao.currentCopy(
      trip,
      files: false,
    ))!.entries.entries)
      e.key: e.value.fields,
  };

  Future<void> note(String text) =>
      (db.update(db.itineraryItems)..where((i) => i.title.equals('Colosseum')))
          .write(ItineraryItemsCompanion(notes: Value(text)));

  Future<String?> notes() async => (await (db.select(
    db.itineraryItems,
  )..where((i) => i.title.equals('Colosseum'))).getSingle()).notes;

  Future<int> photo(List<int> bytes, {List<int>? preview}) async {
    final id = await db
        .into(db.attachments)
        .insert(
          AttachmentsCompanion.insert(
            tripId: Value(trip),
            kind: AttachmentKind.photo,
            mimeType: 'image/jpeg',
            byteSize: bytes.length,
            sortOrder: const Value(1),
            thumbnail: Value(
              preview == null ? null : Uint8List.fromList(preview),
            ),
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
    return id;
  }
}
