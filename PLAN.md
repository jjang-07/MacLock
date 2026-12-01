# MacLock — Implementation Plan

A macOS focus app that hard-locks distractions for a set time. You can't end a session early: quitting, force-quitting or rebooting won't stop it.

## Requirements (agreed)

| Area | Decision |
|---|---|
| Strictness | Hard lock with no escape hatch in Release builds |
| Notification Center | Block clicks on the menu bar clock, turn off the right-edge swipe, and close the panel if it opens anyway |
| Apps | User-chosen apps (Messages, Discord, …) are terminated whenever they launch |
| Websites | Blocked system-wide through `/etc/hosts`, managed by a privileged helper |
| Notifications | Do Not Disturb stays on for the whole session |
| UI | Menu bar icon (countdown, quick start) plus a Settings window (lists, schedules, stats) |
| Extras | Schedules, focus stats, "23 min left, stay focused" note when the blocked clock is clicked |
| Target | macOS 26, Xcode 27, Swift 6, SwiftUI. Personal use first, Developer ID distribution later. No App Store, because the sandbox can't allow this. |

## Architecture

```
┌──────────────────────── MacLock.app (user session, not sandboxed) ────────────────────────┐
│  MenuBarExtra (countdown, start)     Settings window (blocklists, schedules, stats)        │
│  Enforcers (run while a session is active):                                                │
│    ClockBlocker      – invisible panel over the clock on every display; click → toast      │
│    NCWatchdog        – detects an open Notification Center panel and closes it             │
│    AppBlocker        – NSWorkspace launch observer → terminate / forceTerminate            │
│    FocusController   – turns DND on/off via the Shortcuts CLI                              │
│  Relaunched by a LaunchAgent (KeepAlive) when quit or killed                               │
└──────────────────────────────────────────┬─────────────────────────────────────────────────┘
                                           │ NSXPCConnection (code-signing-checked)
┌──────────────────────────────────────────▼─────────────────────────────────────────────────┐
│  MacLockDaemon (root, LaunchDaemon registered via SMAppService.daemon)                     │
│    Session authority  – source of truth for start/end; persisted root-only                 │
│    HostsBlocker       – writes/removes a marked block in /etc/hosts, flushes DNS, watches  │
│    Scheduler          – starts sessions from schedules                                     │
│    StatsLog           – records completed sessions                                         │
│    Tamper checks      – rewrites hosts if edited; ignores system clock jumps               │
└────────────────────────────────────────────────────────────────────────────────────────────┘
```

**Key principle:** only the daemon decides whether a session is active. The app asks the daemon and enforces what it's told, so killing the app ends nothing. When the app relaunches, it asks again and resumes enforcing.

### Targets / folders
```
MacLock.xcodeproj
MacLock/            SwiftUI app (menu bar + settings + enforcers)
MacLockDaemon/      command-line tool, embedded at Contents/MacOS/MacLockDaemon
Shared/             XPC protocol, models (Session, Schedule, Blocklist), constants
Resources/          com.maclock.daemon.plist  → Contents/Library/LaunchDaemons/
                    com.maclock.agent.plist   → Contents/Library/LaunchAgents/
Spikes/             throwaway feasibility experiments (Milestone 0)
```

### Development safety (important)
A hard lock with no escape is risky while the code is still buggy, because a bug could lock you out.
- In `DEBUG` builds only, add an **escape hatch** (a menu item plus `MacLockDaemon --dev-reset`) guarded by `#if DEBUG`. Release builds don't include it.
- Use 1–2 minute sessions while testing.
- Keep a written recovery recipe (in `RECOVERY.md`, Milestone 7): `sudo launchctl bootout system/com.maclock.daemon`, remove the hosts block, delete the state file.

---

## Milestones

Each milestone produces something that builds, runs and can be tested on its own. Finish its **"Done when"** checks before moving on.

