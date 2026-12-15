import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/daos/currency_dao.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<Map<String, CurrencyRow>> byCode() async {
    final rows = await db.currencyDao.watchCurrencies().first;
    return {for (final r in rows) r.code: r};
  }

  Future<int> addCost(int currencyId) async {
    final tripId = await db.tripDao.createTrip(
      TripsCompanion.insert(title: 'Trip'),
    );
    return db.costDao.addCost(
      CostsCompanion.insert(
        tripId: Value(tripId),
        amountMinor: 1000,
        currency: currencyId,
        reason: 'Food',
      ),
    );
  }

  group('seeding', () {
    test('a fresh database holds the built-ins, EUR the base', () async {
      final rows = await db.currencyDao.watchCurrencies().first;
      expect(rows.map((c) => c.code), ['EUR', 'USD', 'GBP', 'CHF']);
      // Ids follow the enum order, which is what the v23 migration relies on.
      expect(rows.map((c) => c.id), [1, 2, 3, 4]);
      expect(rows.where((c) => c.isBase).map((c) => c.code), ['EUR']);
      expect(rows.first.rate, 1);
      // Nothing else has a rate: the app has no way to know one, and a made-up
      // rate would be worse than none.
      expect(rows.skip(1).map((c) => c.rate), everyElement(isNull));
    });

    test('seeding again adds nothing', () async {
      await db.currencyDao.seedBuiltinCurrencies();
      expect(await db.currencyDao.watchCurrencies().first, hasLength(4));
    });
  });

  group('add / edit / rate', () {
    test('adds a currency at the end of the list', () async {
      final id = await db.currencyDao.addCurrency(
        code: 'JPY',
        symbol: '¥',
        rate: 0.006,
      );
      final rows = await db.currencyDao.watchCurrencies().first;
      expect(rows.last.id, id);
      expect(rows.last.code, 'JPY');
      expect(rows.last.rate, 0.006);
    });

    test('edits code and symbol without touching the rate', () async {
      final usd = (await byCode())['USD']!;
      await db.currencyDao.setRate(usd.id, 0.92);
      await db.currencyDao.editCurrency(usd.id, code: 'USX', symbol: r'$');
      final rows = await db.currencyDao.watchCurrencies().first;
      final edited = rows.firstWhere((c) => c.id == usd.id);
      expect(edited.code, 'USX');
      expect(edited.symbol, r'$');
      expect(edited.rate, 0.92);
    });

    test('a null rate means "not known"', () async {
      final usd = (await byCode())['USD']!;
      await db.currencyDao.setRate(usd.id, 0.92);
      await db.currencyDao.setRate(usd.id, null);
      expect((await byCode())['USD']!.rate, isNull);
    });

    test("the base's own rate cannot be set away from 1", () async {
      final eur = (await byCode())['EUR']!;
      await db.currencyDao.setRate(eur.id, 0.5);
      expect((await byCode())['EUR']!.rate, 1);
    });

    test('reorders by the given ids', () async {
      final all = await db.currencyDao.watchCurrencies().first;
      await db.currencyDao.reorderCurrencies([
        for (final c in all.reversed) c.id,
      ]);
      final rows = await db.currencyDao.watchCurrencies().first;
      expect(rows.map((c) => c.code), ['CHF', 'GBP', 'USD', 'EUR']);
    });
  });

  group('setBase', () {
    test('re-expresses every rate against the new base', () async {
      final codes = await byCode();
      // 1 USD = €0.90, 1 GBP = €1.20.
      await db.currencyDao.setRate(codes['USD']!.id, 0.9);
      await db.currencyDao.setRate(codes['GBP']!.id, 1.2);

      await db.currencyDao.setBase(codes['USD']!.id);

      final after = await byCode();
      expect(after['USD']!.isBase, isTrue);
      expect(after['USD']!.rate, 1);
      expect(after['EUR']!.isBase, isFalse);
      // €1 is now worth 1/0.9 = 1.111… USD, and £1 is 1.2/0.9 = 1.333… USD.
      expect(after['EUR']!.rate, closeTo(1 / 0.9, 1e-12));
      expect(after['GBP']!.rate, closeTo(1.2 / 0.9, 1e-12));
      // CHF still has no rate — a base change cannot invent one.
      expect(after['CHF']!.rate, isNull);
    });

    test('clears the rates when the new base has none to divide by', () async {
      final codes = await byCode();
      await db.currencyDao.setRate(codes['USD']!.id, 0.9);

      expect(await db.currencyDao.rebaseClearsRates(codes['GBP']!.id), isTrue);
      await db.currencyDao.setBase(codes['GBP']!.id);

      final after = await byCode();
      expect(after['GBP']!.isBase, isTrue);
      expect(after['GBP']!.rate, 1);
      expect(after['USD']!.rate, isNull);
      expect(after['EUR']!.rate, isNull);
    });

    test('rebaseClearsRates is false when nothing would be lost', () async {
      final codes = await byCode();
      // Nothing but the base has a rate, so moving to a rateless currency
      // discards nothing.
      expect(await db.currencyDao.rebaseClearsRates(codes['GBP']!.id), isFalse);
      // And a target with a rate can always be divided by.
      await db.currencyDao.setRate(codes['USD']!.id, 0.9);
      expect(await db.currencyDao.rebaseClearsRates(codes['USD']!.id), isFalse);
    });
  });

  group('delete', () {
    test('deletes a currency nothing uses', () async {
      final chf = (await byCode())['CHF']!;
      await db.currencyDao.deleteCurrency(chf.id);
      expect((await byCode()).keys, ['EUR', 'USD', 'GBP']);
    });

    test('refuses to delete a currency an expense is recorded in', () async {
      final usd = (await byCode())['USD']!;
      await addCost(usd.id);
      await expectLater(
        db.currencyDao.deleteCurrency(usd.id),
        throwsA(
          isA<CurrencyInUseException>()
              .having((e) => e.costCount, 'costCount', 1)
              .having((e) => e.isBase, 'isBase', isFalse),
        ),
      );
      expect((await byCode()).containsKey('USD'), isTrue);
    });

    test('refuses to delete the base currency', () async {
      final eur = (await byCode())['EUR']!;
      await expectLater(
        db.currencyDao.deleteCurrency(eur.id),
        throwsA(
          isA<CurrencyInUseException>().having(
            (e) => e.isBase,
            'isBase',
            isTrue,
          ),
        ),
      );
    });
  });

  test('counts the expenses recorded in each currency', () async {
    final codes = await byCode();
    await addCost(codes['EUR']!.id);
    await addCost(codes['EUR']!.id);
    await addCost(codes['USD']!.id);

    expect(await db.currencyDao.countCosts(codes['EUR']!.id), 2);
    final counts = await db.currencyDao.watchCostCounts().first;
    expect(counts[codes['EUR']!.id], 2);
    expect(counts[codes['USD']!.id], 1);
    expect(counts.containsKey(codes['GBP']!.id), isFalse);
  });

  group('fetched rates', () {
    final dec14 = DateTime(2026, 12, 14);
    final dec12 = DateTime(2026, 12, 12);

    test('writes the currencies the server knows, with their date', () async {
      await db.currencyDao.addCurrency(code: 'XYZ', symbol: 'X', rate: 2);
      final written = await db.currencyDao.applyFetchedRates('EUR', {
        'USD': (rate: 0.93, date: dec14),
        'GBP': (rate: 1.19, date: DateTime(2026, 12, 14, 16, 30)),
        'EUR': (rate: 5, date: dec14),
        'JPY': (rate: 0.006, date: dec14),
      });

      expect(written, {'USD', 'GBP'});
      final after = await byCode();
      expect(after['USD']!.rate, 0.93);
      expect(after['USD']!.rateDate, dec14);
      // A day, not an instant.
      expect(after['GBP']!.rateDate, dec14);
      // The base stays 1, and a currency the server lacks keeps its own rate.
      expect(after['EUR']!.rate, 1);
      expect(after['EUR']!.rateDate, isNull);
      expect(after['XYZ']!.rate, 2);
      expect(after['XYZ']!.rateDate, isNull);
      // Nothing is created for a code the database does not have.
      expect(after.containsKey('JPY'), isFalse);
    });

    test('writes nothing once the base has moved', () async {
      await db.currencyDao.setBase((await byCode())['USD']!.id);
      final written = await db.currencyDao.applyFetchedRates('EUR', {
        'GBP': (rate: 1.19, date: dec14),
      });

      expect(written, isNull);
      expect((await byCode())['GBP']!.rate, isNull);
    });

    test('a rate typed by hand drops the date', () async {
      final usd = (await byCode())['USD']!;
      await db.currencyDao.applyFetchedRates('EUR', {
        'USD': (rate: 0.93, date: dec14),
      });
      await db.currencyDao.setRate(usd.id, 0.95);

      final after = (await byCode())['USD']!;
      expect(after.rate, 0.95);
      expect(after.rateDate, isNull);
    });

    test('keeps a rate far below 1 at full precision', () async {
      await db.currencyDao.addCurrency(code: 'VND', symbol: '₫');
      await db.currencyDao.applyFetchedRates('EUR', {
        'VND': (rate: 1 / 28119, date: dec14),
      });
      expect((await byCode())['VND']!.rate, 1 / 28119);
    });

    test(
      'a new base dates each rate by the older of the two it is made of',
      () async {
        final codes = await byCode();
        await db.currencyDao.applyFetchedRates('EUR', {
          'USD': (rate: 0.9, date: dec12),
          'GBP': (rate: 1.2, date: dec14),
        });
        await db.currencyDao.setRate(codes['CHF']!.id, 1.05);

        await db.currencyDao.setBase(codes['GBP']!.id);

        final after = await byCode();
        expect(after['GBP']!.rateDate, isNull);
        expect(after['USD']!.rateDate, dec12);
        // The old base's 1 is no rate of its own: it is dated by the new base's.
        expect(after['EUR']!.rateDate, dec14);
        // Typed by hand, so still typed by hand.
        expect(after['CHF']!.rateDate, isNull);
      },
    );

    test('a new base typed by hand leaves no rate dated', () async {
      final codes = await byCode();
      await db.currencyDao.applyFetchedRates('EUR', {
        'USD': (rate: 0.9, date: dec14),
      });
      await db.currencyDao.setRate(codes['GBP']!.id, 1.2);

      await db.currencyDao.setBase(codes['GBP']!.id);

      final after = await byCode();
      expect(after['USD']!.rate, closeTo(0.75, 1e-12));
      expect(after['USD']!.rateDate, isNull);
      expect(after['EUR']!.rateDate, isNull);
    });
  });
}
