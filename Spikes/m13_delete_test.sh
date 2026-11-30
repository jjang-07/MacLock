#!/bin/bash
# M13: moving or deleting MacLock.app mid-session must not end enforcement early or leave the website block behind.
APP=/Applications/MacLock.app
MOVED_DIR="$HOME/MacLock-moved-test"; MOVED="$MOVED_DIR/MacLock.app"
DIR="/Library/Application Support/MacLock"
log() { echo "[$(date +%H:%M:%S)] $*"; }
active() { [ -e "$DIR/state.json" ]; }
blocked() { grep -q ">>> MacLock" /etc/hosts; }
apppath() { ps -axo comm | grep -m1 "MacLock.app/Contents/MacOS/MacLock$"; }

active && { log "a session is running; not testing"; exit 1; }
old=$(pgrep -x MacLockDaemon); pkill -x MacLock; sleep 1
rm -rf "$APP" && cp -R build/cli/debug/MacLock.app /Applications/ || { log "FAIL install"; exit 1; }
for i in $(seq 1 30); do n=$(pgrep -x MacLockDaemon); [ -n "$n" ] && [ "$n" != "$old" ] && break; sleep 1; done
daemon=$(pgrep -x MacLockDaemon); log "daemon $old -> $daemon"

open "$APP" --args -start-seconds 120
for i in $(seq 1 20); do active && break; sleep 0.5; done
active || { log "FAIL no session"; exit 1; }
sleep 3; blocked && log "session on, website block on"

log "TEST A: move the app elsewhere, then kill it"
mkdir -p "$MOVED_DIR" && mv "$APP" "$MOVED_DIR/" && pkill -x MacLock
sleep 4
[ "$(pgrep -x MacLockDaemon)" = "$daemon" ] && log "PASS daemon kept running" || log "FAIL daemon changed: $(pgrep -x MacLockDaemon)"
p=$(apppath); [[ "$p" == "$MOVED"* ]] && log "PASS relaunched from the moved copy" || log "FAIL app path: '$p'"

log "TEST B: delete it completely, then kill it"
rm -rf "$MOVED" && pkill -x MacLock
sleep 5
[ "$(pgrep -x MacLockDaemon)" = "$daemon" ] && log "PASS daemon still running" || log "FAIL daemon: '$(pgrep -x MacLockDaemon)'"
active && blocked && log "PASS session and website block still on" || log "FAIL session/block gone early"
pgrep -x MacLock >/dev/null && log "note: app running?" || log "app not running (expected, it's deleted)"

log "waiting for the session to end"
while active; do sleep 1; done; sleep 3
blocked && log "FAIL website block left behind" || log "PASS website block removed at the end"
pgrep -x MacLockDaemon >/dev/null && log "daemon $(pgrep -x MacLockDaemon) still alive" || log "daemon exited"
/usr/bin/log show --last 3m --info --predicate 'subsystem == "com.maclock.daemon"' --style compact | grep -E "gone|replaced|Relaunch|Stats" | tail -5

log "TEST C: reinstall"
cp -R build/cli/debug/MacLock.app /Applications/ && rmdir "$MOVED_DIR"
open "$APP"
# launchd lost the bundle (EX_CONFIG); the app re-registers the helper after ~15 s without an answer.
for i in $(seq 1 60); do n=$(pgrep -x MacLockDaemon); [ -n "$n" ] && [ "$n" != "$daemon" ] && break; sleep 1; done
n=$(pgrep -x MacLockDaemon)
[ -n "$n" ] && [ "$n" != "$daemon" ] && log "PASS helper back after ${i}s (pid $n)" || log "FAIL helper not back"
/usr/bin/log show --last 2m --info --predicate 'subsystem == "com.maclock.app" AND category == "DaemonClient"' --style compact | tail -3
log "ALL DONE"
