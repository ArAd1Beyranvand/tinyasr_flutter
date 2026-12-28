import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  test('round-trips 16 kHz mono PCM WAV', () {
    final samples = Float32List.fromList([0, 0.5, -0.5, 0.25]);
    final wav = TinyAsrWav.encodePcm16(samples);
    final decoded = TinyAsrWav.decode(wav);
    expect(decoded.sampleRate, 16000);
    expect(decoded.channels, 1);
    expect(decoded.samples.length, samples.length);
    expect(decoded.samples[1], closeTo(0.5, 0.001));
    expect(decoded.samples[2], closeTo(-0.5, 0.001));
  });

  test('rejects non-WAV bytes with a clear error', () {
    expect(
      () => TinyAsrWav.decode(Uint8List.fromList(List<int>.filled(64, 1))),
      throwsA(
        isA<TinyAsrAudioException>().having(
          (e) => e.message,
          'message',
          contains('Not a WAV file'),
        ),
      ),
    );
  });

  test('rejects stereo and non-16 kHz WAV files', () {
    final samples = Float32List(8);
    final wav = TinyAsrWav.encodePcm16(samples);
    final stereo = Uint8List.fromList(wav);
    stereo[22] = 2; // channels
    expect(
      () => TinyAsrWav.decode(stereo),
      throwsA(
        isA<TinyAsrAudioException>().having(
          (e) => e.message,
          'message',
          contains('mono'),
        ),
      ),
    );

    final wrongRate = TinyAsrWav.encodePcm16(samples, sampleRate: 44100);
    expect(
      () => TinyAsrWav.decode(wrongRate),
      throwsA(
        isA<TinyAsrAudioException>().having(
          (e) => e.message,
          'message',
          contains('16 kHz'),
        ),
      ),
    );
  });

  test('converts 16-bit PCM to float', () {
    final bytes = Uint8List(4);
    final data = ByteData.sublistView(bytes);
    data.setInt16(0, 0, Endian.little);
    data.setInt16(2, 32767, Endian.little);
    final floats = TinyAsrWav.pcm16LeToFloat32(bytes);
    expect(floats[0], 0);
    expect(floats[1], closeTo(32767 / 32768.0, 1e-6));
  });
}
