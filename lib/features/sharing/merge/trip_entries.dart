/// What a trip looks like to the merge core: every row of a [TripBundle] as a
/// [MergeEntry], and the rules between them.
///
/// The entry's fields are a file format, since their stamps travel by field
/// name. Rename or regroup one only with a new [TripHistory.formatVersion].
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../trip_bundle.dart';
import 'trip_history.dart';
import 'trip_merge.dart';

/// The kinds of rows that need an id across devices. [name] is stored with the
/// row's id, and [type] names the kind in a [MergeDoc]; neither may change.
enum TripRowKind {
  group,
  decision,
  option,
  item,
  track,
  attachment,
  cost,
  checklist,
  checklistItem;

  String get type => name;

  String key(int rowId) => '$name:$rowId';
}

/// The id of the one entry that is the trip itself.
const String kTripEntryId = 'trip';

const Set<String> _silent = {'order'};

final MergeSchema tripMergeSchema = {
  'trip': MergeType(detach: (f, isLive) => _drop(f, 'cover', 'photo', isLive)),
  // Named by a hash of the name, so adding the same person twice is one entry.
  'participant': const MergeType(),
  TripRowKind.group.type: const MergeType(),
  TripRowKind.decision.type: MergeType(
    silentFields: _silent,
    detach: (f, isLive) {
      final chosen = f['chosen'];
      final placed = _drop(f, 'place', 'group', isLive);
      return chosen is! String || isLive(chosen)
          ? placed
          : {...placed, 'chosen': null};
    },
  ),
  TripRowKind.option.type: MergeType(
    silentFields: _silent,
    ownersOf: (f) => _strings([f['decision']]),
  ),
  TripRowKind.item.type: MergeType(
    silentFields: _silent,
    ownersOf: (f) => _strings([_part(f, 'place', 'option')]),
    detach: (f, isLive) => _drop(f, 'place', 'group', isLive),
  ),
  TripRowKind.track.type: MergeType(
    silentFields: _silent,
    ownersOf: (f) => _strings([f['item']]),
  ),
  TripRowKind.attachment.type: MergeType(
    silentFields: _silent,
    ownersOf: _targets,
  ),
  TripRowKind.cost.type: const MergeType(ownersOf: _targets),
  TripRowKind.checklist.type: const MergeType(silentFields: _silent),
  TripRowKind.checklistItem.type: MergeType(
    silentFields: _silent,
    ownersOf: (f) => _strings([f['checklist']]),
  ),
};

Iterable<String> _targets(Map<String, Object?> fields) =>
    _strings([_part(fields, 'on', 'item'), _part(fields, 'on', 'group')]);

Iterable<String> _strings(List<Object?> values) => values.whereType<String>();

Object? _part(Map<String, Object?> fields, String field, String part) =>
    switch (fields[field]) {
      final Map<dynamic, dynamic> value => value[part],
      _ => null,
    };

/// [fields] with the reference [part] of [field] cleared if it leads nowhere.
Map<String, Object?> _drop(
  Map<String, Object?> fields,
  String field,
  String part,
  bool Function(String id) isLive,
) {
  final id = _part(fields, field, part);
  if (id is! String || isLive(id)) return fields;
  return {
    ...fields,
    field: <String, Object?>{...(fields[field]! as Map).cast(), part: null},
  };
}

