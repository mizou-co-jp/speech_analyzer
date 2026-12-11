import AVFoundation
import Foundation
import Speech

/// One microphone transcription: `AVAudioEngine` tap → format conversion →
/// `AsyncStream<AnalyzerInput>` → `SpeechAnalyzer` → result events.
final class LiveSession: @unchecked Sendable {
  let id: Int
  private let engine = AVAudioEngine()
  private let analyzer: SpeechAnalyzer
  private let input: AsyncStream<AnalyzerInput>.Continuation
  private let inputStream: AsyncStream<AnalyzerInput>
  private let analyzerFormat: AVAudioFormat
  private var converter: AVAudioConverter?
  private var resultsTask: Task<Void, Never>?
  private var stopped = false
  /// Set once `finalizeAndFinishThroughEndOfInput` has been requested.
  private var finalizing = false
  /// Interruption / route-change observers; removed in `teardownAudio`.
  private var observers: [NSObjectProtocol] = []
  private weak var plugin: SpeechAnalyzerPlugin?

  private init(id: Int, module: any SpeechModule, analyzerFormat: AVAudioFormat) {
    self.id = id
    self.analyzerFormat = analyzerFormat
    analyzer = SpeechAnalyzer(modules: [module])
    (inputStream, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
  }

  /// Checks permissions and assets, then starts the microphone.
  @MainActor
  static func start(id: Int, config: TranscriberConfig, plugin: SpeechAnalyzerPlugin) async throws
    -> LiveSession
  {
    guard AVAudioApplication.shared.recordPermission == .granted else {
      throw PluginError.permissionDenied("microphone")
    }
    let locale = try await Availability.requireReady(config)
    let transcriber = config.makeModule(locale: locale, volatile: true)
    try await Availability.requireInstalled(transcriber, locale: locale.bcp47)
    guard
      let format = await SpeechAnalyzer.bestAvailableAudioFormat(
        compatibleWith: [transcriber.module])
    else {
      throw PluginError.unsupportedDevice("No audio format is compatible with the transcriber.")
    }

    let session = LiveSession(id: id, module: transcriber.module, analyzerFormat: format)
    session.plugin = plugin
    let results = transcriber.results()
    session.resultsTask = Task { @MainActor [weak plugin] in
      do {
        for try await segment in results {
          plugin?.emitData(id, segment)
        }
        plugin?.emitDone(id)
      } catch is CancellationError {
        // Cancelled from Dart; nobody is listening.
      } catch {
        plugin?.emitError(id, error)
      }
      session.teardownAudio()
      if plugin?.live === session { plugin?.live = nil }
    }

    do {
      try await session.analyzer.prepareToAnalyze(in: format)
      try await session.analyzer.start(inputSequence: session.inputStream)
      try session.startAudio()
    } catch {
      session.resultsTask?.cancel()
      session.teardownAudio()
      await session.analyzer.cancelAndFinishNow()
      throw error
    }
    return session
  }

  private func startAudio() throws {
    let audioSession = AVAudioSession.sharedInstance()
    try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
    try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

    let node = engine.inputNode
    let inputFormat = node.outputFormat(forBus: 0)
    guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
      throw PluginError.unsupportedDevice("No microphone input is available.")
    }
    if inputFormat != analyzerFormat {
      converter = AVAudioConverter(from: inputFormat, to: analyzerFormat)
      // Avoid priming frames that would shift timestamps.
      converter?.primeMethod = .none
    }
    node.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
      guard let self, let converted = self.convert(buffer) else { return }
      self.input.yield(AnalyzerInput(buffer: converted))
    }
    engine.prepare()
    try engine.start()
    observeAudioEnd()
  }

  /// An audio-session interruption (phone call, Siri, …) or an engine
  /// configuration change (route change, sample-rate change) stops the input
  /// tap for good. Treat either like `stopLive`: finalize what was heard and
  /// close the Dart stream with `done`.
  private func observeAudioEnd() {
    let center = NotificationCenter.default
    observers.append(
      center.addObserver(
        forName: AVAudioSession.interruptionNotification,
        object: AVAudioSession.sharedInstance(), queue: .main
      ) { [weak self] note in
        let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
        Task { @MainActor in await self?.endFromSystem() }
      })
    observers.append(
      center.addObserver(
        forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
      ) { [weak self] _ in
        Task { @MainActor in await self?.endFromSystem() }
      })
  }

  @MainActor
  private func endFromSystem() async {
    guard !stopped else { return }
    do {
      try await stop()
    } catch {
      // Finalizing failed: drop the session and report the error.
      resultsTask?.cancel()
      await analyzer.cancelAndFinishNow()
      plugin?.emitError(id, error)
      if plugin?.live === self { plugin?.live = nil }
    }
  }

  private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
    guard let converter else { return buffer }
    let ratio = analyzerFormat.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
    guard let output = AVAudioPCMBuffer(pcmFormat: analyzerFormat, frameCapacity: capacity) else {
      return nil
    }
    var consumed = false
    var error: NSError?
    converter.convert(to: output, error: &error) { _, status in
      if consumed {
        status.pointee = .noDataNow
        return nil
      }
      consumed = true
      status.pointee = .haveData
      return buffer
    }
    return error == nil && output.frameLength > 0 ? output : nil
  }

  private func teardownAudio() {
    guard !stopped else { return }
    stopped = true
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers.removeAll()
    engine.inputNode.removeTap(onBus: 0)
    engine.stop()
    input.finish()
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  /// Stops the microphone and finalizes; the results task then emits `done`.
  @MainActor
  func stop() async throws {
    teardownAudio()
    // Interruption and Dart's stopLive can both ask; finalize only once.
    guard !finalizing else { return }
    finalizing = true
    try await analyzer.finalizeAndFinishThroughEndOfInput()
  }

  /// Stops immediately and drops pending audio. No further events are sent.
  @MainActor
  func cancel() async {
    resultsTask?.cancel()
    teardownAudio()
    await analyzer.cancelAndFinishNow()
  }
}