### M0 — Feasibility spikes ✅ DONE — see `Spikes/RESULTS.md`
The Notification Center pieces rely on undocumented macOS behavior, so check each one before building on it. Write small throwaway scripts or apps in `Spikes/`.
1. **Clock overlay:** a borderless `NSPanel` placed above the menu bar level (try `CGWindowLevelForKey(.mainMenuWindow) + 1` and `.statusBar + 1`), with `canJoinAllSpaces`, `stationary` and `fullScreenAuxiliary`, over the clock's rectangle. Does it swallow clicks? Does it hold up in full-screen apps?
2. **Finding the clock:** use the Accessibility API on the `com.apple.controlcenter` process's menu bar items and find the clock item's frame. Fallback: a fixed-width region at the right edge of the menu bar.
3. **Detecting and closing NC:** can we detect the open panel (`CGWindowListCopyWindowInfo` filtered to the `NotificationCenter` owner, or an AX observer)? Can we close it (send Escape, or `killall NotificationCenter`, which respawns)?
4. **Right-edge swipe:** do `defaults write com.apple.AppleMultitouchTrackpad TrackpadTwoFingerFromRightEdgeSwipeGesture -int 0` (and the `com.apple.driver.AppleBluetoothMultitouch.trackpad` domain) take effect without logging out? If not, the watchdog from spike 3 covers the gap.
5. **DND:** create the Shortcuts "MacLock Focus On" / "MacLock Focus Off" (using the *Set Focus* action) and check that `shortcuts run "MacLock Focus On"` works from code.

**Done when:** each spike has a written yes/no result plus the exact values that worked. Update this plan if anything fails.

### M1 — Project skeleton ✅ DONE
- Create the Xcode project: macOS App target in SwiftUI, deployment target macOS 26, **App Sandbox off**, Hardened Runtime on, signed with your Apple ID's development team.
- `LSUIElement = YES` (no Dock icon). Add a `MenuBarExtra` with a lock icon, a `Settings` scene and a Quit item.
- Add the `Shared/` group and the `MacLockDaemon` target (an empty `main.swift` for now).

**Done when:** the lock icon shows in the menu bar, Settings opens, and both targets build.

Notes from M1:
- Settings is a regular `Window(id: "settings")` opened with `openWindow` + `NSApp.activate()`. `SettingsLink` did nothing in this menu-bar-only app.
- The user runs **Ice** (menu bar manager), which hides new menu bar icons. Onboarding (M13) should tell users to make MacLock always visible.
- Signed "to run locally" (ad-hoc). M7 needs a real Apple Development certificate (add your Apple ID in Xcode → Settings → Accounts).

### M2 — Session model and timer (app-only, soft for now) ✅ DONE
- `Shared/Session.swift`: `Session { id, start, end, source(manual|schedule) }`.
- `SessionStore` (`@Observable`, MainActor): start(duration), remaining time, a `isActive` flag.
- Menu bar popover: presets (25 / 50 / 90 min), a custom duration picker and a Start button. While a session runs, the menu bar shows `🔒 23:41` and a progress view, and there's no Stop button (except the DEBUG escape).

**Done when:** a 1-minute session counts down in the menu bar and ends by itself.

### M3 — Clock blocker + feedback toast ✅ DONE
- `ClockBlocker`: port `Spikes/overlay_spike.swift`. One invisible panel per display, fitted to the clock through `CGWindowList` (no Accessibility needed). Cache the last rect per display, **never remove panels during a session**, re-layout every 0.5s and on space/app/screen changes.
- When the overlay is clicked, show a small toast just below it: "23 min left — stay focused." It fades after about 2 seconds.

**Done when:** clicking the clock during a session shows the toast instead of Notification Center, on every display and in full-screen apps; after the session the clock works again.

