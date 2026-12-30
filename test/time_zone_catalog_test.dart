import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/core/time_zone.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/itinerary/time_zone_catalog.dart';

void main() {
  setUpAll(loadTimeZones);

  List<String> find(String query, [String language = 'en']) => [
    for (final zone in searchTimeZones(query, language)) zone.id,
  ];

  test('every zone is known to this build and has a country', () {
    final now = DateTime.utc(2027, 2, 20);
    for (final zone in kTimeZoneCatalog) {
      expect(timeZoneOffsetAt(zone.id, now), isNotNull, reason: zone.id);
      expect(zone.country.en, isNotEmpty, reason: zone.id);
    }
  });

  group('the search', () {
    test('finds a city in the language of the app and in English', () {
      expect(find('kopenh', 'de'), ['Europe/Copenhagen']);
      expect(find('Copenh', 'de'), ['Europe/Copenhagen']);
      expect(find('kopenh'), isEmpty);
      expect(find('哥本哈根', 'zh'), ['Europe/Copenhagen']);
    });

    test('finds a country by its name and abbreviation', () {
      expect(find('Deutschland', 'de').first, 'Europe/Berlin');
      expect(find(' usa ').first, 'America/New_York');
    });

    test('puts a city that begins with the query first', () {
      expect(find('rom', 'de').first, 'Europe/Rome');
    });

    test('does not know a city no zone is named after', () {
      expect(find('München', 'de'), isEmpty);
    });

    test('lists all zones for an empty query', () {
      expect(find(''), hasLength(kTimeZoneCatalog.length));
    });
  });

  test('a zone the catalog does not list is read off its name', () {
    expect(timeZoneCity('America/Fort_Wayne', 'de'), 'Fort Wayne');
    expect(timeZoneCity('Europe/Rome', 'de'), 'Rom');
  });

  group('the device zone', () {
    test('shows the time of the device, whichever that is', () {
      final id = deviceTimeZone()!;
      for (final at in [DateTime(2027, 1, 5, 12), DateTime(2027, 7, 5, 12)]) {
        expect(timeZoneOffsetAt(id, at), at.timeZoneOffset.inMinutes);
      }
    });

    test('is one of the plan, else one of the country, where it can be', () {
      final now = DateTime(2027);
      expect(
        deviceTimeZone(
          preferred: ['Asia/Tokyo', 'Europe/Oslo'],
          countryCodes: ['SE'],
          now: now,
        ),
        'Europe/Oslo',
      );
      expect(
        deviceTimeZone(countryCodes: ['JP', 'SE'], now: now),
        'Europe/Stockholm',
      );
      expect(deviceTimeZone(now: now), 'Europe/Berlin');
    }, skip: DateTime(2027).timeZoneName != 'CET');
  });

  group('the last leg before a new one', () {
    ItineraryItem leg(int id, DateTime day, int? start, String? zone) =>
        ItineraryItem(
          id: id,
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          sortOrder: id,
          startMinutes: start,
          endDayOffset: 0,
          chordDisplay: TrackDisplay.auto,
          toTimeZone: zone,
        );
    final first = DateTime(2027, 2, 20);
    final second = DateTime(2027, 2, 21);
    final legs = [
      leg(1, second, 600, 'Asia/Tokyo'),
      leg(2, first, 600, 'Europe/Paris'),
      leg(3, first, 900, null),
    ];

    test('is the latest that says where it arrived', () {
      expect(lastZonedLegBefore(legs, second, 700)?.id, 1);
      expect(lastZonedLegBefore(legs, second, null)?.id, 1);
      expect(lastZonedLegBefore(legs, second, 500)?.id, 2);
      expect(lastZonedLegBefore(legs, first, null)?.id, 2);
      expect(lastZonedLegBefore(legs, first, 500), isNull);
    });
  });
}
