import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/date_format.dart';
import '../../../core/format/distance_total_format.dart';
import '../../../core/format/money_format.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../data/database/app_database.dart';
import '../../../l10n/app_localizations.dart';
import '../../itinerary/application/itinerary_providers.dart';
import '../../itinerary/application/transport_mode_providers.dart';
import '../../itinerary/transport_stats.dart';
import '../../itinerary/widgets/transport_mode.dart';
import '../../map/widgets/visited_countries_map.dart';
import '../../trips/application/stats_days_provider.dart';
import '../../trips/application/stats_trips_provider.dart';
import '../../trips/application/trip_providers.dart';
import '../../trips/trip_filter.dart';
import '../../trips/widgets/query_result_line.dart';
import '../../trips/widgets/trip_filter_sheet.dart';
import '../application/cost_providers.dart';
import '../application/currency_providers.dart';
import '../cost_reason_icons.dart';
import '../trip_stats.dart';
import 'cost_form_sheet.dart';
import 'stats_days_sheet.dart';

/// Which per-person figure the balances section shows.
enum _PersonView { paid, share, balances }

/// Statistics for a single trip, or — when [tripId] is null — pooled across all
/// trips: an expenses tab (category breakdown plus per-person paid totals and
/// settle-up balances, one section per currency) and a transport tab.
class TripStatsScreen extends ConsumerStatefulWidget {
  const TripStatsScreen({super.key, this.tripId});

  /// The trip to report on, or null for the all-trips overview.
  final int? tripId;

  @override
  ConsumerState<TripStatsScreen> createState() => _TripStatsScreenState();
}

class _TripStatsScreenState extends ConsumerState<TripStatsScreen> {
  /// The currency **code** whose section is on screen; null until the stats
  /// name one.
  String? _currency;
  _PersonView _personView = _PersonView.balances;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final localeName = Localizations.localeOf(context).languageCode;
    final tripId = widget.tripId;
    final allTrips = tripId == null;
    final trip = allTrips ? null : ref.watch(tripProvider(tripId)).value;
    // A single trip may be narrowed to some of its days; see statsDaysProvider.
    final days = allTrips ? null : ref.watch(statsDaysProvider(tripId));
    final statDays = allTrips
        ? const <DateTime>[]
        : ref.watch(statDaysProvider(tripId));
    final shown = allTrips ? null : ref.watch(shownTripStatsProvider(tripId));
    final TripStats stats = shown == null
        ? ref.watch(allTripsStatsProvider)
        : shown.stats;
    final transportStats = allTrips
        ? ref.watch(allTripsTransportStatsProvider)
        : ref.watch(shownTransportStatsProvider(tripId));
    final meName = ref.watch(mePersonProvider).value?.name;
    final book = ref.watch(currencyBookProvider);
    final accent = trip != null
        ? Color(trip.colorValue)
        : Theme.of(context).colorScheme.primary;
    // The all-trips reading has a filter of its own; see statsTripQueryProvider
    // for why it is neither the overview's nor remembered.
    final query = allTrips ? ref.watch(statsTripQueryProvider) : null;
    if (allTrips) {
      // Held for the filter sheet, which reads them when it opens.
      ref.watch(allParticipantsProvider);
      ref.watch(tagListProvider);
      ref.watch(routineListProvider);
    }

