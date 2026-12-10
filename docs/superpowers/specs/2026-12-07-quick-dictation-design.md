# Quick Dictation — design

Date: 2026-12-07
Status: approved by the user on 2026-12-07. Decisions marked *my call* were made by Claude and are open to correction.

## Intent

A personal, offline dictation tool for one person on one Mac. Press a hotkey, speak a short passage, and press the hotkey again. The text then appears wherever the cursor is (Google Chrome, Obsidian, Claude Code in a terminal, WhatsApp Desktop) and is also left on the clipboard. It replaces typing for short messages, notes and prompts. The user didn't state a deeper motivation. When asked what to focus on, they accepted the priorities below.

## Goals, in priority order

1. **Speed.** Text appears within about 1.5 s of the stop press for a 10–30 s clip. The spike measured 0.3–0.8 s for transcription alone.
2. **Reliable delivery.** Pasting works in all four target apps, and the text is never lost. It always stays on the clipboard, so a failed paste costs one manual ⌘V.
3. **Accurate everyday English** from the user's own voice.
4. **Stays out of the way.** A menu bar icon that shows its state, short start/stop sounds, and no windows during normal use.

## Non-goals

- Custom vocabulary or post-transcription fix-up rules. The user dropped this requirement after the spike showed Apple's engine ignores word lists on their voice.
- Long recordings, meetings, or more than one speaker.
- Languages other than English. The user never switches language mid-sentence.
- Transcript history, an editing window, or a settings window.
- Distribution to other people or other Macs (no notarisation, no Developer ID).

## Anti-goals (failure even if it "works")

- Text pasted into the wrong window.
- A wait long enough that typing would have been faster.
- A recording left running without the user noticing.

## Constraints

- Hardware: Apple M1 Pro, 16 GB memory.
- OS: macOS 27.2.1 only. No backward compatibility is needed.
- Toolchain: **Command Line Tools for Xcode 27.2 only, with no Xcode.** Swift 6.4.2 and the macOS 27.2 SDK. The spike verified each of these without Xcode: SpeechAnalyzer compiles and runs; `swift test` runs Swift Testing tests (on a clean build); a menu bar `.app` can be packaged and signed by hand; and a stable self-signed certificate keeps the Accessibility permission across rebuilds with changed code.
- Fully offline in use. **Exception:** Apple's speech model for the chosen language downloads once, on first use (a few seconds in the spike). After that, no network is needed.
- Project folder: `~/personal_projects/dictation-apps/quick-dictation` (a git repo on `main`, no commits yet). Its `.venv` came from the Python option and isn't used.

## Approaches considered

| | A. Python + Whisper (mlx-whisper) | **B. Swift + Apple on-device speech (chosen)** | C. Hammerspoon + CLI transcriber |
|---|---|---|---|
| Speed | ~1–1.5 s | 0.3–0.8 s measured | Slow if the model reloads per press |
| Custom vocabulary | Prompt hint, well proven | Word list ignored on the user's voice | Clumsy |
| Noise | Add-on model (RNNoise / DeepFilterNet) | macOS built-in voice isolation | Clumsy |
| Memory | ~1.5–2 GB (model held in memory) | Low; the system holds the model | Varies |
| Permissions | Granted to Terminal until packaged | The app's own, stable with self-signing | Hammerspoon's |
| Setup | ~2.5 GB of downloads | Command Line Tools only (verified) | Small |

C was dropped early as clumsy. A was the earlier recommendation because of custom vocabulary. **B was chosen** once the user dropped custom vocabulary, since it then wins on speed, memory and built-in noise isolation. The user also chose to skip a louder-noise retest.

### Spike results (throwaway test, user's real voice, 6 clips)

