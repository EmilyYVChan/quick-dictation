# Quick Dictation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A macOS menu bar app that toggles offline dictation with ⌃⌥⌘D, transcribes with Apple's on-device speech engine, copies the text, and pastes it into the app you were in.

**Architecture:** A Swift package with a pure, unit-tested core library (`DictationCore`: state machine, transcript assembly, paste decision, language, mono extraction) and a thin executable (`QuickDictation`) of system adapters: hotkey, audio capture, speech, delivery, permissions, menu bar. The state machine emits `Effect` values, and the app executes them. A shell script packages and signs the `.app` without Xcode.

**Tech Stack:** Swift 6.4 (Command Line Tools for Xcode 27.2, no Xcode), SwiftPM, Swift Testing, AppKit, AVFoundation, Speech (`SpeechAnalyzer`/`DictationTranscriber`), Carbon hotkeys, CoreGraphics events, ServiceManagement.

**Spec:** `docs/superpowers/specs/2026-12-07-quick-dictation-design.md`

## Global Constraints

- macOS 27.2 only; Apple M1 Pro. No backward compatibility.
- Build with Command Line Tools only: no Xcode, no `.xcodeproj`, no asset catalogs (use SF Symbols).
- `// swift-tools-version: 6.2`; `platforms: [.macOS(.v26)]`.
- Tests use Swift Testing (`import Testing`, `@Test`, `#expect`). XCTest isn't available.
- Fully offline in use. The only network use is the one-time `AssetInventory` model download per language.
- Hotkey: ⌃⌥⌘D, toggle. A constant in code, with no settings UI.
- Default language `en_GB`. The menu also offers `en_US` and `en_AU`. The choice persists in `UserDefaults`.
- Engine: `DictationTranscriber(locale:preset: .shortDictation)`. **Never wait for `isFinal`**: keep the latest text per segment start time.
- Voice processing is always on. Its input is 9 identical channels at 48 kHz Float32, and only **channel 0, as mono**, goes to the engine.
- The mic is on only while recording. The "Tink" sound plays on the **first audio buffer**, not on the key press.
- The clipboard is left holding the transcript, never restored. Empty or whitespace-only text never touches the clipboard.
- Paste only if the app that was frontmost at the stop press is still frontmost, and it isn't Quick Dictation itself.
- Auto-stop at 180 s: copy, don't paste.
- Sounds: `Tink` (mic live), `Pop` (stop), `Basso` (error).
- Icons: idle `mic`, recording `mic.fill` tinted red, transcribing `ellipsis.circle`.
- Exact status copy: `Ready — ⌃⌥⌘D to dictate`, `Missing: Accessibility`, `Missing: Microphone`, `Missing: Speech Recognition`, `Downloading speech model…`, `Nothing heard`, `Auto-stopped — text copied`, `App changed — text copied`, `Hotkey ⌃⌥⌘D unavailable`, `Transcription failed`.
- Bundle ID `local.quickdictation`. App name `QuickDictation.app`, installed to `~/Applications`.
- Sign with hardened runtime **and always with** `Resources/QuickDictation.entitlements` (`com.apple.security.device.audio-input`). Not sandboxed.
- Signing identity: self-signed, CN `Quick Dictation Local Signing`, valid 3650 days, in a dedicated keychain `~/Library/Keychains/quickdictation-signing.keychain-db`. Its password is in `~/.config/quick-dictation/keychain-password` (mode 600). Never use the login keychain, and never regenerate the identity if one exists.

## Review Focus

1. **Hotkey pressed while the speech model is still downloading or a permission is missing:** expect `Basso`, a status line saying why, and no recording. → Task 6 test `hotkeyWhenNotReadyRefuses`.
2. **Start then stop before the mic is live (a double-tap):** expect transcription of whatever arrived. If nothing arrived, `Nothing heard`, with no paste and no clipboard change. → Task 6 test `stopBeforeAudioLiveStillTranscribes`.
3. **Microphone unavailable or denied when starting:** expect a return to idle with `Basso` and `Missing: Microphone`, not a stuck "recording" icon. → Task 6 test `captureFailureReturnsToIdle`.
4. **Whitespace-only or empty transcript:** treat as empty. → Task 2 test `whitespaceOnlyIsEmpty`, Task 6 test `emptyTranscriptDoesNotDeliver`.
5. **Focus changed, or Quick Dictation's own menu frontmost, at delivery time:** copy only, with `App changed — text copied`. → Task 5 tests.

