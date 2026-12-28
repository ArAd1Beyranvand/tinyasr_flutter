import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'exceptions.dart';
import 'models.dart';

/// Downloads official TinyASR models into the app support directory.
class TinyAsrModelDownloader {
  /// Creates a downloader.
  ///
  /// [cacheDirectory] overrides the default `{appSupport}/tinyasr_models`.
  TinyAsrModelDownloader({Directory? cacheDirectory, HttpClient? httpClient})
    : _cacheDirectory = cacheDirectory,
      _httpClient = httpClient;

  final Directory? _cacheDirectory;
  final HttpClient? _httpClient;

  /// Resolves the cache directory, creating it if needed.
  Future<Directory> cacheDirectory() async {
    final override = _cacheDirectory;
    if (override != null) {
      await override.create(recursive: true);
      return override;
    }
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/tinyasr_models');
    await dir.create(recursive: true);
    return dir;
  }

  /// Ensures [model], Silero VAD, and optional extras are cached locally.
  Future<TinyAsrModelFiles> ensure(
    TinyAsrModel model, {
    bool paragraphModel = false,
    bool languageId = false,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  }) async {
    final dir = await cacheDirectory();
    final asrPath = await _ensureFile(dir, model.file, onProgress);
    final vadPath = await _ensureFile(dir, TinyAsrModels.vad, onProgress);
    String? paraPath;
    String? lidPath;
    if (paragraphModel) {
      paraPath = await _ensureFile(dir, TinyAsrModels.tinypar, onProgress);
    }
    if (languageId) {
      lidPath = await _ensureFile(dir, TinyAsrModels.tinylid, onProgress);
    }
    return TinyAsrModelFiles(
      model: model,
      asrPath: asrPath,
      vadPath: vadPath,
      paraPath: paraPath,
      lidPath: lidPath,
    );
  }

  Future<String> _ensureFile(
    Directory dir,
    TinyAsrModelFile file,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  ) async {
    final uncompressed = File('${dir.path}/${file.uncompressedName}');
    if (await uncompressed.exists() && await uncompressed.length() > 0) {
      onProgress?.call(
        TinyAsrDownloadProgress(
          fileName: file.uncompressedName,
          receivedBytes: file.bytes,
          totalBytes: file.bytes,
          stage: 'done',
        ),
      );
      return uncompressed.path;
    }

    final gz = File('${dir.path}/${file.fileName}');
    if (!await gz.exists() || await gz.length() != file.bytes) {
      await _download(file, gz, onProgress);
    }

    onProgress?.call(
      TinyAsrDownloadProgress(
        fileName: file.fileName,
        receivedBytes: file.bytes,
        totalBytes: file.bytes,
        stage: 'verify',
      ),
    );
    final digest = sha256.convert(await gz.readAsBytes()).toString();
    if (digest != file.sha256) {
      await gz.delete();
      throw TinyAsrModelException(
        'SHA-256 mismatch for ${file.fileName}: expected ${file.sha256}, got $digest.',
      );
    }

    onProgress?.call(
      TinyAsrDownloadProgress(
        fileName: file.fileName,
        receivedBytes: file.bytes,
        totalBytes: file.bytes,
        stage: 'decompress',
      ),
    );
    await _gunzip(gz, uncompressed);
    onProgress?.call(
      TinyAsrDownloadProgress(
        fileName: file.uncompressedName,
        receivedBytes: file.bytes,
        totalBytes: file.bytes,
        stage: 'done',
      ),
    );
    return uncompressed.path;
  }

  Future<void> _download(
    TinyAsrModelFile file,
    File destination,
    void Function(TinyAsrDownloadProgress progress)? onProgress,
  ) async {
    final client = _httpClient ?? HttpClient();
    final owned = _httpClient == null;
    try {
      final request = await client.getUrl(Uri.parse(file.url));
      request.followRedirects = true;
      request.maxRedirects = 8;
      final response = await request.close();
      if (response.statusCode != 200) {
        throw TinyAsrModelException(
          'Download failed for ${file.fileName}: HTTP ${response.statusCode} from ${file.url}',
        );
      }
      final tmp = File('${destination.path}.part');
      final sink = tmp.openWrite();
      var received = 0;
      final total = response.contentLength > 0
          ? response.contentLength
          : file.bytes;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(
            TinyAsrDownloadProgress(
              fileName: file.fileName,
              receivedBytes: received,
              totalBytes: total,
              stage: 'download',
            ),
          );
        }
      } finally {
        await sink.close();
      }
      if (await destination.exists()) {
        await destination.delete();
      }
      await tmp.rename(destination.path);
    } on TinyAsrException {
      rethrow;
    } catch (error) {
      throw TinyAsrModelException(
        'Could not download ${file.fileName} from ${file.url}',
        cause: error,
      );
    } finally {
      if (owned) {
        client.close(force: true);
      }
    }
  }

  Future<void> _gunzip(File gz, File destination) async {
    final tmp = File('${destination.path}.part');
    try {
      final input = gz.openRead().transform(gzip.decoder);
      final sink = tmp.openWrite();
      try {
        await sink.addStream(input);
      } finally {
        await sink.close();
      }
      if (await destination.exists()) {
        await destination.delete();
      }
      await tmp.rename(destination.path);
    } catch (error) {
      if (await tmp.exists()) {
        await tmp.delete();
      }
      throw TinyAsrModelException(
        'Could not decompress ${gz.path}',
        cause: error,
      );
    }
  }
}
