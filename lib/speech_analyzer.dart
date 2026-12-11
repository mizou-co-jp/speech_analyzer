
import 'speech_analyzer_platform_interface.dart';

class SpeechAnalyzer {
  Future<String?> getPlatformVersion() {
    return SpeechAnalyzerPlatform.instance.getPlatformVersion();
  }
}
