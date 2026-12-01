#!/bin/bash
# Apps get to finish quitting (e.g. answer "Save changes?") before the session starts.
# Uses a stand-in app (SlowQuit) that delays quitting by 8 s. Usage: m19_save_test.sh plan.json SlowQuit.app
APP=/Applications/MacLock.app; DIR="/Library/Application Support/MacLock"; PLAN="$1"; SLOW="$2"
log() { echo "[$(date +%H:%M:%S)] $*"; }
active() { [ -e "$DIR/state.json" ]; }
active && { log "a session is running; not testing"; exit 1; }
pkill -x MacLock; sleep 1; rm -rf "$APP" && cp -R build/cli/debug/MacLock.app /Applications/ || exit 1
open "$SLOW"; sleep 2; pgrep -x SlowQuit >/dev/null && log "SlowQuit open"
sleep 3
open "$APP" --args -close-then-plan-file "$PLAN" -debug-end-after 40
t0=$(date +%s)
sleep 6
if pgrep -x SlowQuit >/dev/null && ! active; then log "PASS SlowQuit is still quitting and the session is waiting"; else log "FAIL SlowQuit: $(pgrep -x SlowQuit >/dev/null && echo running || echo gone), session: $(active && echo started || echo waiting)"; fi
for i in $(seq 1 40); do active && break; sleep 0.5; done
active && log "PASS session started $(( $(date +%s) - t0 ))s after asking (SlowQuit took ~8 s to quit)" || log "FAIL session didn't start"
pgrep -x SlowQuit >/dev/null && log "FAIL SlowQuit still running" || log "PASS SlowQuit closed normally (not force-quit)"
while active; do sleep 1; done
log "ALL DONE"
