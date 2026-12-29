/// The history of a shared trip, as it is stored and as it travels in a `.tpt`.
library;

import 'dart:convert';
import 'dart:math';

import '../trip_bundle.dart';
import 'trip_entries.dart';
import 'trip_merge.dart';

final Random _random = Random.secure();

/// A new id that no other device will come up with.
String newUid() =>
    base64Url.encode([for (var i = 0; i < 12; i++) _random.nextInt(256)]);

/// A trip's id across devices and its [MergeDoc].
class TripHistory {
  const TripHistory({required this.uid, this.doc = const MergeDoc()});

  final String uid;
  final MergeDoc doc;

  /// Bump when an older app must not merge with what this one writes. It then
  /// imports the trip as a copy.
  static const int formatVersion = 1;

  /// Reads the history [bundle] carries. Null when it has none, or one from an
  /// app too new to be understood; a [FormatException] when it does not fit the
  /// trip beside it.
  static TripHistory? of(TripBundle bundle) {
    final json = bundle.history;
    final version = json?['version'];
    if (json == null || (version is int && version > formatVersion)) {
      return null;
    }
    final uid = json['uid'];
    if (uid is! String) throw const FormatException('No trip id.');
    return TripHistory.decode(json, entries: tripEntries(bundle, tripUid: uid));
  }

  /// Leaves out every value that is also in [entries], for a file that holds
  /// the trip itself. [TripHistory.decode] then needs the same entries.
  ///
  /// A stamp is `[device, counter]`, the device as an index into `devices`.
  Map<String, dynamic> encode({Map<String, MergeEntry> entries = const {}}) {
    final devices = doc.seen.counters.keys.toList();
    final indexOf = {for (final (i, d) in devices.indexed) d: i};
    List<List<int>> vector(VersionVector v) => [
      for (final e in v.counters.entries) [indexOf[e.key]!, e.value],
    ];

    return {
      'version': formatVersion,
      'uid': uid,
      'devices': devices,
      'seen': vector(doc.seen),
      'records': {
        for (final MapEntry(key: id, value: record) in doc.records.entries)
          id: {
            'type': record.type,
            if (record.fields.isNotEmpty)
              'fields': {
                for (final MapEntry(key: name, value: field)
                    in record.fields.entries)
                  name: [
                    indexOf[field.stamp.replica]!,
                    field.stamp.counter,
                    if (!_holds(entries[id], name, field.value)) field.value,
                  ],
              },
            'touched': vector(record.touched),
            if (record.removed.counters.isNotEmpty)
              'removed': vector(record.removed),
          },
      },
    };
  }

  static bool _holds(MergeEntry? entry, String field, Object? value) =>
      entry != null &&
      entry.fields.containsKey(field) &&
      jsonEquals(entry.fields[field], value);

  /// The inverse of [encode]. Throws a [FormatException] if [json] contradicts
  /// itself or [entries]: a merge would act on it by deleting things.
  factory TripHistory.decode(
    Map<String, dynamic> json, {
    Map<String, MergeEntry>? entries,
  }) {
    try {
      return _decode(json, entries);
    } on TypeError catch (e) {
      throw FormatException('Malformed trip history: $e');
    }
  }

  static TripHistory _decode(
    Map<String, dynamic> json,
    Map<String, MergeEntry>? entries,
  ) {
    void check(bool condition) {
      if (!condition) throw const FormatException('Inconsistent trip history.');
    }

    final devices = [for (final d in json['devices'] as List) d as String];
    check(devices.toSet().length == devices.length);

    MergeStamp stamp(List<dynamic> pair) {
      final (device, counter) = (pair[0] as int, pair[1] as int);
      check(device >= 0 && device < devices.length && counter > 0);
      return MergeStamp(counter, devices[device]);
    }

    VersionVector vector(Object? pairs) {
      var result = const VersionVector();
      for (final pair in pairs as List? ?? const []) {
        check((pair as List).length == 2);
        result = result.including(stamp(pair));
      }
      return result;
    }

    final seen = vector(json['seen']);
    final records = <String, MergeRecord>{};
    for (final MapEntry(key: id, value: raw)
        in (json['records'] as Map<String, dynamic>).entries) {
      final record = raw as Map<String, dynamic>;
      final touched = vector(record['touched']);
      final removed = vector(record['removed']);
      check(seen.containsAll(touched) && seen.containsAll(removed));

      final fields = <String, MergeField>{};
      for (final MapEntry(key: name, value: raw)
          in (record['fields'] as Map<String, dynamic>? ?? const {}).entries) {
        final field = raw as List;
        check(field.length == 2 || field.length == 3);
        final edit = stamp(field);
        check(touched.contains(edit));
        final entry = entries?[id];
        check(field.length == 3 || (entry?.fields.containsKey(name) ?? false));
        fields[name] = MergeField(
          field.length == 3 ? field[2] : entry!.fields[name],
          edit,
        );
      }
      records[id] = MergeRecord(
        type: record['type'] as String,
        fields: fields,
        touched: touched,
        removed: removed,
      );
    }

    final doc = MergeDoc.restore(
      seen: seen,
      records: records,
      schema: tripMergeSchema,
    );
    if (entries != null) {
      final live = doc.liveEntries(tripMergeSchema);
      check(
        live.length == entries.length &&
            live.entries.every((e) => entries[e.key]?.type == e.value.type),
      );
    }
    return TripHistory(uid: json['uid'] as String, doc: doc);
  }
}
