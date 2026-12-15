import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info.dart';
import '../../../core/format/money_format.dart';
import '../../../core/providers.dart';
import '../../../core/settings/server_setting.dart';
import '../../../data/database/app_database.dart';
import '../data/exchange_rate_client.dart';

export '../../../core/settings/server_setting.dart';

/// The managed currencies in display order — the built-ins plus any the user
/// added. Feeds the expense form's picker and the settings list.
final currenciesProvider = StreamProvider.autoDispose<List<CurrencyRow>>((ref) {
  return ref.watch(repositoryProvider).watchCurrencies();
});

/// The same currencies as the pure [CurrencyBook] everything that prints or
/// converts money reads. [CurrencyBook.empty] until the stream first resolves,
/// which formats amounts without a symbol rather than throwing.
final currencyBookProvider = Provider.autoDispose<CurrencyBook>((ref) {
  final rows = ref.watch(currenciesProvider).value;
  if (rows == null) return CurrencyBook.empty;
  return CurrencyBook.fromRows(rows);
});

/// How many expenses are recorded in each currency, keyed by currency id. Lets
/// the settings list show which currencies are still in use — and so cannot be
/// deleted — without a query per row.
final currencyCostCountsProvider = StreamProvider.autoDispose<Map<int, int>>((
  ref,
) {
  return ref.watch(repositoryProvider).watchCurrencyCostCounts();
});

/// The Frankfurter server the rates are fetched from, remembered across
/// launches: [kFrankfurterUrl] unless the user set another, such as their own.
/// A setting of the device like the routing servers, so it stays out of the
/// database and out of a `.tpt`.
final exchangeRateServerProvider =
    NotifierProvider<ServerSettingController, Uri>(
      () => ServerSettingController(
        key: 'exchange_rate_server',
        fallback: kFrankfurterUrl,
        defaultPath: kFrankfurterPath,
      ),
    );

/// The client fetching rates from [exchangeRateServerProvider]. It holds an
/// HTTP client, so it lives for the app session and is closed on dispose.
///
/// It is only ever called from [CurrencyController.fetchRates], on a press:
/// no provider builds on it, so nothing asks the server again by itself.
final exchangeRateClientProvider = Provider<ExchangeRateClient>((ref) {
  final client = ExchangeRateClient(
    server: ref.watch(exchangeRateServerProvider),
    userAgent: buildUserAgent(ref.watch(appVersionProvider)),
    // Not from the web build: see [BrouterRouteEngine.sendUserAgent].
    sendUserAgent: !kIsWeb,
  );
  ref.onDispose(client.close);
  return client;
});

/// What [CurrencyController.fetchRates] did: the codes it wrote a rate for,
/// and the currencies the server has no rate for, which keep theirs.
typedef RateFetchResult = ({Set<String> updated, List<String> missing});

final currencyControllerProvider = Provider<CurrencyController>(
  (ref) => CurrencyController(ref),
);

/// Add/edit/re-rate/rebase/reorder/delete for the currencies managed in
/// settings — the money counterpart to `TransportModeController`.
class CurrencyController {
  CurrencyController(this._ref);
  final Ref _ref;

  Future<int> addCurrency({
    required String code,
    required String symbol,
    double? rate,
  }) => _ref
      .read(repositoryProvider)
      .addCurrency(code: code, symbol: symbol, rate: rate);

  Future<void> editCurrency(int id, {String? code, String? symbol}) => _ref
      .read(repositoryProvider)
      .editCurrency(id, code: code, symbol: symbol);

  /// Sets what one unit of the currency is worth in the base one (see
  /// `Currencies.rate`); null clears it back to "not known".
  Future<void> setRate(int id, double? rate) =>
      _ref.read(repositoryProvider).setCurrencyRate(id, rate);

  /// Fetches the current rates against the base currency and writes them to
  /// every other currency the server knows. A currency it does not know keeps
  /// the rate it had, typed or fetched, and is named in the result.
  ///
  /// Returns null when there is no base, when there is nothing to fetch a rate
  /// for, or when the base moved while the rates were on their way (they were
  /// against the old one, so none is written). Throws `ExchangeRateException` when the fetch fails, and then
  /// writes nothing.
  Future<RateFetchResult?> fetchRates() async {
    final repository = _ref.read(repositoryProvider);
    final rows = await repository.allCurrencies();
    final base = rows.where((c) => c.isBase).firstOrNull;
    final others = [
      for (final c in rows)
        if (!c.isBase) c.code,
    ];
    if (base == null || others.isEmpty) return null;
    final quotes = await _ref
        .read(exchangeRateClientProvider)
        .latest(base.code);
    final rates = {
      for (final q in quotes) q.code: (rate: q.rate, date: q.date),
    };
    final updated = await repository.applyFetchedRates(base.code, rates);
    if (updated == null) return null;
    return (
      updated: updated,
      missing: [
        for (final code in others)
          if (!updated.contains(code)) code,
      ],
    );
  }

  /// Makes the currency the base, re-expressing every other rate against it.
  Future<void> setBase(int id) =>
      _ref.read(repositoryProvider).setBaseCurrency(id);

  /// Whether [setBase] would have to discard the other currencies' rates, so
  /// the user can be warned first.
  Future<bool> rebaseClearsRates(int id) =>
      _ref.read(repositoryProvider).rebaseClearsRates(id);

  /// Deletes a currency. Throws `CurrencyInUseException` when an expense still
  /// uses it, or when it is the base.
  Future<void> deleteCurrency(int id) =>
      _ref.read(repositoryProvider).deleteCurrency(id);

  Future<void> reorderCurrencies(List<int> orderedIds) =>
      _ref.read(repositoryProvider).reorderCurrencies(orderedIds);
}
