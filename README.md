<div align="center">

<img src="assets/logo.svg" alt="agent-spotter logo: an eye with a crosshair pupil" width="140">

# agent-spotter

**Find out when an AI agent, not a human, is controlling the mouse and keyboard.**

An open-source macOS tool that sees which process generated each input event,<br />
names the app, and hands you the evidence. Not a verdict.

[![CI](https://github.com/vlad-dobrescu/agent-spotter/actions/workflows/ci.yml/badge.svg)](https://github.com/vlad-dobrescu/agent-spotter/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue?style=flat-square)](LICENSE)
![Platform](https://img.shields.io/badge/macOS-14%2B%20(tested%20on%2027.2)-lightgrey?style=flat-square)
![Status](https://img.shields.io/badge/status-v0.1%20preview-orange?style=flat-square)

<a href="#try-it"><img alt="Try it" src="https://img.shields.io/badge/Try%20it-4493F8?style=for-the-badge" height="36"></a>
<a href="examples/claude-computer-use/report.md"><img alt="Sample report" src="https://img.shields.io/badge/Sample%20report-2ea44f?style=for-the-badge" height="36"></a>
<a href="docs/how-it-works.md"><img alt="How it works" src="https://img.shields.io/badge/How%20it%20works-6e7681?style=for-the-badge" height="36"></a>

<br />

<img src="assets/hero.svg" alt="Terminal output of spotter run: 189 events, none from hardware, all from the Claude app (bundle com.anthropic.claudefordesktop, team Q6L2SF6YDW), typed into TextEdit, followed by three behavioral flags for superhuman typing speed." width="900" />

<sub>A real run: an AI agent (Claude's computer use) types into TextEdit. agent-spotter names the app that did it.</sub>

</div>

## Why

AI agents can now operate a Mac like a person: they move the mouse, click and type. Online assessments, exams and
remote-work checks mostly watch the browser, and browsers cannot see input that another program injects at the
operating-system level. agent-spotter looks one layer down, on the user's own machine, and reports which process
posted the input.

It reports **evidence, not verdicts**. Every finding says how strong it is and lists innocent explanations, because a
false accusation hurts a real person. Read [RESPONSIBLE_USE.md](RESPONSIBLE_USE.md) before relying on it.

## What it does

- **Names the source of input.** Hardware input has source process ID 0. Anything another process posts carries that
  process's ID, which agent-spotter resolves to the app, its bundle ID and its code-signing team. Writing that field
  from a script does not change it.
- **Looks around the machine.** It reports known agent and remote-control apps, a virtual machine, virtual input
  devices, and other processes holding an *active* event tap (the one thing that can rewrite the source).
- **Adds timing evidence.** Sustained superhuman typing or instant key release is flagged as supporting evidence.
- **Writes a report** you can read, verify and pass on: [JSON schema](schemas/README.md), Markdown, integrity hash.
- **Asks first, collects little.** Consent every session, a visible REC indicator, no keystrokes recorded, nothing saved
  unless you choose to. See [privacy](docs/privacy.md).

<a id="try-it"></a>

## Try it

Tested on Apple Silicon only; needs a Swift 6 toolchain (Xcode or just the Command Line Tools). Targets macOS 14+; CI builds on
macOS 15 and all hands-on testing was on macOS 27.2.

```bash
git clone https://github.com/vlad-dobrescu/agent-spotter && cd agent-spotter
swift build
```

**1. Without Input Monitoring.** These do not read live input; `env` only lists device properties and never opens a
device. Replay a recorded
agent session, print what is collected, and scan the environment:

```bash
.build/debug/spotter replay Tests/SpotterCoreTests/Fixtures/claude-computer-use-posttopid.jsonl
.build/debug/spotter --manifest
.build/debug/spotter env
```

**2. Watch live.** Grant **Input Monitoring** to your terminal app (System Settings → Privacy & Security), then:

```bash
.build/debug/spotter run --report report.json --markdown report.md   # Ctrl-C to stop
.build/debug/spotter report report.json                              # verify and render
```

**3. Menu-bar app** with consent dialog, REC indicator and save-on-demand reports:

```bash
Scripts/make-app.sh --install && open -n ~/Applications/agent-spotter.app
```

On macOS 27 the app may not appear in the Input Monitoring list by itself: click **+** and pick
`~/Applications/agent-spotter.app`. More in the [getting-started guide](docs/getting-started.md).

## What it catches

Each card is real output from a run on the author's Mac, trimmed, with a few comments added.

### An AI agent drives an app
The headline example above: input from Claude's computer-use helper is attributed to `Claude.app`, with the
bundle ID, team ID and target app. Full [sample report](examples/claude-computer-use/report.md).

### AppleScript and other relays
<img src="assets/relay.svg" alt="spotter output: two key events attributed to System Events, with a note that it is a relay tool and the original caller is not visible." width="760" />

Keystrokes sent through `osascript` arrive from *System Events*, so that is what is named, flagged as a relay.

### An input-rewriting tap
<img src="assets/tap.svg" alt="spotter env reports a process with an active event tap; spotter run then flags superhuman typing on the source-PID-0 stream." width="900" />

A process with an *active* event tap can rewrite the source ID to 0 so injected input looks like hardware. That does
fool the source check, so `env` reports the tap and the timing flags still fire.

## How it works

1. **Listen.** One listen-only event tap observes mouse and keyboard events. Only timing, type, source process, target
   process, position and modifier flags are read. Never which key.
2. **Attribute.** Each non-zero source process ID is resolved straight away (short-lived tools exit fast) to the app, its
   bundle ID, signing team and parent.
3. **Look around.** An environment scan runs before and after the session.
4. **Report.** Findings become a versioned [evidence report](schemas/README.md) with strength, explanation and benign
   causes per signal. There is no score and no verdict field.

Details and measured coverage: [how it works](docs/how-it-works.md).

## What it cannot see

Say it up front, because gaps matter more than features:

| Blind spot | What you get instead |
|---|---|
| Actions through the macOS **Accessibility API** (press a button, set a text field) create no input events | Nothing. Known agent apps running are listed, but a running app is not use |
| An **active event tap** that rewrites the source ID | `env` reports the tap; timing flags may still fire |
| **Virtual input drivers** (Karabiner-style) | Detected only if installed. Not tested against a real driver yet |
| **Secure Event Input** (an app holds it) hides keyboard events from everyone | Reported as a keyboard gap; a gap is never "clean" |
| Another machine typing through a **USB device emulator** | Out of scope: not detectable in software |
| A **host driving a VM** you are inside | VM presence is reported; the host's input is not visible |
| Agents nobody has tested | OpenAI's Skydive, for one, is **untested** here |
| A user who edits or replaces this open-source client | It is a local tool: for tamper resistance you need a hosted, attested setup |

## Privacy

It never records which keys are pressed. Run `spotter --manifest` for the exact fields. Aggregated by default, raw
export is opt-in, no network code at all, home-folder names are removed from report paths. Full detail:
[docs/privacy.md](docs/privacy.md).

## Evidence, not verdicts

A report says *which process produced this input and what else looked unusual*. Accessibility tools, input methods,
remote desktop, Universal Control and macros legitimately do the same. Treat a finding as a reason to look, never as
proof of cheating. See [RESPONSIBLE_USE.md](RESPONSIBLE_USE.md) and
[docs/for-platforms.md](docs/for-platforms.md).

## How well does it work?

Honest status of this **v0.1 preview**: [VALIDATION.md](VALIDATION.md). In short, source attribution matched every
posting mechanism we tried, plus a real computer-use agent, with one exception: an input-rewriting tap fools it
(see above, and `env` reports that tap). Real-person false-positive testing
is **small**: two runs on one Mac (about 9 minutes, 19,000 events), with no events from other processes and no
behavioral flags where that check existed. There is no false-positive rate yet.

## FAQ

<details><summary><b>Is this a keylogger?</b></summary>
No. It never reads which key was pressed. It sees that a key event happened, when, and which process posted it. The
exact field list is in <code>spotter --manifest</code> and is enforced by a test.
</details>

<details><summary><b>Does it upload anything?</b></summary>
No. There is no networking code. Reports stay on your machine until you choose to share one.
</details>

<details><summary><b>Does it detect ChatGPT's Skydive?</b></summary>
Unknown. We could not run it. We tested Claude's computer use and synthetic tools. If you can run Skydive,
<a href="CONTRIBUTING.md#capturing-an-agent">capture a report</a> and open an issue.
</details>

<details><summary><b>Can someone get around it?</b></summary>
Yes. See <i>What it cannot see</i>. It is a client on the user's own computer, so it raises the cost for commodity
agents rather than stopping a determined person.
</details>

<details><summary><b>Why doesn't it block the agent?</b></summary>
By design: it observes and reports. Wrongly blocking real input is worse than reporting it.
</details>

<details><summary><b>Windows or Intel Macs?</b></summary>
Not yet. Windows exposes an "injected" flag on input events, so a port is plausible. Intel and macOS versions other
than 27.2 are untested.
</details>

## Documentation

- [Getting started](docs/getting-started.md): requirements, permissions, the macOS 27 quirks.
- [CLI reference](docs/cli.md)
- [How it works](docs/how-it-works.md): signals, measured coverage, threat model.
- [Privacy](docs/privacy.md) · [For platforms](docs/for-platforms.md) · [Report format](schemas/README.md)
- [VALIDATION.md](VALIDATION.md) · [RESPONSIBLE_USE.md](RESPONSIBLE_USE.md) · [SECURITY.md](SECURITY.md) · [CHANGELOG.md](CHANGELOG.md)

## Contributing

Bug reports, new app rules and agent captures are the most useful. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[Apache-2.0](LICENSE). Use it only on computers you own or have consent to examine.
