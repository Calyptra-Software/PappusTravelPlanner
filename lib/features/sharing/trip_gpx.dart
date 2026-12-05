import 'package:latlong2/latlong.dart';
import 'package:xml/xml.dart';

import '../../core/app_info.dart';
import '../../data/database/tables.dart';
import '../../data/database/track_points.dart';
import 'trip_bundle.dart';
import 'trip_pdf_sections.dart' show bundleItemIsLive, chosenBranchLocalIds;

/// MIME type of an exported set of lines.
const String tripGpxMimeType = 'application/gpx+xml';

/// File extension of an exported set of lines.
const String tripGpxExtension = 'gpx';

/// The namespace OsmAnd declares for its GPX extensions, under the prefix
/// `osmand`. Organic Maps matches the element by that literal prefixed name, so
/// the prefix is part of the format and not a free choice.
const String _osmandNamespace =
    'https://osmand.net/docs/technical/osmand-file-formats/osmand-gpx';

/// Renders the lines a trip's entries carry as a GPX 1.1 document — the format
/// every mapping tool reads — or **null** when the trip holds none.
///
/// This exists because half of what is stored has no original anywhere else:
/// importing one recording across several entries *cuts* it, and those pieces
/// live only here, as do the routes the connection search computed. The packed
/// column was chosen so a line could leave this app without a decoder having to
/// be written first; until there was a way to write one out, that was true only
/// for somebody willing to write the decoder.
///
/// A one-way view, like the PDF and the `.ics` — `.tpt` is still the export that
/// round-trips. What it keeps and what it cannot:
///
/// - **Every line is a `<trk>`, a computed route included**, in plan order.
///   GPX has an `<rte>` for how something could go, and this export once wrote
///   computed routes as one; but the apps it is read in analyze tracks only
///   (OsmAnd's elevation and speed analysis reads `<trk>` segments and nothing
///   else), and a planned route written as a track is what BRouter, Komoot and
///   OsmAnd's own planner export too. What [TrackSource] says about the line
///   (`routed`, `recorded`, `imported`) is kept in the track's `<src>`, the
///   element GPX has for where data came from.
/// - **Only live entries**, the rule the PDF and the calendar already follow:
///   the road not taken does not leave the app.
/// - **A line the map is not drawing is still exported.** Hiding one is a
///   statement about the *picture* (see [TrackDisplay]); a GPX is the record.
///   An eye quietly changing what a file contains would be the worse surprise.
/// - **Heights where the line has them, and no timestamps**, because the import
///   dropped the times deliberately and this cannot invent them. The day the
///   entry sits on is written as the track's `<desc>` — that much is real — and
///   nothing is claimed about when anybody was at any point. So this is *not*
///   the file that was imported: it is the geometry, at the ~1 m the column
///   stores, with a height on every point of a line stored with heights.
/// - **A routine's lines carry no day at all.** Its entries sit on
///   `kRoutineAnchorDay`, which is a sort origin and not a date anybody
///   travelled; writing it out would be the "1970" fiction the app refuses
///   everywhere else. The lines themselves are worth having — the commute's
///   route is a route — so a routine is exported like anything else, minus the
///   one field that would lie.
/// - **Every line carries the color the map draws it in**: the entry's own, or
///   the trip's accent when it has none, which is what a null means there. GPX
///   has no color of its own, so it goes into the track's `<extensions>` as
///   `<osmand:color>`, an element both OsmAnd and Organic Maps read; the
///   red of an entry under way is a state of the moment and is not written.
///
/// With [itemId], only the lines of the entry whose `localId` that is, for
/// opening one leg elsewhere, and whether or not the entry is live: asked for
/// on the entry itself, its lines are what was asked for.
///
/// Pure (no database, no `BuildContext`), like its two siblings.
/// [exportedAt] stamps the document (defaults to now); tests pass a fixed value
/// to get a byte-stable file.
String? buildTripGpx({
  required TripBundle bundle,
  int? itemId,
  String? creator,
  DateTime? exportedAt,
}) {
  final chosen = chosenBranchLocalIds(bundle);
  final isRoutine = bundle.trip.kind == TripKind.routine;
  final lines = <({BundleItem item, BundleTrack track})>[
    for (final item in bundle.items)
      if (itemId == null
          ? bundleItemIsLive(item, chosen)
          : item.localId == itemId)
        for (final track in item.tracks) (item: item, track: track),
  ];
  if (lines.isEmpty) return null;

  final builder = XmlBuilder();
  builder.processing('xml', 'version="1.0" encoding="UTF-8"');
  builder.element(
    'gpx',
    attributes: {
      'version': '1.1',
      'creator': creator ?? kAppName,
      'xmlns': 'http://www.topografix.com/GPX/1/1',
      'xmlns:osmand': _osmandNamespace,
    },
    nest: () {
      builder.element(
        'metadata',
        nest: () {
          _text(builder, 'name', bundle.trip.title);
          // The file's own creation time, which is the one time here nobody has
          // to guess at.
          _text(
            builder,
            'time',
            (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
          );
        },
      );
      for (final line in lines) {
        _line(
          builder,
          line.item,
          line.track,
          isRoutine: isRoutine,
          colorValue: line.item.colorValue ?? bundle.trip.colorValue,
        );
      }
    },
  );
  return builder.buildDocument().toXmlString(pretty: true, indent: '  ');
}

/// One stored line as a `<trk>` drawn in [colorValue] (ARGB).
void _line(
  XmlBuilder builder,
  BundleItem item,
  BundleTrack track, {
  required bool isRoutine,
  required int colorValue,
}) {
  final List<LatLng> points;
  try {
    points = decodeTrackPoints(track.points);
  } on FormatException {
    // A line that will not decode is left out rather than written as an empty
    // one: the same trade the map makes, where a row from somebody else's copy
    // must not cost the whole trip its drawing.
    return;
  }
  if (points.length < 2) return;
  final elevations = trackElevationsOrNull(track.elevations, points.length);

  // The children in the order GPX 1.1 fixes for a <trk>: name, desc, src,
  // type, extensions, then the segment. A strict reader rejects any other.
  builder.element(
    'trk',
    nest: () {
      final name = _nameOf(item, track);
      if (name != null) _text(builder, 'name', name);
      // The day this entry sits on, on a trip that has days. A date and not a
      // time: the points carry no clock, and writing one would invent the very
      // thing the import dropped.
      if (!isRoutine) _text(builder, 'desc', _isoDay(item.date));
      // Where the line came from: a router's proposal, a recording, a file.
      _text(builder, 'src', track.source.name);
      // The portable mode key the bundle already denormalized — "walk",
      // "train", or whatever the user called their own mode.
      if (item.mode != null) _text(builder, 'type', item.mode!);
      builder.element(
        'extensions',
        nest: () => _text(builder, 'osmand:color', _gpxColor(colorValue)),
      );
      builder.element(
        'trkseg',
        nest: () => _points(builder, points, elevations, 'trkpt'),
      );
    },
  );
}

void _points(
  XmlBuilder builder,
  List<LatLng> points,
  List<double>? elevations,
  String pointElement,
) {
  for (final (index, point) in points.indexed) {
    builder.element(
      pointElement,
      attributes: {
        // Five decimals is what the column holds (~1 m); more digits would be
        // precision this app does not have to give.
        'lat': point.latitude.toStringAsFixed(5),
        'lon': point.longitude.toStringAsFixed(5),
      },
      // The height, where the line has one for every point: a tenth of a
      // meter, which is what the column holds.
      nest: elevations == null
          ? null
          : () => _text(builder, 'ele', elevations[index].toStringAsFixed(1)),
    );
  }
}

/// What to call one line in a reader's list: the entry it belongs to, and the
/// name the file gave the line, when either exists.
///
/// Nothing is invented — an entry with no label and a line with no name simply
/// get no `<name>`, which is the rule the table itself follows.
String? _nameOf(BundleItem item, BundleTrack track) {
  final parts = [?_labelOf(item), ?track.name];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// An entry's title, else its ends, else its place, else null.
String? _labelOf(BundleItem item) =>
    item.title ??
    (item.fromLocation != null || item.toLocation != null
        ? '${item.fromLocation ?? '?'} → ${item.toLocation ?? '?'}'
        : item.location);

/// The name the lines of [item] leave the app under: the entry's label, else
/// the trip's title, made into a name every file system takes (the characters
/// Windows refuses, and the separators read as a folder, become `_`).
String itemGpxFileName(TripBundle bundle, BundleItem item) {
  final cleaned = (_labelOf(item) ?? bundle.trip.title)
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
      .trim()
      // Windows drops a trailing dot or space.
      .replaceAll(RegExp(r'[. ]+$'), '');
  return '${cleaned.isEmpty ? 'lines' : cleaned}.$tripGpxExtension';
}

/// An ARGB color as the `#RRGGBB` both OsmAnd and Organic Maps read. The
/// alpha is dropped, since every color the app offers is opaque. `%` and not
/// a mask, since bitwise operators are 32-bit on the web.
String _gpxColor(int argb) =>
    '#${(argb % 0x1000000).toRadixString(16).padLeft(6, '0').toUpperCase()}';

String _isoDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

void _text(XmlBuilder builder, String name, String value) =>
    builder.element(name, nest: () => builder.text(value));
