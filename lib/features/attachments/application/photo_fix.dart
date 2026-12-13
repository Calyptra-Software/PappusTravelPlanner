/// Where the device is at the moment a photo is taken with it.
///
/// Only needed where the camera wrote no position into the file, which is
/// common: geotagging is a setting of the camera app and often off.
library;

import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../map/location/position_feed.dart';

/// The least exact reading that becomes a photo's place, in meters.
///
/// A photo's place is stored and drawn as a point, with no circle around it to
/// say how far off it may be, so a rough one is left out rather than shown as
/// something it is not. An approximate location (Android 12 and later let the
/// user grant only that) is kilometers off and never passes.
const double kMaxPhotoFixAccuracy = 100;

/// How old a reading may be when the camera closes.
const Duration kMaxPhotoFixAge = Duration(seconds: 30);

/// How long to wait for a reading after the camera has closed.
const Duration kPhotoFixPatience = Duration(seconds: 20);

/// One photo's reading of the position, from the press to the answer.
///
/// Listens from the moment it is made, so the receiver is warm by the time the
/// camera closes. Android delivers nothing while the camera app covers this
/// one, so usually the reading arrives just after, with the user still standing
/// where the photo was taken.
class PhotoFix {
  PhotoFix(PositionFeed feed, {this._now = DateTime.now}) {
    _listening = feed.listen(
      PositionDemand.photo,
      onData: _received,
      onError: (_) => _finish(null),
    );
  }

  final DateTime Function() _now;
  late final PositionListening _listening;
  final _answer = Completer<LatLng?>();

  LatLng? _latest;
  DateTime? _receivedAt;
  bool _waiting = false;

  void _received(Position position) {
    if (position.accuracy.abs() > kMaxPhotoFixAccuracy) return;
    final at = LatLng(position.latitude, position.longitude);
    _latest = at;
    _receivedAt = _now();
    if (_waiting) _finish(at);
  }

  /// Where the photo was taken, asked once the camera has closed: the last
  /// reading if it is recent, else the next one to arrive, or null when none
  /// does within [patience]. Ends the listening.
  Future<LatLng?> settle({Duration patience = kPhotoFixPatience}) {
    final receivedAt = _receivedAt;
    if (receivedAt != null &&
        _now().difference(receivedAt) <= kMaxPhotoFixAge) {
      _finish(_latest);
    }
    _waiting = true;
    if (_answer.isCompleted) return _answer.future;
    final timer = Timer(patience, () => _finish(null));
    return _answer.future.whenComplete(timer.cancel);
  }

  /// Ends the listening without an answer. Idempotent.
  void cancel() => _finish(null);

  void _finish(LatLng? at) {
    if (_answer.isCompleted) return;
    _answer.complete(at);
    _listening.cancel();
  }
}