- Apple's `DictationTranscriber`, preset `.shortDictation`, transcribed 10–16 s clips in 0.3–0.8 s.
- US English was the most accurate overall: one perfect clip, with good punctuation. UK English made two extra errors on a technical sentence ("Ref factor", plus an inserted "an"). Singapore English caught "lah" but wrote "Refractor" and dropped punctuation.
- Slang was unreliable in every locale: "rizz" became "risk"/"rise", and "Eh" became "If"/"Hey" or was dropped. This is accepted.
- Noise: with background music at the level used, voice isolation on and off gave the same text. The test was inconclusive, and the user chose not to retest. The first isolation-off attempt returned empty text for unknown reasons. The redo was fine.

## Decisions

### Speech engine

- `SpeechAnalyzer` with one `DictationTranscriber` module, preset `.shortDictation`.
- **Language: UK English by default (`en_GB`)** — the user's decision (UK scored slightly below US on the spike's technical sentence). **Switchable from the menu** to US (`en_US`) or Australian (`en_AU`) English. *The menu is my call:* US scored best in the spike, and the Mac uses an Australian keyboard layout. The choice persists between launches. Switching language downloads that language's model on first use, which needs network once.
- On first launch (and after a language switch), check `AssetInventory` for the model and install it if missing, showing "Downloading speech model…" in the menu. Until it's installed, the hotkey plays the error sound and does nothing else.
- **Don't wait for `isFinal`.** In the spike, short clips produced results that were never marked final. Keep the latest text for each audio segment, keyed by the result's start time. Once the analyzer finishes the input, join the segments in time order with single spaces and trim the result.

### Audio capture and noise isolation

