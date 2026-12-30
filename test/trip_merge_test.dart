import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/features/sharing/merge/trip_merge.dart';

/// A small stand-in for a trip: an item cannot exist without its option but can
/// without its group, and a person is nothing but an id.
final MergeSchema schema = {
  'option': const MergeType(),
  'group': const MergeType(),
  'person': const MergeType(),
  'item': MergeType(
    silentFields: const {'order'},
    ownersOf: (fields) => [?(fields['place'] as Map?)?['option'] as String?],
    detach: (fields, isLive) {
      final place = fields['place'] as Map?;
      final group = place?['group'] as String?;
      if (group == null || isLive(group)) return fields;
      return {
        ...fields,
        'place': {...place!, 'group': null},
      };
    },
  ),
};

MergeEntry item(
  String title, {
  String? option,
  String? group,
  String? notes,
  int order = 0,
}) => MergeEntry('item', {
  'title': title,
  'notes': notes,
  'order': order,
  'place': {'option': option, 'group': group},
});

/// A phone with the trip on it: what the user sees, and the last document.
class Device {
  Device(this.name);

  final String name;
  Map<String, MergeEntry> trip = {};
  MergeDoc doc = const MergeDoc();

  MergeDoc share() => doc = doc.stamp(trip, replica: name, schema: schema);

  MergeResult receive(MergeDoc file, {MergeSide? choose}) {
    final result = mergeDocs(share(), file, schema: schema);
    doc = choose == null
        ? result.doc
        : result.resolve({
            for (final c in result.conflicts) c: choose,
          }, replica: name);
    trip = doc.liveEntries(schema);
    return result;
  }

  void edit(String id, String field, Object? value) => trip[id] = MergeEntry(
    trip[id]!.type,
    {...trip[id]!.fields, field: value},
  );

  Object? read(String id, String field) => trip[id]?.fields[field];
}

/// Comparable form of a document, history included.
Object fingerprint(MergeDoc doc) => {
  'seen': _sorted(doc.seen.counters),
  for (final id in doc.records.keys.toList()..sort())
    id: [
      doc.records[id]!.live,
      _sorted(doc.records[id]!.touched.counters),
      _sorted(doc.records[id]!.removed.counters),
      {
        for (final name in doc.records[id]!.fields.keys.toList()..sort())
          name:
              '${doc.records[id]!.fields[name]!.value} '
              '${doc.records[id]!.fields[name]!.stamp}',
      },
    ],
};

Map<String, int> _sorted(Map<String, int> map) => {
  for (final key in map.keys.toList()..sort()) key: map[key]!,
};

