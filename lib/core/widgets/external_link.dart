/// Opening a link that leaves the app — the data-source attribution under the
/// connection search, the repository and issue tracker in *About*, and the links
/// in a note.
///
/// One helper rather than one per caller, because the part that matters is the
/// failure: a link that silently refuses is worse than none, whether it was an
/// attribution the app owes or the address a bug report is meant to go to.
library;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';

/// Opens [url] in the platform's browser, telling the user when that fails
/// rather than leaving a tap that does nothing.
Future<void> openExternalLink(BuildContext context, String url) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  var opened = false;
  try {
    opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    opened = false;
  }
  if (opened) return;
  // A snackbar is drawn behind a sheet, so from inside one it is a dialog.
  if (context.mounted && ModalRoute.of(context) is PopupRoute) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.linkOpenFailed(url)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).okButtonLabel),
          ),
        ],
      ),
    );
    return;
  }
  messenger?.showSnackBar(SnackBar(content: Text(l10n.linkOpenFailed(url))));
}
