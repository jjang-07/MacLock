# MacLock: poster brief

Everything needed to make the CS193T final-project poster and pitch for MacLock. Written so another agent (or a person) can build the poster from the course template without knowing the project. All numbers are real and current as of 2026-11-30.

---

## 0. Instructions for the poster maker

- **Audience:** a poster session with classmates and campus guests. A 3–5 minute pitch at the poster, and possibly a live demo on a laptop.
- **Graded on (CS193T rubric, 1–4 each, need 8+ total):**
  - **Technical:** use of the course's most sophisticated tools (multi-agent or multi-step workflows, vibe coding), with performance shown through well-designed tests.
  - **Ethics:** analysis tied to concrete design decisions; trade-offs, stakeholders, gaps in safeguards; what widespread use would change.
  - **Context:** a compelling personal need, how the project meets it, what it can and can't do.
- **Make each section map to one of these.** The poster must contain both the project and the ethics reflection.
- **Keep text short.** Use figures where possible; suggested figures are in section 9.
- **Do not invent numbers or features.** Everything below is real. "Not built" items are marked as such.

---

## 1. Title and one-liner

- **Title:** MacLock: an AI focus planner with a lock it can't loosen
- **Alternative:** MacLock: hard-locking distractions, with AI agents that can only make you stricter
- **One-liner:** A macOS app that hard-locks your distractions for a set time, where AI agents plan *what* to block and *when*, a second AI checks their plans, and code enforces rules no AI can override.

## 2. The problem (context)

- **The personal need:** a habit of clicking the date and time in the Mac's menu bar, which opens Notification Center, to check messages, dozens of times a session, even when nothing was there.
- **Why existing blockers didn't work:**
  - They block websites and apps, but not Notification Center, the clock or the fn + N shortcut.
  - They have an off switch, so you can talk yourself out of them.
- **Who it's for:** students and anyone doing deep work on a Mac who wants a lock they can't undo in a moment of weakness. Built for personal use first; it could be shipped later.
- **The insight:** willpower fails in the moment, so the decision has to be made *before* the session, and then be impossible to reverse.

## 3. What MacLock does (the product)

- **A hard lock:** pick a length (or let a schedule start one). Until the timer ends:
  - Notification Center is blocked: an invisible overlay covers the menu bar clock on every display, fn + N is swallowed, and any other way in is closed within about 30 ms.
  - Chosen apps are force-quit the moment they launch.
  - Websites are blocked system-wide, in every browser.
  - Do Not Disturb is on.
- **No early exit:**
  - There's no Stop button. Quitting, force-quitting or restarting the Mac doesn't end a session; a root helper relaunches the app in under a second.
  - Changing the system clock doesn't shorten it.
  - During a session, rules can only get stricter.
- **Safety nets:**
  - A confirmation step before locking in.
  - A 10-second undo for misclicks.
  - Apps get to ask "save changes?" before they close.
- **Schedules** (recurring or one-time), **stats** (focus time, streaks, a 14-day chart) and **distraction stats** (what was blocked, and when in a session).

## 4. The AI features (the agentic part)

All AI features are **optional and off by default**, and they run on **Claude Haiku 5.5** (the cheapest Claude model) through the Anthropic API. **The core rule: AI can only suggest, and only stricter. It can never end a session, unblock anything, or change anything without the user clicking Approve.**

### 4a. Session intent agent (multi-step tool use)
1. The user types the task, for example "Write the intro of my CS193T poster."
2. The agent uses tools on its own: `list_installed_apps`, `get_blocklist`, `get_focus_history`.
3. It asks the user 2–4 questions with `ask_user`, such as which app they'll work in, whether they need a browser, whether they want music, and how long they want to focus.
4. It calls `propose_session`: which apps to keep open (**everything else is closed**), the length, and extra websites to block.
5. The user edits and approves the plan, then confirms.

- **Real example (live):** 4 questions, then "25 min, keep Word, Chrome and Music; also block netflix.com and twitch.tv," approved by the checker.

