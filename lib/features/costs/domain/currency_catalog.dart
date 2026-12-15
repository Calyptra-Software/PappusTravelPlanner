/// The currencies Frankfurter has rates for, offered when a currency is added
/// so that one whose rate can be fetched is picked by name rather than by
/// knowing its code. A code typed by hand is still taken; it just gets no
/// fetched rate.
///
/// Shipped with the app ([kCurrencyCatalog], built by
/// `tool/build_currency_catalog.dart`) rather than asked for when the dialog
/// opens: the app talks to a server only when asked to.
library;

part 'currency_catalog_data.dart';

/// One currency of the catalog: its code, a symbol to start from, and its name
/// in each of the app's languages.
class CatalogCurrency {
  const CatalogCurrency(
    this.code,
    this.symbol, {
    required this.en,
    required this.de,
    required this.zh,
  });

  final String code;
  final String symbol;
  final String en;
  final String de;
  final String zh;

  /// The name in the language [localeName] starts with, English for any other.
  String nameIn(String localeName) =>
      switch (localeName.split(RegExp('[_-]')).first) {
        'de' => de,
        'zh' => zh,
        _ => en,
      };
}

final Map<String, CatalogCurrency> _byCode = {
  for (final c in kCurrencyCatalog) c.code: c,
};

/// The catalog entry for [code], in any case, or null when Frankfurter has no
/// rate for it.
CatalogCurrency? catalogCurrency(String code) =>
    _byCode[code.trim().toUpperCase()];

/// The entries matching what was typed: by code first, then by name in
/// [localeName] or in English, case ignored. Everything for an empty [query].
/// Codes in [exclude] are left out, as currencies the user already has.
List<CatalogCurrency> searchCatalog(
  String query,
  String localeName, {
  Set<String> exclude = const {},
}) {
  final q = query.trim().toLowerCase();
  final byCode = <CatalogCurrency>[];
  final byName = <CatalogCurrency>[];
  for (final c in kCurrencyCatalog) {
    if (exclude.contains(c.code)) continue;
    if (c.code.toLowerCase().startsWith(q)) {
      byCode.add(c);
    } else if (c.nameIn(localeName).toLowerCase().contains(q) ||
        c.en.toLowerCase().contains(q)) {
      byName.add(c);
    }
  }
  return [...byCode, ...byName];
}
