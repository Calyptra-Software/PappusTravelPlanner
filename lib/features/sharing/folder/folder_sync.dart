import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../../data/database/daos/trip_merge_dao.dart' show TripMergeOffer;
import '../../../data/repositories/trip_repository.dart';
import '../trip_bundle.dart';
import 'folder_files.dart';
import 'folder_store.dart';

/// A file in the folder with changes the user has to look at.
typedef PendingChanges = ({
  String file,
  TripBundle bundle,
  TripMergeOffer offer,
});

/// Exchanges one trip with the other devices that use the same folder
/// (`docs/design/merging.md`).
///
/// It writes by itself and reads by itself, but never changes the plan by
/// itself: what the others changed is [pending] until the user has merged it.
///
/// Not to be used concurrently.
class FolderSync {
  FolderSync({
    required this.repository,
    required this.store,
    required this.tripUid,
    required this.fileName,
  });

  final TripRepository repository;
  final FolderStore store;
  final String tripUid;

  /// This device's file.
  final String fileName;

  List<PendingChanges> pending = const [];

  /// Whether a file comes from a version of the app that this one cannot read.
  bool tooNew = false;

  /// What has been read and merged, by file name.
  final Map<String, String> _done = {};

  /// What [pending] was read from, to not read all its photos every time.
  final Map<String, (String version, TripBundle bundle)> _read = {};

  /// The attachments each file speaks of, by file name.
  final Map<String, Set<String>> _mentioned = {};

  /// Whether this device's own file has been looked at. It can be ahead of the
  /// database, if that was restored from a backup.
  bool _readOwn = false;
  Digest? _written;

  /// Reads what the others have written since the last time.
  Future<void> check() async {
    final tripId = await repository.tripIdOf(tripUid);
    if (tripId == null) {
      pending = const [];
      return;
    }
    final files = [
      for (final file in await store.list())
        if (tripUidOfFile(file.name) == tripUid) file,
    ];
    _mentioned.removeWhere((name, _) => files.every((f) => f.name != name));

    tooNew = false;
    final waiting = <PendingChanges>[];
    for (final file in files) {
      final isOwn = file.name == fileName;
      if (isOwn && _readOwn) continue;
      if (_done[file.name] == file.version) continue;

      final TripBundle bundle;
      final TripMergeOffer? offer;
      var complete = true;
      try {
        if (_read[file.name] case (
          final version,
          final known,
        ) when version == file.version) {
          bundle = known;
        } else {
          final bytes = await store.read(file.name);
          if (bytes == null) continue;
          if (isOwn) _written = sha256.convert(bytes);
          (bundle, complete) = await addFiles(
            store,
            TripBundle.decode(bytes),
            except: await repository.attachmentUids(tripId),
          );
        }
        offer = await repository.mergeOffer(bundle);
      } on IncompatibleBundleException {
        tooNew = true;
        continue;
      } on FolderUnavailableException {
        rethrow;
      } catch (_) {
        // Not there in full yet, most likely. Looked at again next time.
        continue;
      }
      // The name of the file says one trip and its content another.
      if (offer?.tripId != tripId) continue;
      _mentioned[file.name] = attachmentUids(bundle);

      if (offer!.conflicts.isNotEmpty || offer.changes.isNotEmpty) {
        waiting.add((file: file.name, bundle: bundle, offer: offer));
        if (complete) _read[file.name] = (file.version, bundle);
        continue;
      }
      if (isOwn) _readOwn = true;
      // Its photos are still on their way.
      if (!complete) continue;
      // Nothing to see, but maybe a new order, or that somebody has agreed.
      await repository.mergeTrip(bundle);
      _done[file.name] = file.version;
      _read.remove(file.name);
    }
    pending = waiting;
  }

  /// To be called when the user has merged [changes].
  void settled(PendingChanges changes) {
    if (changes.file == fileName) _readOwn = true;
    pending = [
      for (final other in pending)
        if (other.file != changes.file) other,
    ];
  }

  /// To be called when a merge was undone: what it brought is new again.
  void reconsider() => _done.clear();

  /// Writes the trip as it is here, unless the folder has it already.
  Future<void> write() async {
    // Its own file has something this database lacks.
    if (pending.any((p) => p.file == fileName)) return;
    final copy = await repository.folderCopy(tripUid);
    if (copy == null) return;
    final (:bundle, :attachments, :deleted) = copy;

    // The photos first, so that no file speaks of one that is not there.
    final present = {
      for (final file in await store.list(kFolderPhotos)) file.name,
    };
    for (final MapEntry(key: uid, value: rowId) in attachments.entries) {
      if (!isSafeUid(uid) || present.contains(uid)) continue;
      final file = await repository.attachmentFile(rowId);
      if (file == null) continue;
      if (file.thumbnail case final thumbnail?) {
        await store.write(previewName(uid), thumbnail, folder: kFolderPhotos);
      }
      await store.write(uid, file.bytes, folder: kFolderPhotos);
    }

    final bytes = encodeForFolder(bundle);
    final digest = sha256.convert(bytes);
    final files = await store.list();
    if (digest != _written || files.every((f) => f.name != fileName)) {
      await store.write(fileName, bytes);
      _written = digest;
      _readOwn = true;
    }

    // A photo deleted here goes once no other file has it any more.
    final others = [
      for (final file in files)
        if (tripUidOfFile(file.name) == tripUid && file.name != fileName)
          file.name,
    ];
    if (!others.every(_mentioned.containsKey)) return;
    for (final uid in deleted) {
      if (!isSafeUid(uid) || !present.contains(uid)) continue;
      if (others.any((name) => _mentioned[name]!.contains(uid))) continue;
      await store.delete(uid, folder: kFolderPhotos);
      await store.delete(previewName(uid), folder: kFolderPhotos);
    }
  }
}

/// [bundle] with the files of its attachments from [store], but for those in
/// [except], and whether all of them were found.
Future<(TripBundle, bool)> addFiles(
  FolderStore store,
  TripBundle bundle, {
  Set<String> except = const {},
}) async {
  final wanted = attachmentUids(bundle).difference(except);
  if (wanted.isEmpty) return (bundle, true);
  final files = <String, AttachmentFile>{};
  for (final uid in wanted) {
    final bytes = await store.read(uid, folder: kFolderPhotos);
    if (bytes == null || bytes.isEmpty) continue;
    final Uint8List? thumbnail = await store.read(
      previewName(uid),
      folder: kFolderPhotos,
    );
    files[uid] = (bytes: bytes, thumbnail: thumbnail);
  }
  return (withFiles(bundle, files), files.length == wanted.length);
}

/// A trip somebody has put into a folder.
typedef FolderTrip = ({String uid, String title, TripBundle bundle});

/// The trips in [store], each from the file written last.
Future<List<FolderTrip>> tripsInFolder(FolderStore store) async {
  final files = await store.list()
    ..sort((a, b) => b.modified.compareTo(a.modified));
  final trips = <String, FolderTrip>{};
  for (final file in files) {
    final uid = tripUidOfFile(file.name);
    if (uid == null || trips.containsKey(uid)) continue;
    final bytes = await store.read(file.name);
    if (bytes == null) continue;
    try {
      final bundle = TripBundle.decode(bytes);
      if (bundle.history?['uid'] != uid) continue;
      trips[uid] = (uid: uid, title: bundle.trip.title, bundle: bundle);
    } catch (_) {
      // Not there in full yet, or not a trip. Another device's file may do.
    }
  }
  return trips.values.toList()..sort((a, b) => a.title.compareTo(b.title));
}
