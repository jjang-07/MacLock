<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="MacLock icon">
</p>

<h1 align="center">MacLock</h1>

<p align="center">
  <b>A macOS focus app that locks away your distractions, with AI agents that plan your focus around your life.</b><br>
  It can't be talked out of a session, and its agents can only ever make the lock stricter.
</p>

<p align="center">
  macOS 26+ · Swift 6 · SwiftUI · Claude agents · EventKit calendars
</p>

---

Pick a length, let a schedule start one, or tell MacLock what you're working on, and it blocks Notification Center, distracting apps and websites, and your notifications until the timer runs out. There's no Stop button. Quitting the app, force-quitting it, or restarting your Mac doesn't end a session.

MacLock started with one habit: clicking the date and time in the menu bar to check messages, even when nothing was there. It grew into a focus system with five AI agents that tailor sessions to your task, plan deep work around your calendar, repair your plan when life gets in the way, and talk with you about how you focus.

## 🤖 The agents

All AI features are optional, off by default, and run on your own Claude API key.

<p align="center"><img src="docs/images/agents.svg" alt="MacLock's five AI agents and what each reads and does" width="100%"></p>

### Plan a Session
Say what you're working on, like *"write the intro of my essay in Google Docs,"* and choose how websites work: **block a few sites**, or **only allow the sites this task needs**.

The agent already knows your installed apps (it finds every browser, Dia, Arc and Firefox included), your rules and your focus history, so it asks all its questions **on one page** instead of one at a time. Then it proposes:
- which apps stay open (everything else closes);
- which websites to block, or which to allow. In allow-only mode it thinks through what each site needs to load: Google Docs, for example, also needs `accounts.google.com`, `gstatic.com` and `googleapis.com`;
- how long to lock in.

You edit the plan, then lock in.

### Plan My Week
Tell it what's coming up, such as *"chem exam Thursday."* It reads every calendar you include, learns when you usually focus, and proposes deep-work blocks around your events, with more of them before the deadline. Tick the ones you want: each becomes a scheduled session, and it can go on your calendar too.

### Calendar Agent
Plans break. The calendar agent watches for it and helps you recover.

<p align="center"><img src="docs/images/calendar-agent.svg" alt="The calendar agent: watch, detect, find slots, pick, ask you" width="100%"></p>

- **Missed a block?** (Your Mac was asleep or off.) It suggests a make-up time, the same day if possible.
- **New event on top of a focus block?** It suggests moving the block. Your own events never move.
- Every suggestion arrives as a notification and a menu bar card with **Move It** / **Skip**.

The free slots are worked out in code, so every suggestion actually fits your calendar. The AI only picks the slot that suits your habits best and explains why in a sentence. With AI off, it still works and suggests the next free slot.

### Assistant
A chat tab where you can talk to MacLock about anything:

> **You:** How's my focus this week? Block Steam and news sites, and find me a study block tomorrow afternoon around my lecture.
>
> **MacLock:** 6h 20m across 8 sessions, with a 4-day streak. Most distractions come in the first 10 minutes, mostly Discord. I've added three cards: block Steam, block 5 news sites, and a study block tomorrow 1:00–3:00 pm, after your lecture.

It can look up your stats and streaks, your distraction patterns, your rules and schedules, your installed apps and your calendar. Changes arrive as cards you **Apply**. It can't unblock anything or end a session.

### Weekly Review
A short look back at your week (sessions, streaks, what the lock caught you reaching for) with one suggestion that never weakens the lock.

### How every agent stays safe

<p align="center"><img src="docs/images/agent-pipeline.svg" alt="AI proposes, rules in code, checker AI, you approve, locked in" width="100%"></p>

- **A second AI checks the first.** Planners' proposals go to a checker model, which sends back anything that leaves distractions open or blocks something the task needs.
- **Code has the final word.** Lengths are clamped, your blocklist can't be overridden, made-up apps and domains are dropped, and every suggested time is computed. The root helper checks each plan again before it starts.
- **Nothing happens without you.** Plans, cards and calendar moves all wait for your tap.
- **Tested.** An evaluation suite runs the real prompts and agents against 27 scenarios and grades every answer in code; every case passed on the latest runs. See [`Eval/README.md`](Eval/README.md).
- **Your data:** Settings → AI lists exactly what each agent sends. Your API key stays in your Keychain. Calendar event titles are shared only if you allow it.

---

## 🔒 The lock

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

### Schedules and your calendar
- **Schedules:** recurring lock windows such as *weekdays 9:00–12:00*, or one-time blocks on a date. They can run overnight. When one opens, MacLock starts a session, or extends the one you're in.
- **Your week at a glance:** Settings → Schedules shows the next seven days from all your calendars, in their own colors, with your focus blocks on top. Click any event and choose **Focus During This**.
- **Every calendar counts:** Google, iCloud and Outlook accounts added on your Mac all work, with no separate sign-in. All calendars are included by default, and you can turn off any that shouldn't count.
- **Focus time on your calendar:** optionally log each session as an event, and add planner blocks as events. MacLock only ever changes events it added itself.

### Stats
Today's, this week's and all-time focus time, your current and longest streaks, and a 14-day chart. MacLock also counts what it blocked (clock clicks, fn + N, blocked apps you tried to open) and shows when in a session you reach for distractions most.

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
- **Open at startup:** **Settings → General → Launch MacLock at startup** (off by default)
- **Stats:** **Settings → Stats**

**Default blocklist:** Messages, FaceTime and Discord; YouTube, Reddit, Instagram, TikTok, X/Twitter and Facebook. You can change all of these between sessions.

---

## How it works

<p align="center"><img src="docs/images/architecture.svg" alt="MacLock.app talks over XPC to a root daemon that owns the session" width="100%"></p>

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
docs/             README diagrams, showcase poster brief and build script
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