---

## File Structure

```
Package.swift
Sources/DictationCore/
  TranscriptAssembler.swift   # merge engine results by segment start time
  MonoExtractor.swift         # channel 0 → mono AVAudioPCMBuffer; concatenate buffers
  DictationLanguage.swift     # en_GB/en_US/en_AU + persistence
  PasteDecision.swift         # paste vs copy-only rule
  DictationStateMachine.swift # states, events, effects, status copy
Sources/QuickDictation/
  main.swift                  # NSApplication bootstrap, --transcribe-file debug mode
  AppController.swift         # owns the state machine, executes effects
  MenuBarController.swift     # status item, icon, menu
  HotkeyManager.swift         # Carbon RegisterEventHotKey for ⌃⌥⌘D
  AudioCapture.swift          # AVAudioEngine + voice processing, first-buffer callback
  SpeechEngine.swift          # AssetInventory + SpeechAnalyzer on a file
  Delivery.swift              # NSPasteboard + CGEvent ⌘V
  Permissions.swift           # mic / speech / accessibility status + prompts
Tests/DictationCoreTests/      # one test file per core source file
Resources/Info.plist
Resources/QuickDictation.entitlements
scripts/make-signing-identity.sh
scripts/build.sh
docs/manual-acceptance.md
```

---

### Task 1: Package skeleton, signing and packaging

**Files:**
- Create: `Package.swift`, `Sources/DictationCore/DictationCore.swift` (placeholder `public enum DictationCore { public static let version = "0.1.0" }`), `Sources/QuickDictation/main.swift` (an empty `NSApplication` with `.accessory` policy and a status item showing SF Symbol `mic`), `Tests/DictationCoreTests/SmokeTests.swift`, `Resources/Info.plist`, `Resources/QuickDictation.entitlements`, `scripts/make-signing-identity.sh`, `scripts/build.sh`
- Modify: `.gitignore` (add `.build/`, `dist/`)

**Interfaces:**
- Produces: library target `DictationCore`, executable target `QuickDictation` (depends on `DictationCore`), test target `DictationCoreTests`. `scripts/build.sh` → `~/Applications/QuickDictation.app`.

- [ ] **Step 1: Write the smoke test**

```swift
import Testing
@testable import DictationCore
@Test func coreLoads() { #expect(DictationCore.version == "0.1.0") }
```

- [ ] **Step 2: Run `swift test`.** Expected: fails to build (no package yet).

- [ ] **Step 3: Create `Package.swift`, the placeholder sources, `Info.plist` and entitlements.**
  - `Info.plist` keys: `CFBundleIdentifier` `local.quickdictation`, `CFBundleName` `QuickDictation`, `CFBundleExecutable` `QuickDictation`, `CFBundlePackageType` `APPL`, `CFBundleShortVersionString` `0.1.0`, `LSUIElement` true, `NSMicrophoneUsageDescription` "Quick Dictation records your voice while you dictate.", `NSSpeechRecognitionUsageDescription` "Quick Dictation transcribes your voice on this Mac."
  - Entitlements: `com.apple.security.device.audio-input` true.

- [ ] **Step 4: Run `swift test`.** Expected: `✔ Test run with 1 test … passed`. If a macro error appears after a failed build, `rm -rf .build` and rerun.

