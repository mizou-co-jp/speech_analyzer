# HANDOFF — speech_analyzer

iOS 26 の SpeechAnalyzer（SpeechTranscriber / DictationTranscriber）を Flutter から使う plugin。
issue: mizou-co-jp/tasks#442。GitHub: mizou-co-jp/speech_analyzer（private。公開は利用者に確認してから）。
作業枝 `dev`、`main` は雛形のまま。fvm 3.47.1（`.fvmrc`）。版 0.1.0。**pub.dev へは未公開**。

## 状態（2026-12-12）
- 機能 5 つ（対応確認 / 言語データのダウンロードと進み具合 / ファイルの文字起こし /
  マイクの逐次文字起こし / 型付き例外）を実装済み。README・CHANGELOG・example まで。
- `fvm flutter test` 9 件通過、`fvm dart analyze` と `flutter analyze --fatal-infos` 0 件、
  `fvm dart pub publish --dry-run` 警告 0（80 KB）。

## 設計の判断
- **通信は MethodChannel ＋ EventChannel 1 本（Pigeon は使わない）**: 生成コードに依存せず、寄稿者が生成し直す手間が無いため。
- ストリーム（ダウンロード・マイク）は Dart 側で整数 id を振り、イベント `{id, event: data|error|done}` で多重化。
  購読の取り消しで `cancelDownload` / `cancelLive` を送る。
- マイクは同時に 1 本だけ（2 本目は `BusyException`）。開始処理中に届いた停止・取り消しは保留して開始直後に実行する。
- マイク: AVAudioEngine の tap → `bestAvailableAudioFormat` へ AVAudioConverter で変換 → `AsyncStream<AnalyzerInput>`。
  途中結果は live のときだけ（`volatileResults`）。ファイル: `analyzeSequence(from:)` → `finalizeAndFinish(through:)`、確定結果だけ集める。
- 時刻は `audioTimeRange` を常に付け、マイクロ秒の整数で渡して `Duration` に戻す。
- iOS 27 専用 API（AnalyzerInputConverter 等）は最低 iOS 26 なので使っていない。
- SPM（`ios/speech_analyzer/Package.swift`）と CocoaPods（podspec）の両方。PrivacyInfo を同梱。
- publish workflow は Flutter plugin のため dart-lang の再利用 workflow ではなく flutter-action 版（タグ `v*` で発火・OIDC）。

## 確かめたこと
- example のシミュレータ向けビルド（SPM 経路）が通る。Swift の警告 0。
- CocoaPods 経路: 使い捨てアプリ（SPM 無効・Podfile 26.0）で `pod install` とビルドが通り、
  `speech_analyzer_privacy.bundle/PrivacyInfo.xcprivacy` が .app に入ることを確認（アプリは削除済み）。
- iOS 27.0 シミュレータで example が起動し、チャンネル経由の呼び出しが返る。
  **ただしシミュレータでは `SpeechTranscriber.isAvailable` が false** だった。

## 確かめていないこと（実機が要る）
- **ファイル・マイクの文字起こしが実際に文字を返すかは未確認**（シミュでは SpeechTranscriber が使えず、
  シミュレータの操作許可も得られなかったため画面操作もしていない）。ダウンロードの進み具合も未確認。
- DictationTranscriber 経路の動作（シミュで動く可能性あり。未試行）。
- SpeechAnalyzer に SFSpeechRecognizer の許可が要るか（今はマイク許可だけを必須にしている）。
- `alternatives` に本文自身が含まれるか（同じ文字列は除外している）。
- `AssetInventory.reserve` が自動で行われるか。

## 残作業
1. 実機（iOS 26）で example を動かし、上の「確かめていないこと」を埋める。
2. 公開するか利用者に確認（GitHub を public に → pub.dev の自動公開設定 → タグ `v0.1.0`）。
3. CI（macos-26 ランナー）が GitHub 上で通るかは未確認（private のため Actions の分数を消費する）。
