# speech_analyzer

[![CI](https://github.com/mizou-co-jp/speech_analyzer/actions/workflows/ci.yml/badge.svg)](https://github.com/mizou-co-jp/speech_analyzer/actions/workflows/ci.yml)

On-device speech-to-text for Flutter using Apple's **SpeechAnalyzer** framework
(iOS 26+): `SpeechTranscriber` for long-form audio and `DictationTranscriber`
for dictation-style input.

- Check device and locale support
- Download language assets with a progress `Stream`
- Transcribe an audio file: full text plus segments with timestamps,
  per-word timing and optional confidence
- Live microphone transcription that separates volatile (in-progress) results
  from final ones
- Typed exceptions (`sealed class SpeechAnalyzerException`)

| Platform | Support |
|---|---|
| iOS 26.0+ | ✅ (Swift Package Manager and CocoaPods) |
| Android, web, desktop | ❌ |

## Installation

```sh
flutter pub add speech_analyzer
```

Set the deployment target to iOS 26.0 (Runner target in Xcode, and
`platform :ios, '26.0'` in `ios/Podfile` if you use CocoaPods), then add the
usage descriptions to `ios/Runner/Info.plist`:

```xml
<key>NSMicrophoneUsageDescription</key>
<string>Used to transcribe what you say.</string>
<key>NSSpeechRecognitionUsageDescription</key>
<string>Used to turn speech into text on this device.</string>
```

## Usage

```dart
import 'package:speech_analyzer/speech_analyzer.dart';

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

- `SpeechTranscriber.isAvailable` is `false` on the iOS Simulator; test
  `SpeechTranscriber` on a device. `DictationTranscriber` is a fallback.
- Times are reported with microsecond precision as `Duration`.

## License

MIT