void main() {
  late Device a, b, c;

  setUp(() {
    a = Device('a')..trip = {'x': item('Lima'), 'y': item('Cusco')};
    b = Device('b')..receive(a.share());
    c = Device('c')..receive(a.share());
  });

  group('without conflicts', () {
    test('a received trip is the one that was sent', () {
      expect(b.trip.keys, ['x', 'y']);
      expect(b.read('x', 'title'), 'Lima');
    });

    test('edits to different fields of one entry both arrive', () {
      a.edit('x', 'title', 'Lima, Miraflores');
      b.edit('x', 'notes', 'Ceviche');
      final result = a.receive(b.share());
      expect(result.conflicts, isEmpty);
      expect(a.read('x', 'title'), 'Lima, Miraflores');
      expect(a.read('x', 'notes'), 'Ceviche');
    });

    test('additions on both sides are kept', () {
      a.trip['a1'] = item('Arequipa');
      b.trip['b1'] = item('Puno');
      a.receive(b.share());
      expect(a.trip.keys, unorderedEquals(['x', 'y', 'a1', 'b1']));
    });

    test('a deletion arrives, also through a third device', () {
      b.trip.remove('x');
      c.receive(b.share());
      a.receive(c.share());
      expect(a.trip.keys, ['y']);
    });

    test('an old file does not undo newer edits or deletions', () {
      final old = b.share();
      a.edit('x', 'title', 'Callao');
      a.trip.remove('y');
      final result = a.receive(old);
      expect(result.conflicts, isEmpty);
      expect(a.read('x', 'title'), 'Callao');
      expect(a.trip.keys, ['x']);
    });

    test('an edit relayed late does not undo the one that followed it', () {
      b.edit('x', 'title', 'first');
      c.receive(b.share());
      final relayed = c.share();
      a.receive(b.share());
      a.edit('x', 'title', 'second');
      expect(a.receive(relayed).conflicts, isEmpty);
      expect(a.read('x', 'title'), 'second');
    });

    test('the same change on both sides is no conflict', () {
      a.edit('x', 'title', 'Callao');
      b.edit('x', 'title', 'Callao');
      expect(a.receive(b.share()).conflicts, isEmpty);
    });

    test('clearing a field arrives', () {
      a.edit('x', 'notes', 'Ceviche');
      b.receive(a.share());
      b.edit('x', 'notes', null);
      a.receive(b.share());
      expect(a.read('x', 'notes'), isNull);
    });

    test('a record without fields can be added, removed and added again', () {
      a.trip['p'] = const MergeEntry('person');
      b.receive(a.share());
      expect(b.trip, contains('p'));
      b.trip.remove('p');
      a.receive(b.share());
      expect(a.trip, isNot(contains('p')));
      a.trip['p'] = const MergeEntry('person');
      expect(b.receive(a.share()).restorations, isEmpty);
      expect(b.trip, contains('p'));
    });
  });

  group('conflicts', () {
    setUp(() {
      a.edit('x', 'title', 'from a');
      b.edit('x', 'title', 'from b');
    });

    test('are reported with both values and settled alike everywhere', () {
      final fileA = a.share();
      final conflict = a.receive(b.share()).conflicts.single;
      expect(conflict.recordId, 'x');
      expect(conflict.field, 'title');
      expect(conflict.local, 'from a');
      expect(conflict.remote, 'from b');
      expect(a.read('x', 'title'), conflict.valueOf(conflict.winner));

      b.receive(fileA);
      expect(fingerprint(b.doc), fingerprint(a.doc));
    });

    for (final side in MergeSide.values) {
      test('choosing the $side value travels without being asked again', () {
        a.receive(b.share(), choose: side);
        final chosen = side == MergeSide.local ? 'from a' : 'from b';
        expect(a.read('x', 'title'), chosen);
        for (final other in [b, c]) {
          expect(other.receive(a.share()).conflicts, isEmpty);
          expect(other.read('x', 'title'), chosen);
        }
      });
    }

    test('in a silent field are not reported', () {
      a.receive(b.share());
      b.receive(a.share());
      a.edit('x', 'order', 1);
      b.edit('x', 'order', 2);
      expect(a.receive(b.share()).conflicts, isEmpty);
    });
  });

  group('deleting against editing', () {
    test('keeps the edited entry whole and says so on either side', () {
      a.trip.remove('x');
      b.edit('x', 'notes', 'Ceviche');
      final fileA = a.share();
      expect(
        a.receive(b.share()).restorations.single.deletedBy,
        MergeSide.local,
      );
      expect(a.read('x', 'title'), 'Lima');
      expect(a.read('x', 'notes'), 'Ceviche');
      expect(b.receive(fileA).restorations.single.deletedBy, MergeSide.remote);
      expect(fingerprint(b.doc), fingerprint(a.doc));
    });

    test('a kept entry can be deleted again', () {
      a.trip.remove('x');
      b.edit('x', 'notes', 'Ceviche');
      a.receive(b.share());
      a.trip.remove('x');
      b.receive(a.share());
      expect(b.trip.keys, ['y']);
    });

    test('a deleted record keeps none of its values', () {
      a.trip.remove('x');
      expect(a.share().records['x']!.fields, isEmpty);
    });

    test('brings back the option an edited entry stands in', () {
      a.trip['o'] = const MergeEntry('option', {'label': 'By train'});
      a.trip['i'] = item('Train', option: 'o');
      a.trip['j'] = item('Taxi', option: 'o');
      b.receive(a.share());
      a.trip.removeWhere((id, _) => {'o', 'i', 'j'}.contains(id));
      b.edit('i', 'notes', 'Seat 12');
      a.receive(b.share());
      expect(a.trip.keys, unorderedEquals(['x', 'y', 'o', 'i']));
      expect(a.read('o', 'label'), 'By train');

      // Kept only for its entry until now, but the user sees it as their own.
      a.trip.remove('i');
      b.receive(a.share());
      expect(b.trip, contains('o'));
    });

    test('an entry moved into a deleted group leaves it', () {
      a.trip['g'] = const MergeEntry('group', {'label': 'Transfer'});
      b.receive(a.share());
      a.trip.remove('g');
      b.edit('x', 'place', {'option': null, 'group': 'g'});
      a.receive(b.share());
      expect(a.trip, isNot(contains('g')));
      expect(a.read('x', 'place'), {'option': null, 'group': null});
    });
  });

  test('staying in an option that was deleted there brings it back', () {
    final a = Device('a'), b = Device('b');
    a.trip = {
      'o1': const MergeEntry('option', {'label': 'Museum'}),
      'o2': const MergeEntry('option', {'label': 'Beach'}),
      'i': item('Lunch', option: 'o1'),
    };
    b.receive(a.share());
    a.edit('i', 'place', {'option': 'o1', 'group': 'g'});
    a.trip['g'] = const MergeEntry('group', {'label': null});
    b.edit('i', 'place', {'option': 'o2', 'group': null});
    b.trip.remove('o1');
    for (final (device, file, side) in [
      (a, b.share(), MergeSide.local),
      (b, a.share(), MergeSide.remote),
    ]) {
      expect(device.receive(file, choose: side).conflicts, hasLength(1));
      expect((device.read('i', 'place')! as Map)['option'], 'o1');
      expect(device.read('o1', 'label'), 'Museum');
    }
  });

  group('a newer app version', () {
    test('keeps its fields and records through an older one', () {
      final newer = {...schema, 'poll': const MergeType()};
      final sent = a.doc.stamp(
        {
          ...a.trip,
          'x': MergeEntry('item', {...a.trip['x']!.fields, 'rating': 5}),
          'q': const MergeEntry('poll', {'question': 'Where to?'}),
        },
        replica: 'a',
        schema: newer,
      );
      b.receive(sent);
      expect(b.trip, isNot(contains('q')));
      // The database an older version writes to has no place for the field.
      b.trip['x'] = item('Callao');
      final back = mergeDocs(sent, b.share(), schema: newer).doc;
      final entries = back.liveEntries(newer);
      expect(entries['q']!.fields['question'], 'Where to?');
      expect(entries['x']!.fields['rating'], 5);
      expect(entries['x']!.fields['title'], 'Callao');
    });
  });

  test('stamping an unchanged trip returns the same document', () {
    final doc = a.share();
    expect(identical(a.share(), doc), isTrue);
    b.receive(doc);
    expect(identical(b.share(), b.doc), isTrue);
  });

  test('equality looks into lists and maps', () {
    expect(
      jsonEquals(
        {
          'a': [1, null],
          'b': 2,
        },
        {
          'b': 2.0,
          'a': [1, null],
        },
      ),
      isTrue,
    );
    expect(jsonEquals({'a': null}, {'b': null}), isFalse);
    expect(jsonEquals([1], [1, 2]), isFalse);
  });

  group('random histories', () {
    const runs = 1000;

    test('end in the same trip everywhere', () {
      for (var seed = 0; seed < runs; seed++) {
        final random = Random(seed);
        final devices = [
          for (var i = 0; i < 2 + random.nextInt(3); i++) Device('d$i'),
        ];
        final files = <MergeDoc>[];
        for (var step = 0; step < 40; step++) {
          final device = devices[random.nextInt(devices.length)];
          switch (random.nextInt(4)) {
            case 0:
              files.add(device.share());
            case 1 when files.isNotEmpty:
              // Any file ever sent, so also stale and own ones.
              final file = files[random.nextInt(files.length)];
              final ours = device.share();
              final merged = mergeDocs(ours, file, schema: schema).doc;
              expect(
                fingerprint(mergeDocs(file, ours, schema: schema).doc),
                fingerprint(merged),
                reason: 'order of the sides, seed $seed',
              );
              expect(
                fingerprint(mergeDocs(merged, file, schema: schema).doc),
                fingerprint(merged),
                reason: 'merging twice, seed $seed',
              );
              final choices = [null, ...MergeSide.values];
              device.receive(file, choose: choices[random.nextInt(3)]);
              _expectSound(device.trip, seed);
            default:
              _editRandomly(device, random, '$seed-$step');
          }
        }

        for (var round = 0; round < devices.length + 1; round++) {
          for (final to in [...devices]..shuffle(random)) {
            for (final from in [...devices]..shuffle(random)) {
              if (from != to) to.receive(from.share());
            }
          }
        }
        for (final device in devices) {
          _expectSound(device.trip, seed);
          expect(
            fingerprint(device.share()),
            fingerprint(devices.first.share()),
            reason: 'seed $seed',
          );
        }
      }
    });

    test('report no conflict while devices take turns', () {
      for (var seed = 0; seed < runs; seed++) {
        final random = Random(seed);
        final devices = [Device('d0'), Device('d1'), Device('d2')];
        var holder = devices.first;
        for (var turn = 0; turn < 10; turn++) {
          for (var i = 0; i < 4; i++) {
            _editRandomly(holder, random, '$seed-$turn-$i');
          }
          final before = {...holder.trip};
          final next = devices[random.nextInt(3)];
          final result = next.receive(holder.share());
          expect(result.conflicts, isEmpty, reason: 'seed $seed');
          expect(result.restorations, isEmpty, reason: 'seed $seed');
          _expectSameTrip(next.trip, before, seed);
          holder = next;
        }
      }
    });
  });
}