    // Keep the selected currency valid as data streams in.
    final currencies = [for (final c in stats.byCurrency) c.currency];
    final selected = currencies.contains(_currency)
        ? _currency!
        : (currencies.isEmpty ? null : currencies.first);
    final current = selected == null
        ? null
        : stats.byCurrency.firstWhere((c) => c.currency == selected);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(allTrips ? l10n.statsAllTripsTitle : l10n.statsTitle),
          actions: [
            if (query != null)
              IconButton(
                tooltip: l10n.filterTitle,
                icon: Badge.count(
                  count: query.activeFilterCount,
                  isLabelVisible: query.hasActiveFilters,
                  child: const Icon(Icons.tune),
                ),
                onPressed: () => _openFilters(query),
              ),
            if (tripId != null && statDays.length > 1)
              IconButton(
                tooltip: l10n.statsDaysTitle,
                icon: Badge(
                  isLabelVisible: days != null,
                  child: const Icon(Icons.date_range),
                ),
                onPressed: () => _openDays(tripId, statDays, days),
              ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.statsTabExpenses),
              Tab(text: l10n.statsTabTransport),
              Tab(text: l10n.statsTabCountries),
            ],
          ),
        ),
        body: _withCountLine(
          query,
          tripId == null || days == null
              ? null
              : QueryResultLine(
                  label: l10n.statsDaysMatching(
                    statDays.where(days.contains).length,
                    statDays.length,
                  ),
                  onClear: () => ref
                      .read(statsDaysProvider(tripId).notifier)
                      .setDays(null),
                ),
          TabBarView(
            children: [
              _expensesTab(
                context,
                l10n: l10n,
                localeName: localeName,
                accent: accent,
                meName: meName,
                currencies: currencies,
                selected: selected,
                current: current,
                currency: book.byCode(selected),
                narrowed: days != null,
                leftOut: shown?.leftOut ?? 0,
              ),
              _TransportTab(stats: transportStats, accent: accent),
              // Where the trips *were*, as an aggregate among aggregates: the
              // map answers "where did I go", this answers "how much have I
              // seen".
              VisitedCountriesMap(tripId: tripId, accent: accent),
            ],
          ),
        ),
      ),
    );
  }

  /// Puts the count line above the tabs on the all-trips reading, where it
  /// says for all three of them which trips they are about — "40 of 40 trips"
  /// included, so opening the screen says plainly that nothing is left out.
  ///
  /// A single trip has [daysLine] there instead, while it is narrowed to some
  /// of its days; unnarrowed it is plainly the whole trip and says nothing.
  Widget _withCountLine(TripQuery? query, Widget? daysLine, Widget tabs) {
    if (daysLine != null) {
      return Column(
        children: [
          daysLine,
          Expanded(child: tabs),
        ],
      );
    }
    if (query == null) return tabs;
    final l10n = AppLocalizations.of(context);
    final counted = ref.watch(statsTripsProvider).length;
    final total = ref.watch(allStatsTripsProvider).length;
    return Column(
      children: [
        QueryResultLine(
          label: l10n.tripsMatching(counted, total),
          onClear: query.hasActiveFilters
              ? () => ref
                    .read(statsTripQueryProvider.notifier)
                    .setQuery(query.clearedFilters())
              : null,
        ),
        Expanded(child: tabs),
      ],
    );
  }

  /// Picks the days the trip's statistics are narrowed to.
  Future<void> _openDays(
    int tripId,
    List<DateTime> statDays,
    Set<DateTime>? days,
  ) async {
    final result = await showAppSheet<StatsDaysResult>(
      context,
      builder: (_) => StatsDaysSheet(days: statDays, selected: days),
    );
    if (result != null && mounted) {
      ref.read(statsDaysProvider(tripId).notifier).setDays(result.days);
    }
  }

  /// The overview's filter sheet, less its sort: a sum has no order.
  ///
  /// The rosters are read here rather than watched in `build`, which is safe
  /// only because [build] watches them on this reading — a `ref.read` of an
  /// autoDispose provider nothing listens to comes back loading, and the sheet
  /// would open with no tags, no people and no routines to offer.
  Future<void> _openFilters(TripQuery query) async {
    final people =
        <int, Person>{
          for (final list
              in (ref.read(allParticipantsProvider).value ?? const {}).values)
            for (final person in list) person.id: person,
        }.values.toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    final updated = await showAppSheet<TripQuery>(
      context,
      builder: (_) => TripFilterSheet(
        query: query,
        people: people,
        tags: ref.read(tagListProvider).value ?? const [],
        routines: ref.read(routineListProvider).value ?? const [],
        showSort: false,
      ),
    );
    if (updated != null && mounted) {
      ref.read(statsTripQueryProvider.notifier).setQuery(updated);
    }
  }

  Widget _expensesTab(
    BuildContext context, {
    required AppLocalizations l10n,
    required String localeName,
    required Color accent,
    required String? meName,
    required List<String> currencies,
    required String? selected,
    required CurrencyStats? current,
    required CurrencyInfo? currency,
    required bool narrowed,
    required int leftOut,
  }) {
    // Said wherever the expenses are, the empty tab included: on days whose
    // spending was all booked to the trip, "no expenses" alone would be wrong.
    final leftOutNote = leftOut == 0
        ? null
        : l10n.statsTripCostsLeftOut(leftOut);
    if (current == null) {
      return _EmptyState(message: l10n.statsNoData, detail: leftOutNote);
    }
    // The balances are debts, and debts are settled for the trip, never for a
    // day: on some of its days they would be no debts at all, and a payment
    // recorded from them would be wrong. Who paid what, and whose share, stay.
    final personView = narrowed && _personView == _PersonView.balances
        ? _PersonView.paid
        : _personView;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (leftOutNote != null) ...[
          Text(
            leftOutNote,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (currencies.length > 1) ...[
          _CurrencySelector(
            currencies: currencies,
            selected: selected!,
            onChanged: (c) => setState(() => _currency = c),
          ),
          const SizedBox(height: 16),
        ],
        _SummaryStrip(
          stats: current,
          currency: currency,
          localeName: localeName,
        ),
        const SizedBox(height: 24),
        _SectionHeader(l10n.statsByCategory),
        const SizedBox(height: 12),
        _CategoryList(
          stats: current,
          currency: currency,
          accent: accent,
          localeName: localeName,
        ),
        // What came back from outside the group, by whom — the one figure the
        // all-trips reading adds up across trips for an employer's allowances.
        if (current.reimbursementsBySource.isNotEmpty) ...[
          const SizedBox(height: 24),
          _SectionHeader(l10n.statsReimbursedBy),
          const SizedBox(height: 12),
          _SourceList(
            stats: current,
            currency: currency,
            accent: accent,
            localeName: localeName,
          ),
        ],
        const SizedBox(height: 24),
        _SectionHeader(l10n.statsByPerson),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<_PersonView>(
            segments: [
              ButtonSegment(
                value: _PersonView.paid,
                label: Text(l10n.statsScopePaid),
              ),
              ButtonSegment(
                value: _PersonView.share,
                label: Text(l10n.statsScopeShare),
              ),
              if (!narrowed)
                ButtonSegment(
                  value: _PersonView.balances,
                  label: Text(l10n.statsScopeBalances),
                ),
            ],
            selected: {personView},
            onSelectionChanged: (s) => setState(() => _personView = s.first),
          ),
        ),
        const SizedBox(height: 12),
        switch (personView) {
          _PersonView.paid => _PersonAmountList(
            stats: current,
            currency: currency,
            accent: accent,
            localeName: localeName,
            meName: meName,
            amountOf: (p) => p.paidMinor,
          ),
          _PersonView.share => _PersonAmountList(
            stats: current,
            currency: currency,
            accent: accent,
            localeName: localeName,
            meName: meName,
            amountOf: (p) => p.shareMinor,
          ),
          _PersonView.balances => _BalancesSection(
            stats: current,
            currency: currency,
            localeName: localeName,
            meName: meName,
            // Booking a settlement writes to one trip, so it is offered on a
            // trip's statistics only — not on the pooled all-trips view.
            tripId: widget.tripId,
          ),
        },
      ],
    );
  }
}

