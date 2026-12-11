import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'speech_analyzer_method_channel.dart';
import 'src/config.dart';
import 'src/models.dart';

/// The interface that platform implementations of `speech_analyzer` extend.
///
/// Apps should use `SpeechAnalyzer` instead. This class is public so tests can
/// replace [instance] with a fake.
abstract class SpeechAnalyzerPlatform extends PlatformInterface {
  /// Constructs a SpeechAnalyzerPlatform.
  SpeechAnalyzerPlatform() : super(token: _token);

  static final Object _token = Object();

  static SpeechAnalyzerPlatform _instance = MethodChannelSpeechAnalyzer();

  /// The default instance of [SpeechAnalyzerPlatform] to use.
  ///
  /// Defaults to [MethodChannelSpeechAnalyzer].
  static SpeechAnalyzerPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [SpeechAnalyzerPlatform] when
  /// they register themselves.
  static set instance(SpeechAnalyzerPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// See `SpeechAnalyzer.isAvailable`.
  Future<bool> isAvailable(TranscriberType type) =>
      throw UnimplementedError('isAvailable() has not been implemented.');

  /// See `SpeechAnalyzer.supportedLocales`.
  Future<List<String>> supportedLocales(TranscriberType type) =>
      throw UnimplementedError('supportedLocales() has not been implemented.');

  /// See `SpeechAnalyzer.installedLocales`.
  Future<List<String>> installedLocales(TranscriberType type) =>
      throw UnimplementedError('installedLocales() has not been implemented.');

  /// See `SpeechAnalyzer.supportedLocale`.
  Future<String?> supportedLocale(TranscriberType type, String locale) =>
      throw UnimplementedError('supportedLocale() has not been implemented.');

  /// See `SpeechAnalyzer.assetStatus`.
  Future<AssetStatus> assetStatus(TranscriberConfig config) =>
      throw UnimplementedError('assetStatus() has not been implemented.');

  /// See `SpeechAnalyzer.downloadAssets`.
  Stream<AssetDownloadProgress> downloadAssets(TranscriberConfig config) =>
      throw UnimplementedError('downloadAssets() has not been implemented.');

  /// See `SpeechAnalyzer.reservedLocales`.
  Future<List<String>> reservedLocales() =>
      throw UnimplementedError('reservedLocales() has not been implemented.');

  /// See `SpeechAnalyzer.maximumReservedLocales`.
  Future<int> maximumReservedLocales() => throw UnimplementedError(
    'maximumReservedLocales() has not been implemented.',
  );

  /// See `SpeechAnalyzer.reserveLocale`.
  Future<bool> reserveLocale(String locale) =>
      throw UnimplementedError('reserveLocale() has not been implemented.');

  /// See `SpeechAnalyzer.releaseLocale`.
  Future<bool> releaseLocale(String locale) =>
      throw UnimplementedError('releaseLocale() has not been implemented.');

  /// See `SpeechAnalyzer.transcribeFile`.
  Future<Transcription> transcribeFile(String path, TranscriberConfig config) =>
      throw UnimplementedError('transcribeFile() has not been implemented.');

  /// See `SpeechAnalyzer.microphonePermission`.
  Future<PermissionStatus> microphonePermission() => throw UnimplementedError(
    'microphonePermission() has not been implemented.',
  );

  /// See `SpeechAnalyzer.requestMicrophonePermission`.
  Future<PermissionStatus> requestMicrophonePermission() =>
      throw UnimplementedError(
        'requestMicrophonePermission() has not been implemented.',
      );

  /// See `SpeechAnalyzer.speechRecognitionPermission`.
  Future<PermissionStatus> speechRecognitionPermission() =>
      throw UnimplementedError(
        'speechRecognitionPermission() has not been implemented.',
      );

  /// See `SpeechAnalyzer.requestSpeechRecognitionPermission`.
  Future<PermissionStatus> requestSpeechRecognitionPermission() =>
      throw UnimplementedError(
        'requestSpeechRecognitionPermission() has not been implemented.',
      );

  /// See `SpeechAnalyzer.startLiveTranscription`.
  Stream<TranscriptionSegment> startLiveTranscription(
    TranscriberConfig config,
  ) => throw UnimplementedError(
    'startLiveTranscription() has not been implemented.',
  );

  /// See `SpeechAnalyzer.stopLiveTranscription`.
  Future<void> stopLiveTranscription() => throw UnimplementedError(
    'stopLiveTranscription() has not been implemented.',
  );
}
