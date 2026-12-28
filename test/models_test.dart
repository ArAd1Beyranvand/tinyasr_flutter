import 'package:flutter_test/flutter_test.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  test('catalog includes Persian and English packs with verified URLs', () {
    expect(TinyAsrModels.fa.file.fileName, 'fa.tzf.gz');
    expect(
      TinyAsrModels.fa.file.url,
      'https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/fa.tzf.gz',
    );
    expect(TinyAsrModels.en.file.fileName, 'en-ru-uk.tzf.gz');
    expect(
      TinyAsrModels.vad.url,
      'https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/silero_vad.onnx.gz',
    );
    expect(TinyAsrModels.tinypar.fileName, 'tinypar.tpar.gz');
    expect(TinyAsrModels.tinylid.fileName, 'tinylid.bin.gz');
  });

  test('forLanguage prefers dedicated Persian and default English packs', () {
    expect(TinyAsrModels.forLanguage('fa').id, 'fa');
    expect(TinyAsrModels.forLanguage('en').id, 'en-ru-uk');
    expect(TinyAsrModels.forLanguage('ar').id, 'ar');
    expect(TinyAsrModels.forLanguage('zh').file.sha256, isNotEmpty);
  });

  test('every ASR pack has a Hugging Face models/ URL and sha256', () {
    expect(TinyAsrModels.asr, isNotEmpty);
    for (final model in TinyAsrModels.asr) {
      expect(model.file.url, contains('/models/${model.file.fileName}'));
      expect(model.file.sha256, hasLength(64));
      expect(model.file.bytes, greaterThan(1000));
      expect(model.languages, isNotEmpty);
    }
  });

  test('unknown language throws', () {
    expect(
      () => TinyAsrModels.forLanguage('xx-not-a-lang'),
      throwsArgumentError,
    );
  });
}
