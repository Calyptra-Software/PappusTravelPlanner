import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../l10n/app_localizations.dart';
import '../application/last_merge.dart';
import '../application/shared_folders.dart';

/// Says that a trip was merged, and offers to undo it.
SnackBar mergedMessage(
  AppLocalizations l10n,
  GoRouter router,
  ProviderContainer container,
) => SnackBar(
  content: Text(l10n.mergeTripSuccess),
  // It may not time out, so it needs another way to be closed (see the message
  // after creating a trip from a routine).
  showCloseIcon: true,
  action: SnackBarAction(
    label: l10n.undo,
    onPressed: () {
      final context = router.routerDelegate.navigatorKey.currentContext;
      if (context != null) undoLastMerge(context, container);
    },
  ),
);

/// Undoes the last merge, asking first if that would also take back edits made
/// since.
///
/// Takes the [container] rather than a `WidgetRef`, since the message offering
/// this outlives the screen that showed it.
Future<void> undoLastMerge(
  BuildContext context,
  ProviderContainer container,
) async {
  final before = container.read(lastMergeProvider);
  if (before == null) return;
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final repository = container.read(repositoryProvider);
  try {
    if (await repository.editedSinceMerge(before)) {
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.undoMergeQuestion),
          content: Text(l10n.undoMergeBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.undo),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await repository.undoMerge(before);
    container.read(lastMergeProvider.notifier).forget();
    container.read(sharedFoldersProvider.notifier).reconsider(before.tripId);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.undoMergeDone)));
  } catch (_) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.undoMergeFailed)));
  }
}
