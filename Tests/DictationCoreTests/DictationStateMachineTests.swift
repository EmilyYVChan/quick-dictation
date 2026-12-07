import Testing
@testable import DictationCore

private typealias M = DictationStateMachine

/// Drive a fresh machine through `events`, discarding their effects.
private func machine(after events: [Event]) -> M {
    var m = M()
    for e in events { _ = m.handle(e) }
    return m
}

private let recordingNotLive: [Event] = [.hotkeyPressed]
private let recordingLive: [Event] = [.hotkeyPressed, .audioLive]
private let transcribingManual: [Event] = [.hotkeyPressed, .audioLive, .hotkeyPressed]
private let transcribingAuto: [Event] = [.hotkeyPressed, .audioLive, .autoStopFired]

// MARK: - One test per transition-table row

@Test func idleHotkeyWithBlockerRefuses() {
    var m = M(); m.blocker = "Missing: Microphone"
    #expect(m.handle(.hotkeyPressed) == [.playSound(.basso), .setStatus("Missing: Microphone")])
    #expect(m.state == .idle)
}

@Test func idleHotkeyStartsRecording() {
    var m = M()
    #expect(m.handle(.hotkeyPressed) == [.startCapture, .scheduleAutoStop(seconds: 180)])
    #expect(m.state == .recording(live: false))
}

@Test func firstAudioPlaysTink() {
    var m = machine(after: recordingNotLive)
    #expect(m.handle(.audioLive) == [.playSound(.tink), .setIcon(.recording)])
    #expect(m.state == .recording(live: true))
}

@Test func captureFailureReturnsToIdle() {
    var m = machine(after: recordingNotLive)
    #expect(m.handle(.captureFailed) == [.cancelAutoStop, .setIcon(.idle), .playSound(.basso), .setStatus("Missing: Microphone")])
    #expect(m.state == .idle)
}

@Test func hotkeyWhileRecordingStops() {
    var m = machine(after: recordingLive)
    #expect(m.handle(.hotkeyPressed) == [.rememberFrontmostApp, .stopCapture, .cancelAutoStop, .playSound(.pop), .setIcon(.transcribing), .transcribe])
    #expect(m.state == .transcribing(autoStopped: false))
}

@Test func autoStopStopsWithoutRememberingApp() {
    var m = machine(after: recordingLive)
    #expect(m.handle(.autoStopFired) == [.stopCapture, .playSound(.pop), .setIcon(.transcribing), .transcribe])
    #expect(m.state == .transcribing(autoStopped: true))
}

@Test func ignoresHotkeyWhileTranscribing() {
    var m = machine(after: transcribingManual)
    #expect(m.handle(.hotkeyPressed) == [])
    #expect(m.state == .transcribing(autoStopped: false))
}

@Test func emptyTranscriptDoesNotDeliver() {
    var m = machine(after: transcribingManual)
    let effects = m.handle(.transcriptionFinished("   "))
    #expect(effects == [.setIcon(.idle), .playSound(.basso), .setStatus("Nothing heard")])
    #expect(m.state == .idle)
}

@Test func manualStopDeliversWithPaste() {
    var m = machine(after: transcribingManual)
    #expect(m.handle(.transcriptionFinished("Hello")) == [.setIcon(.idle), .deliver(text: "Hello", allowPaste: true)])
    #expect(m.state == .idle)
}

@Test func autoStopDeliversCopyOnly() {
    var m = machine(after: transcribingAuto)
    #expect(m.handle(.transcriptionFinished("Hello")) == [.setIcon(.idle), .deliver(text: "Hello", allowPaste: false), .playSound(.basso), .setStatus("Auto-stopped — text copied")])
    #expect(m.state == .idle)
}

@Test func transcriptionFailureReturnsToIdle() {
    var m = machine(after: transcribingManual)
    #expect(m.handle(.transcriptionFailed) == [.setIcon(.idle), .playSound(.basso), .setStatus("Transcription failed")])
    #expect(m.state == .idle)
}

// MARK: - Review-focus and flow tests

@Test func hotkeyWhenNotReadyRefuses() {
    var m = M(); m.blocker = "Downloading speech model…"
    #expect(m.handle(.hotkeyPressed) == [.playSound(.basso), .setStatus("Downloading speech model…")])
    #expect(m.state == .idle)
}

@Test func stopBeforeAudioLiveStillTranscribes() {
    var m = machine(after: recordingNotLive)
    let effects = m.handle(.hotkeyPressed)
    #expect(m.state == .transcribing(autoStopped: false))
    #expect(effects.contains(.transcribe))
}

@Test func unlistedEventsAreIgnored() {
    var idle = M()
    #expect(idle.handle(.audioLive) == [])
    #expect(idle.handle(.transcriptionFinished("x")) == [])
    var live = machine(after: recordingLive)
    #expect(live.handle(.audioLive) == [])
    #expect(live.state == .recording(live: true))
}

@Test func fullCycle() {
    var m = M()
    var last: [Effect] = []
    for e in [Event.hotkeyPressed, .audioLive, .hotkeyPressed, .transcriptionFinished("Hello")] { last = m.handle(e) }
    #expect(m.state == .idle)
    #expect(last.last == .deliver(text: "Hello", allowPaste: true))
}

@Test func constants() {
    #expect(M.autoStopSeconds == 180)
    #expect(M.readyStatus == "Ready — ⌃⌥⌘D to dictate")
}
