# tinyasr_flutter

[![CI](https://github.com/vahid75hj/tinyasr_flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/vahid75hj/tinyasr_flutter/actions/workflows/ci.yml)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)
[![pub package](https://img.shields.io/badge/pub-tinyasr__flutter-blue)](https://pub.dev/packages/tinyasr_flutter)

Offline, on-device speech recognition for **Flutter on Android and iOS**, powered by Telegram's [TinyASR](https://github.com/dkaraush/tinyasr) engine.

TinyASR runs fully on the device: streaming recognition with partial results, a second-pass full-context decode, punctuation, capitalization, word timestamps, optional paragraph breaks, Silero VAD, and optional spoken language identification (`tinylid`). Models are quantized INT4 packs of about 30–38 MiB and are **downloaded on demand** — they are not bundled in this pub package.

## Features

- Flutter FFI plugin (`ffiPlugin`) for Android and iOS
- High-level Dart API: `TinyAsrEngine.load`, file transcription, `startStream` / `feedPcm` / `finish`
- Inference on a background isolate so the UI thread does not jank
- Pure-Dart WAV / PCM helper with strict 16 kHz mono validation
- Curated model catalog, including **Persian (`fa`)** and **English (`en`)**
- Prebuilt native libraries from GitHub Releases (no Rust toolchain required for app developers)
- Scripts and GitHub Actions to rebuild `libtinyasr.so` and `TinyASR.xcframework` from source

## Installation

```yaml
dependencies:
  tinyasr_flutter: ^0.1.0
```

Native libraries are fetched at build time from the matching GitHub Release (`v0.1.0`) and verified with SHA-256.

### Android

The plugin downloads `libtinyasr.so` for `arm64-v8a`, `armeabi-v7a`, and `x86_64`.

Local override while developing:

```bash
export TINYASR_NATIVE_DIR=/path/to/jniLibs   # contains <abi>/libtinyasr.so
# or
./gradlew -PtinyasrNativeDir=/path/to/jniLibs
```

Add microphone / network permissions in the **app** manifest if you record or download models:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
```

### iOS

The podspec downloads `TinyASR.xcframework` (static library for device `aarch64-apple-ios` and simulator `aarch64-apple-ios-sim` / `x86_64-apple-ios`). Dart resolves symbols with `DynamicLibrary.process()`. `ios/Classes/tinyasr_flutter.c` references the C API so the static archive is not stripped.

Local override:

```bash
export TINYASR_XCFRAMEWORK=/path/to/TinyASR.xcframework
```

Add to the app `Info.plist`:

```xml
<key>NSMicrophoneUsageDescription</key>
<string>This app needs the microphone to transcribe speech offline.</string>
```

Minimums: Android `minSdk` 24, iOS 15.

## Quick start

### Download a model

```dart
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

final downloader = TinyAsrModelDownloader();
final files = await downloader.ensure(
  TinyAsrModels.fa, // or TinyAsrModels.en / TinyAsrModels.forLanguage('en')
  paragraphModel: true,
  onProgress: (p) => print('${p.stage} ${p.fileName} ${p.fraction}'),
);
```

Models are cached under the app support directory. Gzipped Hugging Face files (`*.tzf.gz`, `silero_vad.onnx.gz`, optional `tinypar.tpar.gz` and `tinylid.bin.gz`) are verified with SHA-256 and decompressed.

### File transcription

Audio must be **16 kHz mono**. WAV may be 16-bit PCM or 32-bit float. Other formats fail with a clear `TinyAsrAudioException`.

```dart
final engine = await TinyAsrEngine.load(
  asrPath: files.asrPath,
  vadPath: files.vadPath,
  paraPath: files.paraPath,
);

final result = await engine.transcribeFile('/path/to/clip.wav', language: 'fa');
print(result.text);
for (final word in result.words) {
  print('${word.text} ${word.start}-${word.end}');
}

await engine.dispose();
```

Raw 16-bit PCM:

```dart
final pcm = TinyAsrWav.pcm16LeToFloat32(pcm16leBytes);
final result = await engine.transcribePcm(pcm, language: 'en');
```

### Streaming / live transcription

TinyASR v10 recognizes **exactly one language** per session. Pass a single code such as `fa` or `en`.

```dart
final stream = await engine.startStream(language: 'fa');
stream.partials.listen((partial) => print(partial.text));

// Microphone callbacks typically deliver 16-bit PCM:
await stream.feedPcm16(chunk);

final finalResult = await stream.finish(); // second-pass full-context decode
print(finalResult.text);
```

## Models

Official runtime files: [huggingface.co/TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) (`models/`).

| Language | Pack | File |
| --- | --- | --- |
| Persian | `fa` | `fa.tzf.gz` |
| English (default) | `en-ru-uk` | `en-ru-uk.tzf.gz` |
| English / Spanish / Italian / Portuguese | `en-es-it-pt` | `en-es-it-pt.tzf.gz` |
| Arabic | `ar` | `ar.tzf.gz` |
| Chinese | `zh` | `zh.tzf.gz` |
| Hindi / Marathi / Urdu | `hi-mr-ur` | `hi-mr-ur.tzf.gz` |
| … | see `TinyAsrModels.asr` | 38 ASR packs |

Shared files:

- `silero_vad.onnx.gz` (required)
- `tinypar.tpar.gz` (optional paragraphs)
- `tinylid.bin.gz` (optional language ID)

`TinyAsrModels.forLanguage('fa')` selects the dedicated Persian pack. `TinyAsrModels.forLanguage('en')` selects `en-ru-uk`, the pack used in the Hugging Face quick start.

## Build native libraries from source

```bash
# Host (Linux/macOS) shared library for tests
scripts/build_native.sh host

# Android ABIs (NDK + cargo-ndk)
scripts/build_native.sh android

# iOS xcframework (macOS + Xcode)
scripts/build_native.sh ios
```

The script clones [dkaraush/tinyasr](https://github.com/dkaraush/tinyasr) and builds with `--features c-api`. Upstream `Cargo.toml` emits a static library; Android/Linux/Dart tests request a `cdylib` so `DynamicLibrary.open` can load `libtinyasr.so`.

On a version tag `v*`, `.github/workflows/build-native.yml` cross-compiles Android on `ubuntu-latest` and iOS on `macos-latest`, then attaches:

- `libtinyasr-arm64-v8a.so`
- `libtinyasr-armeabi-v7a.so`
- `libtinyasr-x86_64.so`
- `TinyASR.xcframework.zip`
- `SHA256SUMS`

## Regenerating FFI bindings

Headers in `src/tinyasr.h` and `src/tinylid.h` are copied from upstream. After updating them:

```bash
dart run ffigen --config ffigen.yaml
```

## Example

```bash
cd example
flutter run
```

The example defaults to Persian and English, downloads the selected pack with a progress bar, records from the microphone or opens a WAV/PCM file, and shows live partial text plus the final punctuated transcript.

## License

This plugin is licensed under the **GNU General Public License v3.0** (see [LICENSE](LICENSE)), matching upstream TinyASR.

If you distribute an application that ships this library or the TinyASR models, GPL-3.0 requires that you release the corresponding source of the app.

## Attribution

- Engine and C API: [dkaraush/tinyasr](https://github.com/dkaraush/tinyasr)
- Models: [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) (Telegram)
- Voice activity detection: [Silero VAD](https://github.com/snakers4/silero-vad) (MIT)

This package is an independent Flutter FFI wrapper. It is not an official Telegram or TinyASR product.
