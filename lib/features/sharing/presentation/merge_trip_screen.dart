import 'package:material_ui/material_ui.dart';

import '../../../data/database/daos/trip_merge_dao.dart'
    show ConflictKey, TripMergeOffer;
import '../../../l10n/app_localizations.dart';
import '../merge/trip_changes.dart';
import '../merge/trip_merge.dart';
import '../merge/trip_refusals.dart' show ChangeKey;
import 'merge_labels.dart';

/// What to do with a file holding a trip that is here already.
class MergeTripChoice {
  const MergeTripChoice.copy() : theirs = null, refused = const {};
  const MergeTripChoice.merge(
    Set<ConflictKey> this.theirs, {
    this.refused = const {},
  });

  /// The conflicts in which the file's version counts, or null to import the
  /// file as a trip of its own.
  final Set<ConflictKey>? theirs;

  /// The changes from the file that are not wanted.
  final Set<ChangeKey> refused;
}

/// Shows what merging the file into the trip [offer] names would do, and asks
/// whether to do it or to import the file beside it. Resolves to null when the
/// user cancels. With [fromFolder] it is a file from the shared folder of the
/// trip, which can only be merged.
Future<MergeTripChoice?> showMergeTrip(
  BuildContext context,
  TripMergeOffer offer, {
  required bool isRoutine,
  bool fromFolder = false,
}) => Navigator.of(context).push<MergeTripChoice>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _MergeTripScreen(
      offer: offer,
      isRoutine: isRoutine,
      fromFolder: fromFolder,
    ),
  ),
);

class _MergeTripScreen extends StatefulWidget {
  const _MergeTripScreen({
    required this.offer,
    required this.isRoutine,
    required this.fromFolder,
  });

  final TripMergeOffer offer;
  final bool isRoutine;
  final bool fromFolder;

  @override
  State<_MergeTripScreen> createState() => _MergeTripScreenState();
}

class _MergeTripScreenState extends State<_MergeTripScreen> {
  final Set<ConflictKey> _theirs = {};
  Set<ChangeKey> _refused = {};

  static ConflictKey _key(MergeConflict conflict) =>
      (recordId: conflict.recordId, field: conflict.field);

  void _choose(Iterable<MergeConflict> conflicts, MergeSide side) => setState(
    () {
      final keys = conflicts.map(_key);
      side == MergeSide.remote ? _theirs.addAll(keys) : _theirs.removeAll(keys);
    },
  );

  void _take(ChangeKey change, bool take) => setState(() {
    final refusals = widget.offer.refusals;
    _refused = take
        ? refusals.allow(_refused, change)
        : refusals.withLinked({..._refused, change});
  });

