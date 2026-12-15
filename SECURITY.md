# Security policy

agent-spotter is an early preview. It handles sensitive context (it observes input events), so please report problems
privately.

## Reporting a vulnerability

Use GitHub's private reporting: **Security → Report a vulnerability** on this repository. Please do not open a public issue
for a security problem. Include what you saw, how to reproduce it, and the macOS version.

## What counts

- Anything that makes the tool record keystrokes, characters or other content it says it does not collect.
- Any way for a report or the app to leak data off the machine.
- Memory-safety or privilege problems in the capture code or the menu-bar app.

## What does not

Ways to make injected input look like hardware input (for example an input-rewriting tap) are **known limits**, documented
in the README and [VALIDATION.md](VALIDATION.md). New evasion techniques are welcome as regular issues, because the
detection rules and docs are public.

There is no bounty. We aim to acknowledge reports within a week.
