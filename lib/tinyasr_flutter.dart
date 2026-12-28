/// Offline on-device speech recognition for Flutter, powered by Telegram TinyASR.
///
/// Load a model with [TinyAsrEngine.load], then transcribe files or stream
/// microphone audio. Models are downloaded on demand with
/// [TinyAsrModelDownloader]; they are not bundled in this package.
library;

export 'src/downloader.dart';
export 'src/engine.dart';
export 'src/exceptions.dart';
export 'src/models.dart';
export 'src/native_library.dart';
export 'src/result.dart';
export 'src/wav.dart';
