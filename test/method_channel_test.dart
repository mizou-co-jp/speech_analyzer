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
      handle(
        (call) async => switch (call.method) {
          'isAvailable' => true,
          'supportedLocales' => ['en-US', 'ja-JP'],
          'supportedLocale' => 'en-US',
          'assetStatus' => 'installed',
          _ => null,
        },
      );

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

  group('downloadAssets', () {
    late MockStreamHandlerEventSink sink;

    setUp(() {
      messenger.setMockStreamHandler(
        platform.eventChannel,
        MockStreamHandler.inline(onListen: (_, events) => sink = events),
      );
    });

    test('streams progress tagged with its id and closes on done', () async {
      handle((call) async {
        final id = (call.arguments as Map)['id'];
        if (call.method == 'downloadAssets') {
          sink.success({'id': id + 100, 'event': 'done'}); // another stream
          sink.success({
            'id': id,
            'event': 'data',
            'data': {
              'fractionCompleted': 0.5,
              'completedUnitCount': 5,
              'totalUnitCount': 10,
              'isFinished': false,
            },
          });
          sink.success({
            'id': id,
            'event': 'data',
            'data': {
              'fractionCompleted': 1.0,
              'completedUnitCount': 10,
              'totalUnitCount': 10,
              'isFinished': true,
            },
          });
          sink.success({'id': id, 'event': 'done'});
        }
        return null;
      });

      final events = await platform
          .downloadAssets(const SpeechTranscriberConfig(locale: 'ja-JP'))
          .toList();

      expect(events, const [
        AssetDownloadProgress(
          fractionCompleted: 0.5,
          completedUnitCount: 5,
          totalUnitCount: 10,
          isFinished: false,
        ),
        AssetDownloadProgress(
          fractionCompleted: 1,
          completedUnitCount: 10,
          totalUnitCount: 10,
          isFinished: true,
        ),
      ]);
    });

    test('cancelling the subscription cancels the native download', () async {
      handle((call) async => null);
      final sub = platform
          .downloadAssets(const SpeechTranscriberConfig(locale: 'ja-JP'))
          .listen((_) {});
      await pumpEventQueue();
      await sub.cancel();

      expect(calls.map((c) => c.method), ['downloadAssets', 'cancelDownload']);
      expect(
        (calls.last.arguments as Map)['id'],
        (calls.first.arguments as Map)['id'],
      );
    });
  });
}
