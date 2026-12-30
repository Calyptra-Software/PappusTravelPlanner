import 'package:material_ui/material_ui.dart';

import '../../../data/database/daos/trip_merge_dao.dart' show TripMergeOffer;
import '../../../l10n/app_localizations.dart';
import '../merge/trip_merge.dart' show MergeSide;

/// What to do with a file holding a trip that is here already.
class MergeTripChoice {
  const MergeTripChoice.copy() : prefer = null;
  const MergeTripChoice.merge(MergeSide this.prefer);

  /// Whose version to keep of what both sides changed, or null to import the
  /// file as a trip of its own.
  final MergeSide? prefer;
}

/// Asks whether to merge the file into the trip [offer] names or to import it
/// beside it. Resolves to null when the user cancels.
Future<MergeTripChoice?> showMergeTripDialog(
  BuildContext context,
  TripMergeOffer offer,
) => showDialog<MergeTripChoice>(
  context: context,
  builder: (_) => _MergeTripDialog(offer: offer),
);

class _MergeTripDialog extends StatefulWidget {
  const _MergeTripDialog({required this.offer});

  final TripMergeOffer offer;

  @override
  State<_MergeTripDialog> createState() => _MergeTripDialogState();
}

class _MergeTripDialogState extends State<_MergeTripDialog> {
  MergeSide _prefer = MergeSide.local;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final offer = widget.offer;
    return AlertDialog(
      title: Text(l10n.mergeTripTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.mergeTripMessage(offer.title)),
          if (offer.conflicts > 0) ...[
            const SizedBox(height: 16),
            Text(l10n.mergeTripConflicts(offer.conflicts)),
            RadioGroup<MergeSide>(
              groupValue: _prefer,
              onChanged: (side) => setState(() => _prefer = side ?? _prefer),
              child: Column(
                children: [
                  for (final (side, label) in [
                    (MergeSide.local, l10n.mergeKeepMine),
                    (MergeSide.remote, l10n.mergeKeepTheirs),
                  ])
                    RadioListTile<MergeSide>(
                      contentPadding: EdgeInsets.zero,
                      title: Text(label),
                      value: side,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, const MergeTripChoice.copy()),
          child: Text(l10n.mergeTripAsCopy),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, MergeTripChoice.merge(_prefer)),
          child: Text(l10n.mergeTripAction),
        ),
      ],
    );
  }
}