### M4 — Notification Center watchdog + shortcut blocker ✅ DONE
- `NCWatchdog`: poll every 0.1s for a `"Notification Center"` window at layer 21. When one appears, post Escape **and** `killall NotificationCenter` at the same time. This is the backup for keyboard shortcuts and hot corners; the overlay is the main defense.
- Swipe gesture: no changes needed (it doesn't open NC on this machine; the watchdog covers it anyway).

**Done when:** you can't keep Notification Center open for more than a split second during a session by any method.

Notes from M4 (what was actually built):
- `ShortcutBlocker`: a `CGEventTap` swallows Globe/fn + N (keycode 45 + `.maskSecondaryFn`) so the panel never opens. Verified: 18/18 presses swallowed.
- `NotificationCenterWatchdog`: with Accessibility, an `AXObserver` on Notification Center fires `AXWindowCreated` slightly *before* the panel is on screen, so each event starts a 1.5s burst of 30ms checks; plus a 2s safety poll that re-attaches after Notification Center restarts. Without Accessibility, it falls back to polling 10×/s (≈1.5% CPU — too much to keep as the default).
- Closing = `SIGKILL` to `com.apple.notificationcenterui` (launchd restarts it; no permission needed). Posting Escape was dropped.
- Both the shortcut blocker and the event-based watchdog need **Accessibility**. Until the app has a stable signing certificate, every rebuild invalidates the grant (`tccutil reset Accessibility com.maclock.app`, then re-grant).
- Bug fixed: the focus toast replaced its `NSHostingView` on every show, which could crash AppKit's constraint pass. Now one hosting view with `sizingOptions = []`.

### M5 — App blocker ✅ DONE
- `AppBlocker`: subscribe to `NSWorkspace.didLaunchApplicationNotification`. If the bundle ID is on the blocklist, call `terminate()`, then `forceTerminate()` after 2 seconds. At session start, sweep the apps already running.
- For now, keep the blocklist in `UserDefaults` (it moves to the daemon in M10). Default list: Messages (`com.apple.MobileSMS`) and FaceTime.

**Done when:** opening Messages during a session closes it immediately, and Messages opens normally after the session.

Notes from M5:
- Apps already running at session start get `terminate()`, then `forceTerminate()` after 2s. Apps launched during a session get `forceTerminate()` immediately: no glimpse of the window.
- Defaults: Messages, FaceTime, Discord (`com.hnc.Discord`, not installed here). `AppBlocklist.protected` (MacLock, Finder, Dock, System Settings, Terminal, Xcode, ...) can never be blocked.
- A toast "Messages is blocked — N min left" shows at the top right of the main screen.
- Bug fixed: with `sizingOptions = []`, `NSHostingView.fittingSize` is 0×0, so every toast (including the clock's) was invisible after the M4 crash fix. Size is now measured with a standalone `NSHostingController.sizeThatFits`.

### M6 — Do Not Disturb ✅ DONE
- `FocusController`: run `/usr/bin/shortcuts run "MacLock Focus On|Off"` with `Process`, and check its exit status.
- First-run onboarding: detect whether the shortcuts exist (`shortcuts list`). If they don't, explain how to create them, or ship `.shortcut` files to import. (Both already exist on this Mac.) DND state can't be read back, so trust the exit code.

**Done when:** DND turns on when a session starts and off when it ends.

Notes from M6:
- `FocusController` runs the Shortcuts off the main thread; DND turns on about 1s after a session starts (Shortcuts' launch time).
- It only runs "Focus Off" if it ran "Focus On" for this session. Known gap: if DND was already on before the session, it's turned off when the session ends (DND state can't be read without Full Disk Access).
- Missing shortcuts are logged, not fatal. Onboarding (M13) should check `shortcuts list` and offer to set them up.

### M7 — Privileged daemon + XPC (the hard lock starts here) ✅ DONE
- `MacLockDaemon`: an `NSXPCListener(machServiceName: "com.maclock.daemon")` with a `MacLockDaemonProtocol` in `Shared/`: `startSession(duration)`, `currentSession()`, `debugReset()` (`#if DEBUG` only).
- Check that only the real app can connect, using `listener.setConnectionCodeSigningRequirement(...)` with your team ID.
- Register the daemon from the app with `SMAppService.daemon(plistName: "com.maclock.daemon.plist")`. You approve it once in System Settings → General → Login Items. (Keep the app in `/Applications` from now on.)
- Session state is saved to `/Library/Application Support/MacLock/state.json` (owned by root, mode 600).
- `SessionStore` now *asks* the daemon instead of keeping its own timer, polling and pushing updates over XPC.
- Write `RECOVERY.md`.

**Done when:** you start a session, quit MacLock, reopen it, and the session is still running with the right time left.

Notes from M7:
- Signed with an Apple Development certificate (team `W9Z56Z2W36`). The keychain was missing Apple's **WWDR G3** intermediate, so the identity showed as invalid until it was imported.
- The embedded daemon needs `CodeSignOnCopy` on its copy phase and `CREATE_INFOPLIST_SECTION_IN_BINARY` so it's signed as `com.maclock.daemon` by the same team. The daemon only accepts XPC clients signed as `com.maclock.app` by its own team (read from its own signature at launch).
- `SMAppService.register()` throws "Operation not permitted" until the user approves the helper in Login Items; `sfltool dumpbtm` shows it as "disallowed" until then.
- Verified: a session survives `kill -9` of the app; on reopen the app gets the same session back from the daemon.
- Bug fixed: since M3 the menu bar countdown didn't update (the store wasn't SwiftUI-owned state). Now `SessionStore.shared`, handed to SwiftUI through `@State`.
- Not done yet: the app doesn't verify the daemon's signature on its side (M13 hardening).

### M8 — Survive quit, kill and reboot ✅ DONE
- Add the LaunchAgent (`SMAppService.agent(plistName: "com.maclock.agent.plist")`) with `KeepAlive = true`, pointing at the app binary, so launchd relaunches the app within seconds if you quit or force-quit it.
- The app's Quit menu item is hidden or disabled during sessions.
- **Clock tampering:** the daemon tracks elapsed time with a monotonic clock (`ContinuousClock`) and saves the remaining seconds about every 10 seconds. Moving the system date forward doesn't end the session early. Decide (and write down) whether time keeps counting while the Mac is powered off; the recommendation is that it does, using wall time but rejecting jumps forward.
- On boot the daemon reloads its state and continues the session.

**Done when:** force-quitting brings the app back within about 5 seconds with all enforcers active; a reboot in the middle of a session resumes the lock after login; changing the system clock doesn't end the session.

Notes from M8 (what was actually built):
- **No LaunchAgent.** The root daemon's `Supervisor` checks once a second during a session whether `MacLock` runs for the console user (`sysctl KERN_PROC_UID`, `SCDynamicStoreCopyConsoleUser`) and relaunches it with `launchctl asuser <uid> sudo -u <user> open -g <app>`. Going through `open` means there's never a second copy. Verified: back 0.3–0.7s after `kill -9`, with overlays and countdown.
- Running `open` as root fails silently; it has to run as the user inside their session.
- launchd starts the daemon with a **relative** argv[0] (`Contents/MacOS/MacLockDaemon`); use `Bundle.main.executableURL` for real paths.
- Clock changes: `ClockGuard` compares wall time with `ContinuousClock` every tick and shifts the session by any jump over 2s (unit-tested; live test skipped).
- The daemon exits when its binary's inode changes (app reinstalled), and launchd's KeepAlive starts the new one. Before this existed, updates needed `sudo launchctl kickstart -k system/com.maclock.daemon`.
- Not yet verified live: reboot mid-session (should work: the state file persists, the daemon is RunAtLoad, and the supervisor relaunches the app at login), and the self-update on the next install.

### M9 — Website blocking ✅ DONE
- `HostsBlocker` (in the daemon): at session start, add a block between `# >>> MacLock` / `# <<< MacLock` markers mapping each domain and its `www.` version to `0.0.0.0` and `::`. Remove it at session end. Then flush DNS with `dscacheutil -flushcache` and `killall -HUP mDNSResponder`.
- On every daemon start, reconcile: if no session is active, make sure the block is gone. This prevents websites from staying blocked by accident.
- Watch `/etc/hosts` with `DispatchSource` and put the block back if it's edited during a session.
- Known gaps (document them): browsers using DNS-over-HTTPS, and tabs that were already open with live connections. Mitigations: tell the user to turn off "Secure DNS" in their browser, and optionally reload or quit browsers at session start. A packet-filter (`pf`) rule is a possible upgrade later.

**Done when:** youtube.com doesn't load in Safari or Chrome during a session, loads afterwards, and editing hosts mid-session gets reverted.

Notes from M9:
- `HostsFile` (Shared, unit-tested) is pure text logic: it only ever touches lines between the markers, and `normalize` rejects anything that isn't a plain domain (so input can't inject extra hosts lines).
- The daemon reconciles `/etc/hosts` every tick during a session (undoes edits within ~1s) and every 5s otherwise (cleans up after a crash). It writes atomically, keeps mode 644, flushes DNS, and saves a one-time `hosts.backup`.
- Verified: youtube.com resolved to 0.0.0.0 and failed in the browser while apple.com loaded; after the session `/etc/hosts` was byte-identical to the original and YouTube loaded again.
- The daemon self-update (from M8) was verified on this install.
- Browsers show blocked sites as "no internet". Possible M13 polish: point blocked sites at a small local "Blocked by MacLock" page.

