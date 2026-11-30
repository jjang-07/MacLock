#!/bin/bash
# M17: a manual session can be undone in its first 10 s (and isn't counted); after that the helper refuses.
APP=/Applications/MacLock.app; DIR="/Library/Application Support/MacLock"
log() { echo "[$(date +%H:%M:%S)] $*"; }
active() { [ -e "$DIR/state.json" ]; }
lines() { [ -e "$DIR/sessions.jsonl" ] && wc -l < "$DIR/sessions.jsonl" | tr -d ' ' || echo 0; }
debuglog() { /usr/bin/log show --last 40s --predicate 'subsystem BEGINSWITH "com.maclock" AND (category == "Debug" OR eventMessage CONTAINS "undone")' --style compact | grep -E "Undo|undone" | tail -2; }
active && { log "a session is running; not testing"; exit 1; }
old=$(pgrep -x MacLockDaemon); pkill -x MacLock; sleep 1
rm -rf "$APP" && cp -R build/cli/debug/MacLock.app /Applications/ || exit 1
for i in $(seq 1 30); do n=$(pgrep -x MacLockDaemon); [ -n "$n" ] && [ "$n" != "$old" ] && break; sleep 1; done
log "helper $old -> $(pgrep -x MacLockDaemon)"
before=$(lines)

log "TEST 1: undo 3 s after starting"
open "$APP" --args -start-seconds 120 -undo-after 3; sleep 8
active && log "FAIL session still running" || log "PASS session undone"
debuglog
[ "$(lines)" = "$before" ] && log "PASS undone session not counted in stats" || log "FAIL stats changed"

log "TEST 2: undo 15 s after starting (helper must refuse)"
pkill -x MacLock; sleep 1.5
open "$APP" --args -start-seconds 60 -undo-after 15; sleep 20
active && log "PASS session still running after a late undo" || log "FAIL late undo ended the session"
debuglog
while active; do sleep 1; done; sleep 2
[ "$(lines)" = "$((before + 1))" ] && log "PASS the 60 s session was counted" || log "FAIL stats lines: $(lines)"
log "ALL DONE"
