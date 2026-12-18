# speech_analyzer

[![CI](https://github.com/mizou-co-jp/speech_analyzer/actions/workflows/ci.yml/badge.svg)](https://github.com/mizou-co-jp/speech_analyzer/actions/workflows/ci.yml)

**On-device speech-to-text for Flutter, built on Apple's iOS 26 SpeechAnalyzer.**
Transcribe audio files with per-word timestamps, or stream live microphone
transcription with in-progress and final results, with no server and no API key.

<img src="https://raw.githubusercontent.com/mizou-co-jp/speech_analyzer/main/doc/images/example-home.png" width="300" alt="The example app: locale picker, asset download, file transcription and microphone buttons">

Uses `SpeechTranscriber` for long-form audio and `DictationTranscriber` for
dictation-style input.

- Check device and locale support
- Download language assets with a progress `Stream`
- Transcribe an audio file: full text plus segments with timestamps,
  per-word timing and optional confidence
- Live microphone transcription that separates volatile (in-progress) results
  from final ones
- Typed exceptions (`sealed class SpeechAnalyzerException`)

## Platform support

| Platform | Support |
|---|---|
| iOS 26.0+ (device) | Yes, via Swift Package Manager or CocoaPods |
| iOS Simulator | Builds and runs, but `SpeechTranscriber.isAvailable` is `false`; use a device for recognition |
| Android, web, macOS, Windows, Linux | No (iOS-only plugin) |

Requires Flutter 3.38+ and Dart 3.13+.

## Quick start

1. Add the package and set the Runner's deployment target to iOS 26.0
   (and `platform :ios, '26.0'` in `ios/Podfile` if you use CocoaPods):

   ```sh
   flutter pub add speech_analyzer
   ```

2. Add the usage descriptions to `ios/Runner/Info.plist`:

   ```xml
   <key>NSMicrophoneUsageDescription</key>
   <string>Used to transcribe what you say.</string>
   <key>NSSpeechRecognitionUsageDescription</key>
   <string>Used to turn speech into text on this device.</string>
   ```

3. Transcribe an audio file:

   ```dart
   import 'package:speech_analyzer/speech_analyzer.dart';

   Future<String> transcribe(String path) async {
     const analyzer = SpeechAnalyzer();
     const config = SpeechTranscriberConfig(locale: 'en-US');
     if (await analyzer.assetStatus(config) != AssetStatus.installed) {
       await analyzer.downloadAssets(config).drain<void>();
     }
     final result = await analyzer.transcribeFile(path, config: config);
     return result.text;
   }
   ```

## Usage

```dart
const analyzer = SpeechAnalyzer();
const config = SpeechTranscriberConfig(locale: 'en-US', confidence: true);
```

### Check support and download assets

```dart
if (!await analyzer.isAvailable()) return; // SpeechTranscriber unsupported

switch (await analyzer.assetStatus(config)) {
  case AssetStatus.unsupported:
    return; // locale not supported
  case AssetStatus.supported:
  case AssetStatus.downloading:
    await for (final p in analyzer.downloadAssets(config)) {
      print('${(p.fractionCompleted * 100).round()}%');
    }
  case AssetStatus.installed:
    break;
}
```

Cancelling the subscription cancels the download. `supportedLocales()`,
`installedLocales()` and `supportedLocale('en')` (closest supported
equivalent) help you pick a locale. `reserveLocale` / `releaseLocale` wrap
`AssetInventory`'s reservations.

### Transcribe a file

```dart
final result = await analyzer.transcribeFile('/path/to/audio.m4a', config: config);
print(result.text);
for (final segment in result.segments) {
  print('${segment.start} – ${segment.end}: ${segment.text}');
  for (final word in segment.words) {
    print('  ${word.text} ${word.start} ${word.confidence}');
  }
}
```

Any format `AVAudioFile` can read works (m4a, wav, caf, mp3, …).

### Live microphone transcription

```dart
final mic = await analyzer.requestMicrophonePermission();
if (!mic.isGranted) return;

final sub = analyzer.startLiveTranscription(config: config).listen((segment) {
  if (segment.isFinal) {
    // Append to the transcript.
  } else {
    // Replace the in-progress text.
  }
});

// Later: finish and flush the remaining audio (the stream then closes)…
await analyzer.stopLiveTranscription();
// …or drop everything immediately.
await sub.cancel();
```

Only one live session can run at a time; a second one fails with
`BusyException` (and `stopLiveTranscription()` still stops the first).

If the audio session is interrupted (a phone call, Siri, …) or the audio
route or engine configuration changes, the session ends as if
`stopLiveTranscription()` had been called: the remaining audio is finalized
and the stream closes.

### Dictation

```dart
const dictation = DictationTranscriberConfig(
  locale: 'ja-JP',
  punctuation: true,
  contentHints: {DictationContentHint.shortForm},
);
```

`DictationTranscriber` supports more locales and older hardware than
`SpeechTranscriber`. Pass `type: TranscriberType.dictation` to the support
queries.

### Errors

All methods throw subclasses of `SpeechAnalyzerException`:

| Exception | When |
|---|---|
| `UnsupportedDeviceException` | The transcriber cannot run on this device |
| `UnsupportedLocaleException` | The locale is not supported |
| `AssetsNotInstalledException` | Call `downloadAssets` first |
| `PermissionDeniedException` | Microphone (or speech recognition) permission missing |
| `AudioFileException` | The file is missing or not readable as audio |
| `BusyException` | A live session is already running |
| `AnalysisFailedException` | Any other native error (`nativeDomain`, `nativeCode`) |

## Notes

- `DictationTranscriber` is a fallback where `SpeechTranscriber` is unavailable.
- Times are reported with microsecond precision as `Duration`.

## License

MIT
