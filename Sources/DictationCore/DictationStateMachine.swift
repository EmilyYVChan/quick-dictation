import Foundation

public enum Sound: String, Sendable { case tink = "Tink", pop = "Pop", basso = "Basso" }

public enum IconState: Sendable { case idle, recording, transcribing }

/// Side effects the app performs, in the order given.
public enum Effect: Equatable, Sendable {
    case startCapture, stopCapture
    case playSound(Sound), setIcon(IconState), setStatus(String)
    case scheduleAutoStop(seconds: Double), cancelAutoStop
    case rememberFrontmostApp
    case transcribe
    case deliver(text: String, allowPaste: Bool)
}

public enum Event: Equatable, Sendable {
    case hotkeyPressed, audioLive, captureFailed
    case autoStopFired
    case transcriptionFinished(String), transcriptionFailed
}

/// idle → recording → transcribing → idle. Pure: emits effects, performs none.
public struct DictationStateMachine {
    public enum State: Equatable { case idle, recording(live: Bool), transcribing(autoStopped: Bool) }

    public static let autoStopSeconds: Double = 180
    public static let readyStatus = "Ready — ⌃⌥⌘D to dictate"

    public private(set) var state: State = .idle
    /// Non-nil ⇒ refuse to start recording; the value is the status to show.
    public var blocker: String?

    public init() {}

    public mutating func handle(_ event: Event) -> [Effect] {
        switch (state, event) {
        case (.idle, .hotkeyPressed):
            if let blocker { return [.playSound(.basso), .setStatus(blocker)] }
            state = .recording(live: false)
            return [.startCapture, .scheduleAutoStop(seconds: Self.autoStopSeconds)]

        case (.recording(live: false), .audioLive):
            state = .recording(live: true)
            return [.playSound(.tink), .setIcon(.recording)]

        case (.recording, .captureFailed):
            state = .idle
            return [.cancelAutoStop, .setIcon(.idle), .playSound(.basso), .setStatus("Missing: Microphone")]

        case (.recording, .hotkeyPressed):
            state = .transcribing(autoStopped: false)
            return [.rememberFrontmostApp, .stopCapture, .cancelAutoStop, .playSound(.pop), .setIcon(.transcribing), .transcribe]

        case (.recording, .autoStopFired):
            state = .transcribing(autoStopped: true)
            return [.stopCapture, .playSound(.pop), .setIcon(.transcribing), .transcribe]

        case (.transcribing(let autoStopped), .transcriptionFinished(let text)):
            state = .idle
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return [.setIcon(.idle), .playSound(.basso), .setStatus("Nothing heard")]
            }
            if autoStopped {
                return [.setIcon(.idle), .deliver(text: text, allowPaste: false), .playSound(.basso), .setStatus("Auto-stopped — text copied")]
            }
            return [.setIcon(.idle), .deliver(text: text, allowPaste: true)]

        case (.transcribing, .transcriptionFailed):
            state = .idle
            return [.setIcon(.idle), .playSound(.basso), .setStatus("Transcription failed")]

        default:
            return []
        }
    }
}
