# MacLock

**A macOS focus app that locks away your distractions for a set amount of time, and can't be talked out of it.**

Pick a length, or let a schedule start one for you, and MacLock blocks Notification Center, distracting apps and websites, and your notifications until the timer runs out. There's no Stop button. Quitting the app, force-quitting it, or restarting your Mac doesn't end a session.

MacLock started with one habit: clicking the date and time in the menu bar to check messages, even when nothing was there. So it goes further than most blockers. It covers that clock, the keyboard shortcut, and every other way into Notification Center.

---

## Features

### What a session locks
| | How |
|---|---|
| **Notification Center** | An invisible overlay covers the menu bar clock on every display, including in full screen. The 🌐/fn + N shortcut is swallowed, and a watchdog closes the panel within about 30 ms if it opens any other way. |
| **Apps** | Blocked apps are force-quit the moment they launch, before their window can appear. Apps that are already open are asked to quit *before* the session starts, so each can ask you to save your work; the session begins once they've closed. |
| **Websites** | Blocked across the whole system, in every browser, including the `www.` and `m.` versions. A planned session can instead allow *only* the sites the task needs. |
| **Notifications** | Do Not Disturb stays on for the whole session. |

### The hard lock
- **No early exit.** Once a session starts, it runs until the timer ends. You can only make it **longer** (+15 min).
- **One safety net for misclicks.** Starting asks for confirmation first, and a session you started by hand can be undone within its first 10 seconds. After that, it's locked.
- **Survives quitting and crashes.** If MacLock is quit or killed, it relaunches in under a second.
- **Survives restarts.** The session picks up again as soon as you log in.
- **Clock-proof.** Changing the system date or time doesn't shorten a session.
- **Rules can only get stricter mid-session.** You can add apps and websites to block during a session, but you can't remove any. Schedules can't be changed while they're running or within 10 minutes of starting.

### Schedules
Recurring lock windows, such as *weekdays 9:00–12:00*, or one-time blocks on a specific date. They can run overnight, such as *22:00–01:00*. When a window opens, MacLock starts a session, or extends the one you're in, so a schedule never cuts a session short.

