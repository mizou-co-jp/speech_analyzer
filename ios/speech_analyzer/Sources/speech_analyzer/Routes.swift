import Foundation

extension SpeechAnalyzerPlugin {
  /// Handlers for everything except availability. Returns `nil` for unknown
  /// methods and `NSNull()` for void results.
  @MainActor
  func routeMore(_ method: String, _ args: [String: Any]) async throws -> Any? {
    switch method {
    // Assets
    case "downloadAssets":
      try await startDownload(id: try args.int("id"), config: TranscriberConfig(args.map("config")))
      return NSNull()
    case "cancelDownload":
      cancelDownload(id: try args.int("id"))
      return NSNull()
    case "reservedLocales":
      return await Assets.reservedLocales()
    case "maximumReservedLocales":
      return Assets.maximumReservedLocales
    case "reserveLocale":
      return try await Assets.reserve(try args.string("locale"))
    case "releaseLocale":
      return await Assets.release(try args.string("locale"))
    // File transcription
    case "transcribeFile":
      return try await FileTranscription.transcribe(
        path: try args.string("path"), config: TranscriberConfig(args.map("config")))
    default:
      return nil
    }
  }
}
