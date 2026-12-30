/// Merges copies of one trip that were edited on different devices.
///
/// Pure (no database or I/O) and ignorant of trips: a copy is a set of records
/// with named fields, and what a record means comes in through [MergeSchema].
/// `docs/design/merging.md` has the reasons.
///
/// The cycle on a device is: [MergeDoc.stamp] the trip as it is now against the
/// last document, [mergeDocs] with a received one, optionally
/// [MergeResult.resolve], write [MergeDoc.liveEntries] back.
library;

/// Marks one round of edits on one device: a Lamport clock with the device's id
/// as tie-breaker.
///
/// A new stamp counts past everything its device has seen, so an edit made in
/// knowledge of another always compares greater.
class MergeStamp implements Comparable<MergeStamp> {
  const MergeStamp(this.counter, this.replica);

  final int counter;

  /// The device's id. It must never be used by two diverging copies, or two
  /// different edits share a stamp and one is lost unnoticed.
  final String replica;

  @override
  int compareTo(MergeStamp other) {
    final byCounter = counter.compareTo(other.counter);
    return byCounter != 0 ? byCounter : replica.compareTo(other.replica);
  }

  @override
  bool operator ==(Object other) =>
      other is MergeStamp &&
      other.counter == counter &&
      other.replica == replica;

  @override
  int get hashCode => Object.hash(counter, replica);

  @override
  String toString() => '$counter@$replica';
}

/// A set of stamps, as the highest counter per device.
///
/// Holding a device's stamp implies holding its earlier ones, since a device
/// always passes on its whole document.
class VersionVector {
  const VersionVector([this.counters = const {}]);

  final Map<String, int> counters;

  int get maxCounter =>
      counters.values.fold(0, (max, counter) => counter > max ? counter : max);

  bool contains(MergeStamp stamp) =>
      stamp.counter <= (counters[stamp.replica] ?? 0);

  bool containsAll(VersionVector other) =>
      other.counters.entries.every((e) => e.value <= (counters[e.key] ?? 0));

  VersionVector join(VersionVector other) {
    if (containsAll(other)) return this;
    final joined = {...counters};
    for (final MapEntry(key: replica, value: counter)
        in other.counters.entries) {
      if (counter > (joined[replica] ?? 0)) joined[replica] = counter;
    }
    return VersionVector(joined);
  }

  VersionVector including(MergeStamp stamp) =>
      join(VersionVector({stamp.replica: stamp.counter}));

  @override
  bool operator ==(Object other) =>
      other is VersionVector && containsAll(other) && other.containsAll(this);

  @override
  int get hashCode => Object.hashAllUnordered([
    for (final e in counters.entries)
      if (e.value > 0) Object.hash(e.key, e.value),
  ]);

  @override
  String toString() => counters.toString();
}

/// What the merge has to know about one type of record.
class MergeType {
  const MergeType({
    this.silentFields = const {},
    this.ownersOf = _noOwners,
    this.detach = _keepFields,
  });

  /// Fields whose conflicts are settled without being reported.
  final Set<String> silentFields;

  /// The ids of the records this one cannot exist without. A record that
  /// survives a merge brings them back if they were deleted.
  final Iterable<String> Function(Map<String, Object?> fields) ownersOf;

  /// Returns the fields with every reference dropped that the record can do
  /// without and that [isLive] says is gone.
  final Map<String, Object?> Function(
    Map<String, Object?> fields,
    bool Function(String id) isLive,
  )
  detach;

  static Iterable<String> _noOwners(Map<String, Object?> fields) => const [];

  static Map<String, Object?> _keepFields(
    Map<String, Object?> fields,
    bool Function(String id) isLive,
  ) => fields;
}

/// The record types this app version knows, by name. Records of other types
/// come from a newer version; they are carried along untouched.
typedef MergeSchema = Map<String, MergeType>;

/// A record as the app sees it, without its history.
///
/// Values are what JSON can hold. Things that only make sense together belong
/// in one field, since fields are merged independently of each other.
class MergeEntry {
  const MergeEntry(this.type, [this.fields = const {}]);

  final String type;
  final Map<String, Object?> fields;

  @override
  String toString() => '$type$fields';
}

/// A field's value and the edit it comes from.
class MergeField {
  const MergeField(this.value, this.stamp);

  final Object? value;
  final MergeStamp stamp;
}

/// A record with its history. A deleted one keeps no values, only the fact.
class MergeRecord {
  const MergeRecord({
    required this.type,
    this.fields = const {},
    this.touched = const VersionVector(),
    this.removed = const VersionVector(),
    this.live = true,
  });

  final String type;
  final Map<String, MergeField> fields;

  /// Every edit ever made to this record.
  final VersionVector touched;

  /// The edits that were known where the record was deleted.
  final VersionVector removed;

