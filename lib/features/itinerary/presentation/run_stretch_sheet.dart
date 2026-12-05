import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/date_format.dart' show normalizeDay;
import '../../../core/providers.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../l10n/app_localizations.dart';
import '../../attachments/trip_gallery.dart' show itemLabel;
import '../day_blocks.dart';
import '../widgets/item_times.dart';

/// Why a stretch of a run cannot become a decision inside it, or null when it
/// can. The rules are `AlternativeDao.createSetInRun`'s, said before the tap
/// rather than thrown after it.
enum StretchProblem { acrossChoice, wholeGroup, acrossDays }

/// The problem with taking [members] from [start] to [end] (inclusive) as a
/// stretch, or null when there is none.
StretchProblem? stretchProblem(List<DayBlock> members, int start, int end) {
  final stretch = members.sublist(start, end + 1);
  if (stretch.any((m) => m is! ItemBlock)) return StretchProblem.acrossChoice;
  final entries = members.whereType<ItemBlock>().length;
  if (stretch.length >= entries) return StretchProblem.wholeGroup;
  final days = {
    for (final m in stretch) normalizeDay((m as ItemBlock).item.date),
  };
  if (days.length > 1) return StretchProblem.acrossDays;
  return null;
}

/// The range a tap at [index] leaves, from the range [current] (null for
/// none): the first tap picks one entry, a tap outside the range stretches it
/// to there, and a tap inside shrinks it from the nearer end, a tap on its only
/// entry clearing it. Picking a long stretch is two taps, its two ends.
({int start, int end})? tapStretch(({int start, int end})? current, int index) {
  if (current == null) return (start: index, end: index);
  final (:start, :end) = current;
  if (index < start) return (start: index, end: end);
  if (index > end) return (start: start, end: index);
  if (start == end) return null;
  if (index == start) return (start: start + 1, end: end);
  if (index == end) return (start: start, end: end - 1);
  return (start: start, end: index);
}

/// Lets the user pick a stretch of a run and turns it into a decision inside
/// the run (`TripRepository.createAlternativeSetInRun`). Offered on the run's
/// label: the stretch is a part of the run, and the run is where it is picked.
Future<void> showRunStretchSheet(
  BuildContext context, {
  required List<DayBlock> members,
}) => showAppSheet<void>(
  context,
  builder: (context) => _RunStretchSheet(members: members),
);

class _RunStretchSheet extends ConsumerStatefulWidget {
  const _RunStretchSheet({required this.members});

  final List<DayBlock> members;

  @override
  ConsumerState<_RunStretchSheet> createState() => _RunStretchSheetState();
}

class _RunStretchSheetState extends ConsumerState<_RunStretchSheet> {
  ({int start, int end})? _range;
  bool _saving = false;

  bool _picked(int i) {
    final range = _range;
    return range != null && i >= range.start && i <= range.end;
  }

  Future<void> _create() async {
    final range = _range!;
    setState(() => _saving = true);
    final ids = [
      for (final m in widget.members.sublist(range.start, range.end + 1))
        (m as ItemBlock).item.id,
    ];
    await ref.read(repositoryProvider).createAlternativeSetInRun(ids);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final range = _range;
    final problem = range == null
        ? null
        : stretchProblem(widget.members, range.start, range.end);
    final problemText = switch (problem) {
      StretchProblem.acrossChoice => l10n.stretchAcrossChoice,
      StretchProblem.wholeGroup => l10n.stretchWholeGroup,
      StretchProblem.acrossDays => l10n.stretchAcrossDays,
      null => null,
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.stretchSheetTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            l10n.stretchSheetHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: widget.members.length,
              itemBuilder: (context, i) => switch (widget.members[i]) {
                ItemBlock(:final item) => CheckboxListTile(
                  key: ValueKey('stretch-item-${item.id}'),
                  value: _picked(i),
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: Text(itemLabel(item) ?? l10n.untitledEntry),
                  subtitle: ItemTimes.hasAny(item)
                      ? ItemTimes(item: item)
                      : null,
                  onChanged: _saving
                      ? null
                      : (_) => setState(() => _range = tapStretch(_range, i)),
                ),
                // A decision already in the run is a boundary, not a pick.
                DecisionBlock(:final set) => ListTile(
                  key: ValueKey('stretch-set-${set.id}'),
                  dense: true,
                  enabled: false,
                  leading: const Icon(Icons.alt_route),
                  title: Text(
                    (set.label ?? '').isNotEmpty
                        ? set.label!
                        : l10n.decisionDefaultLabel,
                  ),
                ),
                GroupBlock() => const SizedBox.shrink(),
              },
            ),
          ),
          if (problemText != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                problemText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              icon: const Icon(Icons.alt_route, size: 18),
              label: Text(l10n.planAlternatives),
              onPressed: range == null || problem != null || _saving
                  ? null
                  : _create,
            ),
          ),
        ],
      ),
    );
  }
}
