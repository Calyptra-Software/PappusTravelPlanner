import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/features/attachments/application/photo_fix.dart';
import 'package:travelplanner/features/map/location/position_feed.dart';

/// Which of the receiver's readings becomes a photo's place.
void main() {
  late StreamController<Position> receiver;
  late PositionFeed feed;
  late DateTime now;

  setUp(() {
    receiver = StreamController<Position>.broadcast(sync: true);
    feed = PositionFeed(open: (_) => receiver.stream);
    now = DateTime.utc(2026, 5, 1, 12);
  });
  tearDown(() => feed.dispose());

  void emit(double latitude, {double accuracy = 8}) => receiver.add(
    Position(
      latitude: latitude,
      longitude: 9.9,
      timestamp: now,
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    ),
  );

  PhotoFix start() => PhotoFix(feed, now: () => now);

  test('a reading from just before is taken at once', () async {
    final fix = start();
    emit(53.5);
    now = now.add(const Duration(seconds: 10));

    expect(await fix.settle(), const LatLng(53.5, 9.9));
    // And the receiver is let go.
    expect(feed.openFor, isNull);
  });

  test('one from before a long stay in the camera is not', () async {
    final fix = start();
    emit(53.5);
    now = now.add(const Duration(minutes: 5));

    final answer = fix.settle();
    emit(53.6);
    expect(await answer, const LatLng(53.6, 9.9));
  });

  test('a rough reading is passed over for a better one', () async {
    final fix = start();
    final answer = fix.settle();
    emit(50, accuracy: 2000);
    emit(53.6);
    expect(await answer, const LatLng(53.6, 9.9));
  });

  test('nothing exact enough in time is no position', () async {
    final fix = start();
    final answer = fix.settle(patience: const Duration(milliseconds: 20));
    emit(50, accuracy: 2000);
    expect(await answer, isNull);
    expect(feed.openFor, isNull);
  });

  test('a receiver that fails is no position', () async {
    final fix = start();
    final answer = fix.settle();
    receiver.addError(Exception('switched off'));
    expect(await answer, isNull);
  });
}
