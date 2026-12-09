import AppKit
import ApplicationServices
import AVFoundation
import Speech

@MainActor
enum Permissions {
    enum Pane {
        case accessibility, microphone, speechRecognition

        var url: URL {
            let anchor = switch self {
            case .accessibility: "Privacy_Accessibility"
            case .microphone: "Privacy_Microphone"
            case .speechRecognition: "Privacy_SpeechRecognition"
            }
            return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")!
        }
    }

    static var accessibilityTrusted: Bool { AXIsProcessTrusted() }

    static func promptAccessibility() {
        // Value of kAXTrustedCheckOptionPrompt (a C global Swift 6 rejects as not concurrency-safe).
        let key = "AXTrustedCheckOptionPrompt"
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static var microphoneAuthorized: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    static var speechAuthorized: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }

    nonisolated static func requestMicrophone() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    /// nonisolated: macOS calls the callback on a background queue (see Task 7 crash).
    nonisolated static func requestSpeech() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { @Sendable status in c.resume(returning: status == .authorized) }
        }
    }

    static func openSettings(_ pane: Pane) {
        NSWorkspace.shared.open(pane.url)
    }
}
