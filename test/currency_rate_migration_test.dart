import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:travelplanner/data/database/app_database.dart';

/// Verifies the v46 -> v47 migration that turned `currencies.rate_micros`, an
/// integer in millionths of the base, into the float `rate`, and added
/// `rate_date`. Every stored rate must come across as the same number, and none
/// was fetched, so none may carry a date.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String path;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tp_rate');
    path = p.join(tempDir.path, 'v46.sqlite');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  /// Builds a v46 database at [path]: the current schema with the currencies'
  /// rate put back into millionths, written through the app for the reason
  /// `reimbursement_migration_test.dart` gives.
  Future<void> seedV46Database() async {
    final db = AppDatabase.forTesting(NativeDatabase(File(path)));
    await db.currencyDao.addCurrency(code: 'JPY', symbol: '¥');
    await db.close();

    final raw = sqlite3.open(path);
    raw.execute('ALTER TABLE currencies ADD COLUMN rate_micros INTEGER');
    raw.execute('ALTER TABLE currencies DROP COLUMN rate');
    raw.execute('ALTER TABLE currencies DROP COLUMN rate_date');
    raw.execute(
      "UPDATE currencies SET rate_micros = 1000000 WHERE code = 'EUR'",
    );
    raw.execute(
      "UPDATE currencies SET rate_micros = 920000 WHERE code = 'USD'",
    );
    raw.execute("UPDATE currencies SET rate_micros = 6123 WHERE code = 'JPY'");
    raw.execute('PRAGMA user_version = 46');
    raw.close();
  }

  test('v46 -> v47 keeps every rate as the same number, undated', () async {
    await seedV46Database();

    final db = AppDatabase.forTesting(NativeDatabase(File(path)));
    addTearDown(db.close);

    final rows = {
      for (final c in await db.currencyDao.allCurrencies()) c.code: c,
    };
    expect(rows['EUR']!.rate, 1);
    expect(rows['USD']!.rate, 0.92);
    expect(rows['JPY']!.rate, 0.006123);
    expect(rows['GBP']!.rate, isNull);
    expect(rows.values.map((c) => c.rateDate), everyElement(isNull));

    // The old column is gone, and the new one takes a rate it could not hold.
    final columns =
        (await db.customSelect('PRAGMA table_info(currencies)').get()).map(
          (r) => r.read<String>('name'),
        );
    expect(columns, isNot(contains('rate_micros')));
    await db.currencyDao.setRate(rows['JPY']!.id, 0.00612345678);
    expect(
      (await db.currencyDao.allCurrencies())
          .firstWhere((c) => c.code == 'JPY')
          .rate,
      0.00612345678,
    );
  });
}
