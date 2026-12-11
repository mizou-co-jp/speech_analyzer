import AVFoundation
import Foundation
import Speech

/// Transcribes a whole audio file with `SpeechAnalyzer.analyzeSequence(from:)`.
enum FileTranscription {
  static func transcribe(path: String, config: TranscriberConfig) async throws -> [String: Any] {
    let locale = try await Availability.requireReady(config)
    guard FileManager.default.fileExists(atPath: path) else {
      throw PluginError.audioFile(path, "No file at \(path).")
    }
    let file: AVAudioFile
    do {
      file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
    } catch {
      throw PluginError.audioFile(
        path, "Could not open \(path) as audio: \(error.localizedDescription)")
    }

    let transcriber = config.makeModule(locale: locale, volatile: false)
    try await Availability.requireInstalled(transcriber, locale: config.locale)

    // Start consuming results before analysis so nothing is missed.
    let results = transcriber.results()
    let collector = Task { () throws -> [[String: Any]] in
      var segments: [[String: Any]] = []
      for try await segment in results where segment["isFinal"] as? Bool == true {
        segments.append(segment)
      }
      return segments
    }

    let analyzer = SpeechAnalyzer(modules: [transcriber.module])
    do {
      if let lastSample = try await analyzer.analyzeSequence(from: file) {
        try await analyzer.finalizeAndFinish(through: lastSample)
      } else {
        await analyzer.cancelAndFinishNow()
      }
    } catch {
      collector.cancel()
      throw error
    }
    let segments = try await collector.value.sorted {
      ($0["startUs"] as? Int ?? 0) < ($1["startUs"] as? Int ?? 0)
    }
    return ["segments": segments]
  }
}
