import Foundation
import Speech

/// Device and locale support checks.
enum Availability {
  static func isAvailable(_ type: TranscriberType) -> Bool {
    switch type {
    case .speech: return SpeechTranscriber.isAvailable
    // DictationTranscriber has no availability flag; it exists on iOS 26+.
    case .dictation: return true
    }
  }

  static func supportedLocales(_ type: TranscriberType) async -> [String] {
    switch type {
    case .speech: return await SpeechTranscriber.supportedLocales.map(\.bcp47).sorted()
    case .dictation: return await DictationTranscriber.supportedLocales.map(\.bcp47).sorted()
    }
  }

  static func installedLocales(_ type: TranscriberType) async -> [String] {
    switch type {
    case .speech: return await SpeechTranscriber.installedLocales.map(\.bcp47).sorted()
    case .dictation: return await DictationTranscriber.installedLocales.map(\.bcp47).sorted()
    }
  }

  static func supportedLocale(_ type: TranscriberType, _ locale: Locale) async -> Locale? {
    switch type {
    case .speech: return await SpeechTranscriber.supportedLocale(equivalentTo: locale)
    case .dictation: return await DictationTranscriber.supportedLocale(equivalentTo: locale)
    }
  }

  static func supportedLocale(_ type: TranscriberType, _ identifier: String) async -> String? {
    await supportedLocale(type, Locale(identifier: identifier))?.bcp47
  }

  /// `AssetInventory.status(forModules:)` for the module described by `config`.
  static func assetStatus(_ config: TranscriberConfig) async throws -> String {
    guard let locale = await supportedLocale(config.type, Locale(identifier: config.locale))
    else { return AssetInventory.Status.unsupported.dartName }
    let transcriber = config.makeModule(locale: locale, volatile: false)
    return await AssetInventory.status(forModules: [transcriber.module]).dartName
  }

  /// Throws the typed errors shared by file and live transcription.
  static func requireReady(_ config: TranscriberConfig) async throws -> Locale {
    if !isAvailable(config.type) {
      throw PluginError.unsupportedDevice(
        "SpeechTranscriber is not available on this device. Try DictationTranscriber.")
    }
    return try await config.resolvedLocale()
  }

  /// Throws `assetsNotInstalled` unless the module's assets are installed.
  static func requireInstalled(_ transcriber: Transcriber, locale: String) async throws {
    let status = await AssetInventory.status(forModules: [transcriber.module])
    if status == .unsupported { throw PluginError.unsupportedLocale(locale) }
    if status != .installed { throw PluginError.assetsNotInstalled(locale) }
  }
}
