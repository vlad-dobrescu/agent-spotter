# Getting started

## Requirements

- A Mac with Apple Silicon. The package targets macOS 14+. CI builds on macOS 15. All hands-on testing was on macOS 27.2 only.
- A Swift 6 toolchain: Xcode, or just the Command Line Tools (`xcode-select --install`).

## Build

```bash
git clone https://github.com/vlad-dobrescu/agent-spotter && cd agent-spotter
swift build            # debug build; add -c release for the optimised one
swift test             # unit tests (no special permissions)
```

The binary is `.build/debug/spotter`.

## Try it without any permission

These commands never read live input:

```bash
spotter replay Tests/SpotterCoreTests/Fixtures/claude-computer-use-posttopid.jsonl
spotter --manifest
spotter env
```

`replay` summarises a recorded session (79 real events from an AI agent, no key identities). `--manifest` prints every
field the tool ever collects. `env` scans for known agent apps, a virtual machine, virtual input devices and other
processes holding an active event tap.

## Capture live input

Capturing needs **Input Monitoring** for the app that launches `spotter` (your terminal), because macOS attributes the
permission to that app.

1. Run `spotter doctor`. It shows whether the permission is granted.
2. If not, open System Settings → Privacy & Security → Input Monitoring, add your terminal app, and restart it.
3. Run it:

```bash
spotter run --report report.json --markdown report.md
```

You are asked for consent first (`--consent` skips the prompt, for scripts you run yourself). `Ctrl-C` stops the capture
and prints the summary. Nothing is written unless you pass `--report`, `--markdown` or `--raw`.

Check a saved report later with `spotter report report.json`. It verifies the integrity hash and renders the report.

**Accessibility** is only needed by the development tool `spotter-synth` that posts test events. `spotter` itself never
requires it.

## The menu-bar app

```bash
Scripts/make-app.sh --install     # builds ~/Applications/agent-spotter.app
open -n ~/Applications/agent-spotter.app
```

Use `open -n`. It gives the app its own identity, so the permission belongs to the app and not to your shell.

1. Click the eye icon in the menu bar → **Start capture…** and read the consent dialog.
2. A red **REC** appears in the menu bar while capturing.
3. **Stop capture** shows a short review. You choose **Save report…** or **Discard**. Nothing is stored otherwise.
4. If you switch the permission off mid-capture, capture stops within a few seconds, you get a warning, and the saved
   report contains a `permission-revoked` gap.

If macOS hides the menu-bar item because the bar is full, make room or quit another item.

### macOS 27 permission quirks

- **The app is not listed in Input Monitoring on its own.** The prompt does not appear. Open System Settings → Privacy &
  Security → Input Monitoring, click **+**, and pick the app (Home → Applications → agent-spotter), then switch it on.
  The app's permission window explains this.
- **Revoking does not stop a running process.** macOS says the app "will be able to monitor input from your keyboard
  until it is quit". The app works around this by asking a freshly launched copy of itself every few seconds.
- **Rebuilding loses the permission.** Ad-hoc signing changes the app's identity on every build, so macOS treats it as a
  new app. Re-add it with **+** after each rebuild, or run `Scripts/make-dev-cert.sh` once. That creates a self-signed
  local identity "agent-spotter dev" in your login keychain (read the script first; it changes your keychain, and the key
  stays on your Mac). `make-app.sh` then signs with it automatically and the permission survives rebuilds.
- **Downloaded builds are quarantined.** An app downloaded from the internet that is not notarised is blocked by
  Gatekeeper. Build from source, or clear the flag yourself after checking the source:
  `xattr -dr com.apple.quarantine agent-spotter.app`.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `spotter run` reports no events at all | Input Monitoring is not granted to the terminal. Run `spotter doctor` |
| Everything is attributed to a gap, keyboard silent | An app holds Secure Event Input (a password field is focused). It hides keyboard events from every observer |
| The Input Monitoring switch looks on but the app says denied, or nothing is captured, after a rebuild | The app's identity changed, so the old entry no longer applies. Remove it and re-add the app with **+** |
| Report says an **unresolved** process | The process exited before it could be identified. The event is still counted |
