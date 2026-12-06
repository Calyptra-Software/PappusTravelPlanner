import 'package:material_ui/material_ui.dart';

import '../../../core/format/date_format.dart';
import '../../../l10n/app_localizations.dart';

/// Picks the days a trip's statistics are narrowed to, from [days] (the trip's
/// days with an entry, earliest first). Opens with [selected] ticked, every day
/// when null.
///
/// Pops a [StatsDaysResult]: the ticked days, or null when every one of them is
/// ticked, which is the whole trip and is said as such. Any set of days, not a
/// range: the days worth counting apart (the ski days, the weekend) are rarely
/// next to each other.
class StatsDaysSheet extends StatefulWidget {
  const StatsDaysSheet({super.key, required this.days, this.selected});

  final List<DateTime> days;
  final Set<DateTime>? selected;

  @override
  State<StatsDaysSheet> createState() => _StatsDaysSheetState();
}

class _StatsDaysSheetState extends State<StatsDaysSheet> {
  late Set<DateTime> _draft = {...(widget.selected ?? widget.days)};

  bool get _all => widget.days.every(_draft.contains);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final localeName = Localizations.localeOf(context).languageCode;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.statsDaysTitle,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: _all
                        ? null
                        : () => setState(() => _draft = {...widget.days}),
                    child: Text(l10n.statsAllDays),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final day in widget.days)
                    FilterChip(
                      label: Text(formatDay(day, localeName)),
                      selected: _draft.contains(day),
                      onSelected: (on) => setState(
                        () => on ? _draft.add(day) : _draft.remove(day),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  // No day at all would be a statistic of nothing.
                  onPressed: _draft.isEmpty
                      ? null
                      : () => Navigator.of(
                          context,
                        ).pop(StatsDaysResult(_all ? null : {..._draft})),
                  child: Text(MaterialLocalizations.of(context).okButtonLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What [StatsDaysSheet] pops: a wrapper, because null is an answer (the whole
/// trip) and must be told apart from the sheet being dismissed.
final class StatsDaysResult {
  const StatsDaysResult(this.days);

  /// The ticked days, or null for every day.
  final Set<DateTime>? days;
}
