import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelplanner/core/app_info.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/core/settings/locale_provider.dart'
    show sharedPreferencesProvider;
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/costs/application/currency_providers.dart';
import 'package:travelplanner/features/costs/data/exchange_rate_client.dart';

import 'currency_fixture.dart';

/// [CurrencyController] over a real database, with Frankfurter's answer
/// recorded (`test/fixtures/frankfurter_rates_eur.json`, 2026-12-15).
void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  final answer = File(
    'test/fixtures/frankfurter_rates_eur.json',
  ).readAsStringSync();

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  tearDown(() => db.close());

  ProviderContainer container({http.Client? server}) {
    final container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(TripRepository(db)),
        sharedPreferencesProvider.overrideWithValue(prefs),
        appVersionProvider.overrideWithValue('1.2.3'),
        if (server != null)
          exchangeRateClientProvider.overrideWith(
            (ref) => ExchangeRateClient(httpClient: server),
          ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<Map<String, CurrencyRow>> byCode() async => {
    for (final c in await db.currencyDao.allCurrencies()) c.code: c,
  };

  test('the client asks the server set in settings, naming the app', () async {
    await prefs.setString('exchange_rate_server', 'https://rates.example.org');
    final client = container().read(exchangeRateClientProvider);

    // An address without a path gets the one Frankfurter's API is under.
    expect(client.server, Uri.parse('https://rates.example.org/v2'));
    expect(client.userAgent, buildUserAgent('1.2.3'));
    expect(client.sendUserAgent, isTrue);
  });

  test('the client asks Frankfurter unless another server is set', () {
    expect(
      container().read(exchangeRateClientProvider).server,
      kFrankfurterUrl,
    );
  });

  test(
    'fetching writes every rate the server has, and names the rest',
    () async {
      final asked = <Uri>[];
      final controller = container(
        server: MockClient((request) async {
          asked.add(request.url);
          return http.Response(answer, 200);
        }),
      ).read(currencyControllerProvider);
      await controller.addCurrency(code: 'VND', symbol: '₫');
      await controller.addCurrency(code: 'XYZ', symbol: 'X', rate: 2);

      final result = await controller.fetchRates();

      expect(asked.single.queryParameters, {'base': 'EUR'});
      expect(result!.updated, {'USD', 'GBP', 'CHF', 'VND'});
      expect(result.missing, ['XYZ']);
      final after = await byCode();
      expect(after['USD']!.rate, 1 / 1.0755);
      expect(after['USD']!.rateDate, DateTime(2026, 12, 15));
      expect(after['VND']!.rate, 1 / 28013);
      // Made up, so the server has nothing for it, and it keeps its own.
      expect(after['XYZ']!.rate, 2);
      expect(after['XYZ']!.rateDate, isNull);
    },
  );

  test('with nothing but the base there is nothing to ask for', () async {
    var asked = false;
    final controller = container(
      server: MockClient((_) async {
        asked = true;
        return http.Response('[]', 200);
      }),
    ).read(currencyControllerProvider);
    for (final id in [usdId, gbpId, chfId]) {
      await controller.deleteCurrency(id);
    }

    expect(await controller.fetchRates(), isNull);
    expect(asked, isFalse);
  });

  test('rates for a base that moved meanwhile are not written', () async {
    final controller = container(
      server: MockClient((_) async {
        // The user makes USD the base while the request is on its way.
        await db.currencyDao.setBase(usdId);
        return http.Response(answer, 200);
      }),
    ).read(currencyControllerProvider);

    expect(await controller.fetchRates(), isNull);
    expect((await byCode())['GBP']!.rate, isNull);
  });

  test('a failed fetch writes nothing', () async {
    final controller = container(
      server: MockClient((_) async => http.Response('busy', 503)),
    ).read(currencyControllerProvider);

    await expectLater(
      controller.fetchRates(),
      throwsA(isA<ExchangeRateException>()),
    );
    expect(
      (await byCode()).values.where((c) => !c.isBase).map((c) => c.rate),
      everyElement(isNull),
    );
  });

  test('a rate typed by hand goes through to the database', () async {
    final controller = container().read(currencyControllerProvider);
    await controller.setRate(usdId, 0.93);
    await controller.editCurrency(usdId, symbol: r'$');

    final usd = (await byCode())['USD']!;
    expect(usd.rate, 0.93);
    expect(usd.symbol, r'$');
  });
}
