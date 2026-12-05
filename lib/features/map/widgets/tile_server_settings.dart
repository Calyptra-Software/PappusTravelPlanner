import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/text_prompt_dialog.dart';
import '../../../l10n/app_localizations.dart';
import '../basemap.dart';
import '../basemap_provider.dart';

/// An address of a tile server, as the settings show it for an example.
const String kTileServerExample = 'https://tiles.example.org/{z}/{x}/{y}.png';

/// The settings row for the user's own tile server: the address, a tap to
/// set or change it, and a way to remove it.
class TileServerSettings extends ConsumerWidget {
  const TileServerSettings({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(customTileServerProvider.notifier);
    final typed = await showTextPromptDialog(
      context,
      title: l10n.tileServer,
      label: l10n.routingServerAddress,
      hint: l10n.tileServerHint(kTileServerExample),
      initial: ref.read(customTileServerProvider)?.urlTemplate,
      confirmLabel: l10n.save,
      textCapitalization: TextCapitalization.none,
      keyboardType: TextInputType.url,
    );
    if (typed == null) return;
    // A field cleared removes the server, as the button beside it does.
    if (typed.trim().isEmpty) {
      await controller.set(null);
      return;
    }
    final template = parseTileTemplate(typed);
    if (template == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.tileServerInvalid(kTileServerExample))),
      );
      return;
    }
    await controller.set(template);
    // Set to be used: a server typed in and then still to be picked from
    // the map is a step nobody would guess.
    final custom = ref.read(customTileServerProvider);
    if (custom != null && context.mounted) {
      await ref.read(basemapProvider.notifier).set(custom);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final server = ref.watch(customTileServerProvider);
    return ListTile(
      leading: const Icon(Icons.map_outlined),
      title: Text(l10n.tileServer),
      subtitle: Text(
        server?.urlTemplate ?? l10n.tileServerNone,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      onTap: () => _edit(context, ref),
      trailing: server == null
          ? null
          : IconButton(
              icon: const Icon(Icons.close),
              tooltip: l10n.tileServerRemove,
              onPressed: () =>
                  ref.read(customTileServerProvider.notifier).set(null),
            ),
    );
  }
}
