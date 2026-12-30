/// How a trip is laid out in a shared folder.
///
/// Every device writes a `.tpt` of its own per trip and only reads those of the
/// others, so no file ever has two writers. The bytes of attachments are kept
/// out of it, each in a file that is written once: otherwise every edit would
/// have every photo transferred again, once per device.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../merge/trip_history.dart' show newUid;
import '../trip_bundle.dart';

/// The folder in the shared one that holds the attachments of all its trips.
const String kFolderPhotos = 'pappus-photos';

/// The bytes of an attachment and of its preview.
typedef AttachmentFile = ({Uint8List bytes, Uint8List? thumbnail});

final _tripFile = RegExp(
  r'\.([A-Za-z0-9_-]{16})\.[A-Za-z0-9_-]{16}(\..+)?\.tpt$',
);
final _uid = RegExp(r'^[A-Za-z0-9_-]{16}$');

/// Whether [uid] is an id as this app makes them. Ids come from files other
/// people can write, so none may become a file name unchecked.
bool isSafeUid(String uid) => _uid.hasMatch(uid);

/// The trip a file belongs to, or null when it is none of ours. A copy a syncer
/// has put beside the original (`….sync-conflict-….tpt`) is one of ours, too.
String? tripUidOfFile(String name) =>
    name.startsWith('.') ? null : _tripFile.firstMatch(name)?.group(1);

/// A name for this device's file of a trip. It keeps the [title] it was created
/// with, which only serves whoever looks into the folder.
String newTripFileName(String title, String tripUid) {
  final readable = title
      .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '')
      .trim();
  final short = String.fromCharCodes(readable.runes.take(40)).trim();
  return '${short.isEmpty ? 'Trip' : short}.$tripUid.${newUid()}.tpt';
}

String previewName(String attachmentUid) => '$attachmentUid.preview';

/// [bundle] as it is written to the folder.
Uint8List encodeForFolder(TripBundle bundle) {
  final json = bundle.toJson()
    // Private, and would write the file anew for every day folded away.
    ..remove('collapsedDays');
  for (final a in _attachments(json)) {
    a
      ..remove('bytes')
      ..remove('thumbnail');
  }
  return utf8.encode(jsonEncode(json));
}

/// The ids of all attachments in [bundle] that can have a file.
Set<String> attachmentUids(TripBundle bundle) => {
  for (final a in [
    ...bundle.attachments,
    for (final g in bundle.groups) ...g.attachments,
    for (final i in bundle.items) ...i.attachments,
  ])
    if (a.uid case final uid? when isSafeUid(uid)) uid,
};

/// [bundle] with the bytes of the attachments in [files].
TripBundle withFiles(TripBundle bundle, Map<String, AttachmentFile> files) {
  if (files.isEmpty) return bundle;
  final json = bundle.toJson();
  for (final a in _attachments(json)) {
    if (files[a['uid']] case (:final bytes, :final thumbnail)) {
      a['bytes'] = base64Encode(bytes);
      a['thumbnail'] = thumbnail == null ? null : base64Encode(thumbnail);
    }
  }
  return TripBundle.fromJson(json);
}

Iterable<Map<String, dynamic>> _attachments(Map<String, dynamic> json) => [
  json,
  ...(json['groups'] as List).cast<Map<String, dynamic>>(),
  ...(json['items'] as List).cast<Map<String, dynamic>>(),
].expand((o) => (o['attachments'] as List? ?? []).cast<Map<String, dynamic>>());
