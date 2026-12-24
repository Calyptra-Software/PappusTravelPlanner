import 'dart:math' as math;

import 'navigation.dart';

/// Something navigation says out loud.
sealed class NavAnnouncement {
  const NavAnnouncement();
}

/// A cue, some way [ahead] in meters, or due now where that is null, with the
/// cue that follows it too soon for an announcement ahead of its own.
class CueAnnouncement extends NavAnnouncement {
  const CueAnnouncement(this.cue, {this.ahead, this.then});

  final NavCue cue;
  final int? ahead;
  final NavCue? then;
}

/// The traveler has left the route, or is not on it yet.
class OffRouteAnnouncement extends NavAnnouncement {
  const OffRouteAnnouncement();
}

/// The traveler goes back along the route.
class WrongWayAnnouncement extends NavAnnouncement {
  const WrongWayAnnouncement();
}

/// Where a traveler being navigated is: on the route, off it, or on the way
/// back to it.
enum NavPlace { route, off, wayBack }

/// How long leaving the route, or going the wrong way along it, is not said
/// again after it was: at the edge of the room beside the line the readings
/// go back and forth.
const Duration kAnnouncementPause = Duration(seconds: 30);

/// Decides, reading by reading, what navigation says out loud: each cue once
/// ahead ([NavMode.aheadMeters]) and once when it is due
/// ([NavMode.dueMeters]), and once that the traveler left the route or goes
/// the wrong way.
class NavAnnouncer {
  /// The cues said, by their place along the line, and whether as due.
  final Map<double, bool> _saidDue = {};

  NavPlace _place = NavPlace.route;
  bool _wasWrongWay = false;

  /// Whether leaving the route, or the wrong way, was said since it began.
  bool _toldOff = false;
  bool _toldWrongWay = false;
  DateTime? _offAt;
  DateTime? _wrongWayAt;

  /// Whether the traveler was seen on the way, not only near the route's end:
  /// on a round trip the first reading may be put there, and the start is no
  /// arrival.
  bool _underway = false;

  /// Whether the traveler is at the route's end, after which leaving it is
  /// nothing to say.
  bool _arrived = false;

  /// What to say at a reading taken at [now], or null: the traveler is at
  /// [place], goes the [wrongWay] or not, and has [next] before them, [meters]
  /// away, of the [line] they are on, traveled by [mode].
  NavAnnouncement? update({
    required NavPlace place,
    required bool wrongWay,
    required DateTime now,
    ({NavCue cue, double meters, NavMode mode, NavRoute line})? next,
  }) {
    final from = _place;
    _place = place;
    if (place == NavPlace.off) {
      if (_toldOff || _arrived || !_mayRepeat(_offAt, now)) return null;
      _toldOff = true;
      _offAt = now;
      return const OffRouteAnnouncement();
    }
    _toldOff = false;

    if (place == NavPlace.wayBack || from == NavPlace.wayBack) {
      // Another line, whose cues are its own.
      if (place != from) _saidDue.clear();
    } else if (from == NavPlace.off || (_wasWrongWay && !wrongWay)) {
      // Coming to a missed turn again, it is due again.
      _saidDue.updateAll((_, _) => false);
    }
    _wasWrongWay = wrongWay;
    if (wrongWay) {
      if (_toldWrongWay || _arrived || !_mayRepeat(_wrongWayAt, now)) {
        return null;
      }
      _toldWrongWay = true;
      _wrongWayAt = now;
      return const WrongWayAnnouncement();
    }
    _toldWrongWay = false;
    if (next == null) return null;
    return _cue(next.cue, next.meters, next.mode, next.line);
  }

  NavAnnouncement? _cue(
    NavCue cue,
    double meters,
    NavMode mode,
    NavRoute line,
  ) {
    final arrival = cue is ArriveCue;
    // The way back ends at the route, not at the destination.
    if (arrival && _place == NavPlace.wayBack) return null;
    if (!arrival || meters > mode.aheadMeters) {
      _underway = true;
      _arrived = false;
    } else if (!_underway) {
      _arrived = true;
      return null;
    }

    // "You have reached your destination" is not said a few seconds early.
    final due = arrival ? mode.nowMeters : mode.dueMeters;
    final said = _saidDue[cue.along];
    if (meters <= due) {
      if (said ?? false) return null;
      _saidDue[cue.along] = true;
      if (arrival) _arrived = true;
      return CueAnnouncement(cue, then: _rightAfter(cue, mode, line));
    }
    if (meters > mode.aheadMeters) {
      // Out of its reach again, as on a lap walked twice; a little beyond it
      // is a reading's jitter.
      if (meters > 1.2 * mode.aheadMeters) _saidDue.remove(cue.along);
      return null;
    }
    // Right before it is due, the one would cut the other off.
    if (said != null || meters <= 2 * due) return null;
    _saidDue[cue.along] = false;
    return CueAnnouncement(cue, ahead: spokenMeters(meters));
  }

  /// The cue that follows [cue] so soon that it is not said ahead itself; the
  /// arrival is said by itself.
  static NavCue? _rightAfter(NavCue cue, NavMode mode, NavRoute line) {
    for (final other in line.cues) {
      if (other.along <= cue.along) continue;
      final near = other.along - cue.along <= 2 * mode.dueMeters;
      return near && other is! ArriveCue ? other : null;
    }
    return null;
  }

  static bool _mayRepeat(DateTime? last, DateTime now) =>
      last == null || now.difference(last) >= kAnnouncementPause;
}

/// [meters] as they are said: to the ten below a hundred, else to the fifty.
int spokenMeters(double meters) {
  final step = meters < 95 ? 10 : 50;
  return math.max(1, (meters / step).round()) * step;
}
