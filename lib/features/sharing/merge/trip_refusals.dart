import 'trip_entries.dart';
import 'trip_merge.dart';

/// One thing a merge does here that can be refused: [field] going to its new
/// value, or the whole record coming or going where [field] is null.
typedef ChangeKey = ({String recordId, String? field});

/// Takes back single changes of what turned the plan [before] into [after].
///
/// Changes can need each other: an entry cannot stay in an option that is
/// refused, nor go back into a run that is gone. So refusing one can refuse
/// others, and only sets that [withLinked] or [allow] returned are consistent.
class TripRefusals {
  TripRefusals(this.before, this.after) {
    _link();
  }

  final Map<String, MergeEntry> before;
  final Map<String, MergeEntry> after;

  /// What has to be refused along with a change.
  final Map<ChangeKey, Set<ChangeKey>> _links = {};

  /// The fields that name other records.
  static const _references = {
    'place', 'on', 'decision', 'item', 'checklist', 'chosen', 'cover', //
  };

  /// [refused] with everything that has to be refused along with it.
  Set<ChangeKey> withLinked(Iterable<ChangeKey> refused) {
    final all = <ChangeKey>{};
    final pending = [...refused];
    while (pending.isNotEmpty) {
      final key = pending.removeLast();
      if (all.add(key)) pending.addAll(_links[key] ?? const {});
    }
    return all;
  }

  /// [refused] without [key], and without whatever cannot be refused while
  /// [key] is not.
  Set<ChangeKey> allow(Set<ChangeKey> refused, ChangeKey key) => {
    for (final other in refused)
      if (!withLinked([other]).contains(key)) other,
  };

  /// [after] without the changes in [refused]. It may need tidying.
  Map<String, MergeEntry> apply(Set<ChangeKey> refused) {
    final plan = {...after};
    for (final (:recordId, :field) in withLinked(refused)) {
      final old = before[recordId];
      if (field == null) {
        old == null ? plan.remove(recordId) : plan[recordId] = old;
        continue;
      }
      final now = plan[recordId];
      if (old == null || now == null || !old.fields.containsKey(field)) {
        continue;
      }
      plan[recordId] = MergeEntry(now.type, {
        ...now.fields,
        field: old.fields[field],
        // A place in the order means nothing on another day.
        if (field == 'place') 'order': old.fields['order'],
      });
    }
    return {
      for (final MapEntry(key: id, value: entry) in plan.entries)
        id: MergeEntry(
          entry.type,
          tripMergeSchema[entry.type]!.detach(entry.fields, plan.containsKey),
        ),
    };
  }

  void _link() {
    void link(ChangeKey from, ChangeKey to) =>
        _links.putIfAbsent(from, () => {}).add(to);
    ChangeKey whole(String id) => (recordId: id, field: null);

    // What points at a record that is new goes with it. A new entry in a new
    // run can do without the run.
    for (final MapEntry(key: id, value: entry) in after.entries) {
      final isNew = !before.containsKey(id);
      final owners = _owners(entry);
      for (final (field, target) in _targets(entry)) {
        if (before.containsKey(target) || !after.containsKey(target)) continue;
        if (!isNew) {
          link(whole(target), (recordId: id, field: field));
        } else if (owners.contains(target)) {
          link(whole(target), whole(id));
        }
      }
    }

    // A record comes back with what was in it, and what goes back into it
    // needs it.
    for (final MapEntry(key: id, value: entry) in before.entries) {
      final isGone = !after.containsKey(id);
      final owners = _owners(entry);
      for (final (field, target) in _targets(entry)) {
        if (after.containsKey(target) || !before.containsKey(target)) continue;
        final change = isGone ? whole(id) : (recordId: id, field: field);
        link(whole(target), change);
        if (!isGone || owners.contains(target)) link(change, whole(target));
      }
    }

    // A run is in one place, so it moves into or out of an option as one.
    final runs = <Object, List<ChangeKey>>{};
    for (final MapEntry(key: id, value: entry) in after.entries) {
      final (old, now) = (before[id]?.fields['place'], entry.fields['place']);
      if (old is! Map || now is! Map || now['group'] == null) continue;
      if (old['group'] != now['group'] || old['option'] == now['option']) {
        continue;
      }
      runs.putIfAbsent(now['group'] as Object, () => []).add((
        recordId: id,
        field: 'place',
      ));
    }
    for (final members in runs.values) {
      for (final other in members.skip(1)) {
        link(members.first, other);
        link(other, members.first);
      }
    }
  }

  static Set<String> _owners(MergeEntry entry) => {
    ...?tripMergeSchema[entry.type]?.ownersOf(entry.fields),
  };

  /// The records [entry] names, with the field that does.
  static Iterable<(String field, String target)> _targets(
    MergeEntry entry,
  ) sync* {
    for (final field in _references) {
      switch (entry.fields[field]) {
        case final String target:
          yield (field, target);
        case final Map<dynamic, dynamic> parts:
          yield* parts.values.whereType<String>().map((id) => (field, id));
      }
    }
  }
}
