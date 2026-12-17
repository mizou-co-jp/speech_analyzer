import 'package:flutter/foundation.dart';

Duration _micros(Object? value) =>
    Duration(microseconds: (value as num).round());

/// Status of the on-device language model (`AssetInventory.Status`).
enum AssetStatus {
  /// The locale cannot be used with this transcriber on this device.
  unsupported,

  /// The locale is supported but its assets are not downloaded.
  supported,

  /// The assets are being downloaded.
  downloading,

  /// The assets are installed and ready to use.
  installed,
}

/// Authorization state of a permission.
enum PermissionStatus {
  /// The user has not been asked yet.
  notDetermined,

  /// The user denied the permission.
  denied,

  /// The permission is blocked, for example by parental controls or MDM.
  restricted,

  /// The permission was granted.
  granted;

  /// Whether the feature can be used.
  bool get isGranted => this == granted;
}

/// Progress of an asset download (`AssetInstallationRequest.progress`).
@immutable
class AssetDownloadProgress {
  /// Creates a [AssetDownloadProgress].
  const AssetDownloadProgress({
    required this.fractionCompleted,
    required this.completedUnitCount,
    required this.totalUnitCount,
    required this.isFinished,
  });

  /// Decodes a platform channel map.
  factory AssetDownloadProgress.fromMap(Map<Object?, Object?> map) =>
      AssetDownloadProgress(
        fractionCompleted: (map['fractionCompleted'] as num).toDouble(),
        completedUnitCount: (map['completedUnitCount'] as num).toInt(),
        totalUnitCount: (map['totalUnitCount'] as num).toInt(),
        isFinished: map['isFinished'] as bool,
      );

  /// `0.0` to `1.0`.
  final double fractionCompleted;

  /// Units done, as reported by `Progress`.
  final int completedUnitCount;

  /// Total units, as reported by `Progress`.
  final int totalUnitCount;

  /// `true` for the last event, once the assets are installed.
  final bool isFinished;

  @override
  bool operator ==(Object other) =>
      other is AssetDownloadProgress &&
      other.fractionCompleted == fractionCompleted &&
      other.completedUnitCount == completedUnitCount &&
      other.totalUnitCount == totalUnitCount &&
      other.isFinished == isFinished;

  @override
  int get hashCode => Object.hash(
    fractionCompleted,
    completedUnitCount,
    totalUnitCount,
    isFinished,
  );

  @override
  String toString() =>
      'AssetDownloadProgress(${(fractionCompleted * 100).toStringAsFixed(1)}%, '
      '$completedUnitCount/$totalUnitCount, finished: $isFinished)';
}

/// One word (attributed run) inside a [TranscriptionSegment], taken from the
/// `audioTimeRange` and `transcriptionConfidence` attributes.
@immutable
class TranscribedWord {
  /// Creates a [TranscribedWord].
  const TranscribedWord({
    required this.text,
    required this.start,
    required this.end,
    this.confidence,
  });

  /// Decodes a platform channel map.
  factory TranscribedWord.fromMap(Map<Object?, Object?> map) => TranscribedWord(
    text: map['text'] as String,
    start: _micros(map['startUs']),
    end: _micros(map['endUs']),
    confidence: (map['confidence'] as num?)?.toDouble(),
  );

  /// The text of this run.
  final String text;

  /// Start time in the audio.
  final Duration start;

  /// End time in the audio.
  final Duration end;

  /// `0.0` to `1.0`, only when `confidence` was requested.
  final double? confidence;

  @override
  bool operator ==(Object other) =>
      other is TranscribedWord &&
      other.text == text &&
      other.start == start &&
      other.end == end &&
      other.confidence == confidence;

  @override
  int get hashCode => Object.hash(text, start, end, confidence);

  @override
  String toString() => 'TranscribedWord("$text", $start-$end)';
}

/// One result from the transcriber (`SpeechTranscriber.Result` /
/// `DictationTranscriber.Result`).
///
/// During live transcription a volatile segment ([isFinal] `false`) is later
/// replaced by newer volatile segments and finally by a final one covering
/// the same time range.
@immutable
class TranscriptionSegment {
  /// Creates a [TranscriptionSegment].
  const TranscriptionSegment({
    required this.text,
    required this.start,
    required this.end,
    required this.isFinal,
    this.alternatives = const [],
    this.words = const [],
  });

  /// Decodes a platform channel map.
  factory TranscriptionSegment.fromMap(Map<Object?, Object?> map) =>
      TranscriptionSegment(
        text: map['text'] as String,
        start: _micros(map['startUs']),
        end: _micros(map['endUs']),
        isFinal: map['isFinal'] as bool,
        alternatives: List.unmodifiable(
          (map['alternatives'] as List? ?? const []).cast<String>(),
        ),
        words: List.unmodifiable([
          for (final w in (map['words'] as List? ?? const []))
            TranscribedWord.fromMap(w as Map<Object?, Object?>),
        ]),
      );

  /// The transcribed text.
  final String text;

  /// Start of the segment in the audio (`range.start`).
  final Duration start;

  /// End of the segment in the audio (`range.end`).
  final Duration end;

  /// `false` for a volatile (in-progress) guess, `true` once finalized.
  final bool isFinal;

  /// Other candidates, when `alternatives` was requested. Does not include
  /// [text] itself.
  final List<String> alternatives;

  /// Word level timing (and confidence, when requested).
  final List<TranscribedWord> words;

  @override
  bool operator ==(Object other) =>
      other is TranscriptionSegment &&
      other.text == text &&
      other.start == start &&
      other.end == end &&
      other.isFinal == isFinal &&
      listEquals(other.alternatives, alternatives) &&
      listEquals(other.words, words);

  @override
  int get hashCode => Object.hash(
    text,
    start,
    end,
    isFinal,
    Object.hashAll(alternatives),
    Object.hashAll(words),
  );

  @override
  String toString() =>
      'TranscriptionSegment("$text", $start-$end, final: $isFinal)';
}

/// The result of transcribing a whole file.
@immutable
class Transcription {
  /// Creates a [Transcription].
  const Transcription({required this.segments});

  /// Decodes a platform channel map.
  factory Transcription.fromMap(Map<Object?, Object?> map) => Transcription(
    segments: List.unmodifiable([
      for (final s in (map['segments'] as List))
        TranscriptionSegment.fromMap(s as Map<Object?, Object?>),
    ]),
  );

  /// Final segments in audio order.
  final List<TranscriptionSegment> segments;

  /// All segments joined together.
  String get text => segments.map((s) => s.text).join();

  /// End of the last segment, or [Duration.zero] when nothing was heard.
  Duration get duration => segments.isEmpty ? Duration.zero : segments.last.end;

  @override
  bool operator ==(Object other) =>
      other is Transcription && listEquals(other.segments, segments);

  @override
  int get hashCode => Object.hashAll(segments);

  @override
  String toString() => 'Transcription(${segments.length} segments, "$text")';
}
