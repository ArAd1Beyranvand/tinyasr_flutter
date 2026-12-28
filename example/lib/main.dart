import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:tinyasr_flutter/tinyasr_flutter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TinyAsrExampleApp());
}

class TinyAsrExampleApp extends StatelessWidget {
  const TinyAsrExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TinyASR Flutter',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2A6F97)),
        useMaterial3: true,
      ),
      home: const TinyAsrHomePage(),
    );
  }
}

class TinyAsrHomePage extends StatefulWidget {
  const TinyAsrHomePage({super.key});

  @override
  State<TinyAsrHomePage> createState() => _TinyAsrHomePageState();
}

class _TinyAsrHomePageState extends State<TinyAsrHomePage> {
  final _downloader = TinyAsrModelDownloader();
  final _recorder = AudioRecorder();

  String _language = 'fa';
  TinyAsrEngine? _engine;
  TinyAsrStream? _stream;
  StreamSubscription<TinyAsrPartialResult>? _partialSub;
  StreamSubscription<Uint8List>? _micSub;

  String _status = 'Pick Persian or English, then download the model.';
  String _partial = '';
  String _finalText = '';
  String _elapsed = '';
  double? _progress;
  bool _busy = false;
  bool _recording = false;

  TinyAsrModel get _model => TinyAsrModels.forLanguage(_language);

  @override
  void dispose() {
    unawaited(_stopRecording());
    unawaited(_engine?.dispose() ?? Future<void>.value());
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _downloadAndLoad() async {
    setState(() {
      _busy = true;
      _status = 'Downloading ${_model.displayName}…';
      _progress = 0;
    });
    try {
      final files = await _downloader.ensure(
        _model,
        paragraphModel: true,
        onProgress: (progress) {
          if (!mounted) {
            return;
          }
          setState(() {
            _progress = progress.fraction;
            _status =
                '${progress.stage} ${progress.fileName}'
                '${progress.fraction == null ? '' : ' ${(progress.fraction! * 100).toStringAsFixed(0)}%'}';
          });
        },
      );
      await _engine?.dispose();
      final engine = await TinyAsrEngine.load(
        asrPath: files.asrPath,
        vadPath: files.vadPath,
        paraPath: files.paraPath,
        threads: 2,
      );
      setState(() {
        _engine = engine;
        _progress = 1;
        _status =
            'Loaded ${_model.id} (native v${engine.nativeVersion}). '
            'Languages: ${engine.languages.join(', ')}';
      });
    } catch (error) {
      setState(() {
        _status = 'Load failed: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      await _stopRecording();
      return;
    }
    final engine = _engine;
    if (engine == null) {
      setState(() => _status = 'Download and load a model first.');
      return;
    }
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      setState(() => _status = 'Microphone permission is required.');
      return;
    }
    if (!await _recorder.hasPermission()) {
      setState(() => _status = 'Recorder permission was denied.');
      return;
    }

    final stream = await engine.startStream(language: _language);
    _partialSub = stream.partials.listen((partial) {
      if (!mounted) {
        return;
      }
      setState(() {
        _partial = partial.text;
      });
    });
    final micStream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ),
    );
    _micSub = micStream.listen((chunk) {
      unawaited(stream.feedPcm16(chunk));
    });
    setState(() {
      _stream = stream;
      _recording = true;
      _partial = '';
      _finalText = '';
      _elapsed = '';
      _status = 'Listening ($_language)…';
    });
  }

  Future<void> _stopRecording() async {
    if (!_recording) {
      return;
    }
    await _micSub?.cancel();
    _micSub = null;
    await _recorder.stop();
    final stream = _stream;
    _stream = null;
    await _partialSub?.cancel();
    _partialSub = null;
    if (stream != null) {
      final started = DateTime.now();
      final result = await stream.finish();
      if (!mounted) {
        return;
      }
      setState(() {
        _recording = false;
        _finalText = result.text;
        _partial = '';
        _elapsed =
            '${DateTime.now().difference(started).inMilliseconds} ms final pass';
        _status = 'Finished streaming transcription.';
      });
    } else if (mounted) {
      setState(() => _recording = false);
    }
  }

  Future<void> _pickAndTranscribe() async {
    final engine = _engine;
    if (engine == null) {
      setState(() => _status = 'Download and load a model first.');
      return;
    }
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['wav', 'pcm', 'raw'],
    );
    final path = picked?.files.single.path;
    if (path == null) {
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Transcribing $path…';
    });
    try {
      final started = DateTime.now();
      final result = await engine.transcribeFile(path, language: _language);
      setState(() {
        _finalText = result.text;
        _partial = '';
        _elapsed =
            '${result.elapsed?.inMilliseconds ?? DateTime.now().difference(started).inMilliseconds} ms';
        _status = 'File transcription complete (${result.words.length} words).';
      });
    } catch (error) {
      setState(() => _status = 'Transcription failed: $error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _transcribeSilenceSample() async {
    final engine = _engine;
    if (engine == null) {
      setState(() => _status = 'Download and load a model first.');
      return;
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/tinyasr_silence.wav');
    await file.writeAsBytes(TinyAsrWav.encodePcm16(Float32List(16000)));
    setState(() {
      _busy = true;
      _status = 'Transcribing 1 s silence sample…';
    });
    try {
      final result = await engine.transcribeFile(
        file.path,
        language: _language,
      );
      setState(() {
        _finalText = result.text.isEmpty ? '(empty transcript)' : result.text;
        _elapsed = '${result.elapsed?.inMilliseconds ?? 0} ms';
        _status = 'Sample transcription complete.';
      });
    } catch (error) {
      setState(() => _status = 'Sample transcription failed: $error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('TinyASR offline transcription')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'On-device recognition with Telegram TinyASR. Models download once '
            'from Hugging Face and stay in the app support directory.',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Persian (fa)'),
                selected: _language == 'fa',
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _language = 'fa'),
              ),
              ChoiceChip(
                label: const Text('English (en)'),
                selected: _language == 'en',
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _language = 'en'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _downloadAndLoad,
            icon: const Icon(Icons.download),
            label: Text('Download & load ${_model.id}'),
          ),
          if (_progress != null) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: _progress == 0 ? null : _progress),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _toggleRecord,
                icon: Icon(_recording ? Icons.stop : Icons.mic),
                label: Text(
                  _recording ? 'Stop & finalize' : 'Record microphone',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _busy || _recording ? null : _pickAndTranscribe,
                icon: const Icon(Icons.audio_file),
                label: const Text('Pick WAV / PCM'),
              ),
              OutlinedButton.icon(
                onPressed: _busy || _recording
                    ? null
                    : _transcribeSilenceSample,
                icon: const Icon(Icons.graphic_eq),
                label: const Text('Run silence sample'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(_status, style: Theme.of(context).textTheme.bodyMedium),
          if (_elapsed.isNotEmpty) Text('Elapsed: $_elapsed'),
          const SizedBox(height: 12),
          Text('Live partial', style: Theme.of(context).textTheme.titleMedium),
          Text(_partial.isEmpty ? '—' : _partial),
          const SizedBox(height: 12),
          Text('Final text', style: Theme.of(context).textTheme.titleMedium),
          SelectableText(_finalText.isEmpty ? '—' : _finalText),
        ],
      ),
    );
  }
}