class _CurrencySelector extends StatelessWidget {
  const _CurrencySelector({
    required this.currencies,
    required this.selected,
    required this.onChanged,
  });

  /// Currency codes, in the order the statistics report them.
  final List<String> currencies;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: SegmentedButton<String>(
        segments: [
          for (final c in currencies) ButtonSegment(value: c, label: Text(c)),
        ],
        selected: {selected},
        onSelectionChanged: (s) => onChanged(s.first),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({
    required this.stats,
    required this.currency,
    required this.localeName,
  });

  final CurrencyStats stats;

  /// The currency [stats] is in, resolved for its symbol. Null only while the
  /// currencies are still loading.
  final CurrencyInfo? currency;
  final String localeName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    // Split the total into paid/open percentages; the open share takes the
    // remainder so the two always add up to 100 (no rounding drift).
    final paidPercent = stats.totalMinor == 0
        ? 0
        : (stats.paidMinor * 100 / stats.totalMinor).round();
    final openPercent = stats.totalMinor == 0 ? 0 : 100 - paidPercent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              formatMoney(stats.totalMinor, currency, localeName),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              l10n.statsExpenses(stats.count),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              Icons.check_circle,
              size: 16,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Text(
              l10n.statsPaidAmount(
                formatMoney(stats.paidMinor, currency, localeName),
                paidPercent,
              ),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(width: 16),
            Icon(
              Icons.pending_outlined,
              size: 16,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              l10n.statsOpenAmount(
                formatMoney(stats.openMinor, currency, localeName),
                openPercent,
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
        if (stats.reimbursedMinor != 0) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                Icons.savings_outlined,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                l10n.statsReimbursedAmount(
                  formatMoney(stats.reimbursedMinor, currency, localeName),
                ),
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
    );
  }
}

class _CategoryList extends ConsumerWidget {
  const _CategoryList({
    required this.stats,
    required this.currency,
    required this.accent,
    required this.localeName,
  });

  final CurrencyStats stats;
  final CurrencyInfo? currency;
  final Color accent;
  final String localeName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final icons = ref.watch(reasonIconsProvider);
    return Column(
      children: [
        for (final cat in stats.byCategory)
          _BarRow(
            leading: Icon(
              iconForReason(icons[cat.reason]),
              size: 20,
              color: accent,
            ),
            label: cat.reason,
            trailing: formatMoney(cat.amountMinor, currency, localeName),
            secondary: '${(cat.fraction * 100).round()}%',
            fraction: cat.fraction,
            color: accent,
          ),
      ],
    );
  }
}

/// The reimbursements' sources — an employer, an insurer — as bars sized against
/// the largest. A source is nobody on the trip, so it has no person icon.
class _SourceList extends StatelessWidget {
  const _SourceList({
    required this.stats,
    required this.currency,
    required this.accent,
    required this.localeName,
  });

