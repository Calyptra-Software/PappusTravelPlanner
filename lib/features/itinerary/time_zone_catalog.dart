import '../../core/time_zone.dart';
import '../../data/database/app_database.dart';
import 'entry_times.dart';

part 'time_zone_catalog_data.dart';

/// The time zones a leg's ends can be given by hand, found by city or country.
///
/// Bundled, so looking for one asks no server. A city is found only where a
/// zone is named after it: Berlin is, Munich is not, and its country is the way
/// there.

/// A country as the catalog names it, in the app's languages.
class CatalogCountry {
  const CatalogCountry({
    required this.en,
    required this.de,
    required this.zh,
    this.also = const [],
  });

  final String en;
  final String de;
  final String zh;

  /// Abbreviations it is also looked for by, such as "USA".
  final List<String> also;

  String name(String languageCode) => switch (languageCode) {
    'de' => de,
    'zh' => zh,
    _ => en,
  };
}

/// A time zone and the city it is named after.
class CatalogTimeZone {
  const CatalogTimeZone(
    this.id,
    this.countryCode, {
    required this.en,
    required this.de,
    required this.zh,
  });

  /// The IANA name, which is what a leg stores.
  final String id;

  /// ISO 3166-1 alpha-2.
  final String countryCode;

  final String en;
  final String de;
  final String zh;

  CatalogCountry get country => _countries[countryCode]!;

  String city(String languageCode) => switch (languageCode) {
    'de' => de,
    'zh' => zh,
    _ => en,
  };
}

final Map<String, CatalogTimeZone> _byId = {
  for (final zone in kTimeZoneCatalog) zone.id: zone,
};

/// The catalog's entry for the IANA name [id], or null for one it does not
/// list, such as an outdated name.
CatalogTimeZone? catalogTimeZone(String id) => _byId[id];

/// The city the zone [id] is named after, for reading. One the catalog does not
/// list is read off its name.
String timeZoneCity(String id, String languageCode) =>
    _byId[id]?.city(languageCode) ?? id.split('/').last.replaceAll('_', ' ');

/// The zones whose city or country matches [query], best first: a city that
/// begins with it, then a country that does, then either containing it. Names
/// are matched in the language [languageCode] and in English. All zones, by
/// city, for an empty query.
List<CatalogTimeZone> searchTimeZones(String query, String languageCode) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) {
    return [...kTimeZoneCatalog]..sort(
      (a, b) => a
          .city(languageCode)
          .toLowerCase()
          .compareTo(b.city(languageCode).toLowerCase()),
    );
  }
  final ranked = List.generate(4, (_) => <CatalogTimeZone>[]);
  for (final zone in kTimeZoneCatalog) {
    final cities = [zone.city(languageCode), zone.en];
    final countries = [zone.country.name(languageCode), zone.country.en];
    bool starts(String s) => s.toLowerCase().startsWith(needle);
    bool contains(String s) => s.toLowerCase().contains(needle);
    final rank = cities.any(starts)
        ? 0
        : countries.any(starts) || zone.country.also.any(starts)
        ? 1
        : cities.any(contains)
        ? 2
        : countries.any(contains)
        ? 3
        : null;
    if (rank != null) ranked[rank].add(zone);
  }
  return [for (final zones in ranked) ...zones];
}

/// The minutes [id]'s clock is ahead of UTC at [instant], or null for a zone
/// this build does not know.
int? timeZoneOffsetAt(String id, DateTime instant) {
  final zone = timeZoneNamed(id);
  if (zone == null) return null;
  return zone.timeZone(instant.millisecondsSinceEpoch).offset.inMinutes;
}

/// Zones to take first where several show the device's time and none is in its
/// country.
const List<String> _commonZones = [
  'Europe/Berlin',
  'Europe/London',
  'Europe/Helsinki',
  'America/New_York',
  'America/Chicago',
  'America/Denver',
  'America/Los_Angeles',
  'America/Lima',
  'America/Sao_Paulo',
  'Asia/Dubai',
  'Asia/Kolkata',
  'Asia/Bangkok',
  'Asia/Shanghai',
  'Asia/Tokyo',
  'Australia/Sydney',
  'Pacific/Auckland',
];

/// A zone that shows the same time as the device all year, or null when none
/// does.
///
/// Dart does not say which zone the device is in, only its offset at a given
/// time. Of the zones that share all of those, one the plan already uses
/// ([preferred]) comes first, then one in a country of [countryCodes] (the
/// device's region), then a common one. It may name another city than the
/// device's settings do, never another time.
String? deviceTimeZone({
  Iterable<String> preferred = const [],
  Iterable<String> countryCodes = const [],
  DateTime? now,
}) {
  final year = (now ?? DateTime.now()).year;
  final probes = [
    for (var month = 1; month <= 24; month++)
      for (final day in [1, 15]) DateTime(year, month, day, 12),
  ];
  bool matches(String id) => probes.every(
    (at) => timeZoneOffsetAt(id, at) == at.timeZoneOffset.inMinutes,
  );
  return preferred.where(matches).firstOrNull ??
      kTimeZoneCatalog
          .where((z) => countryCodes.contains(z.countryCode))
          .map((z) => z.id)
          .where(matches)
          .firstOrNull ??
      _commonZones.where(matches).firstOrNull ??
      kTimeZoneCatalog.map((z) => z.id).where(matches).firstOrNull;
}

/// The last leg among [items] that has arrived by [minutes] on [day] and says
/// in which zone: where a leg added there sets off from. Without [minutes],
/// after everything on that day.
ItineraryItem? lastZonedLegBefore(
  Iterable<ItineraryItem> items,
  DateTime day,
  int? minutes,
) {
  int startOf(ItineraryItem item) {
    final times = item.times;
    return times.plannedStart ?? times.actualStart ?? -1;
  }

  ItineraryItem? last;
  for (final item in items) {
    if (item.toTimeZone == null || item.date.isAfter(day)) continue;
    if (item.date == day && minutes != null && startOf(item) >= minutes) {
      continue;
    }
    if (last == null || !_before(item, last, startOf)) last = item;
  }
  return last;
}

bool _before(
  ItineraryItem a,
  ItineraryItem b,
  int Function(ItineraryItem) startOf,
) {
  if (a.date != b.date) return a.date.isBefore(b.date);
  if (startOf(a) != startOf(b)) return startOf(a) < startOf(b);
  return a.sortOrder < b.sortOrder;
}
