# Contributing

Issues and small PRs are welcome. The most useful contributions right now are bug reports, false-positive reports,
new app rules and agent captures.

## Build and test

```bash
swift build && swift test
swift format lint --strict --recursive Sources Tests Package.swift    # `swift format -i` fixes
```

`swift test` needs no special permissions. Anything that needs Input Monitoring (live capture, `Scripts/integration.sh`)
runs locally and not in CI.

## Ground rules

- **Privacy.** Never record or print which key was pressed (no key codes or characters). Every new collected field must be
  added to `CollectionManifest`; tests enforce this.
- **No verdicts.** Output carries evidence with a strength and benign causes. No `verdict` or `score` field.
- **`SpotterCore` stays free of OS calls.** macOS access lives in `SpotterCapture` and the apps.
- Use short Conventional Commits (`feat:`, `fix:`, `docs:`, `test:`, `chore:`), one logical change per commit.

## Adding an app rule

Rules are JSON data in `Sources/SpotterCore/Environment/DefaultRules.swift` (and loadable with `spotter env --rules`).
A rule needs the app's **bundle ID** and, ideally, its **code-signing team ID**, a strength, why it matters and benign
causes. Mark it `verified: true` only if you saw that app actually drive input. Use the "New app rule" issue form.

<a id="capturing-an-agent"></a>

## Capturing an agent

To contribute evidence from an agent we have not tested (for example OpenAI's Skydive or an open-source clone):

1. Run `spotter run --report agent.json` while the agent performs a short task on a harmless app (like a blank note).
2. Run `spotter report agent.json` to check it.
3. Open an "Agent capture" issue and attach **only the report JSON**. Do not attach `--raw` output, screenshots of your
   desktop or anything with personal content.

## Pull requests

Describe what changed and why, and confirm `swift test` and format lint pass. If detection behaviour changes, say what you
tested it against.
