import AVFoundation
import Foundation
import Speech

/// Microphone and speech recognition permissions, as Dart `PermissionStatus` names.
enum Permissions {
  static func microphone() -> String {
    switch AVAudioApplication.shared.recordPermission {
    case .granted: return "granted"
    case .denied: return "denied"
    case .undetermined: return "notDetermined"
    @unknown default: return "denied"
    }
  }

  static func requestMicrophone() async -> String {
    if AVAudioApplication.shared.recordPermission == .undetermined {
      _ = await AVAudioApplication.requestRecordPermission()
    }
    return microphone()
  }

  static func speechRecognition() -> String {
    name(SFSpeechRecognizer.authorizationStatus())
  }

  static func requestSpeechRecognition() async -> String {
    let status = await withCheckedContinuation { continuation in
      SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
    }
    return name(status)
  }

  private static func name(_ status: SFSpeechRecognizerAuthorizationStatus) -> String {
    switch status {
    case .authorized: return "granted"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notDetermined"
    @unknown default: return "denied"
    }
  }
}
