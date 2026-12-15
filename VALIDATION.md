# Validation status (v0.1 preview)

What has been tested, how, and what has **not**. Nothing here is a false-positive rate or an accuracy figure; there is not
enough data for one.

Tested on: one MacBook Pro (Apple M1), macOS 27.2, built-in keyboard and trackpad, one person.

## Source attribution

| Test | Result |
|---|---|
| Events posted at every level (HID, session, annotated) with every event-source type | All attributed to the posting process (`Scripts/integration.sh`) |
| Events sent to one process (`PostToPid`) | Attributed; visible only at the annotated-session tap, which is why that tap is used |
| Spoofing the source-PID field | Ignored: the real poster is still reported |
| Spoofing the source-state and user-data fields | Writable, so they are never used for classification |
| AppleScript keystrokes | Attributed to *System Events* and flagged as a relay tool |
| A real computer-use agent (Claude) typing into TextEdit | Attributed to `Claude.app` with its bundle ID, team ID and the target app, in two runs |
| Accessibility-API actions (press a button, set a field) | **No events at all.** A known blind spot |
| Process that exits before it can be identified | Reported as `synthetic-unattributed` with the reason |

## Evasion we know about

| Technique | Result |
|---|---|
| An active event tap that rewrites the source ID to 0 | Fools the source check (14 of 16 test events looked like hardware). `spotter env` reports the tap, and timing flags can still fire |
| Holding Secure Event Input | Hides the poster's own keystrokes from the tap. Reported as a keyboard gap |
| A virtual input driver | Detection logic is unit-tested; **never tested against a real driver or VM** |

## Timing flags

Thresholds were set from one real agent run (about 10 to 18 ms between keys, 8 to 15 ms key holds) and tested against
generated human-like and scripted input. Flags are never stronger than "moderate".

## False positives (the weak spot)

| Run | Result |
|---|---|
| About 6 minutes of normal use, 12,323 events | No events from other processes |
| 3 minutes of normal use, 7,058 events, timing flags enabled | No events from other processes, no timing flags |

That is one person on one Mac for about 9 minutes. **Not tested:** external keyboards and mice, KVM switches, Universal
Control, Sidecar, remote desktop, Voice Control, remappers, assistive tech, other people, long sessions, other Macs or
macOS versions. Treat the false-positive behaviour as unknown.

## Performance (release build, M1)

| Case | CPU of one core | Memory |
|---|---|---|
| Capturing, no input | about 0% | 13 MB |
| About 200 events per second (heavy human input) | about 1.5% | 13 MB |
| About 780 events per second (synthetic flood) | about 4.5%, of which about 4% is the cost of any event tap | 13 MB |

## Agent coverage

Tested: Claude computer use. **Not tested:** OpenAI's Skydive, ChatGPT's agent mode and the open-source clones (we could
not run them). Known agent apps in the built-in rule list other than Claude are **unverified**.

## How to reproduce

```bash
swift test                      # unit tests, schema and golden-file tests
Scripts/integration.sh          # needs Input Monitoring and Accessibility for your terminal; not run in CI
```
