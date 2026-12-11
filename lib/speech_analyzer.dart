/// Flutter bindings for Apple's `SpeechAnalyzer`, `SpeechTranscriber` and
/// `DictationTranscriber` (iOS 26 and later).
library;

import 'speech_analyzer_platform_interface.dart';
import 'src/config.dart';
import 'src/models.dart';

export 'src/config.dart';
export 'src/exceptions.dart';
export 'src/models.dart';

/// Entry point of the plugin.
///
/// All methods throw a subclass of `SpeechAnalyzerException` on failure;
/// streams deliver the same exceptions as stream errors.
class SpeechAnalyzer {
  /// Creates a handle. Instances are lightweight and share native state.
  const SpeechAnalyzer();

  SpeechAnalyzerPlatform get _platform => SpeechAnalyzerPlatform.instance;

  // ---------------------------------------------------------------------------
  // Availability
  // ---------------------------------------------------------------------------

  /// Whether the transcriber can run on this device.
  ///
  /// For [TranscriberType.speech] this is `SpeechTranscriber.isAvailable`.
  /// `DictationTranscriber` has no such flag, so for
  /// [TranscriberType.dictation] this is `true` whenever the OS is iOS 26+.
  Future<bool> isAvailable({TranscriberType type = TranscriberType.speech}) =>
      _platform.isAvailable(type);

  /// BCP-47 identifiers of every locale the transcriber supports
  /// (`supportedLocales`), whether or not the assets are installed.
  Future<List<String>> supportedLocales({
    TranscriberType type = TranscriberType.speech,
  }) => _platform.supportedLocales(type);

  /// BCP-47 identifiers of locales whose assets are installed
  /// (`installedLocales`).
  Future<List<String>> installedLocales({
    TranscriberType type = TranscriberType.speech,
  }) => _platform.installedLocales(type);

  /// The supported locale equivalent to [locale] (`supportedLocale(equivalentTo:)`),
  /// e.g. `en` → `en-US`, or `null` when there is none.
  Future<String?> supportedLocale(
    String locale, {
    TranscriberType type = TranscriberType.speech,
  }) => _platform.supportedLocale(type, locale);

  // ---------------------------------------------------------------------------
  // Assets (AssetInventory)
  // ---------------------------------------------------------------------------

  /// Whether the language model needed by [config] is installed
  /// (`AssetInventory.status(forModules:)`).
  Future<AssetStatus> assetStatus(TranscriberConfig config) =>
      _platform.assetStatus(config);

  /// Downloads and installs the language model needed by [config]
  /// (`AssetInventory.assetInstallationRequest(supporting:)`).
  ///
  /// Emits progress events and closes after an event with
  /// [AssetDownloadProgress.isFinished] set. If the assets are already
  /// installed a single finished event is emitted. Cancelling the
  /// subscription cancels the download.
  Stream<AssetDownloadProgress> downloadAssets(TranscriberConfig config) =>
      _platform.downloadAssets(config);

  /// Locales currently reserved by this app (`AssetInventory.reservedLocales`).
  Future<List<String>> reservedLocales() => _platform.reservedLocales();

  /// How many locales an app may reserve at once
  /// (`AssetInventory.maximumReservedLocales`).
  Future<int> maximumReservedLocales() => _platform.maximumReservedLocales();

  /// Reserves [locale] for this app (`AssetInventory.reserve(locale:)`).
  /// Returns `false` if it was already reserved.
  Future<bool> reserveLocale(String locale) => _platform.reserveLocale(locale);

  /// Releases a reservation (`AssetInventory.release(reservedLocale:)`), which
  /// lets the system remove the assets. Returns `false` if it was not reserved.
  Future<bool> releaseLocale(String locale) => _platform.releaseLocale(locale);

  // ---------------------------------------------------------------------------
  // File transcription
  // ---------------------------------------------------------------------------

  /// Transcribes the audio file at [path] (any format `AVAudioFile` reads,
  /// e.g. m4a, wav, caf, mp3).
  ///
  /// Only final results are returned. Throws `AssetsNotInstalledException` if
  /// the language model is missing; call [downloadAssets] first.
  Future<Transcription> transcribeFile(
    String path, {
    required TranscriberConfig config,
  }) => _platform.transcribeFile(path, config);

  // ---------------------------------------------------------------------------
  // Permissions
  // ---------------------------------------------------------------------------

  /// Current microphone permission (`AVAudioApplication.recordPermission`).
  Future<PermissionStatus> microphonePermission() =>
      _platform.microphonePermission();

  /// Asks for microphone access if it has not been decided yet.
  /// Requires `NSMicrophoneUsageDescription` in Info.plist.
  Future<PermissionStatus> requestMicrophonePermission() =>
      _platform.requestMicrophonePermission();

  /// Current speech recognition permission
  /// (`SFSpeechRecognizer.authorizationStatus()`).
  Future<PermissionStatus> speechRecognitionPermission() =>
      _platform.speechRecognitionPermission();

  /// Asks for speech recognition access if it has not been decided yet.
  /// Requires `NSSpeechRecognitionUsageDescription` in Info.plist.
  Future<PermissionStatus> requestSpeechRecognitionPermission() =>
      _platform.requestSpeechRecognitionPermission();

  // ---------------------------------------------------------------------------
  // Live microphone transcription
  // ---------------------------------------------------------------------------

  /// Starts transcribing the microphone when the stream is listened to.
  ///
  /// Volatile segments (`isFinal == false`) are in-progress guesses that are
  /// replaced by later segments; final segments never change. Call
  /// [stopLiveTranscription] to finalize the pending audio and close the
  /// stream, or cancel the subscription to stop immediately and drop it.
  ///
  /// Only one live transcription can run at a time; a second one fails with
  /// `BusyException`. Microphone permission is required and is not requested
  /// automatically.
  Stream<TranscriptionSegment> startLiveTranscription({
    required TranscriberConfig config,
  }) => _platform.startLiveTranscription(config);

  /// Stops the microphone, finalizes the remaining audio and closes the
  /// stream returned by [startLiveTranscription] once the last final segment
  /// has been delivered. Does nothing when no live transcription is running.
  Future<void> stopLiveTranscription() => _platform.stopLiveTranscription();
}
