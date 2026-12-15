# agent-spotter

> Detect when an AI agent, not a human, is controlling the mouse and keyboard.

**Status: early development.** A macOS command-line tool is taking shape; nothing is released yet.

## What it will do
- Observe input events locally (listen-only, with your consent) and report which process injected them.
- Report environment hints (agent apps, remote-control apps, VMs, virtual input drivers).
- Output **evidence, not verdicts**.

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
