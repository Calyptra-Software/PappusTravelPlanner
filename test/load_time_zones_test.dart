import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:travelplanner/core/time_zone.dart';
import 'package:travelplanner/features/transport_search/data/journey_mapper.dart';

void main() {
  setUpAll(loadTimeZones);

  // The router names a stop's zone by its own city, also where that zone is
  // only a link to another one by now.
  test('zones that are links to another are known', () {
    for (final name in [
      'Europe/Stockholm',
      'Europe/Oslo',
      'Europe/Copenhagen',
      'Europe/Amsterdam',
      'Europe/Luxembourg',
      'Europe/Kiev',
      'Asia/Calcutta',
      'UTC',
    ]) {
      expect(() => tz.getLocation(name), returnsNormally, reason: name);
    }
  });

  test('a stop in one is read in its own local time', () {
    // Two zones, since the device may be in either.
    final noon = DateTime.utc(2027, 2, 20, 12);
    expect(localParts(noon, 'Atlantic/Reykjavik').minutes, 12 * 60);
    expect(localParts(noon, 'Europe/Stockholm').minutes, 13 * 60);
  });
}