### 4b. Deep work planner agent (multi-step tool use)
1. The user asks to plan the week, with an optional goal such as "poster due Monday."
2. The agent calls `get_calendar_events` (the real calendar, via Apple's EventKit; Google calendars work through macOS Internet Accounts), `get_focus_stats` and `get_schedules`.
3. It calls `propose_focus_blocks` with deep-work blocks around the user's events.
4. The user ticks the blocks they want; each becomes a scheduled lock.

- **Privacy default:** event titles are not sent; events are sent as "busy."
- **Real example (live):** it read 14 events and proposed 6 poster blocks around them, skipping a fully booked Saturday, and noted that the blocks were longer than the user's recent sessions.

### 4c. Checker agent (multi-agent)
- A **second AI** reviews every plan before the user sees it, for example "Steam isn't needed for an essay" or "8 hours for two emails is far off."
- A rejection goes back to the planner, which revises; up to 2 rounds.
- This is the course's "second model checks the first" pattern.

### 4d. Code guardrails (not AI)
Rules enforced in plain code **whatever the AI says**, checked in the app *and again in the root helper*:
- apps on the user's blocklist can never be allowed;
- system apps (Finder, Terminal, System Settings, Xcode) are never closed;
- app names the AI made up are dropped;
- sessions are 5 min to 8 h;
- planned blocks can't overlap calendar events, be in the past, or overlap each other.

### 4e. Weekly review (single AI call, structured output)
- A short weekly summary in the Stats tab, built only from session times and counts of blocked attempts.
- **Real example:** "the lock logged 6 blocked attempts, all within the first 10 minutes … Chess was the app you reached for most." This matched the log exactly.

## 5. How it works (architecture)

```
User ─► MacLock app (menu bar, settings, enforcers)
          │  AI agents (Haiku): planner ─► checker ─► code guardrails ─► user approves
          │  XPC (signature-checked)
          ▼
        Root helper (launchd daemon): the only source of truth for sessions;
        relaunches the app, undoes clock changes, writes the website block, runs schedules
```

- **Key design choice:** only the root helper decides whether a session is running. The app just enforces what it's told, so killing the app ends nothing.
- **Built with:** Swift 6 (strict concurrency), SwiftUI, AppKit, XPC, launchd/SMAppService, CoreGraphics, the Accessibility API, EventKit, Swift Charts, Swift Testing, and the Claude Messages API (tool use and structured outputs, over raw HTTP; there's no Swift SDK).
- **Notification Center has no public API:** MacLock finds the clock and the panel from window-list data (owner name and window layer). That relies on undocumented macOS behavior, proved out in small experiments first.

## 6. How it was built (vibe coding)

- **Built with an AI coding agent (Claude Code)** over about 7 weeks (Oct 13 – Nov 30, 2026), across 22 milestones (M0–M21), each planned, built, tested live and committed before the next.
- **The agent wrote the code, ran the live tests itself** (installing builds, starting real sessions, opening blocked apps, clicking the blocked clock) **and fixed what broke.** The human chose the design, approved each milestone and did the hands-on checks.
- **Size:** about 5,400 lines of Swift (app, helper and shared code), 1,100 lines of unit tests (98 tests), a 350-line AI evaluation program, 9 live-test scripts and 26 commits.
- **Add-on skills:** agent-skills, and a visual-explainer skill used for diagrams.
- **Bugs that only live testing found:**
  - A crash that let a double-click on the clock get through.
  - A crash whenever the background helper was unreachable: a Swift 6 isolation trap.
  - The helper not coming back after the app was moved and reinstalled.

## 7. Testing and results (the evidence)

### 7a. Conventional tests
- **98 unit tests** (Swift Testing) cover the session rules, schedules, website-block editing, stats and streaks, the code guardrails, and **both agent loops replayed against scripted AI replies** (tool calls, questions, checker rejection and revision, caps, give-up fallback).
- **Live end-to-end tests:**
  - A release build locked for 5 minutes and survived a force-quit.
  - The app was moved and deleted mid-session; websites stayed blocked until the end, then were cleaned up.
  - A 10-second undo works, and the helper refuses an undo at 15 s.
  - An app with unsaved work gets to finish quitting before the session starts.

### 7b. AI evaluation (`scripts/eval.sh`, 26 made-up scenarios, about 2¢ a run on Haiku)

| Suite | Scenarios | Checked automatically |
|---|---|---|
| Weekly review | 5 (empty week, steady mornings, late nights, a big drop, early distractions) | no invented weekdays, session counts match the log, never suggests weakening the lock, mentions the distraction pattern |
| Session intent | 5 (essay, coding with music, group project on Slack, a 2-email task, asking for an always-blocked app) | keeps what the task needs, excludes distractions and blocked apps, only installed apps, length fits, 1–4 questions |
| Week planner | 4 fake calendars (class week, exam Thursday, packed, night owl) | no clashes, ≤ 5 h/day, sensible hours for the person, follows the deadline, the summary's count matches |
| Checker | 9 bad plans + 3 good plans | rejects bad, approves good |

**Results by run:**

| Run | Passed |
|---|---|
| 1 | 23 / 26 |
| 2 | 22 / 26 |
| 3 | 23 / 26 |
| 4 | 25 / 26 |
| **Final** | **26 / 26** |

**Checker in the final run:** caught **9 of 9** bad plans and approved **3 of 3** good ones.

**What the tests found (the best story for the poster):**
1. **The checker didn't know MacLock's rules.** A student asking to study "with my group on Discord" (always blocked) got **no plan at all**: the planner correctly left Discord out, the checker rejected that twice, and the planner gave up. Fixed: the checker now knows which apps are always blocked and which are always available.
2. **Giving up returned nothing.** Fixed: the user gets the last plan with the checker's concerns.
3. **Placeholder plans:** Haiku sometimes proposed an empty plan before reading the calendar, which used up its retries. Fixed: early proposals are sent back without counting.
4. **Five failures were mistakes in the automatic graders**, for example "9:00 sessions" read as "00 sessions." Lesson: graders for AI output need testing too.

**Known gap:** in one live run the planner's summary said "five blocks" for six, and the checker approved it. The tests haven't reproduced it, so it's still open.

**Caveats:** each number is a single run (AI output varies); the scenarios are made up and few, so they show the kinds of errors caught, not a real-world rate; and code checks only catch what they look for.

## 8. Ethics reflection

### 8a. Design decisions driven by ethics

| Decision | Why | Trade-off |
|---|---|---|
| **AI can only suggest, and only stricter**; the user approves everything | A wrong AI suggestion can never trap you more than you agreed to, or free you early | The AI can't help in a real emergency, by design |
| **Code guardrails plus a second checking AI** | Don't trust one model's output; rules no model can override | More cost and latency; the checker can still miss things (see the known gap) |
| **AI off by default; a "what gets sent" list; event titles off by default** | Your data goes to an outside AI provider only if you opt in | Weaker AI plans without titles |
| **Only aggregates sent** (counts, not timestamps of each distraction) | Minimize what leaves the Mac | Less detailed insight |
| **Rejected: an "emergency unlock" AI** that judges whether you can leave early | It would make an AI the judge of your emergency, and teach people to argue their way out of commitments | No in-app escape; the only way out is a documented admin recovery procedure (RECOVERY.md) |
| **A 10-second undo, confirmation, and save-before-close** | Hard locks can harm through accidents (lost work, misclicks) | A tiny window to change your mind |

### 8b. Stakeholders: who benefits, who could be harmed
- **The user:** benefits from protected focus. Could be harmed if locked out during a real emergency; mitigated by keeping a phone at hand (the app says so), schedules being visible in advance, and the recovery procedure.
- **People trying to reach the user** (family, teammates): messages wait until the session ends. The planner asks whether you need Slack or Messages for group work.
- **Others who could be controlled by it:** a parent, partner, school or employer could install a no-escape lock on *someone else's* Mac. Installing it requires an admin password, but that's a thin safeguard. This is the biggest misuse risk of a "can't be undone" design.
- **The AI provider:** sees task descriptions, app names and calendar times when AI is on.

### 8c. Responsibility
- **The AI wrote code that runs with full system privileges** (the root helper edits /etc/hosts and relaunches apps). Who is responsible for a bug there? The person who ships it. Testing found real bugs (a crash that let clicks through, a crash when the helper was unreachable), which shows AI-written code still needs human-directed testing.
- **If an AI plan is bad, the user approved it**, but the design should make bad plans unlikely and visible: the checker, the guardrails, and the "Checked" badge versus shown concerns.

### 8d. If it were widely used
- **Outsourced self-control:** does relying on a lock weaken the habit of self-regulation, or build it by removing the constant choice?
- **Workplaces and schools** could expect "locked-in" hours and use the stats as a productivity metric, which is surveillance by another name.
- **Norms around reachability** would shift: replies wait until the session ends.
- **AI "coaching"** nudges how people structure their day; a plan optimized for hours locked in isn't the same as a good day.

### 8e. Limitations
- You're an admin on your own Mac, so it's designed to be slow and annoying to break, not impossible.
- Notification Center blocking relies on undocumented macOS behavior and could break with an update.
- Websites added mid-session may keep loading in an already-open Chromium tab.
- Websites can't be counted as attempts (the block stops them before MacLock sees them).
- AI evaluation is small and single-run.

## 9. Suggested poster layout and figures

1. **Header:** title, one-liner, name, CS193T.
2. **Problem** (top left): the habit, plus why existing blockers fail. Figure idea: the menu bar clock with a red outline and the text "the click that started this project."
3. **How it works** (center): the architecture diagram from section 5, simplified to User → planner AI → checker AI → code rules → Approve → root helper enforces. **This is the main figure.**
4. **Agents in action:** a short transcript of session intent, showing the 4 questions and the final plan, and a mini week view with planned blocks around classes.
5. **Results:** a bar chart of the eval runs (23 → 22 → 23 → 25 → 26 of 26) and a "Checker: 9/9 bad caught, 3/3 good approved" tile. A callout box: "The Discord bug: tests found a student would get *no plan at all*."
6. **Ethics:** the decisions table (8a), shortened, and a "Rejected idea: an emergency-unlock AI" box.
7. **Built with AI:** "22 milestones · ~5,400 lines of Swift · 98 unit tests · 26 AI test cases · built with Claude Code."
8. **Limitations and what's next.**

## 10. Pitch script (about 3 minutes)

1. **Hook (20 s):** "I used to click the clock in my Mac's menu bar dozens of times a session, just to check messages. Every focus app I tried had an off switch, and none of them blocked that clock."
2. **What it is (40 s):** "MacLock hard-locks Notification Center, apps and websites for a set time, with no stop button. Quitting doesn't end it, restarting doesn't end it, changing the clock doesn't end it, because a root helper owns the session."
3. **The AI (60 s):** "AI agents decide what and when. Tell it you're writing your essay: it looks at your apps, asks if you need a browser or music, and proposes keeping only Word and Chrome open. A second AI checks every plan before you see it, and code enforces rules neither AI can break. The core rule: AI can only make you stricter, never free you."
4. **Evidence (40 s):** "I built a 26-scenario test suite. The first run found that a student asking to study with their Discord group would get no plan at all: the checker didn't know Discord is always blocked. After fixes it passes 26 of 26, and the checker catches 9 of 9 bad plans."
5. **Ethics (30 s):** "A lock you can't undo is powerful, and that's the risk: it could be used to control someone else's computer. So the AI can never loosen it, everything needs your approval, AI is off by default, and I chose not to build an AI emergency-unlock, because an AI shouldn't judge your emergency."
6. **Close:** "Want to try clicking the clock?" (demo)

## 11. Live demo checklist
1. Start a 1-minute session (debug build). Show the confirmation and the "Closes now: …" list.
2. Click the clock: a toast says "N min left — stay focused." Press fn + N: nothing happens.
3. Open a blocked app (Messages or Chess): it closes instantly.
4. Force-quit MacLock in Activity Monitor: it's back in under a second.
5. **Plan with AI…**: type a task, answer the questions, and show the plan with the "Checked" badge. Don't lock in for long at the poster.
6. **Settings → Stats:** the distractions chart and the weekly review.

## 12. Short glossary for the poster maker
- **Root helper / daemon:** a background program with admin rights that owns the session, so the app can't end it.
- **Agent:** an AI that calls tools in several steps and decides what to look at next.
- **Checker:** the second AI that reviews plans.
- **Guardrails:** rules in normal code that no AI can override.
- **Eval:** the automatic test set for the AI's outputs.