  /// A tick for each detail of [change], the first under the record's name.
  Iterable<Widget> _ticks(TripChange change, MergeLabels labels) {
    final details = labels.change(change);
    return [
      for (final (index, MapEntry(:key, :value)) in details.entries.indexed)
        CheckboxListTile(
          value: !_refused.contains(key),
          onChanged: (take) => _take(key, take!),
          secondary: index > 0
              ? const SizedBox(width: 24)
              : Icon(switch (change.kind) {
                  TripChangeKind.added => Icons.add,
                  TripChangeKind.changed => Icons.edit_outlined,
                  TripChangeKind.deleted => Icons.delete_outline,
                }),
          title: index > 0 ? null : Text(labels.name(change.recordId)),
          subtitle: Text(value),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final offer = widget.offer;
    final labels = MergeLabels(
      l10n,
      Localizations.localeOf(context).languageCode,
      offer,
      isRoutine: widget.isRoutine,
    );
    final conflicts = offer.conflicts;
    final changes = {
      for (final change in offer.changes) ...labels.change(change).keys,
    };
    final nothing =
        conflicts.isEmpty && offer.changes.isEmpty && offer.kept.isEmpty;

    final rows = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Text(
          nothing
              ? l10n.mergeTripUnchanged
              : widget.fromFolder
              ? l10n.mergeFolderMessage(offer.title)
              : l10n.mergeTripMessage(offer.title),
        ),
      ),
      if (conflicts.isNotEmpty) ...[
        _Heading(l10n.mergeConflictsTitle(conflicts.length)),
        if (conflicts.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              children: [
                for (final (side, label) in [
                  (MergeSide.local, l10n.mergeKeepAllMine),
                  (MergeSide.remote, l10n.mergeKeepAllTheirs),
                ])
                  TextButton(
                    onPressed: () => _choose(conflicts, side),
                    child: Text(label),
                  ),
              ],
            ),
          ),
        for (final conflict in conflicts)
          _ConflictCard(
            conflict: conflict,
            labels: labels,
            side: _theirs.contains(_key(conflict))
                ? MergeSide.remote
                : MergeSide.local,
            onChanged: (side) => _choose([conflict], side),
          ),
      ],
      if (offer.changes.isNotEmpty) ...[
        _Heading(l10n.mergeChangesTitle),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            widget.fromFolder
                ? l10n.mergeFolderRefuseHint
                : l10n.mergeRefuseHint,
          ),
        ),
        if (changes.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              children: [
                TextButton(
                  onPressed: () => setState(() => _refused = {}),
                  child: Text(l10n.mergeTakeAll),
                ),
                TextButton(
                  onPressed: () => setState(
                    () => _refused = offer.refusals.withLinked(changes),
                  ),
                  child: Text(l10n.mergeTakeNone),
                ),
              ],
            ),
          ),
        for (final change in offer.changes) ..._ticks(change, labels),
      ],
      if (offer.kept.isNotEmpty) ...[
        _Heading(l10n.mergeKeptTitle),
        for (final kept in offer.kept)
          ListTile(
            leading: const Icon(Icons.restore),
            title: Text(labels.name(kept.recordId)),
            subtitle: Text(switch (kept.deletedBy) {
              MergeSide.local => l10n.mergeKeptDeletedHere,
              MergeSide.remote => l10n.mergeKeptDeletedThere,
            }),
          ),
      ],
      const SizedBox(height: 16),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.mergeTripTitle)),
      body: ListView.builder(
        itemCount: rows.length,
        itemBuilder: (_, index) => rows[index],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: 8,
            children: [
              if (!widget.fromFolder)
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, const MergeTripChoice.copy()),
                  child: Text(l10n.mergeTripAsCopy),
                ),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  MergeTripChoice.merge(_theirs, refused: _refused),
                ),
                child: Text(l10n.mergeTripAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// One detail both sides changed, with both versions to pick from.
class _ConflictCard extends StatelessWidget {
  const _ConflictCard({
    required this.conflict,
    required this.labels,
    required this.side,
    required this.onChanged,
  });

  final MergeConflict conflict;
  final MergeLabels labels;
  final MergeSide side;
  final ValueChanged<MergeSide> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mine = labels.value(conflict.field, conflict.local);
    final theirs = labels.value(conflict.field, conflict.remote);
    // Two that read the same differ in something not shown, such as the stops
    // of a route, and showing them would look like a mistake.
    final shown = mine != theirs;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '${labels.name(conflict.recordId)}: '
                '${labels.field(conflict.field, conflict.local, conflict.remote)}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            RadioGroup<MergeSide>(
              groupValue: side,
              onChanged: (side) => onChanged(side!),
              child: Column(
                children: [
                  for (final (side, label, text, value) in [
                    (MergeSide.local, l10n.mergeKeepMine, mine, conflict.local),
                    (
                      MergeSide.remote,
                      l10n.mergeKeepTheirs,
                      theirs,
                      conflict.remote,
                    ),
                  ])
                    RadioListTile<MergeSide>(
                      value: side,
                      title: Text(label),
                      subtitle: shown && text != null
                          ? Text(
                              text,
                              maxLines: 6,
                              overflow: TextOverflow.ellipsis,
                            )
                          : null,
                      secondary: conflict.field == 'color' && value is int
                          ? Icon(Icons.circle, color: Color(value))
                          : null,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
