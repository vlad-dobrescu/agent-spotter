# For platforms (assessments, proctoring, time tracking)

agent-spotter is a local client that writes an evidence report. This page covers how to use that report responsibly.
The open-source tool does not include a server, a dashboard or a score.

## Recommended flow

1. **Tell the person beforehand** what runs, what is collected (`spotter --manifest`), and why.
2. **Get consent** for each session. The tool asks again at the start and shows a visible indicator.
3. **Collect the JSON report** (`spotter run --report`, or the menu-bar app's Save). Reports contain counts and findings,
   not keystrokes.
4. **Verify it**: `spotter report <file>` recomputes the integrity hash and rejects a changed file.
5. **Treat it as evidence for a human reviewer.** Every signal carries a strength and a list of innocent explanations.

## Reading a report

- `events` splits into `hardware_consistent`, `other_processes` and `unknown`. Non-zero `other_processes` means another
  process posted input. That includes accessibility tools, input methods, macros, remote desktop and Universal Control as
  well as AI agents.
- `signals` is the list of findings with an `id`, `strength` (weak, moderate, strong), a plain explanation and benign
  causes. Strength is never a probability.
- `capture_gaps` lists periods where observation was impaired (secure input, tap disabled, permission revoked). **Absence of
  events in a gap is not evidence of human input.**
- `limitations` lists what the report cannot know.
- There is **no verdict, score or risk field**, and none will be added to the open-source output.

The schema and a worked example: [schemas/README.md](../schemas/README.md) and
[examples/claude-computer-use](../examples/claude-computer-use/report.md).

## What the hash does and does not do

The integrity hash is a SHA-256 over the canonical report body. It catches accidental damage and casual edits. **It is not
tamper-proof.** Anyone who can run the client can edit the source, craft a report and compute a matching hash. If you
need to trust a report from an untrusted user's computer, you need something this open-source tool does not provide:
a signed, attested client and a server that checks it.

## Limits to design around

- The Accessibility API produces no input events, so an agent using only it is invisible to this tool.
- A user can run a modified client, or never start this one.
- A clean report is not proof that a person acted alone. See the table in the [README](../README.md#what-it-cannot-see).

## Fairness

Do not use a report as the only basis for an adverse decision. Give the person a way to see the finding and respond.
See [RESPONSIBLE_USE.md](../RESPONSIBLE_USE.md).