- `AVAudioEngine` input node with `setVoiceProcessingEnabled(true)`. This is macOS's built-in voice isolation, and it stays on always.
- **Known quirk:** with voice processing on, the input format is 9 channels at 48 kHz, Float32, with the same signal on every channel. Apple's engine returned empty text for 9-channel audio. Feed it **channel 0 only, as mono**.
- **The mic is on only while recording** (the user's decision). Start the audio engine (with voice processing) on the start press, and stop it fully on the stop press. Nothing listens between uses. The orange mic indicator shows only while dictating, and other apps' audio isn't ducked between uses.
- **"Tink" plays only once audio is actually arriving**: on the first buffer delivered by the input tap, not on the key press. The user waits for the tink, then speaks. Measure the press-to-first-buffer delay early. In the spike, the opening word "Eh" was missed in every clip, which may be startup clipping rather than the engine not knowing the word.
- Hold audio in memory while recording. When recording stops, pass it to the analyzer and transcribe. Measured speed already meets the target, so streaming during recording isn't required (see "Left to the builder").

### Hotkey

- **Default: ⌃⌥⌘D** (Control-Option-Command-D), the user's choice, as a toggle: the first press starts recording, the next stops it.
- It's registered as a global hotkey with Carbon `RegisterEventHotKey`, which needs no Input Monitoring permission.
- Conflict check on this Mac: macOS uses ⌃Space for switching input source (Pinyin is installed). Claude.app and Raycast are installed and commonly use ⌥Space. Obsidian's only ⌃⌥⌘ custom binding is ⌃⌥⌘P (a different key). No enabled macOS shortcut uses ⌃⌥ at all; note that ⌥⌘D (Dock hiding) and ⌃⌘D (look up) are different combinations. Chrome has no ⌃⌥⌘D default. Claude Code never sees it, because a global hotkey is consumed first. **Raycast's own hotkeys couldn't be inspected.**
- The hotkey is a constant in code, with no settings UI. If registration fails (combination taken), show "Hotkey ⌃⌥⌘D unavailable" in the menu.

### Delivery (clipboard and paste)

- When transcription finishes: put the text on the general clipboard (`NSPasteboard`) **and leave it there**. The previous clipboard contents are not restored, because the user wants the text on the clipboard.
- Then post ⌘V as keyboard events (`CGEvent`) to the frontmost app. Requires the Accessibility permission.
- If the text is empty, don't touch the clipboard or paste. Play the error sound and show "Nothing heard" briefly in the menu.
- **Paste into whichever app is frontmost when the text arrives** (the user's decision, 2026-12-10, after acceptance testing; it replaces the earlier "paste only into the app frontmost at the stop press" rule). If the user clicks into another app between stopping and the text arriving, the text goes there; the user prefers this. Paste is skipped only when Quick Dictation itself is frontmost (e.g. its menu is open): the text stays on the clipboard, the error sound plays, and "App changed — text copied" shows beside the menu bar icon. Auto-stop still never pastes.

### States, sounds, and the menu bar

- States: **idle → recording → transcribing → idle**. A hotkey press while transcribing is ignored.
- Sounds: "Tink" when the mic is live (see Audio capture), "Pop" on stop, "Basso" on error. These are built-in system sounds.
- Menu bar icon (SF Symbols): idle `mic`; recording `mic.fill` tinted red; transcribing `ellipsis.circle`.
- Menu items: current status line (e.g. "Ready — ⌃⌥⌘D to dictate", "Missing: Accessibility"); Language ▸ UK (default) / US / Australian; Start at login (toggle, via `SMAppService.mainApp`); Quit.
- **Auto-stop at 3 minutes**: stop recording, transcribe, and copy to the clipboard, but **don't paste**. The user may have walked away, and pasting into whatever is focused risks the wrong-window anti-goal. Play the error sound and show "Auto-stopped — text copied" in the menu. *My call.*

### Permissions

- Microphone (`NSMicrophoneUsageDescription`, plus the hardened-runtime entitlement `com.apple.security.device.audio-input`).
- Speech recognition (`NSSpeechRecognitionUsageDescription`). The spike requested authorization and got "authorized". Keep requesting it on first launch.
- Accessibility (for posting ⌘V). Prompt with `AXIsProcessTrustedWithOptions` on first launch.
- If any permission is missing, the status line names it, and a menu item opens the right System Settings pane. A missing Accessibility permission still lets dictation work up to the clipboard; only the auto-paste is skipped.

### Build and signing (no Xcode)

- Swift Package Manager package: an executable target for the app, a library target for testable logic, and a Swift Testing test target. `swift-tools-version: 6.2` or later (6.0 rejects `.macOS(.v26)`); platform `.macOS(.v26)` or later.
- `scripts/build.sh`: run `swift build -c release`, assemble `QuickDictation.app` (`Info.plist` with `LSUIElement`, the usage strings and a bundle ID), sign with hardened runtime **and always with the entitlements file**, then install to `~/Applications`. In the spike, re-signing without entitlements silently denied the microphone with no prompt.
- `scripts/make-signing-identity.sh` (run once): create a self-signed code-signing certificate in a **dedicated keychain**, never the login keychain. Keep it stable forever: if the certificate changes, every permission is lost.
- Not sandboxed (posting keyboard events to other apps requires that).

### Testing

- Unit tests (Swift Testing) for pure logic: merging segments into the final text, the state machine (including the ignored press while transcribing and auto-stop without paste), and mono extraction from multichannel buffers.
- Manual acceptance checklist, run on the installed app:
  - Paste works in Chrome (address bar and a text field), Obsidian, Claude Code in Terminal, and WhatsApp Desktop.
  - The text is still on the clipboard afterwards.
  - Empty and silent recordings don't paste.
  - Auto-stop copies but doesn't paste.
  - Permissions survive a rebuild and reinstall.
  - Start at login works.
  - The time from stop to text is under 1.5 s for a 30 s clip.

## Left to the builder

- Code structure and naming.
- Whether to stream audio into the analyzer during recording. Do it only if the end-to-end time misses the 1.5 s target. macOS 27 adds new input providers for SpeechAnalyzer that may simplify this.
- How the signing scripts store and unlock the dedicated keychain's password.
- Whether to show a "Downloading…" progress percentage or just the text.

## Open risks

- Raycast hotkeys weren't checked for ⌃⌥⌘D.
- An unexplained empty result happened once in the spike, on an isolation-off clip. With isolation always on it may never recur, but the empty-text path must stay safe (no paste, error sound).
- Noise isolation's real benefit is unmeasured.