  final CurrencyStats stats;
  final CurrencyInfo? currency;
  final Color accent;
  final String localeName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sources = stats.reimbursementsBySource;
    final maxAmount = sources.fold<int>(
      0,
      (m, s) => s.amountMinor > m ? s.amountMinor : m,
    );
    return Column(
      children: [
        for (final source in sources)
          _BarRow(
            leading: Icon(Icons.savings_outlined, size: 20, color: accent),
            label: source.name.isEmpty ? l10n.statsNoSource : source.name,
            trailing: formatMoney(source.amountMinor, currency, localeName),
            fraction: maxAmount == 0 ? 0 : source.amountMinor / maxAmount,
            color: accent,
          ),
      ],
    );
  }
}

/// Per-person breakdown of a single figure ([amountOf]) — either what each
/// person paid or their share of the expenses — as bars sized against the
/// largest amount. Shared by the "Paid" and "Share" views.
class _PersonAmountList extends StatelessWidget {
  const _PersonAmountList({
    required this.stats,
    required this.currency,
    required this.accent,
    required this.localeName,
    required this.meName,
    required this.amountOf,
  });

  final CurrencyStats stats;
  final CurrencyInfo? currency;
  final Color accent;
  final String localeName;
  final String? meName;
  final int Function(PersonStat) amountOf;