### Bug fix — double-click bypass ✅ FIXED
- Cause: showing the toast twice in quick succession (a double-click on the clock) crashed the app in AppKit's constraint pass (SwiftUI `NSHostingView` inside the toast panel). The crash took the clock overlay with it for ~0.85s until the daemon relaunched the app, and the next click opened Notification Center. The M4 "fix" had only hidden this: it made the toast 0×0.
- Fix: the toast is plain AppKit (`NSVisualEffectView` + `NSImageView` + `NSTextField`, manual frames, no constraints). The watchdog also starts a burst of checks on activation, since after a relaunch the panel may already be open with no "window created" event coming.
- Verified with `Spikes/dblclick_monitor` (20 samples/s of overlay frames, stacking order and NC state): before, 2 crashes and NC open ~8s; after, 41 clicks with 0 crashes, 0 overlay gaps, NC never open.
- Idea for M13: draw the clock overlay from a tiny separate process, so a crash in the main UI can never uncover the clock.

### Building without Xcode
Xcode was removed from this Mac (only ~20 GB free; Xcode needs ~40 GB). The Command Line Tools have Swift 6.3 and the macOS 26.5 SDK, which is enough:
- `scripts/build.sh [debug|release]` → `build/cli/<config>/MacLock.app`, signed with the Apple Development identity, same identifiers and team as the Xcode project.
- `scripts/test.sh` runs the Swift Testing suite.
- Install: copy the app to `/Applications`; the daemon notices its binary changed and restarts itself.
The Xcode project still works if Xcode is reinstalled.

