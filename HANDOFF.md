# HANDOFF — speech_analyzer

iOS 26 の SpeechAnalyzer（SpeechTranscriber / DictationTranscriber）を Flutter から使う plugin。
issue: mizou-co-jp/tasks#442。GitHub: mizou-co-jp/speech_analyzer（public）。
作業枝 `dev`、`main` は雛形のまま。fvm 3.47.1（`.fvmrc`）。版 0.1.0。
**2026-12-12 時点: GitHub は public、pub.dev に 0.1.0 公開済み。同日、発行元を mizou.co.jp に移し、GitHub Actions からの自動公開（タグ `v{{version}}`、push イベント）を有効にした。**次の版は version を上げて `v<版>` タグを push すれば公開される（0.1.0 は公開済みなので `v0.1.0` タグの push は失敗する）。

## 状態（2026-12-12）
- 機能 5 つ（対応確認 / 言語データのダウンロードと進み具合 / ファイルの文字起こし /
  マイクの逐次文字起こし / 型付き例外）を実装済み。README・CHANGELOG・example まで。
- コードレビューの指摘 7 件を修正済み（下の「レビュー対応」）。
- `fvm flutter test` 10 件通過、`fvm dart analyze` と `flutter analyze --fatal-infos` 0 件、
  `fvm dart pub publish --dry-run` 警告 0（80 KB）。

## 設計の判断
- **通信は MethodChannel ＋ EventChannel 1 本（Pigeon は使わない）**: 生成コードに依存せず、寄稿者が生成し直す手間が無いため。
- ストリーム（ダウンロード・マイク）は Dart 側で整数 id を振り、イベント `{id, event: data|error|done}` で多重化。
  購読の取り消しで `cancelDownload` / `cancelLive` を送る。
- マイクは同時に 1 本だけ（2 本目は `BusyException`）。開始処理中に届いた停止・取り消しは保留して開始直後に実行する。
  Dart の `_liveId` は既にあれば上書きしない（2 本目が busy で落ちても 1 本目を止められる）。
- 呼び出しは 1 件ずつ別の Task なので順序が入れ替わりうる。**直列化はしない**（startLive の await 中に停止を受けられなくなる）。
  代わりに、どの live とも一致しない id の停止・取り消しは「先に来た終了要求」として記録し、startLive の冒頭で効かせる
  （停止なら done だけ送る／取り消しなら何も送らない）。id は単調増加なので、直近に開始した最大 id 以下は記録しない。
- ダウンロードも同様: 開始の await 中・開始前に来た `cancelDownload` を記録し、await の後と登録前に確かめて黙って終える。
- 音声の割り込み（began）とエンジン構成の変化で、停止と同じく確定結果まで出して done で閉じる。監視は終了時に外す。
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

## レビュー対応（2026-12-12）
1. ダウンロード開始中の取り消しが消える → 記録して開始後に効かせる。
2. Dart `_liveId` の上書き → `??=`。テスト 1 本追加（旧コードで落ちることを確認済み）。
3. 呼び出し順の入れ替わり → 先に来た終了要求の記録。
4. 保留の停止を処理する前に `liveStartingId` を解く。
5. 割り込み・構成変化の監視。
6. 進み具合の間引きは割合が下がったときも送る。
7. `requireInstalled` のエラーに解決済みロケール（bcp47）を渡す。
Swift 側の 1・3〜5 は単体テストが無い（Dart から見えない競合のため）。ビルドが通ることまで。

## 確かめていないこと（実機が要る）
- 割り込み・経路変化での終了（電話・イヤホン抜き差し）が実際に done で閉じるか。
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

## 2026-12-18 README 整備（#472）
README 冒頭に英語の説明と example の画面写真（doc/images/example-home.png、シミュレータで撮影。
SpeechTranscriber は使えない旨の画面で、文字起こし結果は載せていない）、Platform support 表、Quick start を追加。
pubspec に screenshots を追加。`pub publish --dry-run` は警告 0。写真は main に届くまで pub.dev では表示されない。
版上げ・公開・タグ・main への merge は未実施（利用者に聞いてから）。
