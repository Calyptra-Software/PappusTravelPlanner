import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/database/tables.dart' show TripKind;
import '../application/last_merge.dart';
import '../trip_bundle.dart';
import 'merge_trip_screen.dart';
import 'undo_merge.dart';

/// Desktop platforms use file_selector (like the database open in settings) so
/// the chooser parents to the app window on Linux; mobile/web use file_picker.
bool get _isDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS);

/// Lets the user pick a shared `.tpt` trip file and imports it as a new trip.
/// `.tpt` has no registered MIME type, so any file is accepted and validated by
/// parsing.
Future<void> pickAndImportTrip(BuildContext context, WidgetRef ref) async {
  Uint8List? bytes;
  if (_isDesktop) {
    const typeGroup = XTypeGroup(
      label: 'Pappus trip',
      extensions: [tripBundleExtension],
    );
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    bytes = file == null ? null : await file.readAsBytes();
  } else {
    // Read through the picked file rather than off a path, so the one branch
    // works on web and native alike.
    final file = await FilePicker.pickFile();
    bytes = await file?.readAsBytes();
  }
  if (bytes == null || !context.mounted) return;
  await importTripBytes(context, ref, bytes);
}

/// Imports a shared trip bundle's [bytes] and opens the trip: as a new one, or
/// merged into the copy that is here already, if the user wants that. The single
/// entry point for both the manual file picker and opening a received `.tpt`
/// file, so both surface the same localized errors: an invalid file, or one
/// shared from a newer app version.
Future<void> importTripBytes(
  BuildContext context,
  WidgetRef ref,
  Uint8List bytes,
) async {
  final l10n = AppLocalizations.of(context);
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    final repository = container.read(repositoryProvider);
    final bundle = TripBundle.decode(bytes);
    final offer = await repository.mergeOffer(bundle);
    var choice = const MergeTripChoice.copy();
    if (offer != null) {
      if (!context.mounted) return;
      final chosen = await showMergeTrip(
        context,
        offer,
        isRoutine: bundle.trip.kind == TripKind.routine,
      );
      if (chosen == null) return;
      choice = chosen;
    }

    final int id;
    final SnackBar message;
    if (choice.theirs case final theirs?) {
      final (:before, :changed) = await repository.mergeTrip(
        bundle,
        theirs: theirs,
        refused: choice.refused,
      );
      id = before.tripId;
      if (changed) {
        container.read(lastMergeProvider.notifier).remember(before);
      }
      message = changed
          ? SnackBar(
              content: Text(l10n.mergeTripSuccess),
              // It may not time out, so it needs another way to be closed (see
              // the message after creating a trip from a routine).
              showCloseIcon: true,
              action: SnackBarAction(
                label: l10n.undo,
                onPressed: () {
                  final context =
                      router.routerDelegate.navigatorKey.currentContext;
                  if (context != null) undoLastMerge(context, container);
                },
              ),
            )
          : SnackBar(content: Text(l10n.mergeTripUnchanged));
    } else {
      id = await repository.importBundle(bundle);
      message = SnackBar(content: Text(l10n.importTripSuccess));
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(message);
    router.go('/trip/$id');
  } on IncompatibleBundleException {
    messenger.showSnackBar(SnackBar(content: Text(l10n.importTripTooNew)));
  } on FormatException {
    messenger.showSnackBar(SnackBar(content: Text(l10n.importTripInvalid)));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.importTripFailed)));
  }
}