  @override
  Widget build(BuildContext context) {
    final people = [...stats.byPerson]
      ..sort((a, b) => amountOf(b).compareTo(amountOf(a)));
    final maxAmount = people.fold<int>(
      0,
      (m, p) => amountOf(p) > m ? amountOf(p) : m,
    );
    return Column(
      children: [
        for (final person in people)
          _BarRow(
            leading: Icon(
              person.name == meName ? Icons.person : Icons.person_outline,
              size: 20,
            ),
            label: person.name,
            trailing: formatMoney(amountOf(person), currency, localeName),
            fraction: maxAmount == 0 ? 0 : amountOf(person) / maxAmount,
            color: accent,
          ),
      ],
    );
  }
}

class _BalancesSection extends StatelessWidget {
  const _BalancesSection({
    required this.stats,
    required this.currency,
    required this.localeName,
    required this.meName,
    this.tripId,
  });

  final CurrencyStats stats;
  final CurrencyInfo? currency;
  final String localeName;
  final String? meName;

  /// The trip a suggested payment would be recorded on, or null (the all-trips
  /// view) to only suggest.
  final int? tripId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final people = [...stats.byPerson]
      ..sort((a, b) => b.netMinor.compareTo(a.netMinor));
    // Green for positive (owed), red for negative (owes) — same hues as chips.
    final owedColor = theme.colorScheme.primary;
    final owesColor = theme.colorScheme.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final person in people)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(
                  person.name == meName ? Icons.person : Icons.person_outline,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person.name, style: theme.textTheme.bodyLarge),
                      // What the balance already accounts for in settlements,
                      // so a figure that no expense explains still adds up.
                      if (person.settledMinor != 0)
                        Text(
                          person.settledMinor > 0
                              ? l10n.statsSettlementSent(
                                  formatMoney(
                                    person.settledMinor,
                                    currency,
                                    localeName,
                                  ),
                                )
                              : l10n.statsSettlementReceived(
                                  formatMoney(
                                    -person.settledMinor,
                                    currency,
                                    localeName,
                                  ),
                                ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      // What the balance leaves out because somebody paid
                      // without wanting it back: a share that was the
                      // person's, yet shows up in no debt.
                      for (final line in [
                        if (person.invitedMinor != 0)
                          l10n.statsInvitedTo(
                            formatMoney(
                              person.invitedMinor,
                              currency,
                              localeName,
                            ),
                          ),
                        if (person.hostedMinor != 0)
                          l10n.statsInvitedOthers(
                            formatMoney(
                              person.hostedMinor,
                              currency,
                              localeName,
                            ),
                          ),
                      ])
                        Text(
                          line,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      // A reimbursement moves no balance, so the figure on the
                      // right does not explain it; this line says what the
                      // share came to once it came back.
                      if (person.reimbursedMinor != 0)
                        Text(
                          l10n.statsReimbursementLine(
                            formatMoney(
                              person.shareMinor,
                              currency,
                              localeName,
                            ),
                            formatMoney(
                              person.reimbursedMinor,
                              currency,
                              localeName,
                            ),
                            formatMoney(
                              person.borneMinor - person.reimbursedMinor,
                              currency,
                              localeName,
                            ),
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  person.netMinor == 0
                      ? l10n.statsEven
                      : '${person.netMinor > 0 ? l10n.statsGetsBack : l10n.statsOwes} '
                            '${formatMoney(person.netMinor.abs(), currency, localeName)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: person.netMinor == 0
                        ? theme.colorScheme.onSurfaceVariant
                        : (person.netMinor > 0 ? owedColor : owesColor),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        _SectionHeader(l10n.statsSettleUp),
        const SizedBox(height: 8),
        if (stats.settlements.isEmpty)
          Text(
            l10n.statsSettledUp,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final t in stats.settlements)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.arrow_forward,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(l10n.statsTransfer(t.from, t.to))),
                  Text(
                    formatMoney(t.amountMinor, currency, localeName),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  // Books the suggestion as a settlement that actually happened
                  // — the sheet opens prefilled, so it stays a decision the
                  // user confirms rather than one the list makes for them.
                  if (tripId != null) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => showTransferFormSheet(
                        context,
                        tripId: tripId!,
                        amountMinor: t.amountMinor,
                        currencyId: currency?.id,
                        from: t.from,
                        to: t.to,
                      ),
                      child: Text(l10n.statsRecordSettlement),
                    ),
                  ],
                ],
              ),
            ),
      ],
    );
  }
}

