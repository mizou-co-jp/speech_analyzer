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

  // Native events are delivered straight to the channel: the plugin keeps a
  // single subscription for its lifetime, so a per-test mock stream handler
  // would only ever see the first `listen`.
  void emit(Map<String, Object?> event) {
    messenger.handlePlatformMessage(
      platform.eventChannel.name,
      const StandardMethodCodec().encodeSuccessEnvelope(event),
      (_) {},
    );
  }

  setUp(() {
    calls.clear();
    messenger.setMockStreamHandler(
      platform.eventChannel,
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  });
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
    test('streams progress tagged with its id and closes on done', () async {
      handle((call) async {
        final id = (call.arguments as Map)['id'];
        if (call.method == 'downloadAssets') {
          emit({'id': id + 100, 'event': 'done'}); // another stream
          emit({
            'id': id,
            'event': 'data',
            'data': {
              'fractionCompleted': 0.5,
              'completedUnitCount': 5,
              'totalUnitCount': 10,
              'isFinished': false,
            },
          });
          emit({
            'id': id,
            'event': 'data',
            'data': {
              'fractionCompleted': 1.0,
              'completedUnitCount': 10,
              'totalUnitCount': 10,
              'isFinished': true,
            },
          });
          emit({'id': id, 'event': 'done'});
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

  group('transcribeFile', () {
    test('decodes segments, words and the joined text', () async {
      handle(
        (call) async => {
          'segments': [
            {
              'text': 'Hello',
              'startUs': 0,
              'endUs': 500000,
              'isFinal': true,
              'alternatives': ['Hallo'],
              'words': [
                {
                  'text': 'Hello',
                  'startUs': 0,
                  'endUs': 500000,
                  'confidence': 0.9,
                },
              ],
            },
            {
              'text': ' world.',
              'startUs': 600000,
              'endUs': 1200000,
              'isFinal': true,
            },
          ],
        },
      );

      const config = DictationTranscriberConfig(
        locale: 'en-US',
        contentHints: {DictationContentHint.farField},
      );
      final result = await platform.transcribeFile('/a.m4a', config);

      expect(result.text, 'Hello world.');
      expect(result.duration, const Duration(milliseconds: 1200));
      expect(result.segments.first.alternatives, ['Hallo']);
      expect(
        result.segments.first.words.single,
        const TranscribedWord(
          text: 'Hello',
          start: Duration.zero,
          end: Duration(milliseconds: 500),
          confidence: 0.9,
        ),
      );
      expect(calls.single.arguments, {
        'path': '/a.m4a',
        'config': config.toMap(),
      });
      expect((config.toMap())['contentHints'], ['farField']);
    });

    test('a missing model surfaces as AssetsNotInstalledException', () async {
      handle(
        (call) async => throw PlatformException(
          code: 'assetsNotInstalled',
          details: {'locale': 'ja-JP'},
        ),
      );
      await expectLater(
        platform.transcribeFile(
          '/a.m4a',
          const SpeechTranscriberConfig(locale: 'ja-JP'),
        ),
        throwsA(isA<AssetsNotInstalledException>()),
      );
    });
  });

  group('live transcription', () {
    test('streams volatile then final results and stops on request', () async {
      handle((call) async {
        final id = (call.arguments as Map)['id'];
        switch (call.method) {
          case 'startLive':
            for (final isFinal in [false, true]) {
              emit({
                'id': id,
                'event': 'data',
                'data': {
                  'text': 'hi',
                  'startUs': 0,
                  'endUs': 100000,
                  'isFinal': isFinal,
                },
              });
            }
          case 'stopLive':
            emit({'id': id, 'event': 'done'});
        }
        return null;
      });

      final results = <TranscriptionSegment>[];
      final done = platform
          .startLiveTranscription(const SpeechTranscriberConfig(locale: 'en'))
          .forEach(results.add);
      await pumpEventQueue();
      await platform.stopLiveTranscription();
      await done;

      expect(results.map((s) => s.isFinal), [false, true]);
      expect(calls.map((c) => c.method), ['startLive', 'stopLive']);
    });

    test(
      'a second start failing with busy keeps the first stoppable',
      () async {
        int? firstId;
        handle((call) async {
          final id = (call.arguments as Map)['id'] as int;
          switch (call.method) {
            case 'startLive':
              if (firstId != null) throw PlatformException(code: 'busy');
              firstId = id;
            case 'stopLive':
              emit({'id': id, 'event': 'done'});
          }
          return null;
        });

        final first = platform
            .startLiveTranscription(const SpeechTranscriberConfig(locale: 'en'))
            .drain<void>();
        await pumpEventQueue();
        await expectLater(
          platform.startLiveTranscription(
            const SpeechTranscriberConfig(locale: 'en'),
          ),
          emitsError(isA<BusyException>()),
        );
        await platform.stopLiveTranscription();
        await first;

        expect(calls.last.method, 'stopLive');
        expect((calls.last.arguments as Map)['id'], firstId);
      },
    );

    test('a denied microphone fails the stream with a typed error', () async {
      handle(
        (call) async => throw PlatformException(
          code: 'permissionDenied',
          details: {'permission': 'microphone'},
        ),
      );

      await expectLater(
        platform.startLiveTranscription(
          const SpeechTranscriberConfig(locale: 'en'),
        ),
        emitsError(
          isA<PermissionDeniedException>().having(
            (e) => e.permission,
            'permission',
            SpeechPermission.microphone,
          ),
        ),
      );
    });

    test('permission status names are decoded', () async {
      handle((call) async => 'restricted');
      expect(
        await platform.speechRecognitionPermission(),
        PermissionStatus.restricted,
      );
    });
  });
}
