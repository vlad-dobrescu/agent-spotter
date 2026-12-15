"""Asserts classification expectations for Scripts/integration.sh. Usage: check_integration.py synth.log summary.json"""
import json, sys

synth = [json.loads(l) for l in open(sys.argv[1]) if '"synth"' in l]
summary = json.load(open(sys.argv[2]))
by_pid = {s["pid"]: s for s in summary["sources"]}
failures = []

def check(cond, msg):
    print(("PASS " if cond else "FAIL ") + msg)
    if not cond:
        failures.append(msg)

for s in synth:
    label, pid = s["synth"], s["pid"]
    if label.startswith("osascript"):
        relay = [x for x in summary["sources"] if (x.get("app") or {}).get("bundleId") == "com.apple.systemevents"]
        check(bool(relay), f"{label}: attributed to System Events")
        check(all(x["app"]["isIntermediary"] for x in relay), f"{label}: flagged as relay tool")
        check(pid not in by_pid, f"{label}: osascript itself is not the source")
        continue
    if label.startswith("secure"):
        # Keyboard events are expected to be hidden; the point is that the blind spot is reported.
        gaps = [g for g in summary["gaps"] if g["reason"] == "secure-input"]
        check(bool(gaps) and all(g["scope"] == "keyboard" for g in gaps), f"{label}: reported as a keyboard gap")
        seen = by_pid.get(pid, {}).get("typeCounts", {}).get("key-down", 0)
        print(f"INFO {label}: synthetic key-down events visible during secure input: {seen}")
        continue
    src = by_pid.get(pid)
    check(src is not None, f"{label}: source found")
    if src is None:
        continue
    check(src["classification"] == "synthetic-attributed", f"{label}: synthetic-attributed")
    path = (src.get("app") or {}).get("executablePath", "")
    check(path.endswith("spotter-synth"), f"{label}: attributed to spotter-synth")
    if label.startswith("postToPid"):
        check(len(src["targets"]) >= 1, f"{label}: target recorded")

check(4242 not in by_pid, "spoofed pid 4242 never appears as a source")
check(summary["unknownEvents"] == 0, "no events fell inside capture gaps")
print(f"hardware-consistent events seen (your real input): {summary['hardwareConsistentEvents']}")
sys.exit(1 if failures else 0)
