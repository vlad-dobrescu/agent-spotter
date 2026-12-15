# Contributing

Early days; issues and small PRs are welcome.

- Build and test: `swift build && swift test`.
- Format: `swift format lint --strict --recursive Sources Tests Package.swift` (use `swift format -i` to fix).
- **Privacy rule:** never record or print which key was pressed (no keycodes or characters). Any new collected field must be added to `CollectionManifest`; tests enforce this.
- Capture tests that need Input Monitoring run locally, not in CI.
- Use short Conventional Commit messages (`feat:`, `fix:`, `docs:`, `test:`, `chore:`).
