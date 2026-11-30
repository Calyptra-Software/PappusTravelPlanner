/// What a traveler does at a turn of a route: the command of a BRouter voice
/// hint (`VoiceHint.java`), or what a ski run's next leg is. Stored by name,
/// so the order is free.
enum TurnKind {
  straight,
  left,
  slightLeft,
  sharpLeft,
  right,
  slightRight,
  sharpRight,
  keepLeft,
  keepRight,
  uTurnLeft,
  uTurnRight,
  uTurn,
  roundabout,
  roundaboutLeft,
  exitLeft,
  exitRight;

  /// The kind of BRouter's command [code], or null for one that is no turn:
  /// off route (12), a straight line (16), the end (100), or one this app
  /// does not know.
  static TurnKind? ofBrouterCode(int code) => switch (code) {
    1 => straight,
    2 => left,
    3 => slightLeft,
    4 => sharpLeft,
    5 => right,
    6 => slightRight,
    7 => sharpRight,
    8 => keepLeft,
    9 => keepRight,
    10 => uTurnLeft,
    11 => uTurnRight,
    13 => roundabout,
    14 => roundaboutLeft,
    15 => uTurn,
    17 => exitLeft,
    18 => exitRight,
    _ => null,
  };

  static TurnKind? byName(String? name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }
}

/// A turn on a routed line: at point [index] of its line, what to do, and
/// for a roundabout which exit to take ([exit], 0 where it says nothing).
class RouteTurn {
  const RouteTurn(this.index, this.kind, {this.exit = 0});

  final int index;
  final TurnKind kind;
  final int exit;

  /// The same turn at point [index] of another line, for a line this one
  /// became part of.
  RouteTurn at(int index) => RouteTurn(index, kind, exit: exit);

  @override
  bool operator ==(Object other) =>
      other is RouteTurn &&
      other.index == index &&
      other.kind == kind &&
      other.exit == exit;

  @override
  int get hashCode => Object.hash(index, kind, exit);

  @override
  String toString() => 'RouteTurn($index, $kind, exit: $exit)';
}