### M10 — Settings window ✅ DONE
- Tabs: **Blocking** (an app picker from `/Applications` plus a list of website domains), **Schedules**, **Stats**, **General** (permissions status, reinstall the helper).
- Blocklists move into the daemon's config so a non-root user can't edit them; the app reads and writes them over XPC.
- **During a session, the lock can only get stricter:** you can add apps or sites, but you can't remove any, and session length can only go up.

**Done when:** blocklists changed in Settings take effect, and removing an item during a session is refused.

Notes from M10:
- Blocklists live in the daemon (`/Library/Application Support/MacLock/config.json`, root-owned, 644) as `BlockConfig`. The app reads and writes them over XPC (`blockConfig`, `setBlockConfig`); the app keeps a copy in `SessionStore.config`, refreshed every 5s, which `AppBlocker` reads.
- `BlockConfig.applying(_:sessionActive:)` (unit-tested) is the one rule: outside a session anything goes; during one, any change that removes an app or website is refused with a message. Input is sanitized (websites normalized and de-duplicated, protected apps dropped).
- Settings → **Blocking**: app list with icons and an Add App… picker, website list with an inline field; remove buttons are disabled during a session. **General**: status of the helper, Accessibility and the Do Not Disturb shortcuts, with buttons to fix what's missing.
- Verified: adding and removing outside a session; during a session, removing is disabled, an app added while open (Stickies, Chess) is closed within seconds, and a website added mid-session is in /etc/hosts within 0.2s.
- Known limit: a site added **mid-session** that's already open keeps loading in Dia (and Chromium browsers generally) until the browser restarts, because the browser keeps its own DNS cache and open connections. Sites on the list when a session starts are blocked in Dia. Settings now says so after adding a site mid-session. Possible M13 upgrade: a `pf` firewall rule for the domains' current addresses, plus killing their existing connections.
- "Session length can only go up" is deferred to M11: sessions can't be extended yet.

### M11 — Schedules ✅ DONE
- `Schedule { days: Set<Weekday>, start: time, end: time, enabled }`, stored in the daemon.
- The daemon checks every 30 seconds and starts a session with `source = .schedule` when a schedule window opens. If a manual session is already running, the session is extended to whichever end comes later.
- Same rule as M10: a schedule can't be disabled or deleted within 10 minutes of its start time or while it's active.
- Optional: notify the user 5 minutes before a scheduled lock starts.

**Done when:** a schedule set 2 minutes in the future starts a lock by itself, even if the app was quit.

