import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/database_location.dart';
import '../../../core/format/byte_format.dart';
import '../../../core/providers.dart';
import '../../../core/save_file.dart';
import '../../../core/settings/language_dialog.dart';
import '../../../core/settings/theme_mode_dialog.dart';
import '../../../core/widgets/attribution.dart';
import '../../../l10n/app_localizations.dart';
import '../../attachments/application/media_location.dart';
import '../../attachments/application/storage_providers.dart';
import '../../attachments/widgets/photo_location_setting.dart';
import '../../costs/application/cost_providers.dart';
import '../../costs/application/currency_providers.dart';
import '../../costs/presentation/cost_reasons_settings.dart';
import '../../costs/presentation/currencies_settings.dart';
import '../../costs/presentation/people_settings.dart';
import '../../itinerary/application/transport_mode_providers.dart';
import '../../itinerary/presentation/transport_modes_settings.dart';
import '../../map/widgets/tile_server_settings.dart';
import '../application/database_providers.dart';
import 'about_settings.dart';
import '../../route_planner/presentation/routing_server_settings.dart';
import '../../transport_search/presentation/transit_server_settings.dart';

/// Where the database is, and what it weighs.
///
/// One tile and not two: the path and the size are the same question about the
/// same file — "what is the thing I am using" — and two rows saying that would
/// be one too many.
///
/// The size is here rather than on a trip because the number matters at the
/// moment the *file* is moved: exporting reads the whole of it into memory,
/// which is the ceiling `attachment_import.dart` bounds a photo against. A
/// figure on each trip card would turn a planner into a storage manager and
/// still not answer that question.
class _DatabaseTile extends ConsumerWidget {
  const _DatabaseTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final dbPath = ref.watch(activeDbPathProvider);
    final storage = ref.watch(databaseStorageProvider).value;

    // Absent until the numbers arrive — a line that flickered in with a
    // placeholder would be worse than one that simply appears.
    final size = storage == null
        ? null
        : [
            if (storage.fileBytes case final bytes?) formatBytes(bytes),
            if (storage.attachmentCount > 0)
              '${l10n.attachmentsCount(storage.attachmentCount)} '
                  '(${formatBytes(storage.attachmentBytes)})',
          ].join(' · ');

    // The line's *space* is kept from the first frame all the same, which is
    // not the same thing as a placeholder: nothing is drawn in it, and nothing
    // moves when the figures land. A tile that grows a line half a second after
    // the screen opens pushes everything below it down, under a finger that is
    // very likely already scrolling — the settings list is long enough that
    // nobody arrives and waits. Reserved only where a figure is going to
    // appear: every platform with a file has a size to print, and the web has
    // none (`databaseFileSize` is null there), so it reserves nothing rather
    // than carrying a permanent gap.
    final expectsSize = !kIsWeb;
    final shownSize = size != null && size.isNotEmpty ? size : null;

    return ListTile(
      leading: const Icon(Icons.storage_outlined),
      title: Text(l10n.currentDatabase),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(dbPath, style: theme.textTheme.bodySmall),
          if (expectsSize || shownSize != null)
            Text(
              // A space and not the empty string: an empty paragraph is what
              // gets laid out at no height on some platforms, which would give
              // back the shift this is here to remove.
              shownSize ?? ' ',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      isThreeLine: expectsSize || shownSize != null,
    );
  }
}

