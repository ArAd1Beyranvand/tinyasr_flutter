import 'dart:ffi';
import 'dart:io';

import 'exceptions.dart';

/// Opens the TinyASR native library for the current platform.
DynamicLibrary openTinyAsrLibrary({String? libraryPath}) {
  if (libraryPath != null && libraryPath.isNotEmpty) {
    return DynamicLibrary.open(libraryPath);
  }
  final envPath = Platform.environment['TINYASR_LIBRARY_PATH'];
  if (envPath != null && envPath.isNotEmpty) {
    return DynamicLibrary.open(envPath);
  }

  if (Platform.isIOS) {
    // Static library linked into the process with -force_load.
    return DynamicLibrary.process();
  }
  if (Platform.isAndroid) {
    return DynamicLibrary.open('libtinyasr.so');
  }
  if (Platform.isLinux) {
    for (final candidate in _linuxCandidates()) {
      if (File(candidate).existsSync()) {
        return DynamicLibrary.open(candidate);
      }
    }
    try {
      return DynamicLibrary.open('libtinyasr.so');
    } on ArgumentError catch (error) {
      throw TinyAsrException(
        'Could not load libtinyasr.so. Set TINYASR_LIBRARY_PATH to the built library.',
        cause: error,
      );
    }
  }
  if (Platform.isMacOS) {
    try {
      return DynamicLibrary.process();
    } catch (_) {
      return DynamicLibrary.open('libtinyasr.dylib');
    }
  }
  throw TinyAsrException(
    'tinyasr_flutter currently supports Android and iOS '
    '(host ${Platform.operatingSystem} is available for tests).',
  );
}

List<String> _linuxCandidates() {
  final cwd = Directory.current.path;
  return [
    '$cwd/libtinyasr.so',
    '$cwd/native-out/linux-x86_64/libtinyasr.so',
    '/tmp/tinyasr/target/release/libtinyasr.so',
  ];
}
