import AppKit
import AVFoundation
import DictationCore
import Foundation
import Speech

/// Command-line debug modes for checking each adapter in isolation.
/// Launch with `open -W --stdout <file> -a QuickDictation.app --args <mode> …`
/// so macOS attributes permissions to the app.
@MainActor
enum DebugModes {
    /// Returns true if a debug mode was started (it exits the process when done).
    static func runIfRequested(_ args: [String]) -> Bool {
        if let i = args.firstIndex(of: "--transcribe-file"), i + 1 < args.count {
            let url = URL(fileURLWithPath: args[i + 1])
            let language = args.count > i + 2 ? DictationLanguage(rawValue: args[i + 2]) ?? .uk : .uk
            Task { await transcribeFile(url, language) }
            return true
        }
        if args.contains("--paste-test") {
            Task { await pasteTest() }
            return true
        }
        if let i = args.firstIndex(of: "--record-seconds"), i + 1 < args.count, let seconds = Double(args[i + 1]) {
            Task { await recordAndTranscribe(seconds: seconds) }
            return true
        }
        return false
    }

    /// nonisolated: macOS calls the authorization callback on a background queue, and a
    /// main-actor-isolated closure there trips Swift 6's isolation check (SIGTRAP).
    nonisolated private static func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { @Sendable status in c.resume(returning: status == .authorized) }
        }
    }

    static func trace(_ s: String) { print("TRACE \(Date().timeIntervalSince1970): \(s)"); fflush(stdout) }

    private static func transcribeFile(_ url: URL, _ language: DictationLanguage) async {
        trace("auth status before: \(SFSpeechRecognizer.authorizationStatus().rawValue)")
        guard await requestSpeechAuthorization() else { finish("ERROR: speech recognition not authorized", code: 1) }
        let engine = SpeechEngine()
        do {
            trace("authorized; installing model")
            try await engine.installModel(for: language)
            trace("model ready; transcribing")
            let start = Date()
            let text = try await engine.transcribe(fileAt: url, language: language)
            print("TEXT: \(text)")
            print("SECONDS: \(String(format: "%.2f", Date().timeIntervalSince(start)))")
            finish(code: 0)
        } catch {
            finish("ERROR: \(error)", code: 1)
        }
    }

    private static func recordAndTranscribe(seconds: Double) async {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { finish("ERROR: microphone not authorized", code: 1) }
        guard await requestSpeechAuthorization() else { finish("ERROR: speech recognition not authorized", code: 1) }
        let capture = AudioCapture()
        let pressed = Date()
        capture.onFirstBuffer = {
            print("LIVE_AFTER_MS: \(Int(Date().timeIntervalSince(pressed) * 1000))"); fflush(stdout)
            NSSound(named: "Tink")?.play()
        }
        do {
            try capture.start()
            try await Task.sleep(for: .seconds(seconds))
            guard let url = try capture.stop() else { finish("TEXT: (no audio)", code: 0) }
            NSSound(named: "Pop")?.play()
            let start = Date()
            let text = try await SpeechEngine().transcribe(fileAt: url, language: .uk)
            try? FileManager.default.removeItem(at: url)
            print("TEXT: \(text)")
            print("SECONDS: \(String(format: "%.2f", Date().timeIntervalSince(start)))")
            try? await Task.sleep(for: .milliseconds(300))   // let the Pop sound play
            finish(code: 0)
        } catch {
            finish("ERROR: \(error)", code: 1)
        }
    }

    private static func pasteTest() async {
        Delivery.copy("quick dictation paste test")
        print("COPIED; trusted=\(Permissions.accessibilityTrusted)"); fflush(stdout)
        guard Permissions.accessibilityTrusted else {
            Permissions.promptAccessibility()
            finish("NOT PASTED: Accessibility missing", code: 1)
        }
        try? await Task.sleep(for: .seconds(3))
        Delivery.pasteCommandV()
        try? await Task.sleep(for: .milliseconds(200))
        finish("PASTED", code: 0)
    }

    static func finish(_ message: String? = nil, code: Int32) -> Never {
        if let message { print(message) }
        fflush(stdout)
        exit(code)
    }
}
