# agent-spotter

> Detect when an AI agent, not a human, is controlling the mouse and keyboard.

**Status: early development.** A macOS command-line tool is taking shape; nothing is released yet.

## What it will do
- Observe input events locally (listen-only, with your consent) and report which process injected them.
- Report environment hints (agent apps, remote-control apps, VMs, virtual input drivers).
- Output **evidence, not verdicts**.

## Menu-bar app
```bash
Scripts/make-app.sh --install && open -n ~/Applications/agent-spotter.app
```
Shows a red **REC** indicator while capturing, asks for consent every session, guides you through the Input Monitoring permission, and saves a report only when you choose Save. Rebuilds are ad-hoc signed, so macOS forgets the permission after each rebuild; for a stable local identity see `Scripts/make-dev-cert.sh`. macOS can hide menu-bar items when the bar is full.

## Report
`spotter run --report out.json --markdown out.md` writes a versioned evidence report. Format and schema: [`schemas/`](schemas/README.md).

## Privacy
It never records which keys you press. Run `spotter --manifest` for the exact list of fields collected.

## Build
```bash
swift build
swift test
```

License: Apache-2.0.
