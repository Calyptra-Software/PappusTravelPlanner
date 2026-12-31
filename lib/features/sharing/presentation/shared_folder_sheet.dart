import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../data/database/tables.dart' show TripKind;
import '../../../l10n/app_localizations.dart';
import '../application/last_merge.dart';
import '../application/shared_folders.dart';
import '../folder/folder_store.dart';
import '../folder/folder_sync.dart';
import 'merge_trip_screen.dart';
import 'undo_merge.dart';

String _describe(AppLocalizations l10n, SharedFolderProblem problem) =>
    switch (problem) {
      SharedFolderProblem.unavailable => l10n.sharedFolderUnavailable,
      SharedFolderProblem.tooNew => l10n.sharedFolderTooNew,
      SharedFolderProblem.failed => l10n.sharedFolderFailed,
    };

/// Connects a trip with a shared folder, or shows how that is going.
Future<void> showSharedFolderSheet(
  BuildContext context, {
  required int tripId,
  required String title,
}) => showAppSheet<void>(
  context,
  builder: (_) => _SharedFolderSheet(tripId: tripId, title: title),
);

class _SharedFolderSheet extends ConsumerWidget {
  const _SharedFolderSheet({required this.tripId, required this.title});

  final int tripId;
  final String title;

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final folders = ref.read(sharedFoldersProvider.notifier);
    try {
      final location = await pickFolder();
      if (location != null) await folders.connect(tripId, location, title);
    } catch (_) {
      // Behind the sheet it would not be seen.
      if (context.mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(l10n.sharedFolderFailed)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final status = ref.watch(sharedFoldersProvider)[tripId];
    final folders = ref.read(sharedFoldersProvider.notifier);
    final checked = status?.checked;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(l10n.sharedFolder, style: theme.textTheme.titleLarge),
            if (status == null) ...[
              Text(l10n.sharedFolderIntro),
              Text(l10n.sharedFolderPrivacy),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  icon: const Icon(Icons.folder_open),
                  onPressed: () => _pick(context, ref),
                  label: Text(l10n.sharedFolderPick),
                ),
              ),
            ] else ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.folder_shared_outlined),
                title: Text(folderLabel(status.location)),
                subtitle: checked == null
                    ? null
                    : Text(
                        l10n.sharedFolderChecked(
                          TimeOfDay.fromDateTime(checked).format(context),
                        ),
                      ),
              ),
              if (status.problem case final problem?)
                Text(
                  _describe(l10n, problem),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              if (status.pending.isNotEmpty) Text(l10n.sharedFolderChanges),
              Text(l10n.sharedFolderStopNote),
              Align(
                alignment: Alignment.centerRight,
                child: OverflowBar(
                  spacing: 8,
                  overflowAlignment: OverflowBarAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => folders.disconnect(tripId),
                      child: Text(l10n.sharedFolderStop),
                    ),
                    FilledButton(
                      onPressed: () => folders.refresh(),
                      child: Text(l10n.sharedFolderCheck),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Says on the trip that others have changed it, or that the exchange has
/// stopped working. Nothing otherwise.
class SharedFolderBanner extends ConsumerStatefulWidget {
  const SharedFolderBanner({super.key, required this.tripId});

  final int tripId;

  @override
  ConsumerState<SharedFolderBanner> createState() => _SharedFolderBannerState();
}

class _SharedFolderBannerState extends ConsumerState<SharedFolderBanner> {
  @override
  void initState() {
    super.initState();
    if (!sharedFoldersSupported) return;
    // The trip was just opened.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(sharedFoldersProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(sharedFoldersProvider)[widget.tripId];
    final l10n = AppLocalizations.of(context);
    final hasChanges = status?.pending.isNotEmpty ?? false;
    final problem = status?.problem;
    if (!hasChanges && problem == null) return const SizedBox.shrink();
    return Card(
      child: ListTile(
        leading: Icon(
          hasChanges ? Icons.folder_shared_outlined : Icons.sync_problem,
        ),
        title: Text(
          hasChanges ? l10n.sharedFolderChanges : _describe(l10n, problem!),
        ),
        trailing: hasChanges
            ? TextButton(
                onPressed: () => reviewSharedChanges(context, widget.tripId),
                child: Text(l10n.sharedFolderReview),
              )
            : null,
      ),
    );
  }
}

/// Shows what the others have changed about [tripId], one file after another,
/// and merges what the user wants.
Future<void> reviewSharedChanges(BuildContext context, int tripId) async {
  final l10n = AppLocalizations.of(context);
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final repository = container.read(repositoryProvider);
  try {
    while (true) {
      final next = container
          .read(sharedFoldersProvider)[tripId]
          ?.pending
          .firstOrNull;
      if (next == null) return;
      // The trip may have been edited since the folder was read.
      final offer = await repository.mergeOffer(next.bundle);
      if (offer == null || !context.mounted) return;
      final choice = await showMergeTrip(
        context,
        offer,
        isRoutine: next.bundle.trip.kind == TripKind.routine,
        fromFolder: true,
      );
      if (choice == null) return;
      final (:before, :changed) = await repository.mergeTrip(
        next.bundle,
        theirs: choice.theirs!,
        refused: choice.refused,
      );
      if (changed) {
        container.read(lastMergeProvider.notifier).remember(before);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(mergedMessage(l10n, router, container));
      }
      await container
          .read(sharedFoldersProvider.notifier)
          .settled(tripId, next);
    }
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.importTripFailed)));
  }
}

/// Lets the user pick a folder and one of the trips in it, and connects that
/// trip with the folder, importing it first unless it is here already.
Future<void> openTripFromFolder(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final String? location;
  try {
    location = await pickFolder();
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.sharedFolderFailed)));
    return;
  }
  if (location == null) return;
  try {
    final store = container.read(folderOpenerProvider)(location);
    final trips = await tripsInFolder(store);
    final repository = container.read(repositoryProvider);
    final here = {
      for (final trip in trips)
        if (await repository.tripIdOf(trip.uid) != null) trip.uid,
    };
    if (!context.mounted) return;
    final FolderTrip? trip;
    if (trips.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.sharedFolderEmpty)));
      return;
    } else if (trips.length == 1) {
      trip = trips.single;
    } else {
      trip = await showDialog<FolderTrip>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(l10n.sharedFolderChoose),
          children: [
            for (final trip in trips)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(trip.title),
                subtitle: here.contains(trip.uid)
                    ? Text(l10n.sharedFolderHere)
                    : null,
                onTap: () => Navigator.pop(context, trip),
              ),
          ],
        ),
      );
    }
    if (trip == null) return;

    final (bundle, _) = await addFiles(store, trip.bundle);
    final tripId =
        await repository.tripIdOf(trip.uid) ??
        await repository.importBundle(bundle);
    await container
        .read(sharedFoldersProvider.notifier)
        .connect(tripId, location, trip.title);
    router.go('/trip/$tripId');
  } on FolderUnavailableException {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.sharedFolderUnavailable)),
    );
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.importTripFailed)));
  } finally {
    await container
        .read(sharedFoldersProvider.notifier)
        .releaseUnused(location);
  }
}
