import Foundation
import Speech

/// `AssetInventory` reservations.
enum Assets {
  static var maximumReservedLocales: Int { AssetInventory.maximumReservedLocales }

  static func reservedLocales() async -> [String] {
    await AssetInventory.reservedLocales.map(\.bcp47).sorted()
  }

  static func reserve(_ locale: String) async throws -> Bool {
    try await AssetInventory.reserve(locale: Locale(identifier: locale))
  }

  static func release(_ locale: String) async -> Bool {
    await AssetInventory.release(reservedLocale: Locale(identifier: locale))
  }

  static func encode(_ progress: Progress, finished: Bool) -> [String: Any] {
    [
      "fractionCompleted": finished ? 1.0 : progress.fractionCompleted,
      "completedUnitCount": Int(progress.completedUnitCount),
      "totalUnitCount": Int(progress.totalUnitCount),
      "isFinished": finished,
    ]
  }
}

/// Emits a progress event only when the fraction moved by at least 1%
/// in either direction (a restarted download can go backwards).
private final class ProgressThrottle: @unchecked Sendable {
  private var last = -1.0
  private let lock = NSLock()

  func shouldEmit(_ fraction: Double) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    guard abs(fraction - last) >= 0.01 else { return false }
    last = fraction
    return true
  }
}

extension SpeechAnalyzerPlugin {
  /// Starts `AssetInstallationRequest.downloadAndInstall()` and streams
  /// progress events tagged with `id`. Errors raised before the download
  /// starts (unsupported locale, …) are thrown to the method call.
  @MainActor
  func startDownload(id: Int, config: TranscriberConfig) async throws {
    maxStartedDownloadId = max(maxStartedDownloadId, id)
    startingDownloadIds.insert(id)
    defer {
      startingDownloadIds.remove(id)
      cancelledDownloadIds.remove(id)
    }
    // A cancel that arrived before or during the awaits below ends the
    // download quietly: Dart is no longer listening.
    if cancelledDownloadIds.contains(id) { return }
    let locale = try await config.resolvedLocale()
    if cancelledDownloadIds.contains(id) { return }
    let transcriber = config.makeModule(locale: locale, volatile: false)
    let request = try await AssetInventory.assetInstallationRequest(
      supporting: [transcriber.module])
    if cancelledDownloadIds.contains(id) {
      request?.progress.cancel()
      return
    }
    guard let request else {
      // Already installed: report a single finished event.
      emitData(
        id,
        [
          "fractionCompleted": 1.0, "completedUnitCount": 0, "totalUnitCount": 0,
          "isFinished": true,
        ])
      emitDone(id)
      return
    }
    let progress = request.progress
    let throttle = ProgressThrottle()
    let task = Task { @MainActor in
      let observation = progress.observe(\.fractionCompleted, options: [.initial]) {
        [weak self] p, _ in
        guard throttle.shouldEmit(p.fractionCompleted) else { return }
        let data = Assets.encode(p, finished: false)
        Task { @MainActor in self?.emitData(id, data) }
      }
      do {
        try await request.downloadAndInstall()
        observation.invalidate()
        if !Task.isCancelled {
          emitData(id, Assets.encode(progress, finished: true))
          emitDone(id)
        }
      } catch {
        observation.invalidate()
        if !Task.isCancelled { emitError(id, error) }
      }
      downloads[id] = nil
    }
    downloads[id] = (task, request)
  }

  @MainActor
  func cancelDownload(id: Int) {
    guard let entry = downloads.removeValue(forKey: id) else {
      // Not registered yet: remember the cancel for `startDownload`. Ids are
      // increasing, so a cancel for an id that is neither starting nor newer
      // than every started one belongs to a finished download and is dropped.
      if startingDownloadIds.contains(id) || id > maxStartedDownloadId {
        cancelledDownloadIds.insert(id)
      }
      return
    }
    entry.task.cancel()
    entry.request.progress.cancel()
  }
}
