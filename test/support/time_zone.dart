import 'dart:ffi';
import 'dart:io';

/// The `skip:` for a test that moves the process to another time zone with
/// [setTimeZone], which needs the C library of Linux.
final Object? skipWithoutTimeZones = Platform.isLinux
    ? null
    : 'changes the time zone through glibc';

final _libc = DynamicLibrary.process();

final _malloc = _libc
    .lookupFunction<
      Pointer<Uint8> Function(Size),
      Pointer<Uint8> Function(int)
    >('malloc');

final _setenv = _libc
    .lookupFunction<
      Int32 Function(Pointer<Uint8>, Pointer<Uint8>, Int32),
      int Function(Pointer<Uint8>, Pointer<Uint8>, int)
    >('setenv');

final _unsetenv = _libc
    .lookupFunction<
      Int32 Function(Pointer<Uint8>),
      int Function(Pointer<Uint8>)
    >('unsetenv');

final _tzset = _libc.lookupFunction<Void Function(), void Function()>('tzset');

/// Moves this process to the time zone [name], as a flight moves a phone. Null
/// goes back to the one the tests were started in.
void setTimeZone(String? name) {
  final zone = name ?? Platform.environment['TZ'];
  if (zone == null) {
    _unsetenv(_cString('TZ'));
  } else {
    _setenv(_cString('TZ'), _cString(zone), 1);
  }
  _tzset();
}

/// A few bytes per call that are never freed, which a test can afford.
Pointer<Uint8> _cString(String text) {
  final bytes = _malloc(text.length + 1);
  for (var i = 0; i < text.length; i++) {
    bytes[i] = text.codeUnitAt(i);
  }
  bytes[text.length] = 0;
  return bytes;
}
