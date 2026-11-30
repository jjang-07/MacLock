#!/bin/bash
# M18: a planned session closes apps that aren't on its allowlist and blocks its extra websites.
# Usage: Spikes/m18_plan_test.sh plan.json   (the plan should allow every app you have open)
APP=/Applications/MacLock.app; DIR="/Library/Application Support/MacLock"; PLAN="$1"
log() { echo "[$(date +%H:%M:%S)] $*"; }
active() { [ -e "$DIR/state.json" ]; }
active && { log "a session is running; not testing"; exit 1; }
old=$(pgrep -x MacLockDaemon); pkill -x MacLock; sleep 1
rm -rf "$APP" && cp -R build/cli/debug/MacLock.app /Applications/ || exit 1
for i in $(seq 1 30); do n=$(pgrep -x MacLockDaemon); [ -n "$n" ] && [ "$n" != "$old" ] && break; sleep 1; done
log "helper $old -> $(pgrep -x MacLockDaemon)"
open "$APP" --args -plan-file "$PLAN" -debug-end-after 45
for i in $(seq 1 20); do active && break; sleep 0.5; done
active && log "session started" || { log "FAIL no session"; exit 1; }
sleep 4
sudo -n true 2>/dev/null; python3 -c "import json;d=json.load(open('$DIR/state.json'))" 2>/dev/null && echo "(state readable)" || true
grep -q "netflix.com" /etc/hosts && log "PASS extra website netflix.com is blocked" || log "FAIL netflix.com not in hosts"
grep -q "youtube.com" /etc/hosts && log "PASS usual websites still blocked" || log "FAIL usual websites missing"
log "opening TextEdit (not on the allowlist)"
open -a TextEdit; sleep 3
pgrep -x TextEdit >/dev/null && log "FAIL TextEdit is still running" || log "PASS TextEdit was closed"
pgrep -xq Code || pgrep -f "Visual Studio Code.app" >/dev/null && log "PASS VS Code (allowed) still running" || log "FAIL VS Code closed"
pgrep -f "Spotify" >/dev/null && log "PASS Spotify (allowed) still running" || log "note: Spotify not running"
/usr/bin/log show --last 1m --predicate 'subsystem BEGINSWITH "com.maclock" AND (eventMessage CONTAINS "allowlist" OR eventMessage CONTAINS "Blocking")' --style compact | tail -4
while active; do sleep 1; done; sleep 2
grep -q ">>> MacLock" /etc/hosts && log "FAIL website block left behind" || log "PASS website block removed after the session"
log "ALL DONE"
