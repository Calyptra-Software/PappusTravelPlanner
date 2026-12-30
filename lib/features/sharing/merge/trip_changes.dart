import 'trip_entries.dart';
import 'trip_merge.dart';

enum TripChangeKind { added, changed, deleted }

/// One line of what a merge does to the trip here.
class TripChange {
  const TripChange(
    this.kind, {
    required this.recordId,
    required this.type,
    this.fields = const {},
    this.before = const {},
    this.after = const {},
  });

  final TripChangeKind kind;
  final String recordId;
  final String type;

  /// What changed about a record that was here before, by field name.
  final Set<String> fields;

  /// The values of that record, by field name.
  final Map<String, Object?> before;
  final Map<String, Object?> after;

  @override
  String toString() => '${kind.name} $type $fields';
}

/// What turns the plan [before] into [after], in the order of the trip.
///
/// Left out is what somebody looking at the trip would not call a change of its
/// own: a new place in the order, and what comes, goes or moves with its owner,
/// like the lines of an entry or the entries of a decision put on another day.
List<TripChange> tripChanges(
  Map<String, MergeEntry> before,
  Map<String, MergeEntry> after,
) {
  bool isPart(String id, Map<String, MergeEntry> of, Map<String, Object?> to) {
    final f = of[id]!.fields;
    final Object? owner = switch (of[id]!.type) {
      'option' => f['decision'],
      'track' => f['item'],
      'checklistItem' => f['checklist'],
      'attachment' => switch (f['on']) {
        {'item': final item, 'group': final group} => item ?? group,
        _ => null,
      },
      _ => null,
    };
    return owner != null && !to.containsKey(owner);
  }

  // The day of an entry in an option is that of the decision.
  bool movedWithOwner(String field, Object? old, Object? now) =>
      field == 'place' &&
      old is Map &&
      now is Map &&
      now['option'] != null &&
      old['option'] == now['option'] &&
      old['group'] == now['group'];

  final changes = [
    for (final MapEntry(key: id, value: entry) in after.entries)
      if (before[id] case final known?)
        if ({
              for (final MapEntry(key: field, :value) in entry.fields.entries)
                if (!(tripMergeSchema[entry.type]?.silentFields.contains(
                          field,
                        ) ??
                        false) &&
                    !jsonEquals(value, known.fields[field]) &&
                    !movedWithOwner(field, known.fields[field], value))
                  field,
            }
            case final fields when fields.isNotEmpty)
          TripChange(
            TripChangeKind.changed,
            recordId: id,
            type: entry.type,
            fields: fields,
            before: known.fields,
            after: entry.fields,
          )
        else
          ...const <TripChange>[]
      else if (!isPart(id, after, before))
        TripChange(TripChangeKind.added, recordId: id, type: entry.type),
    for (final MapEntry(key: id, value: entry) in before.entries)
      if (!after.containsKey(id) && !isPart(id, before, after))
        TripChange(TripChangeKind.deleted, recordId: id, type: entry.type),
  ];

  const order = [
    'trip', 'participant', 'item', 'group', 'decision', 'option', 'cost', //
    'checklist', 'checklistItem', 'attachment', 'track',
  ];
  (int, String, int, String) key(TripChange change) {
    final entry = (after[change.recordId] ?? before[change.recordId])!;
    final place = entry.fields['place'];
    final slot = entry.fields['order'];
    return (
      order.indexOf(change.type),
      place is Map ? '${place['day']}' : '',
      slot is int ? slot : 0,
      change.recordId,
    );
  }

  return changes..sort((a, b) {
    final (typeA, dayA, slotA, idA) = key(a);
    final (typeB, dayB, slotB, idB) = key(b);
    for (final result in [
      typeA.compareTo(typeB),
      dayA.compareTo(dayB),
      slotA.compareTo(slotB),
    ]) {
      if (result != 0) return result;
    }
    return idA.compareTo(idB);
  });
}
