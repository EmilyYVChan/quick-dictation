# Quick Dictation — manual acceptance checklist

Run on the installed app (`scripts/build.sh`, then launch `~/Applications/QuickDictation.app`).
Hotkey: ⌃⌥⌘D. Wait for the "tink" before speaking. Record PASS / FAIL and notes per line.

| # | Check | Result | Notes |
|---|---|---|---|
| 1 | Pastes into Chrome address bar | PASS | user, 2026-12-10 |
| 2 | Pastes into a Chrome page text field | PASS | user, 2026-12-10 |
| 3 | Pastes into an Obsidian note | PASS | user, 2026-12-10 |
| 4 | Pastes into Claude Code in Terminal | PASS | user, 2026-12-10 |
| 5 | Pastes into WhatsApp Desktop | PASS | user, 2026-12-10 |
| 6 | Text is still on the clipboard afterwards (⌘V again) | PASS | user, 2026-12-10 |
| 7 | Silent recording → `Nothing heard`, clipboard unchanged | PASS | user, 2026-12-10; message shown beside menu bar icon after fix |
| 8 | Switch apps before text arrives → text pastes into the app switched to (rule changed by user 2026-12-10) | PASS | user, 2026-12-10 |
| 9 | Auto-stop copies but doesn't paste (launch with `--auto-stop-seconds 10`) | PASS | user, 2026-12-10; bonk + message beside icon |
| 10 | Permissions survive running `scripts/build.sh` again | PASS | user, 2026-12-10; no prompts after rebuild |
| 11 | Start at login works after logging out and back in | PASS | user, 2026-12-10; icon returned after log out/in |
| 12 | Stop-to-text under 1.5 s for a 30 s clip | PASS | user, 2026-12-10 |
| 13 | Mic indicator (orange dot) off while idle | PASS | user, 2026-12-10 |
| 14 | UK / US / Australian switch works and persists after quitting | PASS | user, 2026-12-10 |
| 15 | Menu open when text arrives → copy only + `App changed — text copied` (added after final review) | PASS | user, 2026-12-10; bonk + message |
| 16 | Offline first launch / language switch → `Speech model not installed`, press refused, retried next press (added after final review) | NOT TESTABLE | 2026-12-10: en_AU/en_GB/en_US already installed on this Mac, so no download was needed; offline dictation in Australian English worked. Failure path covered by unit test blocksWhenDownloadFailed |
