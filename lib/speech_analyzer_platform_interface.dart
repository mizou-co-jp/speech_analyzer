import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'speech_analyzer_method_channel.dart';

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

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }
}