- [ ] **Step 5: Write `scripts/make-signing-identity.sh`.** It exits 0 without changes if the keychain already contains CN `Quick Dictation Local Signing`. Otherwise it:
  1. generates a random password into `~/.config/quick-dictation/keychain-password` (chmod 600);
  2. creates the certificate with `openssl req -x509 -newkey rsa:2048 -nodes -days 3650`, using extensions `basicConstraints=critical,CA:false`, `keyUsage=critical,digitalSignature`, `extendedKeyUsage=critical,codeSigning`;
  3. exports a `.p12` with `-legacy`;
  4. runs `security create-keychain`, `set-keychain-settings` (no auto-lock timeout), `import … -T /usr/bin/codesign` and `set-key-partition-list -S apple-tool:,apple: -s`;
  5. deletes the temporary key, certificate and `.p12` files.

  It must never touch the login keychain.

- [ ] **Step 6: Write `scripts/build.sh`** (`set -euo pipefail`). It:
  1. runs `swift build -c release`;
  2. assembles `dist/QuickDictation.app/Contents/{MacOS,Info.plist}`;
  3. unlocks the dedicated keychain with the stored password;
  4. finds the identity's SHA-1 via `security find-identity -p codesigning <keychain>`;
  5. signs with `codesign --force --options runtime --entitlements Resources/QuickDictation.entitlements --keychain <keychain> -s <sha1>`;
  6. verifies `codesign -d --entitlements - … | grep -q audio-input` (or fails the build);
  7. quits any running copy (`osascript -e 'quit app "QuickDictation"'`, ignoring errors);
  8. copies the app to `~/Applications/`.

- [ ] **Step 7: Verify.** Run `scripts/make-signing-identity.sh && scripts/build.sh && open ~/Applications/QuickDictation.app`. Expected: a `mic` icon appears in the menu bar. `codesign -d -r- ~/Applications/QuickDictation.app` prints `identifier "local.quickdictation" and certificate leaf = H"…"`.

- [ ] **Step 8: Commit** the existing `.gitignore`, `.env.example` and `docs/` together with the new files: `git commit -m "feat: package skeleton with no-Xcode signing and packaging"`.

---

### Task 2: TranscriptAssembler

**Files:** Create `Sources/DictationCore/TranscriptAssembler.swift`, `Tests/DictationCoreTests/TranscriptAssemblerTests.swift`

