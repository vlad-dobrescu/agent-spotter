# CLI reference

```
spotter [--manifest] [--version] <subcommand>
```

| Command | What it does |
|---|---|
| `run` | Consent-gated live capture; prints aggregated evidence when it stops |
| `report <path>` | Verify and render a saved evidence report |
| `env` | One-shot environment scan |
| `doctor` | Check permissions |
| `replay <path>` | Summarise a recorded JSONL event file offline |
| `--manifest` | Print the exact list of collected fields, then exit |

## run

```
spotter run [--consent] [--duration <seconds>] [--report <path>] [--markdown <path>] [--raw <path>] [--json <path>]
```

- `--consent`: give consent non-interactively. Otherwise the tool shows what is collected and asks.
- `--duration`: stop after this many seconds. Without it, run until `Ctrl-C`.
- `--report`: write the versioned evidence report (JSON, [schema v1](../schemas/README.md)).
- `--markdown`: write the same report as Markdown.
- `--raw`: opt in to a raw event export (JSONL). Contains no key identities. Off by default.
- `--json`: debug only. An unstable internal summary format.

Needs Input Monitoring for the app running it. The CLI prints a `● CAPTURING` line while it observes input.

## report

```
spotter report <path> [--format markdown|json]
```

Recomputes the SHA-256 integrity hash of the report body and refuses a report whose hash does not match. A matching hash
means the file was not changed *after* it was written. It does not prove who wrote it; see
[for platforms](for-platforms.md).

## env

```
spotter env [--json <path>] [--rules <path>]
```

Reports, with a strength and the benign explanations for each:
known AI-agent and remote-control apps that are running, a virtual machine, virtual input devices, system extensions, and
other processes that hold an **active** event tap. Running is not use: an app being open does not mean it is driving input.
`--rules` loads your own rule file instead of the built-in list. Rules are data (JSON), so adding an app needs no code.

## doctor

Prints whether Input Monitoring (needed) and Accessibility (optional) are granted.

## replay

```
spotter replay <path.jsonl>
```

Summarises a recorded event file. Process names cannot be resolved offline, so you see PIDs only. An example file is in
`Tests/SpotterCoreTests/Fixtures/`.

## Exit status

`0` on success. Non-zero for a missing permission, an unreadable or tampered report, or an invalid argument.
