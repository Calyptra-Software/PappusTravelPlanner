import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/settings/locale_provider.dart';
import '../folder/folder_files.dart';
import '../folder/folder_store.dart';
import '../folder/folder_sync.dart';

enum SharedFolderProblem { unavailable, tooNew, failed }

/// How the exchange of one trip through a shared folder is going.
class SharedFolderStatus {
  const SharedFolderStatus({
    required this.location,
    this.checked,
    this.problem,
    this.pending = const [],
  });

  /// What [openFolder] takes. [folderLabel] makes it readable.
  final String location;

  /// When the folder was last read, or null if it was not since the start.
  final DateTime? checked;
  final SharedFolderProblem? problem;

  /// The files with changes the user has to look at.
  final List<PendingChanges> pending;
}

/// Opens the folder at a location. Replaced in tests.
final folderOpenerProvider = Provider<FolderStore Function(String location)>(
  (ref) => openFolder,
);

/// The trips here that are kept in a shared folder, by trip.
final sharedFoldersProvider =
    NotifierProvider<SharedFolders, Map<int, SharedFolderStatus>>(
      SharedFolders.new,
    );

/// Keeps every connected trip and its folder up to date with each other.
///
/// The connections belong to the device rather than to the database: a copy of
/// the database on another device must not write the same file.
class SharedFolders extends Notifier<Map<int, SharedFolderStatus>> {
  static const _key = 'shared_folders';

  /// How long the trip has to be left alone before it is written.
  static const Duration writeDelay = Duration(seconds: 3);

  /// By the id of the trip across devices.
  final Map<String, FolderSync> _syncs = {};
  Map<String, ({String folder, String file})> _links = {};
  StreamSubscription<void>? _writes;
  Timer? _pause;

  /// One thing after another, since all of them read and write the same files.
  Future<void> _queue = Future.value();

  @override
  Map<int, SharedFolderStatus> build() {
    _syncs.clear();
    _links = {};
    if (!sharedFoldersSupported) return const {};
    // Another database starts over.
    ref.watch(repositoryProvider);
    ref.onDispose(() {
      _pause?.cancel();
      unawaited(_writes?.cancel());
      _writes = null;
    });
    final stored = ref.read(sharedPreferencesProvider).getString(_key);
    if (stored != null) {
      _links = {
        for (final MapEntry(:key, :value)
            in (jsonDecode(stored) as Map<String, dynamic>).entries)
          key: (
            folder: (value as Map)['folder'] as String,
            file: value['file'] as String,
          ),
      };
    }
    if (_links.isNotEmpty) _listen();
    return const {};
  }

  bool get isActive => _links.isNotEmpty;

  /// Reads what the others wrote, and writes what changed here.
  Future<void> refresh() => _run((sync) async {
    await sync.check();
    await sync.write();
  });

  /// Writes what changed here.
  Future<void> write() {
    _pause?.cancel();
    return _run((sync) => sync.write());
  }

  /// Keeps the trip [tripId] in the folder at [location] from now on.
  Future<void> connect(int tripId, String location, String title) async {
    final uid = await ref.read(repositoryProvider).uidOfTrip(tripId);
    if (uid == null) return;
    if (_links[uid]?.folder != location) {
      _links[uid] = (folder: location, file: newTripFileName(title, uid));
    }
    // The trip may have been deleted and imported again since, so nothing read
    // before counts as known.
    _syncs.remove(uid);
    await _store();
    _listen();
    await refresh();
  }

  /// Leaves the files in the folder: the others may not have read them yet.
  Future<void> disconnect(int tripId) async {
    final uid = await ref.read(repositoryProvider).uidOfTrip(tripId);
    final location = _links.remove(uid)?.folder;
    _syncs.remove(uid);
    await _store();
    state = {...state}..remove(tripId);
    if (location != null) await releaseUnused(location);
  }

  /// Gives up the access to the folder at [location] unless a trip is in it.
  Future<void> releaseUnused(String location) async {
    if (_links.values.any((link) => link.folder == location)) return;
    try {
      await releaseFolder(location);
    } catch (_) {
      // Access that is kept does no harm.
    }
  }

  /// To be called when [changes] were merged into [tripId].
  Future<void> settled(int tripId, PendingChanges changes) async {
    for (final sync in _syncs.values) {
      if (sync.pending.contains(changes)) sync.settled(changes);
    }
    await refresh();
  }

  /// To be called when a merge into [tripId] was undone.
  Future<void> reconsider(int tripId) async {
    if (!isActive) return;
    for (final sync in _syncs.values) {
      sync.reconsider();
    }
    await refresh();
  }

  Future<void> _store() => ref
      .read(sharedPreferencesProvider)
      .setString(
        _key,
        jsonEncode({
          for (final MapEntry(:key, :value) in _links.entries)
            key: {'folder': value.folder, 'file': value.file},
        }),
      );

  void _listen() {
    _writes ??= ref.read(repositoryProvider).tripWrites.listen((_) {
      _pause?.cancel();
      _pause = Timer(writeDelay, write);
    });
  }

  Future<void> _run(Future<void> Function(FolderSync sync) action) {
    final repository = isActive ? ref.read(repositoryProvider) : null;
    if (repository == null) return Future.value();
    return _queue = _queue.then((_) async {
      for (final MapEntry(key: uid, value: link) in {..._links}.entries) {
        if (!ref.mounted) return;
        int? tripId;
        FolderSync? sync;
        SharedFolderProblem? problem;
        try {
          // Not in this database, or deleted.
          tripId = await repository.tripIdOf(uid);
          if (tripId == null) continue;
          sync = _syncs[uid] ??= FolderSync(
            repository: repository,
            store: ref.read(folderOpenerProvider)(link.folder),
            tripUid: uid,
            fileName: link.file,
          );
          await action(sync);
          if (sync.tooNew) problem = SharedFolderProblem.tooNew;
        } on FolderUnavailableException {
          problem = SharedFolderProblem.unavailable;
        } catch (_) {
          problem = SharedFolderProblem.failed;
        }
        // Disconnected, or another database opened, in the meantime.
        if (!ref.mounted || tripId == null || _links[uid] != link) continue;
        if (ref.read(repositoryProvider) != repository) return;
        state = {
          ...state,
          tripId: SharedFolderStatus(
            location: link.folder,
            checked: problem == null ? DateTime.now() : state[tripId]?.checked,
            problem: problem,
            pending: sync?.pending ?? const [],
          ),
        };
      }
    });
  }
}
