# Changelog

## 0.1.0 preview (unreleased)

First public preview.

- Listen-only event tap at the annotated-session point; source process attribution with app, bundle ID, team ID and parent.
- Environment scan: known agent and remote-control apps, virtual machine, virtual input devices, active event taps.
- Timing flags for superhuman typing, instant key release, cursor jumps and perfectly straight strokes.
- Versioned evidence report (JSON schema v1, Markdown, integrity hash). No verdict or score field.
- CLI (`run`, `report`, `env`, `replay`, `doctor`, `--manifest`) and a menu-bar app with consent, REC indicator and
  permission onboarding.
- Known limits: see the README and VALIDATION.md. Tested on macOS 27.2, Apple Silicon, one person.
