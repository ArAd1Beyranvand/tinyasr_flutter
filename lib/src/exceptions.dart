/// Errors thrown by the TinyASR Flutter plugin.
class TinyAsrException implements Exception {
  /// Creates an exception with a human-readable [message].
  const TinyAsrException(this.message, {this.cause});

  /// What went wrong.
  final String message;

  /// Optional underlying error.
  final Object? cause;

  @override
  String toString() => cause == null
      ? 'TinyAsrException: $message'
      : 'TinyAsrException: $message ($cause)';
}

/// Audio that is not 16 kHz mono PCM / WAV as required by TinyASR.
class TinyAsrAudioException extends TinyAsrException {
  /// Creates an audio-format exception.
  const TinyAsrAudioException(super.message, {super.cause});
}

/// Model download, cache, or checksum failure.
class TinyAsrModelException extends TinyAsrException {
  /// Creates a model exception.
  const TinyAsrModelException(super.message, {super.cause});
}