/// Which time axis the transport breakdown reports — the plan, or what actually
/// happened.
enum _TransportView { planned, actual }

/// Per-mode transport breakdown: a summary of total legs, time and distance,
/// then each [TransportMode] with its leg count, total time and distance stacked
/// as bars, and its climb where its lines carry heights. A planned/actual toggle
/// swaps the legs and time between the plan and what was recorded — the
/// transport mirror of the expense tab. Distance has one answer per leg and does
/// not move with the toggle. See [computeTransportStats].
class _TransportTab extends StatefulWidget {
  const _TransportTab({required this.stats, required this.accent});

  final TransportStats stats;
  final Color accent;

  @override
  State<_TransportTab> createState() => _TransportTabState();
}

class _TransportTabState extends State<_TransportTab> {
  _TransportView _view = _TransportView.planned;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final stats = widget.stats;
    if (stats.isEmpty) return _EmptyState(message: l10n.statsNoTransport);

    // The selected axis picks each mode's count and time; the largest of each
    // across modes sizes its column of bars. Order stays by leg usage so the
    // list doesn't reshuffle when the axis changes.
    final actual = _view == _TransportView.actual;
    int countOf(TransportModeStat m) => actual ? m.actualCount : m.legs;
    int timeOf(TransportModeStat m) =>
        actual ? m.actualMinutes : m.plannedMinutes;
    final maxCount = stats.byMode.fold<int>(
      0,
      (m, s) => countOf(s) > m ? countOf(s) : m,
    );
    final maxTime = stats.byMode.fold<int>(
      0,
      (m, s) => timeOf(s) > m ? timeOf(s) : m,
    );
    final totalCount = actual ? stats.totalActualCount : stats.totalLegs;
    final totalTime = actual
        ? stats.totalActualMinutes
        : stats.totalPlannedMinutes;
    final localeName = Localizations.localeOf(context).languageCode;
    final totalMeters = stats.totalMeters;
    final maxMeters = stats.byMode.fold<double>(
      0,
      (m, s) => s.meters > m ? s.meters : m,
    );
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              l10n.statsLegs(totalCount),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              l10n.statsTotalTime(formatDurationHm(totalTime)),
              style: muted,
            ),
          ],
        ),
        if (totalMeters > 0) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                formatDistanceTotal(totalMeters, localeName),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (stats.totalChordMeters > 0)
                Text(
                  l10n.statsChordShare(
                    formatDistanceTotal(stats.totalChordMeters, localeName),
                  ),
                  style: muted,
                ),
            ],
          ),
        ],
        if (stats.totalUnmeasuredLegs > 0) ...[
          const SizedBox(height: 4),
          Text(
            l10n.statsUnmeasuredLegs(stats.totalUnmeasuredLegs),
            style: muted,
          ),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<_TransportView>(
            segments: [
              ButtonSegment(
                value: _TransportView.planned,
                label: Text(l10n.plannedTimes),
              ),
              ButtonSegment(
                value: _TransportView.actual,
                label: Text(l10n.actualTimes),
              ),
            ],
            selected: {_view},
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
        ),
        const SizedBox(height: 24),
        _SectionHeader(l10n.statsByMode),
        const SizedBox(height: 4),
        for (final mode in stats.byMode)
          _TransportModeRow(
            mode: mode.mode,
            legs: countOf(mode),
            minutes: timeOf(mode),
            legsFraction: maxCount == 0 ? 0 : countOf(mode) / maxCount,
            timeFraction: maxTime == 0 ? 0 : timeOf(mode) / maxTime,
            distance: totalMeters > 0 ? mode : null,
            distanceFraction: maxMeters == 0 ? 0 : mode.meters / maxMeters,
            localeName: localeName,
            accent: widget.accent,
          ),
      ],
    );
  }
}

