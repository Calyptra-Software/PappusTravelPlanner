import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelplanner/core/settings/locale_provider.dart'
    show sharedPreferencesProvider;
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/features/costs/application/currency_providers.dart';
import 'package:travelplanner/features/costs/data/exchange_rate_client.dart';
import 'package:travelplanner/features/costs/presentation/currencies_settings.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

/// Records what the settings ask of the currencies instead of writing them.
class _FakeController extends CurrencyController {
  _FakeController(super.ref);

  final rates = <(int, double?)>[];
  final edits = <(int, String?, String?)>[];
  Future<RateFetchResult?> Function() onFetch = () async => null;

  @override
  Future<void> setRate(int id, double? rate) async => rates.add((id, rate));

  @override
  Future<void> editCurrency(int id, {String? code, String? symbol}) async =>
      edits.add((id, code, symbol));

  @override
  Future<RateFetchResult?> fetchRates() => onFetch();
}

void main() {
  final rows = [
    const CurrencyRow(
      id: 1,
      code: 'EUR',
      symbol: '€',
      rate: 1,
      isBase: true,
      sortOrder: 0,
    ),
    CurrencyRow(
      id: 2,
      code: 'USD',
      symbol: r'US$',
      rate: 1 / 1.0755,
      rateDate: DateTime(2026, 12, 15),
      isBase: false,
      sortOrder: 1,
    ),
    const CurrencyRow(
      id: 3,
      code: 'VND',
      symbol: '₫',
      isBase: false,
      sortOrder: 2,
    ),
  ];

  late SharedPreferences prefs;
  late _FakeController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currenciesProvider.overrideWith((ref) => Stream.value(rows)),
          currencyCostCountsProvider.overrideWith(
            (ref) => Stream.value(const <int, int>{}),
          ),
          currencyControllerProvider.overrideWith(
            (ref) => controller = _FakeController(ref),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(child: CurrenciesSettings()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The controller provider is built on first read.
    controller =
        ProviderScope.containerOf(
              tester.element(find.byType(CurrenciesSettings)),
            ).read(currencyControllerProvider)
            as _FakeController;
  }

  testWidgets('a fetched rate says the day it is from', (tester) async {
    await pump(tester);
    expect(
      find.text('1 USD = 0.9298 EUR · As of December 15, 2026'),
      findsOneWidget,
    );
    expect(find.text('No rate set'), findsOneWidget);
  });

  testWidgets('saving a currency with its rate untouched keeps the rate', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text(r'US$  USD'));
    await tester.pumpAndSettle();
    // The field shows the rate rounded; saving it as read would cut the stored
    // one short and drop its date.
    expect(find.widgetWithText(TextFormField, '0.9298'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Symbol'), r'$');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(controller.edits, [(2, 'USD', r'$')]);
    expect(controller.rates, isEmpty);
  });

  testWidgets('an edited rate is saved', (tester) async {
    await pump(tester);
    await tester.tap(find.text(r'US$  USD'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Exchange rate'),
      '0,93',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(controller.rates, [(2, 0.93)]);
  });

  testWidgets('fetching says what was updated and what has no rate', (
    tester,
  ) async {
    await pump(tester);
    controller.onFetch = () async => (updated: {'USD'}, missing: ['VND']);
    await tester.tap(find.text('Update rates'));
    await tester.pumpAndSettle();

    expect(
      find.text('Updated 1 rate. No rate available for VND.'),
      findsOneWidget,
    );
  });

  testWidgets('a failed fetch says why', (tester) async {
    await pump(tester);
    controller.onFetch = () async => throw const ExchangeRateException(
      ExchangeRateFailure.offline,
      'Connection refused',
    );
    await tester.tap(find.text('Update rates'));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not reach the exchange rate server.'),
      findsOneWidget,
    );
  });

  testWidgets('a base the server lacks is named', (tester) async {
    await pump(tester);
    controller.onFetch = () async => throw const ExchangeRateException(
      ExchangeRateFailure.unknownBase,
      'Unknown base currency EUR',
      statusCode: 422,
    );
    await tester.tap(find.text('Update rates'));
    await tester.pumpAndSettle();

    expect(find.textContaining('has no rates for EUR'), findsOneWidget);
  });
}
