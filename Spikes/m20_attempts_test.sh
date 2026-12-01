#!/bin/bash
# M20: blocked attempts during a session are logged (blocked apps, clock clicks).
APP=/Applications/MacLock.app; DIR="/Library/Application Support/MacLock"; CLICK="$1"
LOG="$HOME/Library/Application Support/MacLock/attempts.jsonl"
log() { echo "[$(date +%H:%M:%S)] $*"; }
active() { [ -e "$DIR/state.json" ]; }
count() { [ -e "$LOG" ] && wc -l < "$LOG" | tr -d ' ' || echo 0; }
active && { log "a session is running; not testing"; exit 1; }
pkill -x MacLock; sleep 1; rm -rf "$APP" && cp -R build/cli/debug/MacLock.app /Applications/ || exit 1
sleep 4
before=$(count)
open "$APP" --args -start-seconds 60
for i in $(seq 1 20); do active && break; sleep 0.5; done; sleep 3
log "opening Chess twice and Calculator (all on the blocklist)"
open -a Chess; sleep 3; open -a Chess; sleep 3; open -a Calculator; sleep 3
log "clicking the blocked clock"
"$CLICK"; sleep 2; "$CLICK"; sleep 0.3; "$CLICK"   # the last two are a double click: one attempt
sleep 2
after=$(count); log "attempts logged: $((after - before))"
tail -n $((after - before)) "$LOG"
while active; do sleep 1; done
log "ALL DONE"
