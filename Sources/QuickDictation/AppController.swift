import AppKit
import DictationCore
import ServiceManagement

/// Owns the state machine and executes its effects against the system adapters.
@MainActor
final class AppController {
    private var machine = DictationStateMachine()
    private let capture = AudioCapture()
    private let speech = SpeechEngine()
    private let menuBar = MenuBarController()
    private var hotkey: HotkeyManager?

    private var language = DictationLanguage.load(from: .standard)
    private var modelState = Readiness.ModelState.installed
    private var hotkeyUnavailable = false
    private var recordingURL: URL?
    private var autoStopTask: Task<Void, Never>?
    private var statusRevertTask: Task<Void, Never>?
    /// Test hook: `--auto-stop-seconds N` overrides the 180 s auto-stop.
    private let autoStopOverride: Double?

    init(arguments: [String]) {
        if let i = arguments.firstIndex(of: "--auto-stop-seconds"), i + 1 < arguments.count {
            autoStopOverride = Double(arguments[i + 1])
        } else {
            autoStopOverride = nil
        }
    }

    func launch() {
        menuBar.currentLanguage = language
        menuBar.missingPanes = { Self.missingPanes() }
        menuBar.onSelectLanguage = { [weak self] in self?.selectLanguage($0) }
        menuBar.onToggleLogin = { enable in
            try? enable ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        }
        menuBar.onOpenSettings = { Permissions.openSettings($0) }
        menuBar.onQuit = { NSApp.terminate(nil) }
        capture.onFirstBuffer = { [weak self] in self?.send(.audioLive) }

        let hotkey = HotkeyManager { [weak self] in self?.hotkeyPressed() }
        hotkeyUnavailable = !hotkey.register()
        self.hotkey = hotkey

        Task {
            _ = await Permissions.requestMicrophone()
            _ = await Permissions.requestSpeech()
            if !Permissions.accessibilityTrusted { Permissions.promptAccessibility() }
            await ensureModel()
        }
        refreshStatus()
    }

    // MARK: - Readiness

    private static func missingPanes() -> [Permissions.Pane] {
        var panes: [Permissions.Pane] = []
        if !Permissions.microphoneAuthorized { panes.append(.microphone) }
        if !Permissions.speechAuthorized { panes.append(.speechRecognition) }
        if !Permissions.accessibilityTrusted { panes.append(.accessibility) }
        return panes
    }

    /// Why recording can't start right now, if anything. Permissions are re-read each time,
    /// so granting one in System Settings takes effect on the next press.
    private func currentBlocker() -> String? {
        Readiness.blocker(model: modelState,
                          microphoneAuthorized: Permissions.microphoneAuthorized,
                          speechAuthorized: Permissions.speechAuthorized)
    }

    private func idleStatus() -> String {
        if hotkeyUnavailable { return "Hotkey ⌃⌥⌘D unavailable" }
        if let blocker = currentBlocker() { return blocker }
        if !Permissions.accessibilityTrusted { return "Missing: Accessibility" }
        return DictationStateMachine.readyStatus
    }

    private func refreshStatus() {
        machine.blocker = currentBlocker()
        menuBar.setStatus(idleStatus())
    }

    private func ensureModel() async {
        let wanted = language
        guard !(await speech.isModelInstalled(for: wanted)) else { modelState = .installed; refreshStatus(); return }
        modelState = .downloading
        refreshStatus()
        do {
            try await speech.installModel(for: wanted)
            modelState = .installed
        } catch {
            // Stay blocked: recording now would be untranscribable. Retried on the next press.
            modelState = .missing
            NSSound(named: Sound.basso.rawValue)?.play()
        }
        refreshStatus()
    }

    private func selectLanguage(_ new: DictationLanguage) {
        language = new
        new.save(to: .standard)
        menuBar.currentLanguage = new
        Task { await ensureModel() }
    }

    // MARK: - Events and effects

    private func hotkeyPressed() {
        statusRevertTask?.cancel()
        menuBar.setBanner(nil)
        if modelState == .missing { Task { await ensureModel() } }
        machine.blocker = currentBlocker()
        send(.hotkeyPressed)
    }

    private func send(_ event: Event) {
        for effect in machine.handle(event) { perform(effect) }
    }

    private func perform(_ effect: Effect) {
        switch effect {
        case .startCapture:
            do { try capture.start() } catch { send(.captureFailed) }
        case .stopCapture:
            recordingURL = try? capture.stop()
        case .scheduleAutoStop(let seconds):
            let delay = autoStopOverride ?? seconds
            autoStopTask?.cancel()
            autoStopTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.send(.autoStopFired)
            }
        case .cancelAutoStop:
            autoStopTask?.cancel()
            autoStopTask = nil
        case .transcribe:
            transcribe()
        case .deliver(let text, let allowPaste):
            deliver(text, allowPaste: allowPaste)
        case .playSound(let sound):
            NSSound(named: sound.rawValue)?.play()
        case .setIcon(let state):
            menuBar.setIcon(state)
        case .setStatus(let text):
            showStatus(text)
        }
    }

    private func transcribe() {
        guard let url = recordingURL else { send(.transcriptionFinished("")); return }
        recordingURL = nil
        let language = language
        Task {
            defer { try? FileManager.default.removeItem(at: url) }
            do {
                let text = try await speech.transcribe(fileAt: url, language: language)
                send(.transcriptionFinished(text))
            } catch {
                send(.transcriptionFailed)
            }
        }
    }

    private func deliver(_ text: String, allowPaste: Bool) {
        Delivery.copy(text)
        guard allowPaste else { return }
        let decision = PasteDecision.decide(
            ownMenuOpen: menuBar.isMenuOpen,
            frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier,
            ownPID: ProcessInfo.processInfo.processIdentifier,
            accessibilityTrusted: Permissions.accessibilityTrusted)
        switch decision {
        case .paste:
            Delivery.pasteCommandV()
            refreshStatus()
        case .copyOnly(let status):
            NSSound(named: Sound.basso.rawValue)?.play()
            if let status { showStatus(status) }
        }
    }

    private func showStatus(_ text: String) {
        menuBar.setStatus(text)
        menuBar.setBanner(text)
        statusRevertTask?.cancel()
        statusRevertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.menuBar.setBanner(nil)
            self?.refreshStatus()
        }
    }
}
