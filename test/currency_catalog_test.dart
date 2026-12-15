import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/costs/domain/currency_catalog.dart';

void main() {
  group('kCurrencyCatalog', () {
    test('holds each code once, upper case, in order', () {
      final codes = [for (final c in kCurrencyCatalog) c.code];
      expect(codes.toSet(), hasLength(codes.length));
      expect(codes, everyElement(matches(RegExp(r'^[A-Z]{3}$'))));
      expect(codes, orderedEquals([...codes]..sort()));
    });

    test('has every built-in, so their rates can be fetched', () {
      for (final builtin in Currency.values) {
        expect(catalogCurrency(builtin.code), isNotNull, reason: builtin.code);
      }
    });

    test('names a currency in each of the app languages', () {
      final dong = catalogCurrency('VND')!;
      expect(dong.nameIn('en'), 'Vietnamese Dong');
      expect(dong.nameIn('de'), 'Vietnamesischer Dong');
      expect(dong.nameIn('de_CH'), 'Vietnamesischer Dong');
      expect(dong.nameIn('zh'), '越南盾');
      expect(dong.nameIn('fr'), 'Vietnamese Dong');
      expect(dong.symbol, '₫');
    });

    test('leaves out crypto assets and metals', () {
      expect(catalogCurrency('BTC'), isNull);
      expect(catalogCurrency('XAU'), isNull);
    });
  });

  group('catalogCurrency', () {
    test('ignores case and surrounding space', () {
      expect(catalogCurrency(' jpy ')?.code, 'JPY');
    });

    test('knows nothing of a made-up code', () {
      expect(catalogCurrency('XYZ'), isNull);
    });
  });

  group('searchCatalog', () {
    test('offers everything for an empty query', () {
      expect(searchCatalog('', 'en'), hasLength(kCurrencyCatalog.length));
    });

    test('puts codes starting with the query before names containing it', () {
      final found = searchCatalog('CH', 'en').map((c) => c.code).toList();
      expect(found.first, 'CHF');
      // Czech koruna is found by its name, after every code beginning "CH".
      expect(found, contains('CZK'));
      expect(found.indexOf('CZK'), greaterThan(found.indexOf('CHF')));
    });

    test('finds a currency by its name in the app language or in English', () {
      expect(searchCatalog('schweizer', 'de').map((c) => c.code), ['CHF']);
      expect(searchCatalog('swiss', 'de').map((c) => c.code), ['CHF']);
      expect(searchCatalog('瑞士', 'zh').map((c) => c.code), ['CHF']);
    });

    test('leaves out the currencies the user already has', () {
      final found = searchCatalog('', 'en', exclude: {'EUR', 'USD'});
      expect(found.map((c) => c.code), isNot(contains('EUR')));
      expect(found, hasLength(kCurrencyCatalog.length - 2));
    });
  });
}
