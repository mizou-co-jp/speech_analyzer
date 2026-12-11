import CoreMedia
import Foundation
import Speech

/// `TranscriberType` on the Dart side.
enum TranscriberType: String {
  case speech
  case dictation
}

/// Decoded `TranscriberConfig.toMap()`.
struct TranscriberConfig {
  let type: TranscriberType
  let locale: String
  let args: [String: Any]

  init(_ map: [String: Any]) throws {
    type = try map.transcriberType()
    locale = try map.string("locale")
    args = map
  }

  /// Resolves the requested locale to one the transcriber supports.
  func resolvedLocale() async throws -> Locale {
    guard let l = await Availability.supportedLocale(type, Locale(identifier: locale)) else {
      throw PluginError.unsupportedLocale(locale)
    }
    return l
  }

  /// Builds the module. [volatile] asks for in-progress results (live only).
  func makeModule(locale: Locale, volatile: Bool) -> Transcriber {
    switch type {
    case .speech:
      var reporting: Set<SpeechTranscriber.ReportingOption> = []
      if volatile { reporting.insert(.volatileResults) }
      if args.bool("alternatives") { reporting.insert(.alternativeTranscriptions) }
      if args.bool("fastResults") { reporting.insert(.fastResults) }
      var attributes: Set<SpeechTranscriber.ResultAttributeOption> = [.audioTimeRange]
      if args.bool("confidence") { attributes.insert(.transcriptionConfidence) }
      var transcription: Set<SpeechTranscriber.TranscriptionOption> = []
      if args.bool("etiquetteReplacements") { transcription.insert(.etiquetteReplacements) }
      let module = SpeechTranscriber(
        locale: locale, transcriptionOptions: transcription, reportingOptions: reporting,
        attributeOptions: attributes)
      return Transcriber(module: module) {
        AsyncThrowingStream { continuation in
          let task = Task {
            do {
              for try await r in module.results {
                continuation.yield(
                  encodeSegment(
                    text: r.text, range: r.range, isFinal: r.isFinal,
                    alternatives: r.alternatives))
              }
              continuation.finish()
            } catch {
              continuation.finish(throwing: error)
            }
          }
          continuation.onTermination = { _ in task.cancel() }
        }
      }
    case .dictation:
      var reporting: Set<DictationTranscriber.ReportingOption> = []
      if volatile { reporting.insert(.volatileResults) }
      if args.bool("alternatives") { reporting.insert(.alternativeTranscriptions) }
      if args.bool("frequentFinalization") { reporting.insert(.frequentFinalization) }
      var attributes: Set<DictationTranscriber.ResultAttributeOption> = [.audioTimeRange]
      if args.bool("confidence") { attributes.insert(.transcriptionConfidence) }
      var transcription: Set<DictationTranscriber.TranscriptionOption> = []
      if args.bool("punctuation") { transcription.insert(.punctuation) }
      if args.bool("emoji") { transcription.insert(.emoji) }
      if args.bool("etiquetteReplacements") { transcription.insert(.etiquetteReplacements) }
      var hints: Set<DictationTranscriber.ContentHint> = []
      for name in args["contentHints"] as? [String] ?? [] {
        switch name {
        case "shortForm": hints.insert(.shortForm)
        case "farField": hints.insert(.farField)
        case "atypicalSpeech": hints.insert(.atypicalSpeech)
        default: break
        }
      }
      let module = DictationTranscriber(
        locale: locale, contentHints: hints, transcriptionOptions: transcription,
        reportingOptions: reporting, attributeOptions: attributes)
      return Transcriber(module: module) {
        AsyncThrowingStream { continuation in
          let task = Task {
            do {
              for try await r in module.results {
                continuation.yield(
                  encodeSegment(
                    text: r.text, range: r.range, isFinal: r.isFinal,
                    alternatives: r.alternatives))
              }
              continuation.finish()
            } catch {
              continuation.finish(throwing: error)
            }
          }
          continuation.onTermination = { _ in task.cancel() }
        }
      }
    }
  }
}

/// A module plus a type-erased stream of encoded results.
struct Transcriber {
  let module: any SpeechModule
  /// Starts consuming `module.results`. Call once.
  let results: () -> AsyncThrowingStream<[String: Any], Error>
}

/// Encodes a result for `TranscriptionSegment.fromMap`.
func encodeSegment(
  text: AttributedString, range: CMTimeRange, isFinal: Bool, alternatives: [AttributedString]
) -> [String: Any] {
  let plain = String(text.characters)
  var words: [[String: Any]] = []
  for run in text.runs {
    guard let timeRange = run[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] else {
      continue
    }
    var word: [String: Any] = [
      "text": String(text[run.range].characters),
      "startUs": micros(timeRange.start),
      "endUs": micros(timeRange.end),
    ]
    if let confidence = run[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self] {
      word["confidence"] = confidence
    }
    words.append(word)
  }
  let alts = alternatives.map { String($0.characters) }.filter { $0 != plain }
  return [
    "text": plain,
    "startUs": micros(range.start),
    "endUs": micros(range.end),
    "isFinal": isFinal,
    "alternatives": alts,
    "words": words,
  ]
}
