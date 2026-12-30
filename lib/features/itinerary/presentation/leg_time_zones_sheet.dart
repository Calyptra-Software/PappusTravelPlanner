import 'package:material_ui/material_ui.dart';

import '../../../core/format/date_format.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../l10n/app_localizations.dart';
import '../time_zone_catalog.dart';

/// The IANA names of the time zones at a leg's two ends.
typedef LegZones = ({String from, String to});

/// Asks which time zones a leg departs and arrives in, starting from [initial].
/// Resolves to the zones applied, or null when the sheet was dismissed.
///
/// [fromName] and [toName] say where a zone of [initial] was read from (a stop,
/// say). They are shown for it instead of the zone's own city, since the router
/// may call Stockholm's zone Berlin's. [preview] is the leg's times and duration
/// with the zones chosen, and [departure] when it leaves, for the zones' offsets.
Future<LegZones?> showLegTimeZonesSheet(
  BuildContext context, {
  required LegZones initial,
  required String? Function(LegZones zones) preview,
  required DateTime Function(LegZones zones) departure,
  String? fromName,
  String? toName,
  List<String> usedZones = const [],
}) => showAppSheet<LegZones>(
  context,
  builder: (context) => _LegTimeZonesSheet(
    initial: initial,
    preview: preview,
    departure: departure,
    fromName: fromName,
    toName: toName,
    usedZones: usedZones,
  ),
);

/// Asks for one time zone, by city or country. [usedZones] are offered first,
/// and [at] is when their offsets are read.
Future<String?> pickTimeZone(
  BuildContext context, {
  required String title,
  required DateTime at,
  String? selected,
  List<String> usedZones = const [],
}) => showAppSheet<String>(
  context,
  builder: (context) => _TimeZonePicker(
    title: title,
    at: at,
    selected: selected,
    usedZones: usedZones,
  ),
);

class _LegTimeZonesSheet extends StatefulWidget {
  const _LegTimeZonesSheet({
    required this.initial,
    required this.preview,
    required this.departure,
    required this.fromName,
    required this.toName,
    required this.usedZones,
  });

  final LegZones initial;
  final String? Function(LegZones zones) preview;
  final DateTime Function(LegZones zones) departure;
  final String? fromName;
  final String? toName;
  final List<String> usedZones;

  @override
  State<_LegTimeZonesSheet> createState() => _LegTimeZonesSheetState();
}

class _LegTimeZonesSheetState extends State<_LegTimeZonesSheet> {
  late LegZones _zones = widget.initial;

  /// What each end is called for as long as its zone is the initial one.
  late String? _fromName = widget.fromName;
  late String? _toName = widget.toName;

  Future<void> _pick({required bool from}) async {
    final l10n = AppLocalizations.of(context);
    final picked = await pickTimeZone(
      context,
      title: from ? l10n.timeZoneFrom : l10n.timeZoneTo,
      at: widget.departure(_zones),
      selected: from ? _zones.from : _zones.to,
      usedZones: widget.usedZones,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (from) {
        if (picked != _zones.from) _fromName = null;
        _zones = (from: picked, to: _zones.to);
      } else {
        if (picked != _zones.to) _toName = null;
        _zones = (from: _zones.from, to: picked);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final at = widget.departure(_zones);
    final preview = widget.preview(_zones);

    Widget end({required bool from}) {
      final zone = from ? _zones.from : _zones.to;
      final name = from ? _fromName : _toName;
      final offset = timeZoneOffsetAt(zone, at);
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: Icon(from ? Icons.trip_origin : Icons.place),
        title: Text(name ?? timeZoneCity(zone, language)),
        subtitle: Text(
          [
            from ? l10n.timeDeparts : l10n.timeArrives,
            if (offset != null) formatUtcOffset(offset),
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _pick(from: from),
      );
    }

    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.only(
          top: 4,
          bottom: 16 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(l10n.timeZones, style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: 8),
            end(from: true),
            end(from: false),
            if (preview != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(preview, style: theme.textTheme.bodyLarge),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_zones),
                    child: Text(l10n.timeZonesApply),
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

class _TimeZonePicker extends StatefulWidget {
  const _TimeZonePicker({
    required this.title,
    required this.at,
    required this.selected,
    required this.usedZones,
  });

  final String title;
  final DateTime at;
  final String? selected;
  final List<String> usedZones;

  @override
  State<_TimeZonePicker> createState() => _TimeZonePickerState();
}

class _TimeZonePickerState extends State<_TimeZonePicker> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final media = MediaQuery.of(context);
    final query = _controller.text.trim();
    final matches = searchTimeZones(query, language);
    // Like the all-zones list below it, a shortcut for a query not typed yet.
    final used = query.isEmpty ? widget.usedZones : const <String>[];

    Widget tile(String zone) {
      final offset = timeZoneOffsetAt(zone, widget.at);
      final country = catalogTimeZone(zone)?.country.name(language);
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        title: Text(timeZoneCity(zone, language)),
        subtitle: Text(
          [?country, if (offset != null) formatUtcOffset(offset)].join(' · '),
        ),
        selected: zone == widget.selected,
        trailing: zone == widget.selected ? const Icon(Icons.check) : null,
        onTap: () => Navigator.of(context).pop(zone),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(widget.title, style: theme.textTheme.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: l10n.timeZoneSearch,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (query.isNotEmpty && matches.length == 1) {
                  Navigator.of(context).pop(matches.single.id);
                }
              },
            ),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                if (used.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: Text(
                        l10n.timeZonesUsed,
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                  ),
                  SliverList.list(children: [for (final z in used) tile(z)]),
                  const SliverToBoxAdapter(child: Divider()),
                ],
                if (matches.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(l10n.timeZoneNoMatch),
                    ),
                  ),
                SliverList.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, i) => tile(matches[i].id),
                ),
                SliverPadding(
                  padding: EdgeInsets.only(bottom: 12 + media.padding.bottom),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