/// Settings: language and database location/portability.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// Desktop platforms open/create a database file at a chosen path, and so can
  /// also be reset back to the default one. Mobile (SAF) and the web have no
  /// path to choose: their database always sits at the default location, so
  /// they empty it in place and move data in and out by import/export.
  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    _keepSectionsAlive(ref);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          _SectionHeader(title: l10n.language),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(l10n.language),
            subtitle: Text(currentLanguageLabel(context, ref)),
            onTap: () => showLanguageDialog(context, ref),
          ),
          const Divider(),
          _SectionHeader(title: l10n.theme),
          ListTile(
            leading: const Icon(Icons.brightness_6),
            title: Text(l10n.theme),
            subtitle: Text(currentThemeModeLabel(context, ref)),
            onTap: () => showThemeModeDialog(context, ref),
          ),
          const Divider(),
          _SectionHeader(title: l10n.costReasonsSection),
          const CostReasonsSettings(),
          const Divider(),
          _SectionHeader(title: l10n.currenciesSection),
          const CurrenciesSettings(),
          const Divider(),
          _SectionHeader(title: l10n.transportModesSection),
          const TransportModesSettings(),
          const Divider(),
          _SectionHeader(title: l10n.peopleSection),
          const PeopleSettings(),
          // Only where there is something to decide: Android 10 and later,
          // which is the only place a photograph arrives with its coordinates
          // taken out. Elsewhere the position is simply read, as it always was,
          // and a switch offering to turn on what is already on would be a
          // control that does nothing.
          if (ref.watch(photoLocationProvider).supported) ...[
            const Divider(),
            _SectionHeader(title: l10n.photosSection),
            const PhotoLocationSetting(),
          ],
          const Divider(),
          _SectionHeader(title: l10n.databaseSection),
          const _DatabaseTile(),
          if (_isDesktop) ...[
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: Text(l10n.dbOpen),
              subtitle: Text(l10n.dbOpenSubtitle),
              onTap: () => _openExisting(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.note_add_outlined),
              title: Text(l10n.dbNew),
              subtitle: Text(l10n.dbNewSubtitle),
              onTap: () => _createNew(context, ref),
            ),
            // Only desktop can be pointed away from the default location, so
            // only desktop can be sent back to it.
            ListTile(
              leading: const Icon(Icons.restart_alt),
              title: Text(l10n.dbReset),
              subtitle: Text(l10n.dbResetSubtitle),
              onTap: () => _reset(context, ref),
            ),
          ] else ...[
            // The location is fixed here, so "new" can only mean "empty" —
            // no path to choose, and nothing to fall back to, hence the
            // confirmation.
            ListTile(
              leading: const Icon(Icons.note_add_outlined),
              title: Text(l10n.dbNewEmpty),
              subtitle: Text(l10n.dbNewEmptySubtitle),
              onTap: () => _createEmpty(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.file_download_outlined),
              title: Text(l10n.dbImport),
              subtitle: Text(l10n.dbImportSubtitle),
              onTap: () => _import(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.file_upload_outlined),
              title: Text(l10n.dbExport),
              subtitle: Text(l10n.dbExportSubtitle),
              onTap: () => _export(context, ref),
            ),
          ],
          const Divider(),
          _SectionHeader(title: l10n.mapSection),
          const TileServerSettings(),
          const Divider(),
          _SectionHeader(title: l10n.connectionSearchSection),
          const TransitServerSettings(),
          const Divider(),
          _SectionHeader(title: l10n.routePlannerSection),
          const RoutingServerSettings(),
          const OverpassServerSettings(),
          const TerrainServerSettings(),
          const Divider(),
          // Attribution belongs where it outlives the search sheet: an imported
          // connection stays in the trip long after the search that found it.
          _SectionHeader(title: l10n.dataSourcesSection),
          const DataSourcesSettings(),
          const Divider(),
          _SectionHeader(title: l10n.aboutSection),
          const AboutSettings(),
        ],
      ),
    );
  }

  /// Holds on to what the sections below read, for as long as the screen is
  /// open.
  ///
  /// Every one of them watches an `autoDispose` stream, and a `ListView`
  /// unmounts a child once it has scrolled far enough past it — which drops the
  /// last listener, disposes the stream, and rebuilds that section from
  /// `AsyncLoading` when it comes back. Each section draws its "nothing here"
  /// row while loading, so six people collapse to one line and grow again a
  /// frame later.
  ///
  /// Below the viewport that is invisible. *Above* it, it is a jump of half a
  /// screen: the scroll offset is a number, so content above it getting taller
  /// means the same number now points further up the list — which is why this
  /// was only ever felt scrolling upwards, and always at the same place, where
  /// the four managed lists sit.
  ///
  /// Watching them here is the fix because the screen outlives its own
  /// scrolling: nothing a section needs can be disposed while the screen is on
  /// display. It is the arrangement `trip_checklists_section.dart` already
  /// leans on from the overview beneath it, done deliberately rather than by
  /// luck. The rebuild it costs is one the section was doing anyway.
  void _keepSectionsAlive(WidgetRef ref) {
    ref.watch(reasonRowsProvider);
    ref.watch(currenciesProvider);
    ref.watch(currencyCostCountsProvider);
    ref.watch(transportModesProvider);
    ref.watch(peopleRowsProvider);
    // Not a height any more — `_DatabaseTile` keeps its line's space — but
    // re-running a file stat and a count every time the tile is scrolled back
    // to is work for nothing.
    ref.watch(databaseStorageProvider);
  }

  // --- desktop: open / create in place ---

  Future<void> _openExisting(BuildContext context, WidgetRef ref) async {
    // Use file_selector (not file_picker) on desktop: its native GTK chooser
    // parents the dialog to the app window on Linux, so it opens in front
    // instead of behind. file_picker's XDG-portal path passes no parent handle.
    const typeGroup = XTypeGroup(label: 'SQLite', extensions: ['sqlite', 'db']);
    final file = await openFile(acceptedTypeGroups: [typeGroup]);
    final path = file?.path;
    if (path == null || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(databaseControllerProvider).openExisting(path),
      AppLocalizations.of(context).dbOpened,
    );
  }

  Future<void> _createNew(BuildContext context, WidgetRef ref) async {
    // file_selector parents the save dialog to the app window on Linux; see
    // _openExisting.
    final location = await getSaveLocation(suggestedName: kDatabaseFileName);
    final path = location?.path;
    if (path == null || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(databaseControllerProvider).createNew(path),
      AppLocalizations.of(context).dbCreated,
    );
  }

  // --- mobile & web: new / import / export ---

  Future<void> _createEmpty(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await _confirm(
      context,
      title: l10n.dbNewEmptyConfirmTitle,
      body: l10n.dbNewEmptyConfirmBody,
      action: l10n.dbNewEmptyAction,
    );
    if (!confirmed || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(databaseControllerProvider).createEmpty(),
      l10n.dbNewEmptyDone,
    );
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final file = await FilePicker.pickFile();
    if (file == null || !context.mounted) return;

    final confirmed = await _confirm(
      context,
      title: l10n.dbImportConfirmTitle,
      body: l10n.dbImportConfirmBody,
      action: l10n.dbImportAction,
    );
    if (!confirmed || !context.mounted) return;

    final controller = ref.read(databaseControllerProvider);
    await _run(context, ref, () async {
      if (kIsWeb) {
        // The web has no file paths, so hand over the bytes instead.
        await controller.importFromBytes(await file.readAsBytes());
      } else {
        await controller.importFrom(file.path!);
      }
    }, l10n.dbImported);
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    try {
      final bytes = await ref.read(databaseControllerProvider).exportBytes();
      if (!context.mounted) return;
      // The web storage key has no extension; the browser's download picker
      // requires one, so always suggest a `.sqlite` file name.
      final fileName = kDatabaseFileName.endsWith('.sqlite')
          ? kDatabaseFileName
          : '$kDatabaseFileName.sqlite';
      final saved = await saveBytesToFile(
        dialogTitle: l10n.dbExport,
        fileName: fileName,
        bytes: bytes,
        // What `FilePicker.saveFile` defaults to, kept explicit now that the
        // call goes through our own seam: on Android it is the type the
        // document picker is opened with, so it is not a formality.
        mimeType: 'application/octet-stream',
      );
      if (!saved || !context.mounted) return;
      _snack(context, l10n.dbExported);
    } catch (error) {
      if (context.mounted) _snack(context, l10n.dbError('$error'));
    }
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    await _run(
      context,
      ref,
      () => ref.read(databaseControllerProvider).resetToDefault(),
      AppLocalizations.of(context).dbResetDone,
    );
  }

  /// Asks before an irreversible swap of the whole database's contents.
  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  /// Runs [action], showing a success or error SnackBar.
  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
    String successMessage,
  ) async {
    try {
      await action();
      if (context.mounted) _snack(context, successMessage);
    } catch (error) {
      if (context.mounted) {
        _snack(context, AppLocalizations.of(context).dbError('$error'));
      }
    }
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
