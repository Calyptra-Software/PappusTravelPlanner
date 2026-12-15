import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/app_info.dart';
import '../../../core/format/money_format.dart' show isValidRate;

/// The public Frankfurter instance the currencies' rates are fetched from.
///
/// Frankfurter publishes the reference rates of central banks and other
/// official sources, needs no key, and asks no more of an app than to cache
/// what it fetched; it is open source, so a server of one's own can stand in
/// for it (`exchangeRateServerProvider`). Rates are fetched when the user asks
/// and at no other moment.
final Uri kFrankfurterUrl = Uri.parse('https://api.frankfurter.dev/v2');

/// The path a bare Frankfurter server answers its current API under.
const String kFrankfurterPath = '/v2';

/// Why fetching rates failed, as far as the user can act on it.
enum ExchangeRateFailure {
  /// No answer came: no connection, or the server did not respond in time.
  offline,

  /// The server does not know the base currency, so it has no rate against
  /// it. Nothing can be fetched until another base is chosen.
  unknownBase,

  /// The server answered with an error, or with something that is not a
  /// list of rates.
  server,
}

class ExchangeRateException implements Exception {
  const ExchangeRateException(this.failure, this.message, {this.statusCode});

  final ExchangeRateFailure failure;
  final String message;

  /// The server's HTTP status, when it answered.
  final int? statusCode;

  @override
  String toString() => 'ExchangeRateException($failure): $message';
}

/// One fetched rate: what one unit of [code] is worth in the base currency
/// asked for, and the day its source published it.
typedef ExchangeQuote = ({String code, double rate, DateTime date});

/// Fetches the current rates against a base currency from a Frankfurter
/// server.
class ExchangeRateClient {
  ExchangeRateClient({
    http.Client? httpClient,
    Uri? server,
    String? userAgent,
    this.sendUserAgent = true,
  }) : _http = httpClient ?? http.Client(),
       server = server ?? kFrankfurterUrl,
       userAgent = userAgent ?? buildUserAgent('dev');

  final http.Client _http;
  final Uri server;
  final String userAgent;

  /// Whether [userAgent] goes out as a header: not from a browser, for the
  /// reason `BrouterRouteEngine.sendUserAgent` gives.
  final bool sendUserAgent;

  /// Every rate the server has against [baseCode].
  ///
  /// Asks for all of them rather than for the codes the database holds: the
  /// server refuses a whole request naming one code it does not know (a
  /// currency the user made up), and the server need not learn which
  /// currencies somebody keeps.
  ///
  /// Throws [ExchangeRateException]. Nothing here asks again by itself.
  Future<List<ExchangeQuote>> latest(String baseCode) async {
    final uri = server.replace(
      path: '${server.path}/rates',
      queryParameters: {'base': baseCode},
    );
    final http.Response response;
    try {
      response = await _http
          .get(uri, headers: {if (sendUserAgent) 'User-Agent': userAgent})
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const ExchangeRateException(
        ExchangeRateFailure.offline,
        'Exchange rates timed out',
      );
    } on http.ClientException catch (e) {
      throw ExchangeRateException(
        ExchangeRateFailure.offline,
        'Exchange rates failed: ${e.message}',
      );
    }
    // 422 is Frankfurter's answer to a currency it does not know, and the base
    // is the only one this request names.
    if (response.statusCode == 422) {
      throw ExchangeRateException(
        ExchangeRateFailure.unknownBase,
        'Unknown base currency $baseCode',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode != 200) {
      throw ExchangeRateException(
        ExchangeRateFailure.server,
        'Exchange rate request failed (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }
    try {
      return parseFrankfurterRates(
        utf8.decode(response.bodyBytes),
        baseCode: baseCode,
      );
    } on FormatException catch (e) {
      throw ExchangeRateException(
        ExchangeRateFailure.server,
        'Unreadable exchange rates: ${e.message}',
      );
    }
  }

  /// Releases the underlying HTTP client.
  void close() => _http.close();
}

/// Reads the answer of Frankfurter's `/v2/rates?base=…`: a list of
/// `{"date": "2026-12-14", "base": "EUR", "quote": "USD", "rate": 1.079}`,
/// where `rate` is how many units of `quote` one unit of `base` buys.
///
/// Returns the inverse, what one unit of each quote is worth in [baseCode],
/// since that is what a currency's rate says in this app. A row that is not
/// against [baseCode], or has no positive finite rate or no date, is skipped:
/// it is a foreign answer, and a missing rate is better than a wrong one.
/// Throws [FormatException] when the answer is not a list at all.
List<ExchangeQuote> parseFrankfurterRates(
  String body, {
  required String baseCode,
}) {
  final decoded = jsonDecode(body);
  if (decoded is! List) {
    throw const FormatException('Expected a list of rates');
  }
  final base = baseCode.toUpperCase();
  final byCode = <String, ExchangeQuote>{};
  for (final row in decoded) {
    if (row is! Map) continue;
    final rowBase = row['base'];
    final quote = row['quote'];
    final rate = row['rate'];
    final date = _parseDay(row['date']);
    if (rowBase is! String || rowBase.toUpperCase() != base) continue;
    if (quote is! String || quote.isEmpty) continue;
    if (rate is! num || date == null) continue;
    final code = quote.toUpperCase();
    if (code == base) continue;
    final perUnit = 1 / rate.toDouble();
    if (!isValidRate(perUnit)) continue;
    final known = byCode[code];
    if (known != null && !date.isAfter(known.date)) continue;
    byCode[code] = (code: code, rate: perUnit, date: date);
  }
  return byCode.values.toList();
}

final RegExp _dayPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// A `YYYY-MM-DD` day as local midnight, or null for anything else.
DateTime? _parseDay(Object? value) {
  if (value is! String) return null;
  final match = _dayPattern.firstMatch(value);
  if (match == null) return null;
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return DateTime(int.parse(match[1]!), month, day);
}
