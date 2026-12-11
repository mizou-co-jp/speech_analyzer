import Flutter
import Speech
import UIKit

/// Flutter entry point. Calls arrive on the main thread and are handed to
/// async handlers; results and events are always sent back on the main actor.
public class SpeechAnalyzerPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  /// Running downloads by stream id.
  var downloads: [Int: (task: Task<Void, Never>, request: AssetInstallationRequest)] = [:]
  /// Highest download id that `startDownload` has begun with.
  var maxStartedDownloadId = -1
  /// Download ids still inside `startDownload` (before the task is registered).
  var startingDownloadIds: Set<Int> = []
  /// `cancelDownload` ids that arrived while their download was not registered
  /// yet (still starting, or not started at all).
  var cancelledDownloadIds: Set<Int> = []
  /// The running microphone session, if any.
  var live: LiveSession?
  /// Id of the live session being set up (guards against a second start).
  var liveStartingId: Int?
  /// `stopLive` / `cancelLive` that arrived while the session was being set up.
  var pendingLiveEnd: LiveEnd?
  /// Highest id `startLive` has begun with.
  var maxStartedLiveId = -1
  /// `stopLive` / `cancelLive` that arrived before their `startLive` ran.
  var earlyLiveEnds: [Int: LiveEnd] = [:]

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = SpeechAnalyzerPlugin()
    let channel = FlutterMethodChannel(
      name: "jp.co.mizou/speech_analyzer", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: channel)
    let events = FlutterEventChannel(
      name: "jp.co.mizou/speech_analyzer/events", binaryMessenger: registrar.messenger())
    events.setStreamHandler(instance)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    Task { @MainActor in
      do {
        guard let value = try await self.route(call.method, args) else {
          result(FlutterMethodNotImplemented)
          return
        }
        result(value is NSNull ? nil : value)
      } catch {
        result(PluginError.wrap(error).flutterError)
      }
    }
  }

  /// Returns `nil` for unknown methods and `NSNull()` for void results.
  @MainActor
  private func route(_ method: String, _ args: [String: Any]) async throws -> Any? {
    switch method {
    // Availability
    case "isAvailable":
      return try Availability.isAvailable(args.transcriberType())
    case "supportedLocales":
      return await Availability.supportedLocales(try args.transcriberType())
    case "installedLocales":
      return await Availability.installedLocales(try args.transcriberType())
    case "supportedLocale":
      return await Availability.supportedLocale(
        try args.transcriberType(), try args.string("locale")) ?? NSNull()
    case "assetStatus":
      return try await Availability.assetStatus(try TranscriberConfig(args.map("config")))
    default:
      return try await routeMore(method, args)
    }
  }

  // MARK: - Events

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    eventSink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  /// Sends `{id, event: "data", data}` to Dart.
  @MainActor
  func emitData(_ id: Int, _ data: [String: Any]) {
    eventSink?(["id": id, "event": "data", "data": data])
  }

  /// Sends `{id, event: "done"}` to Dart; the Dart stream closes.
  @MainActor
  func emitDone(_ id: Int) {
    eventSink?(["id": id, "event": "done"])
  }

  /// Sends `{id, event: "error", code, message, details}`; the Dart stream
  /// fails with the matching typed exception and closes.
  @MainActor
  func emitError(_ id: Int, _ error: Error) {
    let e = PluginError.wrap(error)
    eventSink?([
      "id": id, "event": "error", "code": e.code, "message": e.message,
      "details": e.details.map { $0 as Any } ?? NSNull(),
    ])
  }
}