enum LiveEnd { case stop, cancel }

extension SpeechAnalyzerPlugin {
  @MainActor
  func startLive(id: Int, config: TranscriberConfig) async throws {
    maxStartedLiveId = max(maxStartedLiveId, id)
    // Each method call runs in its own Task, so a stop/cancel sent right
    // after the start can be handled first. It was recorded; honour it now.
    switch earlyLiveEnds.removeValue(forKey: id) {
    case .stop?:
      emitDone(id)
      return
    case .cancel?:
      return
    case nil: break
    }
    if live != nil || liveStartingId != nil {
      throw PluginError.busy("A live transcription is already running.")
    }
    liveStartingId = id
    pendingLiveEnd = nil
    let session: LiveSession
    do {
      session = try await LiveSession.start(id: id, config: config, plugin: self)
    } catch {
      liveStartingId = nil
      pendingLiveEnd = nil
      throw error
    }
    live = session
    // Leave the "starting" state before awaiting anything below, so a cancel
    // that arrives during `session.stop()` reaches the running session instead
    // of being parked in `pendingLiveEnd` and dropped.
    let end = pendingLiveEnd
    liveStartingId = nil
    pendingLiveEnd = nil
    // Honour a stop/cancel that Dart sent while the microphone was starting.
    switch end {
    case .stop?: try await session.stop()
    case .cancel?:
      live = nil
      await session.cancel()
    case nil: break
    }
  }

  @MainActor
  func stopLive(id: Int) async throws {
    if liveStartingId == id {
      pendingLiveEnd = pendingLiveEnd ?? .stop
      return
    }
    guard let session = live, session.id == id else {
      recordEarlyLiveEnd(id, .stop)
      return
    }
    try await session.stop()
  }

  @MainActor
  func cancelLive(id: Int) async {
    if liveStartingId == id {
      pendingLiveEnd = .cancel
      return
    }
    guard let session = live, session.id == id else {
      recordEarlyLiveEnd(id, .cancel)
      return
    }
    live = nil
    await session.cancel()
  }

  /// Remembers a stop/cancel for a session whose `startLive` has not run yet.
  /// Dart ids only increase, so an id at or below the newest started one
  /// belongs to a session that already ended and is ignored (nothing piles up).
  @MainActor
  private func recordEarlyLiveEnd(_ id: Int, _ end: LiveEnd) {
    guard id > maxStartedLiveId else { return }
    if end == .cancel || earlyLiveEnds[id] == nil { earlyLiveEnds[id] = end }
  }
}
