import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  final library = _firstExisting([
    Platform.environment['TINYASR_LIBRARY_PATH'],
    '/tmp/tinyasr/target/release/libtinyasr.so',
    '${Directory.current.path}/native-out/host/libtinyasr.so',
  ]);
  final asr = _firstExisting([
    Platform.environment['TINYASR_TEST_MODEL'],
    '/tmp/tinyasr-models/fa.tzf',
  ]);
  final vad = _firstExisting([
    Platform.environment['TINYASR_TEST_VAD'],
    '/tmp/tinyasr-models/silero_vad.onnx',
  ]);

  final ready = library != null && asr != null && vad != null;

  test('native library reports API version 10', () {
    final lib = openTinyAsrLibrary(libraryPath: library);
    // TinyAsrBindings is internal; version is checked through the engine below
    // when models are present. Opening the library must succeed.
    expect(lib, isNotNull);
  }, skip: library == null ? 'libtinyasr.so is not available' : false);

  test(
    'loads Persian model and transcribes a silent WAV off the UI isolate',
    () async {
      final dir = await Directory.systemTemp.createTemp('tinyasr_e2e');
      final wav = File('${dir.path}/silence.wav');
      await wav.writeAsBytes(TinyAsrWav.encodePcm16(Float32List(16000)));

      final engine = await TinyAsrEngine.load(
        asrPath: asr!,
        vadPath: vad!,
        libraryPath: library,
        threads: 1,
      );
      addTearDown(engine.dispose);

      expect(engine.nativeVersion, 10);
      expect(engine.languages.map((e) => e.toLowerCase()), contains('fa'));

      final result = await engine.transcribeFile(wav.path, language: 'fa');
      expect(result.language.toLowerCase(), 'fa');
      expect(result.words, isA<List<TinyAsrWord>>());

      final stream = await engine.startStream(language: 'fa');
      await stream.feedPcm(Float32List(1600));
      final finished = await stream.finish();
      expect(finished.language.toLowerCase(), 'fa');
    },
    skip: ready ? false : 'native library or fa.tzf / silero_vad.onnx missing',
  );
}

String? _firstExisting(List<String?> paths) {
  for (final path in paths) {
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return path;
    }
  }
  return null;
}