Notes from M11:
- `Schedule` (Shared, unit-tested): weekdays + start/end minutes, may cross midnight (the window belongs to the day it starts). `isLocked` = running or starting within 10 min. Overlapping schedules cover until the latest end.
- Schedules are stored in `BlockConfig` (old config files without them still load). `BlockConfig.applying` refuses any change to a locked schedule, session or not; adding schedules is always allowed.
- The daemon's supervisor calls `SessionAuthority.cover(until:)` every tick during a window: starts a session, or extends the running one to the window's end. It never shortens.
- "+15 min" in the popover → XPC `extendSession`; sessions can only get longer (`Session.extended(to:)`).
- Debug "End session" suppresses schedules until the current window ends, or the supervisor would restart the session a second later.
- Verified live (`Spikes/m11_retest.sh`): schedule started a session on its minute; deleting it while running was refused; the session ended with the window; deleting it afterwards was accepted; a 1-minute session extended by 60s lasted ~2 min.
- Testing note: during a session the daemon relaunches the app within ~1s of it quitting, faster than `open --args`, so live tests pass commands through `defaults write com.maclock.app <key>` instead of launch arguments.
- Not done: a notification 5 minutes before a scheduled session (optional; would need notification permission).

### M12 — Focus stats
- The daemon adds each completed session to `sessions.jsonl` (start, end, source, duration).
- Stats tab:
  - today, this week and all-time focus hours
  - current and longest streak (days with at least one completed session)
  - a Swift Charts bar chart of the last 14 days
- Menu bar popover footer: "Today: 2h 15m · 🔥 4-day streak".

**Done when:** stats show correct totals after a few test sessions.

✅ DONE. The daemon logs a session when it expires (also if it expired while the Mac was off); early debug ends aren't counted. The app reads `sessions.jsonl` directly (root-owned, 644). `FocusStats` splits sessions across midnight and counts a streak through yesterday until today has focus time. Live test (`Spikes/m12_live_test.sh`): two 1-minute sessions each added one line, and the popover and Stats tab showed the right totals.

### M13 — Hardening & polish
- Onboarding flow for first launch: helper approval, Accessibility, Shortcuts, browser DNS advice.
- **Self-healing:** if the LaunchAgent gets unregistered, the daemon re-launches the app in the user's session (`launchctl asuser <uid> open -a MacLock`).
- Removing MacLock in the middle of a session: the daemon keeps enforcing the hosts block until the end time, then cleans up after itself.
- Strip the DEBUG escape hatch and test a Release build end to end.
- App icon and menu bar icon states.

**Done when:** a full day of real use with no bugs or bypasses you notice.