  /// Whether the record exists: it was edited without knowledge of its
  /// deletion, or a live record needs it.
  final bool live;

  bool get _editedPastRemoval => !removed.containsAll(touched);

  Map<String, Object?> get values => {
    for (final e in fields.entries) e.key: e.value.value,
  };

  MergeRecord _with({
    Map<String, MergeField>? fields,
    VersionVector? touched,
    VersionVector? removed,
    bool? live,
  }) => MergeRecord(
    type: type,
    fields: fields ?? this.fields,
    touched: touched ?? this.touched,
    removed: removed ?? this.removed,
    live: live ?? this.live,
  );

  MergeRecord _join(MergeRecord other) {
    final joined = {...fields};
    for (final MapEntry(key: name, value: theirs) in other.fields.entries) {
      final ours = joined[name];
      if (ours == null || theirs.stamp.compareTo(ours.stamp) > 0) {
        joined[name] = theirs;
      }
    }
    return _with(
      fields: joined,
      touched: touched.join(other.touched),
      removed: removed.join(other.removed),
    );
  }
}

/// One device's copy of a trip together with the history a merge needs.
class MergeDoc {
  const MergeDoc({this.seen = const VersionVector(), this.records = const {}});

  /// Puts a document back together from its stored parts, working out anew
  /// which of the [records] exist.
  factory MergeDoc.restore({
    required VersionVector seen,
    required Map<String, MergeRecord> records,
    required MergeSchema schema,
  }) => MergeDoc(seen: seen, records: _settle(records, schema));

  /// Every edit this copy takes into account.
  final VersionVector seen;

  /// By an id that is the same on every device.
  final Map<String, MergeRecord> records;

  /// Brings the document up to date with [entries], the trip as it is now, by
  /// attributing every difference to [replica]. Returns this document when
  /// there is none.
  ///
  /// A field this document has and an entry lacks was written by a newer app
  /// version and is kept; a cleared field has to be passed as null.
  MergeDoc stamp(
    Map<String, MergeEntry> entries, {
    required String replica,
    required MergeSchema schema,
  }) {
    final stamp = _nextStamp(replica);
    final updated = {...records};
    var edited = false;
    var deleted = false;

    for (final MapEntry(key: id, value: entry) in entries.entries) {
      final known = records[id];
      final changed = {
        for (final MapEntry(key: name, :value) in entry.fields.entries)
          if (known == null ||
              !known.fields.containsKey(name) ||
              !jsonEquals(known.fields[name]!.value, value))
            name: MergeField(value, stamp),
      };
      if (known != null && known._editedPastRemoval && changed.isEmpty) {
        continue;
      }
      final record = known ?? MergeRecord(type: entry.type);
      updated[id] = record._with(
        fields: {...record.fields, ...changed},
        touched: record.touched.including(stamp),
      );
      edited = true;
    }

    for (final MapEntry(key: id, value: record) in records.entries) {
      if (!record.live ||
          entries.containsKey(id) ||
          !schema.containsKey(record.type)) {
        continue;
      }
      updated[id] = record._with(removed: record.removed.join(record.touched));
      deleted = true;
    }

    if (!edited && !deleted) return this;
    return MergeDoc(
      seen: edited ? seen.including(stamp) : seen,
      records: _settle(updated, schema),
    );
  }

  /// This document without any knowledge of the records in [ids]. Unlike
  /// records missing from what is stamped, they do not count as deleted.
  MergeDoc forget(Set<String> ids) => MergeDoc(
    seen: seen,
    records: {
      for (final e in records.entries)
        if (!ids.contains(e.key)) e.key: e.value,
    },
  );

  /// The trip this document describes, in the form [stamp] takes it.
  Map<String, MergeEntry> liveEntries(MergeSchema schema) {
    bool isLive(String id) => records[id]?.live ?? false;
    return {
      for (final MapEntry(key: id, value: record) in records.entries)
        if (record.live && schema.containsKey(record.type))
          id: MergeEntry(
            record.type,
            schema[record.type]!.detach(record.values, isLive),
          ),
    };
  }

  MergeStamp _nextStamp(String replica) =>
      MergeStamp(seen.maxCounter + 1, replica);
}

enum MergeSide { local, remote }

/// A field both sides changed without knowing of each other's change.
class MergeConflict {
  const MergeConflict({
    required this.recordId,
    required this.type,
    required this.field,
    required this.local,
    required this.remote,
    required this.winner,
  });

  final String recordId;
  final String type;
  final String field;
  final Object? local;
  final Object? remote;

  /// The side the merged document holds. Every device picks the same edit, but
  /// not for a reason a person would recognize.
  final MergeSide winner;

  Object? valueOf(MergeSide side) => switch (side) {
    MergeSide.local => local,
    MergeSide.remote => remote,
  };

  @override
  String toString() => '$type $recordId.$field: $local | $remote';
}

