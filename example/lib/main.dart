import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_analyzer/speech_analyzer.dart';

const analyzer = SpeechAnalyzer();

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'speech_analyzer',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    darkTheme: ThemeData(
      colorSchemeSeed: Colors.indigo,
      brightness: Brightness.dark,
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _locale = 'en-US';
  bool? _available;
  AssetStatus? _status;
  AssetDownloadProgress? _progress;
  String? _error;

  // File transcription
  Transcription? _fileResult;
  bool _transcribingFile = false;

  // Live transcription
  StreamSubscription<TranscriptionSegment>? _live;
  final List<TranscriptionSegment> _finalized = [];
  TranscriptionSegment? _volatile;

  SpeechTranscriberConfig get _config =>
      SpeechTranscriberConfig(locale: _locale, confidence: true);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _live?.cancel();
    super.dispose();
  }

  Future<void> _guard(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
    } on SpeechAnalyzerException catch (e) {
      setState(() => _error = '${e.code}: ${e.message}');
    }
  }

  Future<void> _refresh() => _guard(() async {
    final available = await analyzer.isAvailable();
    final status = available ? await analyzer.assetStatus(_config) : null;
    setState(() {
      _available = available;
      _status = status;
    });
  });

  Future<void> _download() => _guard(() async {
    await for (final progress in analyzer.downloadAssets(_config)) {
      setState(() => _progress = progress);
    }
    await _refresh();
  });

  Future<void> _transcribeSample() => _guard(() async {
    setState(() => _transcribingFile = true);
    try {
      final data = await rootBundle.load('assets/sample.m4a');
      final file = File('${Directory.systemTemp.path}/sample.m4a');
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      final result = await analyzer.transcribeFile(file.path, config: _config);
      setState(() => _fileResult = result);
    } finally {
      setState(() => _transcribingFile = false);
    }
  });

  Future<void> _toggleLive() => _guard(() async {
    if (_live != null) {
      await analyzer.stopLiveTranscription();
      return;
    }
    final mic = await analyzer.requestMicrophonePermission();
    if (!mic.isGranted) {
      setState(() => _error = 'Microphone permission: ${mic.name}');
      return;
    }
    setState(() {
      _finalized.clear();
      _volatile = null;
    });
    _live = analyzer
        .startLiveTranscription(
          config: SpeechTranscriberConfig(locale: _locale),
        )
        .listen(
          (segment) => setState(() {
            if (segment.isFinal) {
              _finalized.add(segment);
              _volatile = null;
            } else {
              _volatile = segment;
            }
          }),
          onError: (Object e) => setState(() {
            _error = e is SpeechAnalyzerException
                ? '${e.code}: ${e.message}'
                : '$e';
          }),
          onDone: () => setState(() {
            _live = null;
            _volatile = null;
          }),
        );
    setState(() {});
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('speech_analyzer')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Text('Locale'),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: _locale,
                items: const [
                  DropdownMenuItem(value: 'en-US', child: Text('en-US')),
                  DropdownMenuItem(value: 'ja-JP', child: Text('ja-JP')),
                ],
                onChanged: _live != null
                    ? null
                    : (value) {
                        setState(() {
                          _locale = value!;
                          _progress = null;
                        });
                        _refresh();
                      },
              ),
            ],
          ),
          Text('SpeechTranscriber available: ${_available ?? '…'}'),
          Text('Assets: ${_status?.name ?? '…'}'),
          if (_progress != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(
                value: _progress!.fractionCompleted,
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: _status == AssetStatus.supported ? _download : null,
                child: const Text('Download assets'),
              ),
              OutlinedButton(onPressed: _refresh, child: const Text('Refresh')),
            ],
          ),
          const Divider(height: 32),
          Text('File', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _transcribingFile ? null : _transcribeSample,
            child: Text(
              _transcribingFile ? 'Transcribing…' : 'Transcribe sample.m4a',
            ),
          ),
          if (_fileResult != null) ...[
            const SizedBox(height: 8),
            Text(_fileResult!.text),
            for (final s in _fileResult!.segments)
              Text(
                '${_time(s.start)} – ${_time(s.end)}  ${s.text.trim()}',
                style: theme.textTheme.bodySmall,
              ),
          ],
          const Divider(height: 32),
          Text('Microphone', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _toggleLive,
            icon: Icon(_live == null ? Icons.mic : Icons.stop),
            label: Text(_live == null ? 'Start' : 'Stop'),
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                for (final s in _finalized) TextSpan(text: s.text),
                if (_volatile != null)
                  TextSpan(
                    text: _volatile!.text,
                    style: TextStyle(color: theme.colorScheme.outline),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _time(Duration d) =>
      '${d.inMinutes}:${(d.inMilliseconds / 1000 % 60).toStringAsFixed(1).padLeft(4, '0')}';
}
