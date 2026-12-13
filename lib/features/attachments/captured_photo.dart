/// The file the camera app writes a photograph to, on its way into the
/// database.
///
/// Split by platform like `open_file.dart`: only Android has a camera app to
/// write one (`application/camera.dart`).
library;

export 'captured_photo_io.dart'
    if (dart.library.js_interop) 'captured_photo_web.dart';
