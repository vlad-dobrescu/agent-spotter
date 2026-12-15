# agent-spotter evidence report

> Evidence, not a verdict. Every signal lists benign causes; interpretation is up to the reader.

## Session

| | |
|---|---|
| Started | 2026-12-15T14:04:05.816Z |
| Ended | 2026-12-15T14:04:45.857Z |
| Duration | 40041 ms |
| Consent given | 2026-12-15T14:04:05.573Z |
| Host | macOS Version 27.2.1 (Build 26B131), arm64, MacBookPro |
| Events | 189 total: 0 hardware-consistent, 189 from other processes, 0 unknown |
| Tool | agent-spotter 0.0.1-dev, rules v2, schema v1 |

## Signals

### source-attribution

- **[strong] Claude posted 189 input events (non-zero source process ID)** (`source.synthetic-attributed`)
  - App: Claude (pid 56599), bundle `com.anthropic.claudefordesktop`, team `Q6L2SF6YDW`
  - Evidence: count_key_down=92, count_key_up=92, count_left_down=2, count_left_up=2, count_mouse_move=1, events=189, first_seen_offset_ms=9965, source_pid=56599, span_ms=1747, targets=TextEdit x189
  - Why it matters: A non-zero source process ID means another process posted these events instead of hardware. Writing the field cannot fake it, but an active event tap can hide it (see environment signals).
  - Benign causes: Accessibility and assistive technology; Input methods and dictation; Remote desktop, KVM and Universal Control; Automation the user started on purpose

### environment

- **[moderate] Claude desktop app (computer use) is running** (`env.app.claude-desktop`)
  - Evidence: bundleId=com.anthropic.claudefordesktop, matchedBy=bundle-id, observed_at=start and end, path=/Applications/Claude.app/Contents/Helpers/app-cu-helper, pids=56599,47218,43546,43458,42620,41054,41053,40666, processes=18, ruleVerified=yes, teamId=Q6L2SF6YDW
  - Why it matters: This app can operate the computer (mouse, keyboard, screen) when granted permissions and given a task. Running is not use.
  - Benign causes: Normal chat use; computer use is only active when a task is running

### behavioral

- **[moderate] Sustained run of keystrokes faster than a person types** (`behavior.key.fast-run`)
  - Evidence: intervalBelowMs=35, longestRun=90, stream=pid 56599
  - Why it matters: Consecutive key presses (auto-repeat excluded) arrived closer together than fast human typing allows.
  - Benign causes: Keyboard firmware macros (QMK/ZMK); Barcode scanners and card readers (they type as a keyboard); Text expanders and clipboard managers; Stenography keyboards; Accessibility and dictation tools
- **[weak] Sustained run of keys released almost instantly after being pressed** (`behavior.key.short-hold`)
  - Evidence: holdBelowMs=25, longestRun=54, stream=pid 56599
  - Why it matters: Human keypresses are held for tens of milliseconds; software often releases immediately.
  - Benign causes: Keyboard firmware macros (QMK/ZMK); Barcode scanners and card readers (they type as a keyboard); Text expanders and clipboard managers; Stenography keyboards; Accessibility and dictation tools
- **[weak] Key-press rate above what people sustain** (`behavior.key.burst-rate`)
  - Evidence: keysInWindow=70, stream=pid 56599, windowMs=1000
  - Why it matters: More key presses in one second than typical sustained human typing.
  - Benign causes: Keyboard firmware macros (QMK/ZMK); Barcode scanners and card readers (they type as a keyboard); Text expanders and clipboard managers; Stenography keyboards; Accessibility and dictation tools

## Limitations

- This report is evidence, not a verdict. Every signal lists benign causes; interpretation is up to the reader.
- Another app's Accessibility or Screen Recording grant cannot be read without Full Disk Access, so a running agent app is reported without knowing whether it was granted control.
- Accessibility-API actions generate no input events, so they cannot be seen by the event tap.
- Input from a second machine through a hardware USB emulator is not detectable in software.
- Matching uses a built-in list of known apps; unknown or renamed tools are not recognised.
- An active event tap or virtual driver can make injected input look like hardware input.
- Source attribution relies on the event source process ID. An active event tap or virtual input driver can make injected input look like hardware input.

## What was collected

Per event: t, tap, type, pid, state, ud, tgtPid, flags, x, y, kbType, dx, dy, ts, autorepeat.

Never collected: keycodes or characters typed; screen contents; clipboard; network traffic; window titles or document contents.

Timing statistics are computed on the fly from event timestamps; raw intervals are never stored, and a report contains counts only for a flag that fired (nothing at all when nothing fired).

Integrity (sha256): `75adff2e919a33b975a7494285e3e0af175f38fd97f840f0bc2dbeeef81fa27f`
