import 'package:flutter/foundation.dart';

/// Which Speech framework module performs the transcription.
enum TranscriberType {
  /// `SpeechTranscriber`: the new general purpose model introduced in iOS 26.
  /// Best for long-form audio such as meetings, lectures and recordings.
  speech,

  /// `DictationTranscriber`: the same model family as keyboard dictation.
  /// Supports more locales and devices, adds punctuation and emoji options.
  dictation,
}

/// Content hints for [DictationTranscriberConfig]
/// (`DictationTranscriber.ContentHint`).
enum DictationContentHint {
  /// `.shortForm`: short utterances such as commands or search queries.
  shortForm,

  /// `.farField`: the speaker is far from the microphone.
  farField,

  /// `.atypicalSpeech`: speech that differs from typical patterns.
  atypicalSpeech,
}

/// Settings for a transcriber module. Use [SpeechTranscriberConfig] or
/// [DictationTranscriberConfig].
///
/// Volatile (in-progress) results and audio time ranges are managed by the
/// plugin: file transcription only reports final results, live transcription
/// always reports both, and every segment carries its time range.
@immutable
sealed class TranscriberConfig {
  const TranscriberConfig({
    required this.locale,
    this.alternatives = false,
    this.confidence = false,
    this.etiquetteReplacements = false,
  });

  /// BCP-47 locale identifier such as `en-US` or `ja-JP`.
  final String locale;

  /// Ask for alternative transcriptions (`.alternativeTranscriptions`).
  final bool alternatives;

  /// Attach a confidence value to each word (`.transcriptionConfidence`).
  final bool confidence;

  /// Replace profanity with redacted text (`.etiquetteReplacements`).
  final bool etiquetteReplacements;

  /// The module this configuration creates.
  TranscriberType get type;

  /// Encodes the configuration for the platform channel.
  Map<String, Object?> toMap();
}

/// Configuration for `SpeechTranscriber`.
final class SpeechTranscriberConfig extends TranscriberConfig {
  /// Creates a [SpeechTranscriberConfig].
  const SpeechTranscriberConfig({
    required super.locale,
    super.alternatives,
    super.confidence,
    super.etiquetteReplacements,
    this.fastResults = false,
  });

  /// Trade accuracy for lower latency (`.fastResults`).
  final bool fastResults;

  @override
  TranscriberType get type => TranscriberType.speech;

  @override
  Map<String, Object?> toMap() => {
    'type': type.name,
    'locale': locale,
    'alternatives': alternatives,
    'confidence': confidence,
    'etiquetteReplacements': etiquetteReplacements,
    'fastResults': fastResults,
  };

  @override
  bool operator ==(Object other) =>
      other is SpeechTranscriberConfig &&
      other.locale == locale &&
      other.alternatives == alternatives &&
      other.confidence == confidence &&
      other.etiquetteReplacements == etiquetteReplacements &&
      other.fastResults == fastResults;

  @override
  int get hashCode => Object.hash(
    type,
    locale,
    alternatives,
    confidence,
    etiquetteReplacements,
    fastResults,
  );

  @override
  String toString() => 'SpeechTranscriberConfig(${toMap()})';
}

/// Configuration for `DictationTranscriber`.
final class DictationTranscriberConfig extends TranscriberConfig {
  /// Creates a [DictationTranscriberConfig].
  const DictationTranscriberConfig({
    required super.locale,
    super.alternatives,
    super.confidence,
    super.etiquetteReplacements,
    this.punctuation = true,
    this.emoji = false,
    this.frequentFinalization = false,
    this.contentHints = const {},
  });

  /// Insert punctuation automatically (`.punctuation`).
  final bool punctuation;

  /// Convert spoken emoji names to emoji (`.emoji`).
  final bool emoji;

  /// Finalize results more often (`.frequentFinalization`).
  final bool frequentFinalization;

  /// Hints about the audio content.
  final Set<DictationContentHint> contentHints;

  @override
  TranscriberType get type => TranscriberType.dictation;

  @override
  Map<String, Object?> toMap() => {
    'type': type.name,
    'locale': locale,
    'alternatives': alternatives,
    'confidence': confidence,
    'etiquetteReplacements': etiquetteReplacements,
    'punctuation': punctuation,
    'emoji': emoji,
    'frequentFinalization': frequentFinalization,
    'contentHints': [for (final h in contentHints) h.name]..sort(),
  };

  @override
  bool operator ==(Object other) =>
      other is DictationTranscriberConfig &&
      other.locale == locale &&
      other.alternatives == alternatives &&
      other.confidence == confidence &&
      other.etiquetteReplacements == etiquetteReplacements &&
      other.punctuation == punctuation &&
      other.emoji == emoji &&
      other.frequentFinalization == frequentFinalization &&
      setEquals(other.contentHints, contentHints);

  @override
  int get hashCode => Object.hash(
    type,
    locale,
    alternatives,
    confidence,
    etiquetteReplacements,
    punctuation,
    emoji,
    frequentFinalization,
    Object.hashAllUnordered(contentHints),
  );

  @override
  String toString() => 'DictationTranscriberConfig(${toMap()})';
}
