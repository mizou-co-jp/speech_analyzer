import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speech_analyzer/speech_analyzer.dart';
import 'package:speech_analyzer/speech_analyzer_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platform = MethodChannelSpeechAnalyzer();
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void handle(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(platform.methodChannel, (call) {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(calls.clear);
  tearDown(
    () => messenger.setMockMethodCallHandler(platform.methodChannel, null),
  );

  group('availability', () {
    test('passes the transcriber type and decodes locales', () async {
      handle((call) async => switch (call.method) {
        'isAvailable' => true,
        'supportedLocales' => ['en-US', 'ja-JP'],
        'supportedLocale' => 'en-US',
        'assetStatus' => 'installed',
        _ => null,
      });

      expect(await platform.isAvailable(TranscriberType.dictation), isTrue);
      expect(await platform.supportedLocales(TranscriberType.speech), [
        'en-US',
        'ja-JP',
      ]);
      expect(
        await platform.supportedLocale(TranscriberType.speech, 'en'),
        'en-US',
      );
      expect(
        await platform.assetStatus(const SpeechTranscriberConfig(locale: 'en')),
        AssetStatus.installed,
      );
      expect(calls.first.arguments, {'type': 'dictation'});
      expect(calls.last.arguments, {
        'config': const SpeechTranscriberConfig(locale: 'en').toMap(),
      });
    });

    test('maps native error codes to typed exceptions', () async {
      handle(
        (call) async => throw PlatformException(
          code: 'unsupportedLocale',
          message: 'nope',
          details: {'locale': 'xx-XX'},
        ),
      );

      await expectLater(
        platform.assetStatus(const SpeechTranscriberConfig(locale: 'xx-XX')),
        throwsA(
          isA<UnsupportedLocaleException>().having(
            (e) => e.locale,
            'locale',
            'xx-XX',
          ),
        ),
      );
    });
  });
}
