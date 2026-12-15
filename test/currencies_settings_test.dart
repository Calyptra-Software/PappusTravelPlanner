import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter/services.dart' show MethodChannel, TextInputAction;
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
  final added = <(String, String, double?)>[];
  Future<RateFetchResult?> Function() onFetch = () async => null;

  @override
  Future<void> setRate(int id, double? rate) async => rates.add((id, rate));

  @override
  Future<void> editCurrency(int id, {String? code, String? symbol}) async =>
      edits.add((id, code, symbol));

  @override
  Future<int> addCurrency({
    required String code,
    required String symbol,
    double? rate,
  }) async {
    added.add((code, symbol, rate));
    return 99;
  }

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

  Future<void> pump(
    WidgetTester tester, {
    Map<int, int> counts = const {},
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currenciesProvider.overrideWith((ref) => Stream.value(rows)),
          currencyCostCountsProvider.overrideWith(
            (ref) => Stream.value(counts),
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

  testWidgets('a server error says so', (tester) async {
    await pump(tester);
    controller.onFetch = () async => throw const ExchangeRateException(
      ExchangeRateFailure.server,
      'Exchange rate request failed (503)',
      statusCode: 503,
    );
    await tester.tap(find.text('Update rates'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'The exchange rate server did not return any rates. Try again later.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a row says how many expenses use the currency', (tester) async {
    await pump(tester, counts: {3: 2});
    expect(find.text('No rate set · Used by 2 expenses'), findsOneWidget);
  });

  testWidgets('the credit links to Frankfurter', (tester) async {
    final opened = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    messenger.setMockMethodCallHandler(launcher, (call) async {
      if (call.method == 'launch') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));

    await pump(tester);
    await tester.tap(find.text('Rates from Frankfurter (frankfurter.dev)'));
    await tester.pumpAndSettle();
    expect(opened, ['https://frankfurter.dev/']);
  });

  group('adding from the catalog', () {
    Future<void> openAdd(WidgetTester tester) async {
      await pump(tester);
      await tester.tap(find.text('Add currency'));
      await tester.pumpAndSettle();
    }

    Finder field(String label) => find.widgetWithText(TextFormField, label);

    testWidgets('finds a currency by name and takes its code and symbol', (
      tester,
    ) async {
      await openAdd(tester);
      await tester.enterText(field('Code'), 'shekel');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Israeli New Shekel'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, 'ILS'), findsOneWidget);
      expect(
        find.text('Israeli New Shekel · rates can be fetched'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextFormField, '₪'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(controller.added, [('ILS', '₪', null)]);
    });

    testWidgets('offers none of the currencies already there', (tester) async {
      await openAdd(tester);
      await tester.enterText(field('Code'), 'US');
      await tester.pumpAndSettle();
      // USD is in the list already; the Australian dollar is found by name.
      expect(find.text('US Dollar'), findsNothing);
      expect(find.text('Australian Dollar'), findsOneWidget);
    });

    testWidgets('a code typed by hand is taken, and said to get no rates', (
      tester,
    ) async {
      await openAdd(tester);
      await tester.enterText(field('Code'), 'xyz');
      await tester.pumpAndSettle();
      expect(
        find.text('Rates for this code cannot be fetched.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(controller.added, [('XYZ', 'XYZ', null)]);
    });

    testWidgets('another pick replaces the symbol it filled in', (
      tester,
    ) async {
      await openAdd(tester);
      await tester.enterText(field('Code'), 'JPY');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Japanese Yen'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Code'), 'THB');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thai Baht'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, 'THB'), findsNWidgets(2));
    });

    testWidgets('a symbol typed by the user is kept', (tester) async {
      await openAdd(tester);
      await tester.enterText(field('Symbol'), 'Bt');
      await tester.enterText(field('Code'), 'THB');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thai Baht'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, 'Bt'), findsOneWidget);
    });

    testWidgets('Enter takes the first match', (tester) async {
      await openAdd(tester);
      await tester.enterText(field('Code'), 'ils');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, 'ILS'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '₪'), findsOneWidget);
    });

    testWidgets('a code already in the list is refused', (tester) async {
      await openAdd(tester);
      await tester.enterText(field('Code'), 'usd');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('That code is already in the list'), findsOneWidget);
      expect(controller.added, isEmpty);
    });
  });
}
