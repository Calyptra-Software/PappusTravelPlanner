import 'trip_entries.dart';
import 'trip_merge.dart';

/// [entries], a merged trip, as a plan the app can hold.
///
/// Edits that were each fine on their own device can combine into something no
/// device would have written: a decision with one option, a run split between
/// two places, two entries in one slot. This settles them the way `GroupDao`
/// and `AlternativeDao` do after a deletion.
///
/// It reads nothing but [entries], and breaks ties by id, so every device
/// arrives at the same plan. A plan that is in order is returned unchanged.
Map<String, MergeEntry> tidyTrip(Map<String, MergeEntry> entries) =>
    (_Plan(entries)
          ..settleDecisions()
          ..settleRuns()
          ..number())
        .entries;

typedef _Fields = Map<String, Object?>;

class _Plan {
  _Plan(Map<String, MergeEntry> entries)
    : entries = {
        for (final id in entries.keys.toList()..sort()) id: entries[id]!,
      };

  /// Sorted by id, so that nothing below depends on where a record came from.
  final Map<String, MergeEntry> entries;

  /// Where the entries of a decision that was dissolved stand on their day:
  /// after everything before the decision, in the order they had.
  final Map<String, (String decision, int index)> _promoted = {};

  _Fields _of(String id) => entries[id]!.fields;

  List<String> _ids(TripRowKind kind) => [
    for (final MapEntry(key: id, value: entry) in entries.entries)
      if (entry.type == kind.type) id,
  ];

  void _set(String id, String field, Object? value) =>
      entries[id] = MergeEntry(entries[id]!.type, {..._of(id), field: value});

  _Fields _place(String id) => (_of(id)['place']! as Map).cast();

  void _setPlace(String id, _Fields change) =>
      _set(id, 'place', {..._place(id), ...change});

  int _order(String id) => _of(id)['order']! as int;

  int _start(String id) => switch (_of(id)['planned']) {
    {'start': final int start} => start,
    _ => 24 * 60,
  };

  /// By slot, then as the app does within one slot, by start time.
  int _bySlot(String a, String b) {
    final byOrder = _order(a).compareTo(_order(b));
    if (byOrder != 0) return byOrder;
    // An entry promoted out of a decision stands where the decision stood.
    final (slotA, indexA) = _promoted[a] ?? (a, 0);
    final (slotB, indexB) = _promoted[b] ?? (b, 0);
    if (slotA == slotB) return indexA.compareTo(indexB);
    final byStart = (slotA == a ? _start(a) : 24 * 60).compareTo(
      slotB == b ? _start(b) : 24 * 60,
    );
    return byStart != 0 ? byStart : slotA.compareTo(slotB);
  }

  List<String> _itemsIn(String option) => [
    for (final id in _ids(TripRowKind.item))
      if (_place(id)['option'] == option) id,
  ]..sort(_bySlot);

  /// Leaves every decision with two options or more, one of them chosen, and
  /// every option's entries on their decision's day.
  void settleDecisions() {
    final options = <String, List<String>>{};
    for (final id in _ids(TripRowKind.option)) {
      options.putIfAbsent(_of(id)['decision']! as String, () => []).add(id);
    }
    for (final decision in _ids(TripRowKind.decision)) {
      final own = (options[decision] ?? [])..sort(_bySlot);
      final place = _place(decision);
      if (own.length < 2) {
        for (final option in own) {
          for (final (index, item) in _itemsIn(option).indexed) {
            _promoted[item] = (decision, index);
            _setPlace(item, {
              'day': place['day'],
              'option': null,
              'group': ?place['group'],
            });
            _set(item, 'order', _order(decision));
          }
          entries.remove(option);
        }
        entries.remove(decision);
        continue;
      }
      if (!own.contains(_of(decision)['chosen'])) {
        _set(decision, 'chosen', own.first);
      }
      for (final option in own) {
        for (final item in _itemsIn(option)) {
          _setPlace(item, {
            'day': place['day'],
            // The run's ticket covers the option already.
            if (place['group'] != null) 'group': null,
          });
        }
      }
    }
  }

