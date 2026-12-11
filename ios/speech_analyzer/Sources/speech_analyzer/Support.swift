import CoreMedia
import Flutter
import Foundation
import Speech

/// An error with a code the Dart side maps to a typed exception.
struct PluginError: Error {
  let code: String
  let message: String
  var details: [String: Any]? = nil

  var flutterError: FlutterError {
    FlutterError(code: code, message: message, details: details)
  }

  static func unsupportedDevice(_ message: String) -> PluginError {
    PluginError(code: "unsupportedDevice", message: message)
  }

  static func unsupportedLocale(_ locale: String) -> PluginError {
    PluginError(
      code: "unsupportedLocale", message: "Locale \(locale) is not supported.",
      details: ["locale": locale])
  }

  static func assetsNotInstalled(_ locale: String) -> PluginError {
    PluginError(
      code: "assetsNotInstalled",
      message: "Speech assets for \(locale) are not installed. Call downloadAssets first.",
      details: ["locale": locale])
  }

  static func permissionDenied(_ permission: String) -> PluginError {
    PluginError(
      code: "permissionDenied", message: "\(permission) permission is not granted.",
      details: ["permission": permission])
  }

  static func audioFile(_ path: String, _ message: String) -> PluginError {
    PluginError(code: "audioFile", message: message, details: ["path": path])
  }

  static func busy(_ message: String) -> PluginError {
    PluginError(code: "busy", message: message)
  }

  static func badArguments(_ message: String) -> PluginError {
    PluginError(code: "badArguments", message: message)
  }

  /// Converts any error into a `PluginError`, keeping the NSError domain/code.
  static func wrap(_ error: Error) -> PluginError {
    if let e = error as? PluginError { return e }
    let ns = error as NSError
    return PluginError(
      code: "analysisFailed", message: ns.localizedDescription,
      details: ["domain": ns.domain, "code": ns.code])
  }
}

extension Dictionary where Key == String, Value == Any {
  func string(_ key: String) throws -> String {
    guard let v = self[key] as? String else {
      throw PluginError.badArguments("Missing string argument '\(key)'.")
    }
    return v
  }

  func int(_ key: String) throws -> Int {
    guard let v = self[key] as? Int else {
      throw PluginError.badArguments("Missing int argument '\(key)'.")
    }
    return v
  }

  func bool(_ key: String) -> Bool { self[key] as? Bool ?? false }

  func map(_ key: String) throws -> [String: Any] {
    guard let v = self[key] as? [String: Any] else {
      throw PluginError.badArguments("Missing map argument '\(key)'.")
    }
    return v
  }

  func transcriberType() throws -> TranscriberType {
    guard let t = TranscriberType(rawValue: try string("type")) else {
      throw PluginError.badArguments("Unknown transcriber type '\(self["type"] ?? "")'.")
    }
    return t
  }
}

/// Microseconds for the Dart side (`Duration(microseconds:)`).
func micros(_ time: CMTime) -> Int {
  guard time.isNumeric else { return 0 }
  return Int((time.seconds * 1_000_000).rounded())
}

extension Locale {
  var bcp47: String { identifier(.bcp47) }
}

extension AssetInventory.Status {
  var dartName: String {
    switch self {
    case .unsupported: return "unsupported"
    case .supported: return "supported"
    case .downloading: return "downloading"
    case .installed: return "installed"
    @unknown default: return "unsupported"
    }
  }
}
