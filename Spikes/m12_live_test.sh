#!/bin/bash
# M12: two 1-minute sessions must each add one line to sessions.jsonl.
APP=/Applications/MacLock.app
DIR="/Library/Application Support/MacLock"
log() { echo "[$(date +%H:%M:%S)] $*"; }
active() { [ -e "$DIR/state.json" ]; }
lines() { [ -e "$DIR/sessions.jsonl" ] && wc -l < "$DIR/sessions.jsonl" | tr -d ' ' || echo 0; }

active && { log "a session is running; not testing"; exit 1; }
old=$(pgrep -x MacLockDaemon); pkill -x MacLock; sleep 1
rm -rf "$APP" && cp -R build/cli/debug/MacLock.app /Applications/ && codesign --verify --deep --strict "$APP" || { log "FAIL install"; exit 1; }
for i in $(seq 1 30); do n=$(pgrep -x MacLockDaemon); [ -n "$n" ] && [ "$n" != "$old" ] && break; sleep 1; done
log "daemon $old -> $(pgrep -x MacLockDaemon)"

before=$(lines)
for run in 1 2; do
  log "session $run: 60s"
  pkill -x MacLock; sleep 1.5; open "$APP" --args -start-seconds 60
  for i in $(seq 1 20); do active && break; sleep 0.5; done
  active || { log "FAIL session didn't start"; exit 1; }
  while active; do sleep 1; done
  sleep 2
  log "ended; log now has $(lines) lines"
done
after=$(lines)
[ $((after - before)) -eq 2 ] && log "PASS 2 sessions logged" || log "FAIL expected 2 new lines, got $((after - before))"
ls -l "$DIR/sessions.jsonl"
tail -2 "$DIR/sessions.jsonl"
/usr/bin/log show --last 4m --info --predicate 'subsystem == "com.maclock.daemon" AND category == "Stats"' --style compact | tail -3
log "ALL DONE"