  /// Leaves every run in one place and with enough in it to be one.
  void settleRuns() {
    for (final group in _ids(TripRowKind.group)) {
      final option = _gather(group);
      final members = [
        for (final id in _ids(TripRowKind.item))
          if (_place(id)['group'] == group) id,
      ];
      final decisions = [
        for (final id in _ids(TripRowKind.decision))
          if (_place(id)['group'] == group) id,
      ];
      final days = {for (final id in members) _place(id)['day']};
      for (final decision in [...decisions]) {
        if (option == null && days.contains(_place(decision)['day'])) continue;
        _setPlace(decision, {'group': null});
        decisions.remove(decision);
      }
      if (members.isNotEmpty && members.length + decisions.length >= 2) {
        continue;
      }

      // Not a run any more. What was shared stays with the entry that is left,
      // or else with the trip.
      final heir = members.firstOrNull;
      for (final kind in [TripRowKind.cost, TripRowKind.attachment]) {
        for (final id in _ids(kind)) {
          if ((_of(id)['on']! as Map)['group'] == group) {
            _set(id, 'on', {'item': heir, 'group': null});
          }
        }
      }
      for (final id in [...members, ...decisions]) {
        _setPlace(id, {'group': null});
      }
      entries.remove(group);
    }
  }

  /// Puts the members of [group] where most of them are, on their days or in
  /// one option, and returns that option.
  String? _gather(String group) {
    final byOption = <String?, List<String>>{};
    for (final id in _ids(TripRowKind.item)) {
      final place = _place(id);
      if (place['group'] != group) continue;
      byOption.putIfAbsent(place['option'] as String?, () => []).add(id);
    }
    if (byOption.isEmpty) return null;
    final option = byOption.keys.reduce((a, b) {
      final byCount = byOption[a]!.length.compareTo(byOption[b]!.length);
      if (byCount != 0) return byCount > 0 ? a : b;
      return (a ?? '').compareTo(b ?? '') < 0 ? a : b;
    });
    for (final MapEntry(key: other, value: ids) in byOption.entries) {
      if (other == option) continue;
      for (final id in ids) {
        _setPlace(id, {
          'option': option,
          if (option != null)
            'day': _place(_of(option)['decision']! as String)['day'],
        });
      }
    }
    return option;
  }

  /// Gives everything in a list a slot of its own, runs in one piece, changing
  /// as few numbers as that takes.
  void number() {
    final plan = <Object, List<String>>{};
    for (final id in [
      ..._ids(TripRowKind.item),
      ..._ids(TripRowKind.decision),
    ]) {
      final place = _place(id);
      plan
          .putIfAbsent((place['option'], place['option'] ?? place['day']), () {
            return [];
          })
          .add(id);
    }
    for (final slots in plan.values) {
      slots.sort(_bySlot);
      final groups = {for (final id in slots) id: _place(id)['group']};
      final done = <Object?>{};
      _number([
        for (final id in slots)
          if (groups[id] == null)
            id
          else if (done.add(groups[id]))
            ...slots.where((other) => groups[other] == groups[id]),
      ]);
    }

    void each(TripRowKind kind, Object? Function(_Fields fields) listOf) {
      final lists = <Object?, List<String>>{};
      for (final id in _ids(kind)) {
        lists.putIfAbsent(listOf(_of(id)), () => []).add(id);
      }
      for (final list in lists.values) {
        _number(list..sort(_bySlot));
      }
    }

    each(TripRowKind.option, (f) => f['decision']);
    each(TripRowKind.track, (f) => f['item']);
    each(TripRowKind.attachment, (f) {
      final on = f['on']! as Map;
      return on['item'] ?? on['group'];
    });
    each(TripRowKind.checklist, (f) => null);
    each(TripRowKind.checklistItem, (f) => f['checklist']);
  }

  void _number(List<String> ids) {
    int? last;
    for (final id in ids) {
      final order = _order(id);
      final next = last == null || order > last ? order : last + 1;
      if (next != order) _set(id, 'order', next);
      last = next;
    }
  }
}
