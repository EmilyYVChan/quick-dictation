# Quick Dictation

Offline push-to-talk dictation for macOS. Press **⌃⌥⌘D**, wait for the "tink", speak, then press **⌃⌥⌘D** again. Apple's on-device speech engine transcribes your words, puts the text on the clipboard, and pastes it into whichever app is in front: Chrome, Obsidian, Claude Code, WhatsApp and so on.

- Works offline once the speech model is on your Mac.
- The microphone is on only while you're dictating, with macOS voice isolation for background noise.
- Built for short dictation by one person in English (UK by default; US and Australian in the menu).

## Requirements

- A Mac with Apple silicon, running macOS 26 or later (tested on macOS 27.2).
- Apple's Command Line Tools (Swift 6.2 or later). **Xcode is not needed.**
- Internet once, the first time you dictate, if your Mac doesn't already have the English speech model.

## Install

1. Install the Command Line Tools by running this in Terminal, then clicking **Install** in the dialog:
   ```sh
   xcode-select --install
   ```
   If older tools are already installed, update them instead:
   ```sh
   softwareupdate --list
   softwareupdate --install "<the Command Line Tools label shown>"
   ```
2. Get the code:
   ```sh
   git clone https://github.com/EmilyYVChan/quick-dictation.git
   cd quick-dictation
   ```
3. Create this Mac's signing certificate (once per Mac):
   ```sh
   scripts/make-signing-identity.sh
   ```
   This creates a self-signed certificate in its own keychain (`~/Library/Keychains/quickdictation-signing.keychain-db`). It never touches your login keychain. Keep the certificate: if it changes, macOS forgets the app's permissions.
4. Build, install to `~/Applications`, and launch:
   ```sh
   scripts/build.sh
   open ~/Applications/QuickDictation.app
   ```
5. Grant the permissions macOS asks for:
   - **Microphone**: to record while you dictate.
   - **Speech Recognition**: to transcribe on your Mac.
   - **Accessibility** (System Settings → Privacy & Security → Accessibility): to paste with ⌘V. Without it, text is still copied to the clipboard.
6. Optional: tick **Start at login** in the 🎙 menu.

## Use

| You do | What happens |
|---|---|
| Press ⌃⌥⌘D | The mic opens; a "tink" plays after about a second. Then speak. |
| Press ⌃⌥⌘D again | A "pop" plays; under a second later the text is pasted and left on the clipboard. |
| Say nothing | A "bonk" plays and "Nothing heard" shows beside the icon. The clipboard is unchanged. |
| Forget to stop | After 3 minutes recording stops; the text is copied but **not** pasted ("Auto-stopped — text copied"). |
| The 🎙 menu is open when the text arrives | The text is copied, not pasted ("App changed — text copied"). |

The 🎙 menu shows the current status and lets you change **Language** (UK, US or Australian English), turn **Start at login** on or off, open System Settings for any missing permission, and quit.

If something blocks dictation, pressing the hotkey plays a bonk and shows why beside the icon, for example "Missing: Microphone" or "Downloading speech model…".

## Update

```sh
git pull
scripts/build.sh
```

Permissions survive rebuilds as long as the signing certificate from step 3 stays the same.

## Using it on several Macs

Install it separately on each Mac with the steps above. Each Mac gets its own certificate, permissions and language setting. Don't copy the built app between Macs: macOS blocks an app signed with another Mac's self-signed certificate.

## Troubleshooting

- **"Hotkey ⌃⌥⌘D unavailable"**: another app (for example Raycast) already uses ⌃⌥⌘D. Change it there, or change the key in `Sources/QuickDictation/HotkeyManager.swift` and rebuild.
- **Text is copied but not pasted**: turn on QuickDictation under System Settings → Privacy & Security → Accessibility.
- **No tink and a bonk**: check the message beside the 🎙 icon. It names the missing permission or says the speech model is downloading.

## Develop

- Run the tests with `scripts/test.sh` (Swift Testing). Plain `swift test` sometimes fails with the Command Line Tools ("plugin for module 'TestingMacros' not found"), and the script works around it.
- Debug modes, launched with `open -W --stdout out.txt -a ~/Applications/QuickDictation.app --args …`:
  - `--transcribe-file <path> [en_GB|en_US|en_AU]`: transcribe an audio file.
  - `--record-seconds <n>`: record and transcribe without the hotkey.
  - `--paste-test`: copy a test string and paste it after 3 seconds.
  - `--auto-stop-seconds <n>`: run the app normally with a shorter auto-stop.

Code layout:

- `Sources/DictationCore`: pure, unit-tested logic (state machine, transcript assembly, paste and readiness rules, language, mono audio extraction).
- `Sources/QuickDictation`: the menu bar app and its system adapters (hotkey, audio capture, speech, clipboard/paste, permissions).
- `scripts/`: build, signing and test scripts.
- `docs/`: design (`docs/superpowers/specs`), implementation plan (`docs/superpowers/plans`) and the manual acceptance checklist.