/// One mode's row in the transport breakdown: its icon and name, with the leg
/// count, total time and distance stacked underneath as labelled bars, and a
/// line saying how much of the distance is straight-line and what it climbed.
class _TransportModeRow extends ConsumerWidget {
  const _TransportModeRow({
    required this.mode,
    required this.legs,
    required this.minutes,
    required this.legsFraction,
    required this.timeFraction,
    required this.distance,
    required this.distanceFraction,
    required this.localeName,
    required this.accent,
  });

  /// The mode's row id (`TransportModes.id`), resolved to icon/label here.
  final int mode;
  final int legs;
  final int minutes;
  final double legsFraction;
  final double timeFraction;

  /// The mode's figures, read for its distance and climb; null while no leg of
  /// any mode has a distance, so a trip without positions shows no empty bar.
  final TransportModeStat? distance;
  final double distanceFraction;
  final String localeName;
  final Color accent;

  /// What qualifies the distance bar: how much of it is straight-line, and the
  /// climb with how much of the distance it covers when that is not all of it.
  String? _details(AppLocalizations l10n) {
    final stat = distance;
    if (stat == null) return null;
    String km(double meters) => formatDistanceTotal(meters, localeName);
    final parts = [
      if (stat.chordMeters > 0) l10n.statsChordShare(km(stat.chordMeters)),
      if (stat.ascent > 0 || stat.descent > 0)
        l10n.statsClimb(
          formatHeightTotal(stat.ascent, localeName),
          formatHeightTotal(stat.descent, localeName),
        ),
      // Compared as printed: a difference too small to show is not a gap.
      if (stat.climbedMeters > 0 && km(stat.climbedMeters) != km(stat.meters))
        l10n.statsClimbCoverage(km(stat.climbedMeters), km(stat.meters)),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final modeRow = ref.watch(transportModesByIdProvider)[mode];
    final stat = distance;
    final details = _details(l10n);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            modeRow?.icon ?? kDefaultTransportModeIcon,
            size: 20,
            color: accent,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  modeRow?.label(l10n) ?? l10n.modeOther,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                _MetricBar(
                  caption: l10n.statsScopeLegs,
                  value: '$legs',
                  fraction: legsFraction,
                  color: accent,
                ),
                const SizedBox(height: 6),
                _MetricBar(
                  caption: l10n.statsScopeTime,
                  value: formatDurationHm(minutes),
                  fraction: timeFraction,
                  color: accent,
                ),
                if (stat != null) ...[
                  const SizedBox(height: 6),
                  _MetricBar(
                    caption: l10n.statsScopeDistance,
                    // A mode none of whose legs could be measured has no
                    // distance, which is not the same as none at all.
                    value: stat.unmeasuredLegs == stat.legs
                        ? '–'
                        : formatDistanceTotal(stat.meters, localeName),
                    fraction: distanceFraction,
                    color: accent,
                  ),
                ],
                if (details != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    details,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A captioned proportional bar with a trailing value — one line of a
/// [_TransportModeRow] (its legs, time or distance).
class _MetricBar extends StatelessWidget {
  const _MetricBar({
    required this.caption,
    required this.value,
    required this.fraction,
    required this.color,
  });

  final String caption;
  final String value;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Row(
      children: [
        SizedBox(
          width: 76,
          child: Text(
            caption,
            style: muted,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: color.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// A label with a proportional bar underneath and a trailing value; the shared
/// row for the category and paid breakdowns.
class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.leading,
    required this.label,
    required this.trailing,
    required this.fraction,
    required this.color,
    this.secondary,
  });

  final Widget leading;
  final String label;
  final String trailing;
  final String? secondary;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (secondary != null) ...[
                      Text(
                        secondary!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      trailing,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: fraction.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: color.withValues(alpha: 0.12),
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message, this.detail});
  final String message;

  /// A second, quieter line qualifying [message], if any.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bar_chart,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 8),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
