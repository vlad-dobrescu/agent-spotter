# How it works

## Where the evidence comes from

macOS tags every input event with the process that created it. Events from the keyboard and trackpad carry **source
process ID 0**. Events another program posts (with `CGEventPost`, `CGEventPostToPid`, AppleScript and so on) carry the
**posting process's ID**, written by the window server. A program cannot set that field to something else: writing it
through the public API is ignored. (An *active event tap* is the one thing that can rewrite it; see below.)

agent-spotter installs one **listen-only event tap** at the annotated-session point and reads, per event, the fields in
`spotter --manifest`. It then resolves each non-zero source PID to the app, bundle ID, path, parent and code-signing team.

Why that tap point: events sent straight to one process (`CGEventPostToPid`, which computer-use agents use) are visible
**only** at the annotated-session tap, not at the lower HID tap.

## Classification

| Class | Meaning |
|---|---|
| `hardware-consistent` | Source PID 0. Consistent with a physical device. Not proof (see rewriting taps) |
| `synthetic-attributed` | A named process posted it. The app, bundle ID and team are listed |
| `synthetic-unattributed` | A non-zero PID that exited before it could be identified |
| relay tool | Posted by a tool that forwards others' commands (System Events for AppleScript). The original caller is not visible |

The class is based on the source PID alone. Timing checks never change it.

## Supporting signals

- **Environment scan** (`spotter env`): known agent and remote-control apps, virtual machines, virtual input devices,
  system extensions and processes holding an active event tap. Rules are JSON, loadable with `--rules`. A running app is not
  proof of use.
- **Timing flags**, per source stream, computed on the fly: sustained key intervals below a person's typing speed, keys
  released almost instantly, key-press rate above what people sustain, cursor teleports followed by instant clicks,
  perfectly straight pointer strokes. They are weak or moderate at most and only support the source finding. They can
  also fire on a rewritten stream, which is why they matter.
- **Capture gaps**: secure input, a disabled tap, a lost permission, buffer overflow. A gap is reported, never hidden.

## Measured coverage

Tested on one M1 Mac, macOS 27.2. Details in [VALIDATION.md](../VALIDATION.md).

| Technique | What agent-spotter sees |
|---|---|
| CGEventPost at HID, session and annotated points | Attributed to the posting process |
| CGEventPostToPid | Attributed (only at the annotated tap) |
| Spoofed source-PID field | Ignored, real poster still shown |
| AppleScript / System Events | Attributed to System Events, marked as a relay |
| Real computer-use agent (Claude) | Attributed to Claude.app with team ID; timing flags fired |
| Accessibility-API actions | **Nothing.** No events are produced |
| Active tap rewriting the source to 0 | Source check fooled. `env` reports the tap; timing flags still fired in our test |
| Secure Event Input held | Keyboard events hidden from everyone; reported as a gap |
| Virtual HID driver, real VM, another machine | Not tested live |

## Honest limits

- A determined user can modify the client, run it selectively or not at all. This is a local tool.
- Behaviour on other Macs, input devices and macOS versions is unknown.
- Agents we have not run, such as OpenAI's Skydive, are untested.

Evidence report format and integrity: [schemas/README.md](../schemas/README.md).