**Progress:**
- ✅ Setup guide (`SetupView`) opens on first launch: helper, Accessibility (now adds MacLock to the list with the system prompt), Shortcuts, and tips (browser DNS cache, phone, menu bar managers). The same checks stay in Settings → General.
- ✅ Self-healing relaunch: already done by the supervisor (M8); no separate LaunchAgent needed.
- ✅ Moving or deleting the app mid-session (`Spikes/m13_delete_test.sh`): the daemon follows a moved app via `proc_pidpath` and relaunches it from there; if the app is deleted, it stays alive, keeps the website block until the session ends, then cleans up. It only exits for a *replaced* binary (reinstall), never a missing one.
- ✅ Lost helper: after the app was opened from another folder and deleted, launchd can't start the helper from a fresh copy (EX_CONFIG 78). The app now notices (no XPC answer for ~15 s), unregisters and registers again (`Spikes/m13_repair_test.sh`). XPC calls time out after 4 s.
- ✅ Fixed a crash: XPC error/invalidation handlers ran off the main thread inside main-actor closures, so Swift 6's isolation check trapped whenever the helper was unreachable.
- ✅ App icon (`scripts/make_icon.swift` → `Resources/AppIcon.icns`) and a third menu bar state (lock with ⚠︎ while the helper isn't allowed).
- ✅ Release build: compiles warning-free, signed with the team ID; none of the debug hooks or the debug end button are in either binary.
- ✅ Release build end-to-end (2026-11-30): a 5-minute session started from the menu blocked all 9 sites, the app came back after being quit (relaunched by the helper), and the session ended on time, removed the website block, and was logged to stats.
- ⏳ A full day of real use.

### M14 — (Later) Distribution
- Paid Apple Developer account → Developer ID signing → notarization (`notarytool`) → a DMG. Optionally Sparkle for updates.
- Re-check the clock overlay and NC watchdog on each new macOS release, since they rely on undocumented behavior.

### M15 — AI setup
- Settings → AI: off by default; the API key lives only in the login Keychain (`APIKeyStore`); address and model are editable (default: the Hopscotch gateway, `anthropic/claude-sonnet-5`); Test Connection; a plain list of what each feature sends.
- `Shared/ClaudeAPI.swift`: raw HTTP to the Messages API (no Swift SDK), with request building and error parsing unit-tested.
- Rule for every AI feature: it can only suggest, and only stricter. It never ends a session, unblocks anything, or changes settings without the user clicking Approve.

✅ Built. Live check: the request reaches the gateway and the key is accepted; the account has no credit yet (HTTP 402), so a real reply is still to be tested.

### M16 — Weekly focus review
- The AI reads the week's session log and writes a short review in the Stats tab: patterns, best times of day, one suggestion.

✅ Built. `Shared/FocusReview.swift` turns the last 7 days of sessions (plus the week before's totals and streaks) into a prompt, sends only session times, and asks for structured JSON (headline, 2–3 observations, one suggestion). `ReviewStore` writes one automatically once a week when AI is on (failed attempts retry at most every 6 h), or on demand from the Stats tab; the latest review is kept in `~/Library/Application Support/MacLock/review.json`. Live check: request reaches the gateway; waiting on credit (the gateway holds $0.08 per request for 8,000 max tokens) to test a real reply.

### M17 — Start confirmation and undo window
- Picking a length shows a confirmation (what gets blocked, until when) before anything locks.
- A session started by hand can be undone in its first 10 s (`Session.undoWindow`), enforced by the helper; undone sessions aren't counted. Schedule-started sessions can't be undone. The one deliberate exception to "no early exit".

✅ Done. `Spikes/m17_undo_test.sh`: undo at 3 s ends the session and leaves stats unchanged; an undo request at 15 s (sent straight to the helper, skipping the app's own check) is refused.

### M18 — Session intent (AI)
- "What are you working on?" → the AI asks which apps the task needs, then proposes blocking everything else (plus the usual websites) for a suggested length. The user approves, then sees the M17 confirmation.
- Never blockable: Finder, System Settings, Terminal, MacLock. The AI can only make the blocklist stricter.
- Checker agent: a second, cheaper model checks each proposal against the rules before it's shown.

✅ Built (AI replies untested until the account has credit).
- `Shared/IntentAgent.swift`: a tool-use loop (`list_installed_apps`, `get_blocklist`, `get_focus_history`, `ask_user` (max 2), `propose_session`), strict tool schemas, all tool results returned in one message. Each proposal goes to the checker model (structured verdict); a rejection goes back to the planner as an error result, at most twice.
- `Shared/SessionPlan.swift`: code checks applied whatever the AI says, in the app *and again in the helper*: length 5–480 min, blocklisted apps can't be allowed, made-up bundle IDs dropped, websites normalized.
- Sessions now carry `allowedApps` and `extraWebsites` (old state files still load). Allowlist mode closes only regular windowed apps; protected apps are never closed.
- "Plan a Session" window (from the popover when AI is on): task → status lines → the AI's questions → an editable proposal (length, kept apps, extra sites, notes, "Checked" badge) → confirmation → lock in.
- Tests: 5 agent tests with scripted model replies (questions, rejection and revision, caps, no plan), plan and allowlist tests; 81 total. Live (`Spikes/m18_plan_test.sh`): a planned session closed TextEdit (not allowed), left allowed apps open, blocked its extra site, and cleaned up.

### M19 — Deep work planner (AI agent)
- Multi-step tool use: `get_focus_stats`, `get_calendar_events` (EventKit; Google calendars via Internet Accounts), `get_schedules`, `propose_schedule`. Proposes deep-work blocks around the week's events; each one needs the user's approval. Checked by the checker agent too.

✅ Built and tested live.
- `Shared/ToolLoop.swift`: the agent loop shared by both agents. `Shared/PlannerAgent.swift`: tools `get_calendar_events`, `get_focus_stats`, `get_schedules`, `propose_focus_blocks`; code checks first (no overlap with real calendar events, 15–240 min, not in the past or over 14 days out, no overlapping blocks, max 12), then the checker model; out of retries, only rule-breaking blocks are dropped.
- One-time schedules (`Schedule.date`), shown as "Tue, Dec 2" in Settings → Schedules. EventKit access (entitlement + usage text) asked only when planning; event titles are sent only if the user turns that on (default: "busy").
- "Plan My Week" window (Settings → Schedules): optional goal → proposal list with checkboxes → adds the ticked blocks as schedules.
- `Shared/FocusPatterns.swift`: aggregate focus summary (lengths, time of day, weekdays) for both agents.
- First real AI runs (2026-11-30, Anthropic API, Sonnet 5 + Haiku 5.5 checker): Test Connection ✓; weekly review grounded in the real log; session intent asked 2 sensible questions and proposed Word + browser for 30 min (checker approved first time); week planner read 14 events and proposed 12 poster blocks around them (checker approved first time). ~20k tokens total.

**Save before closing (added with M19):** the confirmation step lists the open apps a session would close. "Close Apps & Lock In" asks them to quit normally (so they can ask to save) and starts the session once they've all closed; the waiting state lives in `SessionStore`, so it survives the popover closing when a save dialog takes focus. The popover offers Cancel or Lock In Anyway; waiting gives up after 3 minutes. At session start, the force-quit fallback is now 15 s (was 2 s). Live test (`Spikes/m19_save_test.sh` with a stand-in app that takes 8 s to quit): the session waited, then started once the app closed normally.

**Cheapest model (2026-11-30):** both the planner and the checker default to Claude Haiku 5.5 on the Anthropic API (changeable in Settings → AI). Session intent now asks 2–4 questions (work app, browser, music, who they need to reach, length). Live with Haiku: 4 sensible questions → Word + Chrome + Music for 25 min; the week planner proposed 6 blocks around the calendar. Both checker-approved. One miss worth evaluating in M21: the planner's summary said "five blocks" for six, and the checker didn't flag it.

### M20 — Distraction patterns (AI)
- Log blocked attempts (clock clicks, fn+N, blocked app launches, blocked site visits where detectable). The AI finds patterns, and they feed the weekly review.

✅ Done.
- `Shared/BlockedAttempt.swift`: attempt records (clock click, fn+N, Notification Center closed, blocked app launch) and `DistractionPatterns` (counts by type, by minutes into the session, top apps, attempts per focused hour; counts only). Websites can't be counted: the hosts block stops them before MacLock could see.
- `AttemptLog` (app, per user: `~/Library/Application Support/MacLock/attempts.jsonl`), hooked into all four enforcers; a double click or key repeat within 1.5 s counts once.
- Stats tab: "Distractions blocked · last 7 days" (totals, per focused hour, most tried, a chart of when in a session).
- The weekly review prompt now includes the pattern summary; the AI is asked to make one observation about it.
- Live (`Spikes/m20_attempts_test.sh`): Chess ×2, Calculator and clock clicks during a 60 s session were all logged, the double click once. A real Haiku review then said "6 blocked attempts, all within the first 10 minutes … Chess was the app you reached for most", which matched the log exactly.

### M21 — AI evaluation and poster
- A test set of made-up weeks and requests, scored automatically (no invented sessions, rules never weakened, suggestions MacLock can do); the checker's catch rate. Poster with the ethics reflection.

✅ Evaluation done: `Eval/` + `scripts/eval.sh` (26 cases, ~2¢ a run on Haiku). 23/26 on the first run → 26/26 after fixing three real bugs (the checker didn't know MacLock's rules; giving up returned nothing; placeholder proposals) and five grader false alarms. Checker: 9/9 bad plans caught, 3/3 good approved. Details in `Eval/README.md`. ⏳ Poster.

---

## Honest limitations
- You're an admin on your own Mac, so with Terminal and `sudo` you *could* get around the lock (for example by unloading the daemon). The goal is to make getting around it slow and annoying, not impossible. Optional upgrade later: hand admin rights to a separate account whose password you don't know during sessions.
- The Notification Center blocking relies on undocumented macOS behavior (window owner names and layers) and could break with an OS update. Re-run `Spikes/overlay_spike --debug` after each macOS update.
- Do Not Disturb depends on the user-created Shortcuts.
