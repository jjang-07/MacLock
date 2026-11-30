#!/bin/bash
# M13: after the app was opened from another folder and then deleted, launchd can't start the helper
# from a fresh /Applications copy (EX_CONFIG). The app must notice and re-register it.
M="$HOME/MacLock-moved-test"; APP=/Applications/MacLock.app
log() { echo "[$(date +%H:%M:%S)] $*"; }
[ -e "/Library/Application Support/MacLock/state.json" ] && { log "session running; not testing"; exit 1; }
pkill -x MacLock; sleep 1; rm -rf "$APP"; cp -R build/cli/debug/MacLock.app /Applications/; open "$APP"
for i in $(seq 1 60); do pgrep -x MacLockDaemon >/dev/null && break; sleep 1; done
log "baseline helper: $(pgrep -x MacLockDaemon)"
pkill -x MacLock; sleep 1; mkdir -p "$M" && mv "$APP" "$M/" && open "$M/MacLock.app"; sleep 5
rm -rf "$M/MacLock.app"; pkill -x MacLock; sleep 3
cp -R build/cli/debug/MacLock.app /Applications/; rmdir "$M"; sleep 20
log "20s after reinstall: helper '$(pgrep -x MacLockDaemon)', $(launchctl print system/com.maclock.daemon 2>&1 | grep -m1 'last exit')"
open "$APP"; t0=$(date +%s)
for i in $(seq 1 60); do pgrep -x MacLockDaemon >/dev/null && break; sleep 1; done
pgrep -x MacLockDaemon >/dev/null && log "PASS helper back $(( $(date +%s) - t0 ))s after opening the app" || log "FAIL helper not back"
pgrep -x MacLock >/dev/null && log "app still running (no crash)" || log "FAIL app not running"
/usr/bin/log show --last 2m --info --predicate 'subsystem == "com.maclock.app" AND category == "DaemonClient"' --style compact | tail -3
