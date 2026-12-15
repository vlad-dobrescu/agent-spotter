# Privacy

agent-spotter observes input events, so what it does not collect matters most.

## Never collected

Which keys you press (no key codes, no characters), screen contents, clipboard, network traffic, window titles, document
contents. A test fails if the source code uses key-code APIs or if a collected field is missing from the manifest.

## What is collected

Run `spotter --manifest` for the authoritative list. Per input event: wall-clock time, event type (move, click, key down,
key up, scroll), the process that posted it, the process it was aimed at, modifier-key state (shift/ctrl/opt/cmd held),
cursor position, mouse deltas, hardware keyboard-type code, and an OS timestamp used only for timing statistics. For
processes that post events it also resolves the app's path, bundle ID, name, parent and code-signing team ID.

The environment scan reads the running process list **in memory** (only matches against known apps are kept), event taps
registered by other processes, attached input devices (vendor, product, transport), installed system extensions, and
whether the Mac is a virtual machine.

## Defaults

- **Consent every session**, with the field list shown. Nothing starts without it.
- **A visible indicator** while capturing. The menu-bar app shows **REC**; the CLI prints a `CAPTURING` line.
- **Aggregated by default.** Reports hold counts and findings, not an event stream. Raw export (`--raw`) is opt-in.
- **Timing is streamed.** Typing-speed checks work on the fly. Raw intervals are not stored. A flag in a report holds
  only counts.
- **Nothing is saved unless you choose.** The app asks at the end; the CLI writes files only when you pass a path.
- **No network code.** The tool opens no connections and sends nothing anywhere.
- **Paths are redacted.** `/Users/<name>/` becomes `~/` in reports.

## What a report reveals

Which app injected input and how many events; which known agent apps were running; whether a VM or virtual input device
was present; capture gaps; timing flags. It reveals nothing about what was typed or clicked on.

## Your responsibilities

If you use this on other people, you need their consent and a lawful basis. See [RESPONSIBLE_USE.md](../RESPONSIBLE_USE.md).
