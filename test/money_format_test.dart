import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:travelplanner/core/format/money_format.dart';
import 'package:travelplanner/data/database/app_database.dart';

import 'currency_fixture.dart';

/// Currency formatting inserts non-breaking spaces (U+00A0); normalise them so
/// assertions can use plain spaces.
String norm(String s) => s.replaceAll(String.fromCharCode(0xA0), " ");

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => initializeDateFormatting());

  group('parseAmountToMinor', () {
    test('accepts dot and comma decimals', () {
      expect(parseAmountToMinor('49.90'), 4990);
      expect(parseAmountToMinor('49,90'), 4990);
      expect(parseAmountToMinor('7'), 700);
      expect(parseAmountToMinor(' 12.5 '), 1250);
    });

    test('accepts a leading minus as an income', () {
      expect(parseAmountToMinor('-5'), -500);
      expect(parseAmountToMinor('-49,90'), -4990);
    });

    test('rejects invalid input', () {
      expect(parseAmountToMinor(''), isNull);
      expect(parseAmountToMinor('abc'), isNull);
    });
  });

  group('parseRate / formatRate', () {
    test('accepts dot and comma decimals', () {
      expect(parseRate('0.92'), 0.92);
      expect(parseRate('1,08'), 1.08);
      expect(parseRate(' 2 '), 2);
    });

    test('keeps a rate far below 1 at full precision', () {
      // One dong in euros: a millionths encoding would have kept "36".
      expect(parseRate('0.000035563'), 0.000035563);
    });

    test('rejects anything that converts nothing', () {
      expect(parseRate(''), isNull);
      expect(parseRate('abc'), isNull);
      expect(parseRate('0'), isNull);
      expect(parseRate('-1.5'), isNull);
      expect(parseRate('Infinity'), isNull);
      expect(parseRate('NaN'), isNull);
    });

    test('renders a rate without trailing zeros', () {
      expect(formatRate(0.92), '0.92');
      expect(formatRate(1), '1');
      expect(formatRate(1.23456), '1.23456');
    });

    test(
      'renders six significant digits at any size, never as an exponent',
      () {
        expect(formatRate(1 / 28119), '0.0000355631');
        expect(formatRate(28119), '28119');
        expect(formatRate(1 / 1.079), '0.926784');
        expect(formatRate(1234567.8), '1234568');
      },
    );

    test('a rendered rate parses back to itself within the digits shown', () {
      for (final rate in [0.92, 1 / 28119, 28119.0, 1 / 1.079, 0.0001]) {
        expect(parseRate(formatRate(rate)), closeTo(rate, rate * 5e-6));
      }
    });
  });

  group('formatMoney', () {
    final book = seededBook;
    test('is locale-aware with the currency symbol', () {
      expect(norm(formatMoney(4990, book.byCode('EUR'), 'en')), '€49.90');
      expect(norm(formatMoney(4990, book.byCode('EUR'), 'de')), '49,90 €');
      expect(norm(formatMoney(5000, book.byCode('GBP'), 'en')), '£50.00');
    });

    test('prints a bare number for a currency the book does not know', () {
      expect(norm(formatMoney(4990, book.byCode('JPY'), 'en')), '49.90');
    });
  });

  group('sumByCurrency / formatTotals', () {
    Cost cost(int minor, int currencyId, {bool isTransfer = false}) => Cost(
      id: 0,
      itemId: 1,
      amountMinor: minor,
      currency: currencyId,
      reason: 'x',
      paid: false,
      isTransfer: isTransfer,
      isReimbursement: false,
      createdAt: DateTime(2026),
    );

    test('groups amounts per currency code', () {
      final totals = sumByCurrency([
        cost(1000, eurId),
        cost(500, eurId),
        cost(2000, usdId),
      ], seededBook);
      expect(totals['EUR'], 1500);
      expect(totals['USD'], 2000);
      expect(totals.containsKey('GBP'), isFalse);
    });

    test('leaves settlements between people out of the total', () {
      final totals = sumByCurrency([
        cost(1000, eurId),
        cost(2500, eurId, isTransfer: true),
      ], seededBook);
      expect(totals['EUR'], 1000);
    });

    test('formats totals in the book order', () {
      final totals = {'USD': 5000, 'EUR': 34990};
      expect(
        norm(formatTotals(totals, seededBook, 'en')),
        '€349.90 · US\$50.00',
      );
    });

    test('appends the base equivalent once every rate is known', () {
      final book = currencyBook(rates: {'USD': 0.9});
      final totals = {'USD': 5000, 'EUR': 34990};
      expect(
        norm(formatTotals(totals, book, 'en')),
        '€349.90 · US\$50.00 ≈ €394.90',
      );
    });

    test('a currency can be converted once it has a rate, the base always', () {
      final book = currencyBook(rates: {'USD': 0.9});
      expect(book.byCode('EUR')!.hasRate, isTrue);
      expect(book.byCode('USD')!.hasRate, isTrue);
      expect(book.byCode('GBP')!.hasRate, isFalse);
    });

    test('omits the equivalent when a currency has no rate', () {
      final totals = {'USD': 5000, 'EUR': 34990};
      expect(
        norm(formatTotals(totals, seededBook, 'en')),
        '€349.90 · US\$50.00',
      );
    });

    test('never converts a single currency — there is nothing to add up', () {
      final book = currencyBook(rates: {'USD': 0.9});
      expect(norm(formatTotals({'USD': 5000}, book, 'en')), 'US\$50.00');
    });

    test('withBaseTotal false keeps the line to what was spent', () {
      final book = currencyBook(rates: {'USD': 0.9});
      final totals = {'USD': 5000, 'EUR': 34990};
      expect(
        norm(formatTotals(totals, book, 'en', withBaseTotal: false)),
        '€349.90 · US\$50.00',
      );
    });
  });

  group('totalInBase', () {
    test('converts each currency through its rate', () {
      final book = currencyBook(rates: {'USD': 0.9, 'GBP': 1.2});
      expect(totalInBase({'EUR': 1000, 'USD': 1000, 'GBP': 1000}, book), 3100);
    });

    test('is null when any currency has no rate', () {
      final book = currencyBook(rates: {'USD': 0.9});
      expect(totalInBase({'USD': 1000, 'GBP': 1000}, book), isNull);
    });
  });
}