void _expectSameTrip(
  Map<String, MergeEntry> actual,
  Map<String, MergeEntry> expected,
  int seed,
) {
  expect(actual.keys.toSet(), expected.keys.toSet(), reason: 'seed $seed');
  for (final id in expected.keys) {
    expect(
      jsonEquals(actual[id]!.fields, expected[id]!.fields),
      isTrue,
      reason: '$id, seed $seed',
    );
  }
}

/// Every entry is complete and points only at things that exist.
void _expectSound(Map<String, MergeEntry> trip, int seed) {
  for (final MapEntry(key: id, value: entry) in trip.entries) {
    if (entry.type == 'option' || entry.type == 'group') {
      expect(entry.fields, contains('label'), reason: '$id, seed $seed');
    }
    if (entry.type != 'item') continue;
    expect(entry.fields.keys.toSet(), {
      'title',
      'notes',
      'order',
      'place',
    }, reason: '$id, seed $seed');
    for (final target in (entry.fields['place']! as Map).values.nonNulls) {
      expect(trip, contains(target), reason: '$id, seed $seed');
    }
  }
}

/// One thing a user might do. [tag] makes new ids and values unique.
void _editRandomly(Device device, Random random, String tag) {
  String? pick(String type) {
    final ids = [
      for (final e in device.trip.entries)
        if (e.value.type == type) e.key,
    ];
    return ids.isEmpty ? null : ids[random.nextInt(ids.length)];
  }

  Map<String, Object?> somewhere() => {
    'option': random.nextBool() ? pick('option') : null,
    'group': random.nextBool() ? pick('group') : null,
  };

  final target = pick('item');
  switch (random.nextInt(9)) {
    case 0:
      device.trip['option-$tag'] = MergeEntry('option', {'label': tag});
    case 1:
      device.trip['group-$tag'] = MergeEntry('group', {'label': tag});
    case 2:
      // A name two devices may well add independently.
      final person = 'person-${random.nextInt(3)}';
      if (device.trip.remove(person) == null) {
        device.trip[person] = const MergeEntry('person');
      }
    case 3:
      final option = pick('option');
      if (option == null) return;
      device.trip.removeWhere(
        (id, e) =>
            id == option || (e.fields['place'] as Map?)?['option'] == option,
      );
    case 4:
      final group = pick('group');
      if (group == null) return;
      device.trip.remove(group);
      for (final MapEntry(key: id, value: entry) in [...device.trip.entries]) {
        final place = entry.fields['place'] as Map?;
        if (place?['group'] == group) {
          device.edit(id, 'place', {...place!, 'group': null});
        }
      }
    case 5 when target != null:
      device.trip.remove(target);
    case 6 when target != null:
      device.edit(target, 'title', 'title-$tag');
    case 7 when target != null:
      device.edit(target, 'place', somewhere());
    default:
      device.trip['item-$tag'] = MergeEntry('item', {
        'title': tag,
        'notes': null,
        'order': random.nextInt(5),
        'place': somewhere(),
      });
  }
}