**Interfaces:**
- Produces: `public struct TranscriptAssembler { public init(); public mutating func update(segmentStart: Double, text: String); public var text: String { get } }`. `text` joins the segments in ascending start order with single spaces, trimmed of whitespace and newlines. Starts within 0.01 s are treated as the same segment.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func laterUpdateReplacesSameSegment() {
    var a = TranscriptAssembler()
    a.update(segmentStart: 0, text: "Can you")
    a.update(segmentStart: 0.004, text: "Can you send me the photos")
    #expect(a.text == "Can you send me the photos")
}
@Test func segmentsJoinInTimeOrder() {
    var a = TranscriptAssembler()
    a.update(segmentStart: 5.2, text: "The one with the cake.")
    a.update(segmentStart: 0, text: "Send me the photos.")
    #expect(a.text == "Send me the photos. The one with the cake.")
}
@Test func whitespaceOnlyIsEmpty() {
    var a = TranscriptAssembler()
    a.update(segmentStart: 0, text: "  \n ")
    #expect(a.text.isEmpty)
}
@Test func noUpdatesIsEmpty() { #expect(TranscriptAssembler().text.isEmpty) }
```

- [ ] **Step 2: Run `swift test --filter TranscriptAssemblerTests`.** Expected: build fails (type missing).
- [ ] **Step 3: Implement `TranscriptAssembler`.**
- [ ] **Step 4: Run `swift test --filter TranscriptAssemblerTests`.** Expected: 4 passed.
- [ ] **Step 5: Commit** `feat: assemble transcript from non-final segments`.

---

### Task 3: MonoExtractor

**Files:** Create `Sources/DictationCore/MonoExtractor.swift`, `Tests/DictationCoreTests/MonoExtractorTests.swift`

**Interfaces:**
- Produces:
  - `public enum MonoExtractor`
  - `static func channel0(of buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer` returns a mono, non-interleaved Float32 copy at the same sample rate. It accepts non-interleaved Float32 input of any channel count.
  - `static func concatenate(_ buffers: [AVAudioPCMBuffer]) -> AVAudioPCMBuffer?` returns nil for an empty array. All inputs must share one format.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func takesChannelZeroOfNine() {
    let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 9, interleaved: false)!
    let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 4)!; b.frameLength = 4
    for c in 0..<9 { for i in 0..<4 { b.floatChannelData![c][i] = Float(c * 10 + i) } }
    let m = MonoExtractor.channel0(of: b)
    #expect(m.format.channelCount == 1)
    #expect(m.format.sampleRate == 48_000)
    #expect((0..<4).map { m.floatChannelData![0][$0] } == [0, 1, 2, 3])
}
@Test func concatenatesInOrder() { /* two mono buffers [1,2] and [3] → [1,2,3], frameLength 3 */ }
@Test func concatenateEmptyIsNil() { #expect(MonoExtractor.concatenate([]) == nil) }
```

- [ ] **Step 2: Run `swift test --filter MonoExtractorTests`.** Expected: build fails.
- [ ] **Step 3: Implement `MonoExtractor`.**
- [ ] **Step 4: Run `swift test --filter MonoExtractorTests`.** Expected: 3 passed.
- [ ] **Step 5: Commit** `feat: mono extraction for voice-processed audio`.

---

### Task 4: DictationLanguage

**Files:** Create `Sources/DictationCore/DictationLanguage.swift`, `Tests/DictationCoreTests/DictationLanguageTests.swift`

**Interfaces:**
- Produces:
  - `public enum DictationLanguage: String, CaseIterable, Sendable { case uk = "en_GB", us = "en_US", australia = "en_AU" }`
  - `public var displayName: String`, giving `"UK English"`, `"US English"`, `"Australian English"`.
  - `public var locale: Locale`.
  - `public static let defaultsKey = "language"`.
  - `public static func load(from: UserDefaults) -> DictationLanguage`, which returns `.uk` when the value is missing or unknown.
  - `public func save(to: UserDefaults)`.
- `allCases` order is the menu order: UK, US, Australian.

- [ ] **Step 1: Write the failing tests.** Use `UserDefaults(suiteName: "test-\(UUID())")!`:
  - `defaultIsUK`: an empty suite gives `.uk`.
  - `roundTrips`: save `.us`, then load gives `.us`.
  - `unknownValueFallsBackToUK`: a stored `"fr_FR"` gives `.uk`.
  - `menuOrder`: `allCases.map(\.rawValue) == ["en_GB","en_US","en_AU"]`.
- [ ] **Step 2: Run `swift test --filter DictationLanguageTests`.** Expected: build fails.
- [ ] **Step 3: Implement `DictationLanguage`.**
- [ ] **Step 4: Run `swift test --filter DictationLanguageTests`.** Expected: 4 passed.
- [ ] **Step 5: Commit** `feat: language setting with UK default`.

---

### Task 5: PasteDecision

**Files:** Create `Sources/DictationCore/PasteDecision.swift`, `Tests/DictationCoreTests/PasteDecisionTests.swift`

**Interfaces:**
- Produces:
  - `public enum PasteDecision: Equatable { case paste, copyOnly(status: String?) }`
  - `public static func decide(targetPID: Int32?, frontmostPID: Int32?, ownPID: Int32, accessibilityTrusted: Bool) -> PasteDecision`

**Rules, in order:**
1. If not trusted, return `.copyOnly(status: "Missing: Accessibility")`.
2. If `targetPID` is nil, or `frontmostPID != targetPID`, or `frontmostPID == ownPID`, return `.copyOnly(status: "App changed — text copied")`.
3. Otherwise, return `.paste`.

- [ ] **Step 1: Write the failing tests:**
  - `pastesWhenSameAppFrontmost`: (10, 10, own 1, trusted) gives `.paste`.
  - `copiesWhenAppChanged`: (10, 20, …) gives `.copyOnly(status: "App changed — text copied")`.
  - `copiesWhenOwnAppFrontmost`: (1, 1, own 1) gives the same.
  - `copiesWhenNoTarget`: (nil, 10) gives the same.
  - `copiesWhenNotTrusted`: (10, 10, trusted false) gives `.copyOnly(status: "Missing: Accessibility")`.
- [ ] **Step 2: Run `swift test --filter PasteDecisionTests`.** Expected: build fails.
- [ ] **Step 3: Implement `PasteDecision.decide`.**
- [ ] **Step 4: Run `swift test --filter PasteDecisionTests`.** Expected: 5 passed.
- [ ] **Step 5: Commit** `feat: paste-only-into-original-app rule`.

---

### Task 6: DictationStateMachine

**Files:** Create `Sources/DictationCore/DictationStateMachine.swift`, `Tests/DictationCoreTests/DictationStateMachineTests.swift`

**Interfaces:**
- Produces:

```swift
public enum Sound: String, Sendable { case tink = "Tink", pop = "Pop", basso = "Basso" }
public enum IconState: Sendable { case idle, recording, transcribing }
public enum Effect: Equatable, Sendable {
    case startCapture, stopCapture
    case playSound(Sound), setIcon(IconState), setStatus(String)
    case scheduleAutoStop(seconds: Double), cancelAutoStop
    case rememberFrontmostApp           // record target PID at stop press
    case transcribe
    case deliver(text: String, allowPaste: Bool)   // allowPaste false ⇒ copy only
}
public enum Event: Equatable, Sendable {
    case hotkeyPressed, audioLive, captureFailed
    case autoStopFired
    case transcriptionFinished(String), transcriptionFailed
}
public struct DictationStateMachine {
    public enum State: Equatable { case idle, recording(live: Bool), transcribing(autoStopped: Bool) }
    public static let autoStopSeconds: Double = 180
    public static let readyStatus = "Ready — ⌃⌥⌘D to dictate"
    public private(set) var state: State          // starts .idle
    public var blocker: String?                   // non-nil ⇒ refuse to start; value is the status shown
    public init()
    public mutating func handle(_ event: Event) -> [Effect]
}
```

**Transition table.** Effects are listed in this exact order, and any event not listed returns `[]`.

| State | Event | New state | Effects |
|---|---|---|---|
| idle | hotkeyPressed, blocker set | idle | `playSound(.basso)`, `setStatus(blocker)` |
| idle | hotkeyPressed | recording(live: false) | `startCapture`, `scheduleAutoStop(seconds: 180)` |
| recording(false) | audioLive | recording(true) | `playSound(.tink)`, `setIcon(.recording)` |
| recording(_) | captureFailed | idle | `cancelAutoStop`, `setIcon(.idle)`, `playSound(.basso)`, `setStatus("Missing: Microphone")` |
| recording(_) | hotkeyPressed | transcribing(false) | `rememberFrontmostApp`, `stopCapture`, `cancelAutoStop`, `playSound(.pop)`, `setIcon(.transcribing)`, `transcribe` |
| recording(_) | autoStopFired | transcribing(true) | `stopCapture`, `playSound(.pop)`, `setIcon(.transcribing)`, `transcribe` |
| transcribing(_) | hotkeyPressed | unchanged | none |
| transcribing(_) | transcriptionFinished(t), t trimmed empty | idle | `setIcon(.idle)`, `playSound(.basso)`, `setStatus("Nothing heard")` |
| transcribing(false) | transcriptionFinished(t) | idle | `setIcon(.idle)`, `deliver(text: t, allowPaste: true)` |
| transcribing(true) | transcriptionFinished(t) | idle | `setIcon(.idle)`, `deliver(text: t, allowPaste: false)`, `playSound(.basso)`, `setStatus("Auto-stopped — text copied")` |
| transcribing(_) | transcriptionFailed | idle | `setIcon(.idle)`, `playSound(.basso)`, `setStatus("Transcription failed")` |

- [ ] **Step 1: Write the failing tests.** One `@Test` per row, asserting the exact `[Effect]` arrays and the resulting `state`. Plus:
  - `hotkeyWhenNotReadyRefuses`: blocker `"Downloading speech model…"` gives `[.playSound(.basso), .setStatus("Downloading speech model…")]` and state `.idle`.
  - `stopBeforeAudioLiveStillTranscribes`: hotkey, hotkey (no audioLive) gives state `.transcribing(autoStopped: false)` and effects including `.transcribe`.
  - `captureFailureReturnsToIdle`.
  - `emptyTranscriptDoesNotDeliver`: `transcriptionFinished("   ")` gives no `.deliver` effect.
  - `ignoresHotkeyWhileTranscribing`.
  - `fullCycle`: hotkey, audioLive, hotkey, finished("Hello") ends `.idle` with the last effect `.deliver(text: "Hello", allowPaste: true)`.
- [ ] **Step 2: Run `swift test --filter DictationStateMachineTests`.** Expected: build fails.
- [ ] **Step 3: Implement `handle(_:)` per the table.**
- [ ] **Step 4: Run `swift test`.** Expected: all core tests pass.
- [ ] **Step 5: Commit** `feat: dictation state machine`.

---

### Task 7: SpeechEngine with a file-transcription debug mode

**Files:** Create `Sources/QuickDictation/SpeechEngine.swift`. Modify `Sources/QuickDictation/main.swift`.

**Interfaces:**
- Consumes: `TranscriptAssembler`, `DictationLanguage`.
- Produces: `@MainActor final class SpeechEngine`, with:
  - `func isModelInstalled(for: DictationLanguage) async -> Bool`
  - `func installModel(for: DictationLanguage) async throws`
  - `func transcribe(fileAt url: URL, language: DictationLanguage) async throws -> String`

**Approach (proven in the spike):**
1. Create `DictationTranscriber(locale:preset: .shortDictation)`, then use `AssetInventory.assetInstallationRequest(supporting:)` to check and install the model.
2. Create `SpeechAnalyzer(modules:)`. In a child `Task`, iterate `transcriber.results`, feeding `assembler.update(segmentStart: r.range.start.seconds, text: String(r.text.characters))`.
3. Run `analyzer.start(inputAudioFile:finishAfterFile: true)`, await the collector, and return `assembler.text`.
4. The file must be mono, which `AudioCapture` guarantees.

The debug mode is launched as `QuickDictation --transcribe-file <path> [en_GB|en_US|en_AU]`. It requests speech authorization (`SFSpeechRecognizer.requestAuthorization`), prints `TEXT: <text>` and `SECONDS: <elapsed>` to stdout, then exits 0.

- [ ] **Step 1: Make a fixture.** Run `say -o /tmp/qd-fixture.wav --data-format=LEI16@16000 "Can you send me the photos from last night"`.
- [ ] **Step 2: Implement `SpeechEngine` and the debug mode.** Then run `scripts/build.sh`.
- [ ] **Step 3: Verify.** Run `open -W --stdout /tmp/qd-out.txt -a ~/Applications/QuickDictation.app --args --transcribe-file /tmp/qd-fixture.wav en_GB; cat /tmp/qd-out.txt`. Expected: `TEXT:` containing "send me the photos from last night", and `SECONDS:` under 1.5.
- [ ] **Step 4: Commit** `feat: on-device speech engine with file debug mode`.

---

### Task 8: AudioCapture

**Files:** Create `Sources/QuickDictation/AudioCapture.swift`

**Interfaces:**
- Consumes: `MonoExtractor`.
- Produces: `@MainActor final class AudioCapture`, with:
  - `var onFirstBuffer: (() -> Void)?`, called on the main actor exactly once per recording.
  - `func start() throws`, which throws if the mic is unavailable or denied.
  - `func stop() throws -> URL?`, which writes the mono recording to `FileManager.default.temporaryDirectory/qd-<UUID>.caf` and returns nil if no audio arrived. The caller deletes the file after transcribing.

**Approach:**
- Create a **new** `AVAudioEngine` on every `start()`, so nothing stays open between uses.
- Call `inputNode.setVoiceProcessingEnabled(true)`, then install a tap with the node's own output format and a buffer size of 4096.
- In the tap, append `MonoExtractor.channel0(of:)` of each buffer to an array guarded by a lock, and on the first buffer hop to the main actor for `onFirstBuffer`.
- `stop()` removes the tap, stops the engine, then concatenates the buffers and writes them.

- [ ] **Step 1: Implement `AudioCapture`.** Add a debug mode `--record-seconds <n>`: start capture, print `LIVE_AFTER_MS: <ms>` on the first buffer, stop after n seconds, transcribe the file with `SpeechEngine` (`en_GB`), and print `TEXT:`. Run `scripts/build.sh`.
- [ ] **Step 2: Verify manually.** Run `open -W --stdout /tmp/qd-rec.txt -a ~/Applications/QuickDictation.app --args --record-seconds 6`, wait for the tink, say "Testing one two three", then `cat /tmp/qd-rec.txt`. Expected: the first run shows a microphone prompt (allow it); `LIVE_AFTER_MS` is printed (record the value in the commit message); and `TEXT:` contains "testing one two three". The orange mic indicator disappears after the run.
- [ ] **Step 3: Commit** `feat: voice-isolated capture with first-buffer signal (live after N ms)`.

---

### Task 9: Hotkey, delivery and permissions adapters

**Files:** Create `Sources/QuickDictation/HotkeyManager.swift`, `Sources/QuickDictation/Delivery.swift`, `Sources/QuickDictation/Permissions.swift`

**Interfaces:**
- Consumes: `PasteDecision`.
- Produces:
  - `final class HotkeyManager`, with `init(onPress: @escaping @MainActor () -> Void)` and `func register() -> Bool`. It uses `RegisterEventHotKey` with key code `kVK_ANSI_D` (0x02) and modifiers `controlKey | optionKey | cmdKey`, and `InstallEventHandler` for `kEventHotKeyPressed`. It returns false if registration fails.
  - `@MainActor enum Delivery`, with `static func copy(_ text: String)` (clears `NSPasteboard.general` and sets `.string`) and `static func pasteCommandV()` (posts key down and up for virtual key 9 with `.maskCommand` via `CGEvent(keyboardEventSource:virtualKey:keyDown:)` to `.cghidEventTap`).
  - `@MainActor enum Permissions`, with:
    - `static var accessibilityTrusted: Bool` (from `AXIsProcessTrusted()`)
    - `static func promptAccessibility()` (`AXIsProcessTrustedWithOptions` with prompt)
    - `static var microphoneAuthorized: Bool` (`AVCaptureDevice.authorizationStatus(for: .audio) == .authorized`)
    - `static func requestMicrophone() async -> Bool`
    - `static func requestSpeech() async -> Bool`
    - `static func openSettings(_ pane: Pane)`, where `enum Pane { case accessibility, microphone, speechRecognition }` opens `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility` / `Privacy_Microphone` / `Privacy_SpeechRecognition`.

- [ ] **Step 1: Implement the three adapters.** Add a debug mode `--paste-test`: copy `"quick dictation paste test"`, wait 3 s, then call `pasteCommandV()` if `Permissions.accessibilityTrusted`. Run `scripts/build.sh`.
- [ ] **Step 2: Verify.** Run `open -a ~/Applications/QuickDictation.app --args --paste-test`, then click into a TextEdit document within 3 s. Expected: "quick dictation paste test" appears. If Accessibility is missing, grant it in System Settings and rerun.
- [ ] **Step 3: Commit** `feat: hotkey, clipboard/paste and permission adapters`.

---

### Task 10: AppController, menu bar and acceptance

**Files:** Create `Sources/QuickDictation/AppController.swift`, `Sources/QuickDictation/MenuBarController.swift`, `docs/manual-acceptance.md`. Modify `Sources/QuickDictation/main.swift` (normal launch → `AppController`).

**Interfaces:**
- Consumes everything above.
- Produces `@MainActor final class AppController`, which owns `DictationStateMachine`, `AudioCapture`, `SpeechEngine`, `HotkeyManager`, `MenuBarController`, `targetPID: Int32?`, a pending recording URL, and an auto-stop `Task`.
- `MenuBarController`:
  - `func setIcon(_: IconState)`: SF Symbols `mic`, `mic.fill` with the image's `contentTintColor` `.systemRed`, `ellipsis.circle`.
  - `func setStatus(_: String)`
  - Menu callbacks `onSelectLanguage(DictationLanguage)`, `onToggleLogin(Bool)`, `onOpenSettings(Permissions.Pane)`, `onQuit()`.
  - Menu: a disabled status line; Language ▸ UK English (default) / US English / Australian English, with a checkmark on the current one; Start at login (checkmark from `SMAppService.mainApp.status == .enabled`, toggled with `register()`/`unregister()`); an "Open Settings…" item for each missing permission; Quit.

**Launch sequence:**
1. Load the language.
2. Register the hotkey. On failure, set the permanent status `Hotkey ⌃⌥⌘D unavailable`.
3. Request the microphone and speech permissions, and prompt for Accessibility.
4. If the model isn't installed: set `blocker = "Downloading speech model…"`, show it, install, then clear the blocker.
5. Set the blocker to `"Missing: Microphone"` or `"Missing: Speech Recognition"` while either permission is denied.
6. Show `readyStatus`, or `Missing: Accessibility` if not trusted.

A language switch saves the setting and repeats step 4 for the new language.

**Effect execution:**
- `startCapture`: `capture.start()`; if it throws, feed `.captureFailed`.
- `onFirstBuffer`: feed `.audioLive`.
- `rememberFrontmostApp`: `targetPID = NSWorkspace.shared.frontmostApplication?.processIdentifier`.
- `stopCapture`: keep the URL from `capture.stop()`.
- `scheduleAutoStop` / `cancelAutoStop`: start or cancel a `Task.sleep(for: .seconds(180))` that feeds `.autoStopFired`.
- `transcribe`: if there's no URL, feed `.transcriptionFinished("")`. Otherwise run `speech.transcribe`, delete the file, and feed `.transcriptionFinished(text)` or `.transcriptionFailed`.
- `deliver(text, allowPaste)`:
  - Always `Delivery.copy(text)`.
  - If `allowPaste`, apply `PasteDecision.decide(targetPID:frontmostPID:ownPID: ProcessInfo.processInfo.processIdentifier, accessibilityTrusted:)`. On `.paste`, call `pasteCommandV()` and set `readyStatus`. On `.copyOnly(status)`, play `Basso` and set the status.
- `playSound`: `NSSound(named: sound.rawValue)?.play()`.
- The `Nothing heard`, `App changed…` and `Auto-stopped…` statuses revert to `readyStatus` after 4 s.

- [ ] **Step 1: Write `docs/manual-acceptance.md`.** It's a checklist copied from the spec's Testing section:
  - Pastes in Chrome (address bar and a text field), Obsidian, Claude Code in Terminal, and WhatsApp Desktop.
  - The text is still on the clipboard afterwards.
  - A silent recording shows `Nothing heard` and leaves the clipboard unchanged.
  - Switching apps before the text arrives shows `App changed — text copied`.
  - Auto-stop copies but doesn't paste (temporarily set `autoStopSeconds` to 10 for this test, then revert).
  - Permissions survive `scripts/build.sh` being run again.
  - Start at login works after logging out and back in.
  - Stop-to-text is under 1.5 s for a 30 s clip.
  - The mic indicator is off while idle.
  - The UK/US/Australian switch works, and the choice persists after quitting.
- [ ] **Step 2: Implement `MenuBarController` and `AppController`, and wire up `main.swift`.** Run `swift test` (expected: all pass), then `scripts/build.sh`.
- [ ] **Step 3: Run the acceptance checklist.** Run it with the user, since several items need their voice and apps. Record pass or fail per line in `docs/manual-acceptance.md`, and fix failures before continuing.
- [ ] **Step 4: Commit** `feat: menu bar app wiring and acceptance results`.
