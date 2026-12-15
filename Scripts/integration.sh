#!/bin/zsh
# Local integration test (needs Input Monitoring + Accessibility for your terminal; NOT run in CI).
# Captures a session with `spotter run` while `spotter-synth` posts input via several mechanisms,
# then asserts how each mechanism was classified. Moves the mouse 3px and presses F13 only.
set -e
cd "$(dirname "$0")/.."
swift build >/dev/null
B=.build/debug
OUT=.build/integration
rm -rf $OUT && mkdir -p $OUT
: > $OUT/synth.log

$B/spotter run --consent --duration 70 --json $OUT/summary.json --report $OUT/report.json --markdown $OUT/report.md --raw $OUT/raw.jsonl > $OUT/spotter.out 2>&1 &
SP=$!
sleep 2

s() { $B/spotter-synth "$@" >> $OUT/synth.log; sleep 0.4 }
for loc in hid session annotated; do
  for src in hid session private none; do
    s post --loc $loc --src $src --label "post loc=$loc src=$src"
  done
done
s post --loc hid --src private --spoof pid=4242,state=7,ud=99 --label "spoof pid=4242"
s post --loc hid --src private --spoof pid=0,state=0 --label "spoof pid=0"
# Target Finder: events posted to the capturing process itself are not visible to its own tap.
FINDER=$(pgrep -x Finder | head -1)
s pid --target $FINDER --label "postToPid"
s osascript --label "osascript"
s secure --label "secure-input"

# Active-tap rewriter: `run` is blind to it (events look like hardware), `env` must report the tap.
$B/spotter-synth rewrite --seconds 8 --burst --label "rewrite" >> $OUT/synth.log &
RW=$!
sleep 3
$B/spotter env --json $OUT/env.json > $OUT/env.out
wait $RW

wait $SP || true
$B/spotter report $OUT/report.json > /dev/null && echo "PASS evidence report verifies and renders"
python3 Scripts/check_integration.py $OUT/synth.log $OUT/summary.json $OUT/env.json
