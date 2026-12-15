import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelplanner/core/app_info.dart';
import 'package:travelplanner/features/costs/data/exchange_rate_client.dart';

String _fixture(String name) => File('test/fixtures/$name').readAsStringSync();

const _jsonUtf8 = {'content-type': 'application/json; charset=utf-8'};

void main() {
  group('parseFrankfurterRates', () {
    // Recorded from api.frankfurter.dev/v2/rates?base=EUR on 2026-12-15.
    final quotes = {
      for (final q in parseFrankfurterRates(
        _fixture('frankfurter_rates_eur.json'),
        baseCode: 'EUR',
      ))
        q.code: q,
    };

    test('turns "per euro" into what one unit is worth in euros', () {
      // 1 EUR = 1.0755 USD.
      expect(quotes['USD']!.rate, 1 / 1.0755);
      expect(quotes['GBP']!.rate, 1 / 0.83566);
    });

    test('keeps a currency worth a tiny fraction of the base', () {
      // 1 EUR = 28013 VND: one dong is about €0.0000357.
      expect(quotes['VND']!.rate, 1 / 28013);
    });

    test('dates each rate by its own day', () {
      expect(quotes['USD']!.date, DateTime(2026, 12, 15));
      expect(quotes['BTC']!.date, DateTime(2026, 12, 14));
    });

    test('leaves out the base itself', () {
      expect(quotes, isNot(contains('EUR')));
      expect(quotes, hasLength(199));
    });

    test('skips rows it cannot trust', () {
      final body = jsonEncode([
        {'date': '2026-12-15', 'base': 'EUR', 'quote': 'USD', 'rate': 1.07},
        {'date': '2026-12-15', 'base': 'USD', 'quote': 'GBP', 'rate': 0.78},
        {'date': '2026-12-15', 'base': 'EUR', 'quote': 'AAA', 'rate': 0},
        {'date': '2026-12-15', 'base': 'EUR', 'quote': 'BBB', 'rate': -2},
        {'date': '2026-12-15', 'base': 'EUR', 'quote': 'CCC', 'rate': '1.1'},
        {'date': 'yesterday', 'base': 'EUR', 'quote': 'DDD', 'rate': 1.1},
        {'base': 'EUR', 'quote': 'EEE', 'rate': 1.1},
        {'date': '2026-12-15', 'base': 'EUR', 'rate': 1.1},
        'not a row',
      ]);
      final parsed = parseFrankfurterRates(body, baseCode: 'eur');
      expect(parsed.map((q) => q.code), ['USD']);
    });

    test('keeps the newer of two rows for one currency', () {
      final body = jsonEncode([
        {'date': '2026-12-15', 'base': 'EUR', 'quote': 'USD', 'rate': 1.08},
        {'date': '2026-12-14', 'base': 'EUR', 'quote': 'USD', 'rate': 1.07},
      ]);
      final parsed = parseFrankfurterRates(body, baseCode: 'EUR');
      expect(parsed.single.rate, 1 / 1.08);
    });

    test('refuses an answer that is not a list', () {
      expect(
        () => parseFrankfurterRates('{"status": 200}', baseCode: 'EUR'),
        throwsFormatException,
      );
    });
  });

  group('ExchangeRateClient', () {
    test('makes its own HTTP client when given none, and closes it', () {
      final client = ExchangeRateClient();
      expect(client.server, kFrankfurterUrl);
      client.close();
    });

    test('an exception says what failed', () {
      expect(
        const ExchangeRateException(
          ExchangeRateFailure.offline,
          'Connection refused',
        ).toString(),
        'ExchangeRateException(ExchangeRateFailure.offline): '
        'Connection refused',
      );
    });

    test('asks for every rate against the base, and names itself', () async {
      late http.Request sent;
      final client = ExchangeRateClient(
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            _fixture('frankfurter_rates_eur.json'),
            200,
            headers: _jsonUtf8,
          );
        }),
        userAgent: buildUserAgent('1.2.3'),
      );

      final quotes = await client.latest('EUR');

      expect(
        sent.url.toString(),
        'https://api.frankfurter.dev/v2/rates?base=EUR',
      );
      expect(sent.headers['User-Agent'], buildUserAgent('1.2.3'));
      expect(quotes, hasLength(199));
    });

    test('asks a server set in settings under its own path', () async {
      late Uri asked;
      final client = ExchangeRateClient(
        httpClient: MockClient((request) async {
          asked = request.url;
          return http.Response('[]', 200, headers: _jsonUtf8);
        }),
        server: Uri.parse('https://rates.example.org/frankfurter/v2'),
        sendUserAgent: false,
      );

      await client.latest('CHF');

      expect(
        asked.toString(),
        'https://rates.example.org/frankfurter/v2/rates?base=CHF',
      );
    });

    test('a base the server does not know is said as such', () async {
      final client = ExchangeRateClient(
        httpClient: MockClient(
          (_) async => http.Response(
            '{"status":422,"message":"invalid currency: XYZ"}',
            422,
            headers: _jsonUtf8,
          ),
        ),
      );
      await expectLater(
        client.latest('XYZ'),
        throwsA(
          isA<ExchangeRateException>().having(
            (e) => e.failure,
            'failure',
            ExchangeRateFailure.unknownBase,
          ),
        ),
      );
    });

    test('no connection is offline', () async {
      final client = ExchangeRateClient(
        httpClient: MockClient(
          (_) async => throw http.ClientException('Connection refused'),
        ),
      );
      await expectLater(
        client.latest('EUR'),
        throwsA(
          isA<ExchangeRateException>().having(
            (e) => e.failure,
            'failure',
            ExchangeRateFailure.offline,
          ),
        ),
      );
    });

    test('an error status or an unreadable answer is the server', () async {
      for (final response in [
        http.Response('busy', 503),
        http.Response('<html></html>', 200),
      ]) {
        final client = ExchangeRateClient(
          httpClient: MockClient((_) async => response),
        );
        await expectLater(
          client.latest('EUR'),
          throwsA(
            isA<ExchangeRateException>().having(
              (e) => e.failure,
              'failure',
              ExchangeRateFailure.server,
            ),
          ),
        );
      }
    });
  });
}
