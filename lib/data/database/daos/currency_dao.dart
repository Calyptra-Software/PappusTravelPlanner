import 'package:drift/drift.dart';

import '../../../core/format/civil_date.dart';
import '../app_database.dart';
import '../tables.dart';

part 'currency_dao.g.dart';

/// Thrown when a currency cannot be deleted because something still depends on
/// it: an expense is recorded in it, or it is the base every rate is expressed
/// in. Carries which of the two it is so the UI can say so.
class CurrencyInUseException implements Exception {
  const CurrencyInUseException.costs(this.costCount) : isBase = false;
  const CurrencyInUseException.base() : costCount = 0, isBase = true;

  /// How many expenses still use the currency (0 when [isBase] is the reason).
  final int costCount;

  /// Whether the currency is the base one.
  final bool isBase;

  @override
  String toString() => isBase
      ? 'The base currency cannot be deleted.'
      : 'Still used by $costCount expense(s).';
}

/// Manages the reusable list of currencies: the built-ins the database is seeded
/// with plus any the user adds, which one is the **base**, and the exchange rate
/// of each of the others against it. The money counterpart to `TransportModeDao`.
///
/// Rates are stored one-per-currency against the base rather than as an N×N
/// table: a pair's rate is then always derivable (`a → b` is `a → base → b`) and
/// there is no way to enter a set of rates that contradicts itself.
@DriftAccessor(tables: [Currencies, Costs])
class CurrencyDao extends DatabaseAccessor<AppDatabase>
    with _$CurrencyDaoMixin {
  CurrencyDao(super.db);

  /// All currencies in display order (then by id, so ties are stable). Feeds the
  /// expense form's picker, the settings list, and every total's ordering.
  Stream<List<CurrencyRow>> watchCurrencies() {
    return (select(currencies)..orderBy([
          (c) => OrderingTerm(expression: c.sortOrder),
          (c) => OrderingTerm(expression: c.id),
        ]))
        .watch();
  }

  /// All currencies in display order, read once.
  Future<List<CurrencyRow>> allCurrencies() {
    return (select(currencies)..orderBy([
          (c) => OrderingTerm(expression: c.sortOrder),
          (c) => OrderingTerm(expression: c.id),
        ]))
        .get();
  }

  /// Adds a currency, appended after the current ones. [rate] is what one of
  /// its units is worth in the base currency (see [Currencies.rate]); leaving
  /// it null means "not known yet". Returns its new id.
  Future<int> addCurrency({
    required String code,
    required String symbol,
    double? rate,
  }) async {
    final order = await _nextSortOrder();
    return into(currencies).insert(
      CurrenciesCompanion.insert(
        code: code,
        symbol: symbol,
        rate: Value(rate),
        sortOrder: Value(order),
      ),
    );
  }

  /// Edits a currency's code and symbol. The rate is set separately (see
  /// [setRate]) because changing what a currency *is called* and changing what
  /// it is *worth* are different edits.
  Future<void> editCurrency(int id, {String? code, String? symbol}) {
    return (update(currencies)..where((c) => c.id.equals(id))).write(
      CurrenciesCompanion(
        code: code == null ? const Value.absent() : Value(code),
        symbol: symbol == null ? const Value.absent() : Value(symbol),
      ),
    );
  }

  /// Sets what one unit of [id] is worth in the base currency, as typed by the
  /// user. Null clears the rate back to "not known". Either way the rate is no
  /// longer a fetched one, so its date goes too. A no-op on the base currency
  /// itself, whose rate is 1 by definition.
  Future<void> setRate(int id, double? rate) async {
    final row = await (select(
      currencies,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    if (row == null || row.isBase) return;
    await (update(currencies)..where((c) => c.id.equals(id))).write(
      CurrenciesCompanion(rate: Value(rate), rateDate: const Value(null)),
    );
  }

  /// Writes rates fetched from a server: [rates] maps a code to what one unit
  /// is worth in [baseCode] and the day the server's source published it.
  ///
  /// Only currencies the database has are written, and never the base itself.
  /// Nothing is written when [baseCode] is no longer the base, since the
  /// rates were asked for against it and would misprice everything against
  /// another one: the base can move while the request is under way. Returns
  /// the codes that were written, or null when the base had moved.
  Future<Set<String>?> applyFetchedRates(
    String baseCode,
    Map<String, ({double rate, DateTime date})> rates,
  ) {
    return transaction(() async {
      final rows = await select(currencies).get();
      final base = rows.where((c) => c.isBase).firstOrNull;
      if (base == null || base.code != baseCode) return null;
      final written = <String>{};
      for (final row in rows) {
        final fetched = rates[row.code];
        if (row.isBase || fetched == null) continue;
        await (update(currencies)..where((c) => c.id.equals(row.id))).write(
          CurrenciesCompanion(
            rate: Value(fetched.rate),
            rateDate: Value(normalizeDay(fetched.date)),
          ),
        );
        written.add(row.code);
      }
      return written;
    });
  }

  /// Makes [id] the base currency, re-expressing every rate against it.
  ///
  /// Rates are relative, so moving the base has to move them all: a currency
  /// worth `r` old-base units is worth `r / newBaseRate` new-base ones. When the
  /// new base has no rate of its own there is nothing to divide by — the other
  /// currencies' rates say nothing about it — so they are cleared rather than
  /// left pointing at a base that is gone. [rebaseClearsRates] answers that
  /// question up front so the UI can warn first.
  Future<void> setBase(int id) async {
    await transaction(() async {
      final rows = await select(currencies).get();
      final target = rows.where((c) => c.id == id).firstOrNull;
      if (target == null || target.isBase) return;
      final divisor = target.rate;

      for (final row in rows) {
        final isNewBase = row.id == id;
        final rate = isNewBase ? 1.0 : _rebase(_effectiveRate(row), divisor);
        await (update(currencies)..where((c) => c.id.equals(row.id))).write(
          CurrenciesCompanion(
            isBase: Value(isNewBase),
            rate: Value(rate),
            rateDate: Value(
              isNewBase || rate == null ? null : _rebasedDate(row, target),
            ),
          ),
        );
      }
    });
  }

  /// Whether making [id] the base would discard rates the user entered — which
  /// it does exactly when [id] has no rate to divide them by *and* some other
  /// currency has one to lose. See [setBase].
  ///
  /// The current base is not counted among those: its stored 1 is what "base"
  /// means, not a rate anyone typed, so moving away from a base nothing else is
  /// priced against loses nothing worth warning about.
  Future<bool> rebaseClearsRates(int id) async {
    final row = await (select(
      currencies,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    if (row == null || row.isBase) return false;
    if (row.rate != null) return false;
    final others =
        await (select(currencies)..where(
              (c) =>
                  c.rate.isNotNull() &
                  c.id.equals(id).not() &
                  c.isBase.equals(false),
            ))
            .get();
    return others.isNotEmpty;
  }

  /// A row's rate against the current base, treating the base's own as 1.
  double? _effectiveRate(CurrencyRow row) => row.isBase ? 1 : row.rate;

  /// `rate / divisor`, or null when either side is unknown.
  double? _rebase(double? rate, double? divisor) {
    if (rate == null || divisor == null || divisor <= 0) return null;
    return rate / divisor;
  }

  /// The date of [row]'s rate once re-expressed against [newBase]: it is made
  /// of both rates, so it is as old as the older of the two, and typed by hand
  /// (null) if either was. The old base's rate is 1 by definition and so
  /// carries no date of its own: it takes [newBase]'s.
  DateTime? _rebasedDate(CurrencyRow row, CurrencyRow newBase) {
    final divisorDate = newBase.rateDate;
    if (divisorDate == null) return null;
    if (row.isBase) return divisorDate;
    final own = row.rateDate;
    if (own == null) return null;
    return own.isBefore(divisorDate) ? own : divisorDate;
  }

  /// Deletes a currency. Throws [CurrencyInUseException] if it is the base or
  /// any expense is still recorded in it — an amount cannot be left without a
  /// currency, so there is nothing sensible to do but refuse.
  Future<void> deleteCurrency(int id) async {
    final row = await (select(
      currencies,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    if (row == null) return;
    if (row.isBase) throw const CurrencyInUseException.base();
    final used = await countCosts(id);
    if (used > 0) throw CurrencyInUseException.costs(used);
    await (delete(currencies)..where((c) => c.id.equals(id))).go();
  }

  /// How many expenses are recorded in the currency [id].
  Future<int> countCosts(int id) async {
    final count = costs.id.count();
    final row =
        await (selectOnly(costs)
              ..addColumns([count])
              ..where(costs.currency.equals(id)))
            .getSingle();
    return row.read(count) ?? 0;
  }

  /// How many expenses are recorded in each currency, keyed by currency id.
  /// Currencies nothing uses are absent. Lets the settings list say which rows
  /// can still be deleted without a query apiece.
  Stream<Map<int, int>> watchCostCounts() {
    final count = costs.id.count();
    final query = selectOnly(costs)
      ..addColumns([costs.currency, count])
      ..groupBy([costs.currency]);
    return query.watch().map((rows) {
      final byCurrency = <int, int>{};
      for (final row in rows) {
        final id = row.read(costs.currency);
        if (id == null) continue;
        byCurrency[id] = row.read(count) ?? 0;
      }
      return byCurrency;
    });
  }

  /// Writes a new order, given the currency ids top-to-bottom.
  Future<void> reorderCurrencies(List<int> orderedIds) {
    return transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        await (update(currencies)..where((c) => c.id.equals(orderedIds[i])))
            .write(CurrenciesCompanion(sortOrder: Value(i)));
      }
    });
  }

  /// Seeds one row per built-in [Currency], skipping any already present
  /// (matched by `code`). Inserted in enum order so a fresh row's id is its enum
  /// index + 1 — the fact the v23 migration relies on to repoint every existing
  /// cost's stored enum index onto its new row. The first built-in becomes the
  /// base (rate 1); the rest start with no rate, because the app has no way to
  /// know one and a made-up rate is worse than none. Run on database creation
  /// and on the v23 upgrade.
  Future<void> seedBuiltinCurrencies() async {
    for (final currency in Currency.values) {
      final isBase = currency == Currency.values.first;
      await into(currencies).insert(
        CurrenciesCompanion.insert(
          code: currency.code,
          symbol: currency.symbol,
          rate: Value(isBase ? 1.0 : null),
          isBase: Value(isBase),
          sortOrder: Value(currency.index),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  Future<int> _nextSortOrder() async {
    final maxOrder = currencies.sortOrder.max();
    final row = await (selectOnly(
      currencies,
    )..addColumns([maxOrder])).getSingle();
    return (row.read(maxOrder) ?? -1) + 1;
  }
}
