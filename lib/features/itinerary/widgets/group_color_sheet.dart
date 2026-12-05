import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../l10n/app_localizations.dart';
import '../../map/widgets/item_color_field.dart';

/// The one color a run's members share on the map, or [mixed] when they do not
/// agree. [value] is null both for "all in the trip's accent" and when mixed.
typedef SharedColor = ({int? value, bool mixed});

/// Reads the members' map colors as one: the color they all have, or mixed.
SharedColor sharedColor(Iterable<int?> colors) {
  final distinct = colors.toSet();
  if (distinct.length > 1) return (value: null, mixed: true);
  return (value: distinct.firstOrNull, mixed: false);
}

/// Opens the map color of a whole run, from the menu on its label.
///
/// It writes every member's own color (`setGroupColor`) rather than a color of
/// the group's: the color stays a property of the entry, so each member can
/// still be given its own afterwards. [colors] are the members' colors as the
/// run shows them now.
Future<void> showGroupColorSheet(
  BuildContext context, {
  required int groupId,
  required int tripId,
  required Iterable<int?> colors,
}) => showAppSheet<void>(
  context,
  builder: (_) =>
      _GroupColorSheet(groupId: groupId, tripId: tripId, initial: colors),
);

class _GroupColorSheet extends ConsumerStatefulWidget {
  const _GroupColorSheet({
    required this.groupId,
    required this.tripId,
    required this.initial,
  });

  final int groupId;
  final int tripId;
  final Iterable<int?> initial;

  @override
  ConsumerState<_GroupColorSheet> createState() => _GroupColorSheetState();
}

class _GroupColorSheetState extends ConsumerState<_GroupColorSheet> {
  // Held here rather than read back from the database: after the first pick
  // every member has the color just written, so the sheet knows the answer, and
  // a swatch that stayed unmarked after being tapped would look like a miss.
  late SharedColor _color = sharedColor(widget.initial);

  void _set(int? colorValue) {
    setState(() => _color = (value: colorValue, mixed: false));
    ref.read(repositoryProvider).setGroupColor(widget.groupId, colorValue);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: SingleChildScrollView(
          // Written as it is picked, like the marker's sheet: there is nothing
          // to confirm, and a member's own form can change it again.
          child: ItemColorField(
            tripId: widget.tripId,
            value: _color.value,
            mixed: _color.mixed,
            hint: _color.mixed
                ? '${l10n.groupMapColorHint} ${l10n.groupMapColorMixed}'
                : l10n.groupMapColorHint,
            onChanged: _set,
          ),
        ),
      ),
    );
  }
}
