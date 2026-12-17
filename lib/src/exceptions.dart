import 'package:flutter/services.dart';

/// Base class for every error thrown by this plugin.
///
/// Errors are `sealed`, so a `switch` over them is checked for exhaustiveness:
///
/// ```dart
/// try {
///   await analyzer.transcribeFile(path, config: config);
/// } on SpeechAnalyzerException catch (e) {
///   switch (e) {
///     case UnsupportedDeviceException():
///     case UnsupportedLocaleException():
///     case PermissionDeniedException():
///     case AssetsNotInstalledException():
///     case AudioFileException():
///     case BusyException():
///     case AnalysisFailedException():
///   }
/// }
/// ```
sealed class SpeechAnalyzerException implements Exception {
  const SpeechAnalyzerException(this.message);

  /// Human readable description, usually the native error message.
  final String message;

  /// The machine readable code used on the platform channel.
  String get code;

  /// Converts a [PlatformException] raised by the native side into the
  /// matching typed exception. Unknown codes become [AnalysisFailedException].
  factory SpeechAnalyzerException.fromPlatformException(PlatformException e) {
    final details = e.details is Map ? e.details as Map : const {};
    final message = e.message ?? e.code;
    switch (e.code) {
      case UnsupportedDeviceException.errorCode:
        return UnsupportedDeviceException(message);
      case UnsupportedLocaleException.errorCode:
        return UnsupportedLocaleException(
          message,
          locale: details['locale'] as String? ?? '',
        );
      case PermissionDeniedException.errorCode:
        return PermissionDeniedException(
          message,
          permission: SpeechPermission.values.byName(
            details['permission'] as String? ?? 'microphone',
          ),
        );
      case AssetsNotInstalledException.errorCode:
        return AssetsNotInstalledException(
          message,
          locale: details['locale'] as String? ?? '',
        );
      case AudioFileException.errorCode:
        return AudioFileException(message, path: details['path'] as String?);
      case BusyException.errorCode:
        return BusyException(message);
      default:
        return AnalysisFailedException(
          message,
          nativeDomain: details['domain'] as String?,
          nativeCode: details['code'] as int?,
        );
    }
  }

  @override
  String toString() => '$runtimeType($code): $message';
}

/// The device (or simulator) cannot run the requested transcriber, for
/// example `SpeechTranscriber.isAvailable` is `false` on this hardware.
final class UnsupportedDeviceException extends SpeechAnalyzerException {
  /// Creates a [UnsupportedDeviceException].
  const UnsupportedDeviceException(super.message);

  /// Error code used on the platform channel.
  static const errorCode = 'unsupportedDevice';

  @override
  String get code => errorCode;
}

/// The requested locale is not supported by the transcriber.
final class UnsupportedLocaleException extends SpeechAnalyzerException {
  /// Creates a [UnsupportedLocaleException].
  const UnsupportedLocaleException(super.message, {required this.locale});

  /// Error code used on the platform channel.
  static const errorCode = 'unsupportedLocale';

  /// The locale identifier that was rejected.
  final String locale;

  @override
  String get code => errorCode;
}

/// Which permission a [PermissionDeniedException] refers to.
enum SpeechPermission {
  /// `NSMicrophoneUsageDescription` / `AVAudioApplication` record permission.
  microphone,

  /// `NSSpeechRecognitionUsageDescription` / `SFSpeechRecognizer` permission.
  speechRecognition,
}

/// A required permission was denied or restricted.
final class PermissionDeniedException extends SpeechAnalyzerException {
  /// Creates a [PermissionDeniedException].
  const PermissionDeniedException(super.message, {required this.permission});

  /// Error code used on the platform channel.
  static const errorCode = 'permissionDenied';

  /// The permission that is missing.
  final SpeechPermission permission;

  @override
  String get code => errorCode;
}

/// The language model for the locale is not installed yet. Call
/// `SpeechAnalyzer.downloadAssets` first.
final class AssetsNotInstalledException extends SpeechAnalyzerException {
  /// Creates a [AssetsNotInstalledException].
  const AssetsNotInstalledException(super.message, {required this.locale});

  /// Error code used on the platform channel.
  static const errorCode = 'assetsNotInstalled';

  /// The locale whose assets are missing.
  final String locale;

  @override
  String get code => errorCode;
}

/// The audio file does not exist or could not be opened as audio.
final class AudioFileException extends SpeechAnalyzerException {
  /// Creates a [AudioFileException].
  const AudioFileException(super.message, {this.path});

  /// Error code used on the platform channel.
  static const errorCode = 'audioFile';

  /// The path that failed, when known.
  final String? path;

  @override
  String get code => errorCode;
}

/// A live transcription is already running. Only one microphone session can
/// be active at a time.
final class BusyException extends SpeechAnalyzerException {
  /// Creates a [BusyException].
  const BusyException(super.message);

  /// Error code used on the platform channel.
  static const errorCode = 'busy';

  @override
  String get code => errorCode;
}

/// Any other failure reported by the Speech framework.
final class AnalysisFailedException extends SpeechAnalyzerException {
  /// Creates a [AnalysisFailedException].
  const AnalysisFailedException(
    super.message, {
    this.nativeDomain,
    this.nativeCode,
  });

  /// Error code used on the platform channel.
  static const errorCode = 'analysisFailed';

  /// The `NSError` domain, e.g. `SFSpeechErrorDomain`.
  final String? nativeDomain;

  /// The `NSError` code, e.g. a `SFSpeechError.Code` raw value.
  final int? nativeCode;

  @override
  String get code => errorCode;
}