/// A record one side deleted and that exists nevertheless, because the other
/// side had edited it, or something in it, without knowing.
class MergeRestoration {
  const MergeRestoration({
    required this.recordId,
    required this.type,
    required this.deletedBy,
  });

  final String recordId;
  final String type;
  final MergeSide deletedBy;
}

class MergeResult {
  const MergeResult._({
    required this.doc,
    required this.conflicts,
    required this.restorations,
    required this._joined,
    required this._schema,
  });

  final MergeDoc doc;
  final List<MergeConflict> conflicts;
  final List<MergeRestoration> restorations;

  /// [doc]'s records with the values of those that do not exist.
  final Map<String, MergeRecord> _joined;
  final MergeSchema _schema;

  /// [doc] with [choices] settled by hand, where the merge had picked the other
  /// side.
  ///
  /// A choice can need a record that [doc] no longer has, such as the option an
  /// entry stays in, so this starts from before the deleted ones were emptied.
  MergeDoc resolve(
    Map<MergeConflict, MergeSide> choices, {
    required String replica,
  }) {
    final stamp = doc._nextStamp(replica);
    final updated = {..._joined};
    var edited = false;
    for (final MapEntry(key: conflict, value: side) in choices.entries) {
      final record = updated[conflict.recordId]!;
      final value = conflict.valueOf(side);
      if (jsonEquals(record.fields[conflict.field]!.value, value)) continue;
      updated[conflict.recordId] = record._with(
        fields: {...record.fields, conflict.field: MergeField(value, stamp)},
        touched: record.touched.including(stamp),
      );
      edited = true;
    }
    if (!edited) return doc;
    return MergeDoc(
      seen: doc.seen.including(stamp),
      records: _settle(updated, _schema),
    );
  }
}

/// Merges two copies of the same trip. Both must have been stamped, or edits
/// made since are taken for the other side's older state.
///
/// Swapping the sides yields the same document.
MergeResult mergeDocs(
  MergeDoc local,
  MergeDoc remote, {
  required MergeSchema schema,
}) {
  final joined = {...local.records};
  for (final MapEntry(key: id, value: theirs) in remote.records.entries) {
    final ours = joined[id];
    joined[id] = ours == null ? theirs : ours._join(theirs);
  }
  final records = _settle(joined, schema);

  final conflicts = <MergeConflict>[];
  final restorations = <MergeRestoration>[];
  for (final MapEntry(key: id, value: record) in records.entries) {
    final ours = local.records[id];
    final theirs = remote.records[id];
    if (!record.live || ours == null || theirs == null) continue;

    if (ours.live != theirs.live) {
      final (deleted, kept) = ours.live ? (theirs, ours) : (ours, theirs);
      // Otherwise it was brought back in full knowledge of the deletion.
      if (!kept.removed.containsAll(deleted.removed)) {
        restorations.add(
          MergeRestoration(
            recordId: id,
            type: record.type,
            deletedBy: ours.live ? MergeSide.remote : MergeSide.local,
          ),
        );
      }
      continue;
    }

    final silent = schema[record.type]?.silentFields ?? const {};
    for (final MapEntry(key: name, value: our) in ours.fields.entries) {
      final their = theirs.fields[name];
      if (their == null ||
          silent.contains(name) ||
          remote.seen.contains(our.stamp) ||
          local.seen.contains(their.stamp) ||
          jsonEquals(our.value, their.value)) {
        continue;
      }
      conflicts.add(
        MergeConflict(
          recordId: id,
          type: record.type,
          field: name,
          local: our.value,
          remote: their.value,
          winner: our.stamp.compareTo(their.stamp) > 0
              ? MergeSide.local
              : MergeSide.remote,
        ),
      );
    }
  }

  return MergeResult._(
    doc: MergeDoc(seen: local.seen.join(remote.seen), records: records),
    conflicts: conflicts,
    restorations: restorations,
    joined: joined,
    schema: schema,
  );
}

/// Decides which records exist and drops the values of those that do not.
Map<String, MergeRecord> _settle(
  Map<String, MergeRecord> records,
  MergeSchema schema,
) {
  final live = <String>{};
  final pending = [
    for (final e in records.entries)
      if (e.value._editedPastRemoval) e.key,
  ];
  while (pending.isNotEmpty) {
    final id = pending.removeLast();
    final record = records[id];
    if (record == null || !live.add(id)) continue;
    pending.addAll(schema[record.type]?.ownersOf(record.values) ?? const []);
  }
  return {
    for (final MapEntry(key: id, value: record) in records.entries)
      id: live.contains(id)
          ? (record.live ? record : record._with(live: true))
          : record._with(live: false, fields: const {}),
  };
}

/// Whether two JSON values are equal, lists and maps by content.
bool jsonEquals(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && jsonEquals(a[k], b[k]));
  }
  return a == b;
}
