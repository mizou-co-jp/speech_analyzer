import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'speech_analyzer_platform_interface.dart';
import 'src/config.dart';
import 'src/exceptions.dart';
import 'src/models.dart';

/// An implementation of [SpeechAnalyzerPlatform] that uses a method channel
/// for calls and a single event channel for streams.
///
/// Every stream (download progress, live transcription) gets an integer id.
/// Native events carry that id, so several streams can run at the same time
/// over one event channel.
class MethodChannelSpeechAnalyzer extends SpeechAnalyzerPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('jp.co.mizou/speech_analyzer');

  /// The event channel that carries download and transcription events.
  @visibleForTesting
  final eventChannel = const EventChannel('jp.co.mizou/speech_analyzer/events');

  Stream<Map<Object?, Object?>>? _events;
  int _nextId = 0;
  int? _liveId;

  Stream<Map<Object?, Object?>> get _allEvents => _events ??= eventChannel
      .receiveBroadcastStream()
      .map((e) => e as Map<Object?, Object?>)
      .asBroadcastStream();

  Future<T> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return (await methodChannel.invokeMethod<T>(method, arguments)) as T;
    } on PlatformException catch (e) {
      throw SpeechAnalyzerException.fromPlatformException(e);
    }
  }

  Future<List<String>> _invokeList(String method, [Object? arguments]) async {
    final list = await _invoke<List<Object?>>(method, arguments);
    return List.unmodifiable(list.cast<String>());
  }

  static PermissionStatus _permission(String name) =>
      PermissionStatus.values.byName(name);

  /// Runs [method] with a fresh id and turns the events tagged with that id
  /// into a stream. [onCancel] is sent when the listener cancels early.
  Stream<T> _idStream<T>({
    required String method,
    required Map<String, Object?> arguments,
    required String cancelMethod,
    required T Function(Map<Object?, Object?> event) decode,
    void Function(int id)? onStart,
    void Function(int id)? onDone,
  }) {
    late StreamController<T> controller;
    StreamSubscription<Map<Object?, Object?>>? sub;
    var finished = false;
    final id = _nextId++;

    void finish() {
      if (finished) return;
      finished = true;
      onDone?.call(id);
      sub?.cancel();
      controller.close();
    }

    controller = StreamController<T>(
      onListen: () {
        sub = _allEvents.where((e) => e['id'] == id).listen((event) {
          switch (event['event']) {
            case 'data':
              controller.add(decode(event['data'] as Map<Object?, Object?>));
            case 'error':
              controller.addError(
                SpeechAnalyzerException.fromPlatformException(
                  PlatformException(
                    code: event['code'] as String,
                    message: event['message'] as String?,
                    details: event['details'],
                  ),
                ),
              );
              finish();
            case 'done':
              finish();
          }
        }, onError: controller.addError);
        onStart?.call(id);
        _invoke<void>(method, {...arguments, 'id': id}).catchError((Object e) {
          if (!finished) {
            controller.addError(e);
            finish();
          }
        });
      },
      onCancel: () async {
        if (finished) return;
        finished = true;
        onDone?.call(id);
        await sub?.cancel();
        try {
          await _invoke<void>(cancelMethod, {'id': id});
        } on SpeechAnalyzerException {
          // Already finished on the native side.
        }
      },
    );
    return controller.stream;
  }

  @override
  Future<bool> isAvailable(TranscriberType type) =>
      _invoke<bool>('isAvailable', {'type': type.name});

  @override
  Future<List<String>> supportedLocales(TranscriberType type) =>
      _invokeList('supportedLocales', {'type': type.name});

  @override
  Future<List<String>> installedLocales(TranscriberType type) =>
      _invokeList('installedLocales', {'type': type.name});

  @override
  Future<String?> supportedLocale(TranscriberType type, String locale) =>
      _invoke<String?>('supportedLocale', {
        'type': type.name,
        'locale': locale,
      });

  @override
  Future<AssetStatus> assetStatus(TranscriberConfig config) async => AssetStatus
      .values
      .byName(await _invoke<String>('assetStatus', {'config': config.toMap()}));

  @override
  Stream<AssetDownloadProgress> downloadAssets(TranscriberConfig config) =>
      _idStream(
        method: 'downloadAssets',
        arguments: {'config': config.toMap()},
        cancelMethod: 'cancelDownload',
        decode: AssetDownloadProgress.fromMap,
      );

  @override
  Future<List<String>> reservedLocales() => _invokeList('reservedLocales');

  @override
  Future<int> maximumReservedLocales() =>
      _invoke<int>('maximumReservedLocales');

  @override
  Future<bool> reserveLocale(String locale) =>
      _invoke<bool>('reserveLocale', {'locale': locale});

  @override
  Future<bool> releaseLocale(String locale) =>
      _invoke<bool>('releaseLocale', {'locale': locale});

  @override
  Future<Transcription> transcribeFile(
    String path,
    TranscriberConfig config,
  ) async => Transcription.fromMap(
    await _invoke<Map<Object?, Object?>>('transcribeFile', {
      'path': path,
      'config': config.toMap(),
    }),
  );

  @override
  Future<PermissionStatus> microphonePermission() async =>
      _permission(await _invoke<String>('microphonePermission'));

  @override
  Future<PermissionStatus> requestMicrophonePermission() async =>
      _permission(await _invoke<String>('requestMicrophonePermission'));

  @override
  Future<PermissionStatus> speechRecognitionPermission() async =>
      _permission(await _invoke<String>('speechRecognitionPermission'));

  @override
  Future<PermissionStatus> requestSpeechRecognitionPermission() async =>
      _permission(await _invoke<String>('requestSpeechRecognitionPermission'));

  @override
  Stream<TranscriptionSegment> startLiveTranscription(
    TranscriberConfig config,
  ) => _idStream(
    method: 'startLive',
    arguments: {'config': config.toMap()},
    cancelMethod: 'cancelLive',
    decode: TranscriptionSegment.fromMap,
    // Keep the running session's id: a second start fails with `busy`, and
    // overwriting here would let its onDone clear the id of the first one,
    // leaving stopLiveTranscription unable to stop it.
    onStart: (id) => _liveId ??= id,
    onDone: (id) {
      if (_liveId == id) _liveId = null;
    },
  );

  @override
  Future<void> stopLiveTranscription() async {
    final id = _liveId;
    if (id == null) return;
    await _invoke<void>('stopLive', {'id': id});
  }
}