/// Every row of [bundle], which must carry uids, by its id across devices.
///
/// Left out is what stays with each person: tags, everything folded away, and
/// when a row was created. A photo's bytes are left out as well: they never
/// change, so its id stands for them.
///
/// Throws a [FormatException] if an id is missing or used twice.
Map<String, MergeEntry> tripEntries(
  TripBundle bundle, {
  required String tripUid,
}) {
  final entries = <String, MergeEntry>{};
  String add(TripRowKind kind, String? uid, Map<String, Object?> fields) {
    if (uid == null || entries.containsKey(uid)) {
      throw FormatException('A ${kind.name} without an id of its own.');
    }
    entries[uid] = MergeEntry(kind.type, fields);
    return uid;
  }

  final groups = {for (final g in bundle.groups) g.localId: g.uid};
  final options = {
    for (final s in bundle.alternativeSets)
      for (final a in s.alternatives) a.localId: a.uid,
  };
  final items = {for (final i in bundle.items) i.localId: i.uid};
  String? cover;

  void addAttachments(
    List<BundleAttachment> attachments, {
    String? item,
    String? group,
  }) {
    for (final a in attachments) {
      final uid = add(TripRowKind.attachment, a.uid, {
        'on': {'item': item, 'group': group},
        'order': a.sortOrder,
        'name': a.name,
        'file': {
          'kind': a.kind.name,
          'mimeType': a.mimeType,
          'width': a.width,
          'height': a.height,
        },
        'position': a.lat == null || a.lon == null
            ? null
            : {'lat': a.lat, 'lon': a.lon, 'source': a.positionSource?.name},
      });
      if (a.isCover) cover = uid;
    }
  }

  for (final g in bundle.groups) {
    final uid = add(TripRowKind.group, g.uid, {'label': g.label});
    addAttachments(g.attachments, group: uid);
  }

  for (final s in bundle.alternativeSets) {
    final uid = add(TripRowKind.decision, s.uid, {
      'place': {'day': civilDay(s.date), 'group': groups[s.groupLocalId]},
      'order': s.sortOrder,
      'label': s.label,
      'chosen': s.alternatives.where((a) => a.chosen).firstOrNull?.uid,
    });
    for (final a in s.alternatives) {
      add(TripRowKind.option, a.uid, {
        'decision': uid,
        'order': a.sortOrder,
        'label': a.label,
      });
    }
  }

  for (final i in bundle.items) {
    final uid = add(TripRowKind.item, i.uid, {
      'place': {
        'day': civilDay(i.date),
        'group': groups[i.groupLocalId],
        'option': options[i.alternativeLocalId],
      },
      'order': i.sortOrder,
      'kind': i.kind.name,
      'title': i.title,
      'planned': {
        'start': i.startMinutes,
        'end': i.endMinutes,
        'endDay': i.endDayOffset,
        // With the times, since they decide together which day the leg ends on.
        if (i.fromTimeZone != null) 'zones': [i.fromTimeZone, i.toTimeZone],
      },
      'actual': {'start': i.actualStartMinutes, 'end': i.actualEndMinutes},
      'notes': i.notes,
      'color': i.colorValue,
      'chord': i.chordDisplay.name,
      'location': {'name': i.location, 'lat': i.lat, 'lon': i.lon},
      'mode': i.mode,
      'route': {
        'from': {
          'name': i.fromLocation,
          'lat': i.fromLat,
          'lon': i.fromLon,
          'id': i.fromPlaceId,
        },
        'to': {
          'name': i.toLocation,
          'lat': i.toLat,
          'lon': i.toLon,
          'id': i.toPlaceId,
        },
        'stopovers': i.stopovers,
        'runStops': i.runStops,
        'plan': i.routePlan,
      },
    });
    for (final t in i.tracks) {
      add(TripRowKind.track, t.uid, {
        'item': uid,
        'order': t.sortOrder,
        'name': t.name,
        'line': {'source': t.source.name, 'hash': lineHash(t)},
        'display': t.display.name,
      });
    }
    addAttachments(i.attachments, item: uid);
  }
  addAttachments(bundle.attachments);

  for (final c in bundle.costs) {
    add(TripRowKind.cost, c.uid, {
      'on': {'item': items[c.itemLocalId], 'group': groups[c.groupLocalId]},
      'amount': {'minor': c.amountMinor, 'currency': c.currency},
      'reason': c.reason,
      'paid': c.paid,
      'split': {
        'transfer': c.isTransfer,
        'reimbursement': c.isReimbursement,
        'payer': c.paidBy,
        'among': [...c.beneficiaries]..sort(),
        'invited': [...c.invited]..sort(),
      },
    });
  }

  for (final c in bundle.checklists) {
    final uid = add(TripRowKind.checklist, c.uid, {
      'title': c.title,
      'order': c.sortOrder,
    });
    for (final i in c.items) {
      add(TripRowKind.checklistItem, i.uid, {
        'checklist': uid,
        'order': i.sortOrder,
        'label': i.label,
        'done': i.done,
      });
    }
  }

  for (final name in bundle.participants) {
    entries[participantId(tripUid, name)] = MergeEntry('participant', {
      'name': name,
    });
  }

  final trip = bundle.trip;
  entries[kTripEntryId] = MergeEntry('trip', {
    'title': trip.title,
    'destination': trip.destination,
    'dates': {
      'start': trip.startDate == null ? null : civilDay(trip.startDate!),
      'end': trip.endDate == null ? null : civilDay(trip.endDate!),
    },
    'notes': trip.notes,
    'color': trip.colorValue,
    'cover': {'photo': cover, 'hidden': trip.coverHidden},
  });
  return entries;
}

/// The id of the participant [name] in the trip [tripUid].
String participantId(String tripUid, String name) =>
    'participant:${_hash('$tripUid $name')}';

/// The calendar day [date] is, as `2027-02-20`.
String civilDay(DateTime date) {
  String pad(int value, int width) => '$value'.padLeft(width, '0');
  return '${pad(date.year, 4)}-${pad(date.month, 2)}-${pad(date.day, 2)}';
}

/// Stands for the line itself, which is too long to be kept in a history.
String lineHash(BundleTrack track) =>
    _hash('${track.points}\n${track.elevations ?? ''}');

/// Short, but long enough that two values never share one by accident.
String _hash(String value) =>
    base64Url.encode(sha256.convert(utf8.encode(value)).bytes.sublist(0, 15));
