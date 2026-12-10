import Testing
@testable import DictationCore

@Test func readyWhenModelInstalledAndPermitted() {
    #expect(Readiness.blocker(model: .installed, microphoneAuthorized: true, speechAuthorized: true) == nil)
}

@Test func blocksWhileDownloading() {
    #expect(Readiness.blocker(model: .downloading, microphoneAuthorized: true, speechAuthorized: true) == "Downloading speech model…")
}

@Test func blocksWhenDownloadFailed() {
    // A failed download must not look "Ready": recording would be untranscribable.
    #expect(Readiness.blocker(model: .missing, microphoneAuthorized: true, speechAuthorized: true) == "Speech model not installed")
}

@Test func blocksOnMissingMicrophone() {
    #expect(Readiness.blocker(model: .installed, microphoneAuthorized: false, speechAuthorized: true) == "Missing: Microphone")
}

@Test func blocksOnMissingSpeechRecognition() {
    #expect(Readiness.blocker(model: .installed, microphoneAuthorized: true, speechAuthorized: false) == "Missing: Speech Recognition")
}
