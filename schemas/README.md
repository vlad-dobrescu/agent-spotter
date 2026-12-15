# Evidence report format (schema v1)

`spotter run --report out.json` writes a JSON evidence report that validates against
[`report-v1.json`](report-v1.json). `--markdown out.md` renders the same data for people, and
`spotter report out.json` verifies the integrity hash and prints Markdown.

**Evidence, not a verdict.** There is no verdict, score or accusation field, and the schema rejects extra
properties everywhere. Every signal carries `known_benign_causes`.

## Top level
| Field | Meaning |
|---|---|
| `schema_version`, `tool_version`, `ruleset_version` | Versions that produced the report |
| `session` | Start, end, consent time, OS, CPU architecture, hardware family (not the exact model), event counts |
| `signals[]` | The evidence (below) |
| `capture_gaps[]` | Periods when capture was impaired (tap disabled, Secure Event Input, buffer overflow). Absence of events in a gap is not evidence of human input |
| `limitations[]` | What this report cannot see |
| `collection_manifest` | Exactly which fields were collected and what is never collected |
| `integrity` | SHA-256 over the canonical body (`signature` is reserved for a hosted service; the open-source client never signs) |

## Signals
`id`, `category` (`source-attribution`, `environment`, `behavioral`, `ax-hint`), `observation`,
`evidence` (counts and facts), `strength` (`weak`, `moderate`, `strong`: how directly the observation
implies non-human input), `explanation`, `known_benign_causes`, and optionally `attributed_app`.

- `source.synthetic-attributed`: another process posted the input events (non-zero source process ID),
  and which app it was. Writing the field cannot fake it, but an active event tap can hide it.
- `env.*`: known agent or remote-control apps running, VM, virtual input devices, event taps.
- `behavior.*`: timing and cursor-path flags, shown only when a threshold was crossed.

## Integrity hash
Canonical body = the report without `integrity`, serialized as compact JSON with keys sorted
alphabetically and `/` not escaped. The hash catches accidental corruption and edits. It is **not**
tamper-proof: this client is open source and runs on the user's machine.

## Privacy
No keycodes or characters, no screen, clipboard or network data. Home-directory names in paths are
replaced with `~`. Run `spotter --manifest` for the exact list.