### AI planning (optional, off by default)
- **Plan a session:** say what you're working on, such as *"write the intro of my essay,"* and choose how to handle websites: **block a few sites** or **only allow some sites**. The AI looks at your apps, browsers and past sessions, asks its questions together on one page, then proposes which apps to keep open (everything else closes), which websites to block or allow (including the domains those sites need to load), and how long to lock in. You edit and approve it.
- **Plan your week:** tell it what's coming up, such as *"exam Thursday."* The planner reads your calendar for the next week (times only, or titles too if you allow it), looks at when you usually focus, and proposes deep-work blocks around your events. Nothing is scheduled until you pick blocks and add them; each becomes a one-time (or weekly) schedule.
- **Two AIs, plus rules in code:** a second AI checks every proposal against your task before you see it, and MacLock's own code enforces the limits whatever the AI says. The AI can only make a session stricter; it can never end one or unblock anything.
- **Assistant:** a chat tab where you can talk to MacLock freely: "how did I focus this week?", "when do I get distracted?", "block news sites", "find time for two study blocks tomorrow." It reads your stats, rules and calendar, and any change it suggests appears as a card you apply. Like every MacLock AI feature, it can only make the lock stricter.
- **Calendar agent:** see [Calendar](#calendar-optional-off-by-default).
- **Weekly review:** a short summary of your week's focus with one suggestion.
- **Your data:** Settings → AI lists exactly what each feature sends. Your API key stays in your Keychain.
- **Model:** Claude Haiku 5.5 by default for both the planner and the checker.
- **Tested:** an evaluation suite runs the real prompts and agents against 26 scenarios and grades every answer in code. The final run passed 26 / 26. See [`Eval/README.md`](Eval/README.md).

### Calendar (optional, off by default)
Works with any calendar on your Mac, including Google, iCloud and Outlook accounts added in System Settings → Internet Accounts. No separate sign-in.
- **Focus time on your calendar:** each session is logged as an event (stretched if you add time, removed if you undo it), and week-planner blocks are added as events. Titles name the task, or just say "Focus session" if you prefer.
- **Calendar agent:** watches your calendar and focus blocks. If a block was missed (your Mac was asleep or off) or a new event lands on an upcoming block, it suggests a better time, in a notification and in the menu bar. Free slots are worked out in code, so every suggestion fits your calendar; with AI on, the AI picks the slot that best suits your habits and says why. Nothing moves until you tap **Move It**.
- MacLock only ever changes events it added itself.

### Stats
Today's, this week's and all-time focus time, your current and longest streaks, and a 14-day chart. MacLock also counts what it blocked (clock clicks, fn + N, blocked apps you tried to open) and shows when in a session you reach for distractions most. The menu bar popover shows a quick summary, such as *Today: 2h 15m · 🔥 4-day streak*.

### Lightweight
MacLock reacts to system events instead of constantly checking, so it uses about **0% CPU**, even during a session.

---

## Requirements
- macOS 26 (Tahoe) or later
- An admin account, needed once to approve MacLock's background helper
- *Optional:* two Shortcuts for Do Not Disturb (see [Setup](#setup))

## Installation
1. Download **MacLock.dmg** from [Releases](https://github.com/jjang-07/MacLock/releases), open it, and drag **MacLock** into **Applications**.
2. Open MacLock. A 🔓 lock icon appears in the menu bar.
3. Follow the first-launch setup below.

> **Using a menu bar manager** like Ice or Bartender? New icons often start out hidden. Move MacLock to the always-visible section so you can see the countdown.

## Setup
The first time you open MacLock, a short setup guide walks you through these. You can also check them later under **Settings → General**:

| Step | Why | Where |
|---|---|---|
| **Allow the background helper** (required) | It owns the session, so quitting MacLock can't end it, and it blocks websites. | System Settings → General → Login Items & Extensions → turn on **MacLock** |
| **Allow Accessibility** (recommended) | Blocks the 🌐/fn + N shortcut and closes Notification Center instantly. | System Settings → Privacy & Security → Accessibility → turn on **MacLock** |
| **Do Not Disturb Shortcuts** (optional) | macOS has no API for Focus modes, so MacLock runs two Shortcuts you create once. | In **Shortcuts**, create **MacLock Focus On** (action *Set Focus*: Do Not Disturb, on) and **MacLock Focus Off** (Do Not Disturb, off) |

---

## Using MacLock
- **Start a session:** click the menu bar icon, pick **25m**, **50m** or **90m**, or set a custom length, and press **Start**. The icon turns into 🔒 with a live countdown.
- **Add time:** **+15 min** in the popover. You can't take time away.
- **Click the blocked clock:** a small note shows how long is left, for example *23 min left — stay focused.*
- **Choose what to block:** **Settings → Blocking**. Add apps with **Add App…** and websites by typing a domain such as `reddit.com`. Pasting a full URL works too.
- **Schedules:** **Settings → Schedules → Add Schedule…**
- **Stats:** **Settings → Stats**

**Default blocklist:** Messages, FaceTime and Discord; YouTube, Reddit, Instagram, TikTok, X/Twitter and Facebook. You can change all of these between sessions.

---

## How it works

```
┌─────────────── MacLock.app (your user account) ──────────────┐
│ Menu bar UI · Settings · Stats                                │
│ Enforcers, active only during a session:                      │
│   ClockBlocker        invisible overlay over the menu bar     │
│                       clock on every display                  │
│   ShortcutBlocker     CGEventTap that swallows 🌐/fn + N       │
│   NotificationCenter  closes the panel if it opens            │
│     Watchdog          (Accessibility events)                  │
│   AppBlocker          force-quits blocked apps as they launch │
│   FocusController     Do Not Disturb through Shortcuts        │
└──────────────────────────────┬────────────────────────────────┘
                               │ XPC (code-signature checked)
┌──────────────────────────────▼────────────────────────────────┐
│ MacLockDaemon (root LaunchDaemon, registered via SMAppService) │
│   Session authority   the only source of truth for sessions;  │
│                       saved to a root-only file               │
│   Supervisor          relaunches the app if it's quit,        │
│                       undoes system-clock changes, runs       │
│                       schedules                               │
│   Hosts blocker       keeps the website block in /etc/hosts   │
│                       during sessions, undoes manual edits    │
│   Config store        blocklists and schedules, root-owned    │
│   Stats log           records each completed session          │
└────────────────────────────────────────────────────────────────┘
```

**The key design choice:** only the root helper decides whether a session is running. The app just asks it and enforces whatever it's told. That's why quitting the app, editing its preferences, or killing its process can't end a session: the helper owns the session and brings the app straight back.

Some technical notes:
- **Notification Center has no public API.** MacLock finds the clock with CoreGraphics window-list data and detects the open panel by its window owner and layer. These details are undocumented, so they're re-checked on every macOS release. The findings behind them are in [`Spikes/RESULTS.md`](Spikes/RESULTS.md).
- **Website allowlist** sessions point every network service's web proxy at a closed local port and list the allowed sites (plus local and Apple addresses) as proxy bypasses, so only those sites load. Your own proxy settings are saved first and restored when the session ends, even after a crash.
- **Website blocking** adds a clearly marked section to `/etc/hosts` during a session and removes it afterwards. MacLock never touches anything outside its markers, and it only ever writes plain, validated domain names there.
- **Clock-proof timing:** the helper compares the wall clock with a monotonic clock that can't be changed, and shifts the session by any jump it detects.

**Built with:** Swift 6 (strict concurrency) · SwiftUI · AppKit · XPC · launchd / `SMAppService` · CoreGraphics · Accessibility API · EventKit · Swift Charts · Swift Testing · Claude API

---

## Building from source
You only need the **Command Line Tools**, not Xcode (`xcode-select --install`), plus an **Apple Development** signing certificate in your keychain.

```sh
git clone https://github.com/jjang-07/MacLock.git
cd MacLock

scripts/test.sh                 # run the unit tests
scripts/build.sh                # debug build   → build/cli/debug/MacLock.app
scripts/build.sh release        # release build → build/cli/release/MacLock.app

cp -R build/cli/debug/MacLock.app /Applications/    # helpers must run from /Applications
```

After the first install, the helper restarts itself whenever you install a new build. `MacLock.xcodeproj` also works if you prefer Xcode.

To run the AI evaluation (uses your saved API key, about 2 cents a run):

```sh
scripts/eval.sh                 # writes Eval/results-<date>.md
```

**Debug builds** add tools for development: a 1-minute preset, and launch options such as `--args -start-seconds 60`. Release builds don't include any of these.

### Project layout
```
MacLock/          menu bar app, settings, the enforcers (MacLock/Enforcement/) and AI features (MacLock/AI/)
MacLockDaemon/    root helper: sessions, supervisor, website blocking, config, stats
Shared/           code used by both: models, rules, XPC protocol (all unit-tested)
MacLockTests/     Swift Testing suite
LaunchServices/   launchd plist for the helper
Eval/             AI evaluation suite and its results
scripts/          Xcode-free build, test and eval scripts
docs/             showcase poster brief and build script
Spikes/           the experiments used to prove out undocumented macOS behavior
```

---

## Limitations
MacLock is designed to make breaking a session **slow and annoying, never effortless**. It's not meant to be impossible to break:
- **You're an admin on your own Mac.** With Terminal and your password you could unload the helper. [`RECOVERY.md`](RECOVERY.md) documents exactly how, for when something has genuinely gone wrong.
- **Browsers cache connections.** A website added *in the middle of* a session may keep loading in an already-open tab until you quit and reopen the browser. This applies to Chromium-based browsers in particular. Sites on your list when the session starts are blocked right away.
- **Website allowlist mode relies on the system proxy.** Safari and Chromium browsers (Chrome, Arc, Dia, Brave, Edge) follow it; a browser set to ignore system proxy settings, or an app with its own networking, isn't limited. Other allowed apps that use the system proxy (Spotify, Slack…) need their domains on the list, which the AI tries to include.
- **Do Not Disturb depends on your Shortcuts.** If you had Do Not Disturb on before a session, it's turned off when the session ends.
- **Deleting MacLock mid-session** stops the clock and app blocking, but the helper keeps blocking websites until the session would have ended, then cleans up.
- **Undocumented macOS behavior.** The Notification Center blocking depends on internals that a macOS update could change.

## Privacy
Everything stays on your Mac. MacLock has no accounts and no analytics. With AI features off (the default) it makes no network requests; when you turn them on, only what Settings → AI lists is sent to the Claude API, using your own key. Your blocklists, schedules and stats are stored locally in `/Library/Application Support/MacLock/`.

## If you're ever stuck
See [`RECOVERY.md`](RECOVERY.md) for how to end a session by hand, remove the website block, or fully uninstall MacLock.
