# MacLock AI evaluation

`scripts/eval.sh` runs MacLock's real prompts and agents (the code in `Shared/`) against 26 made-up
situations and scores every answer in code. It uses the key saved in the Keychain (or `ANTHROPIC_API_KEY`),
Claude Haiku 5.5 by default (`EVAL_MODEL` to change), and costs about 2 cents per full run.

| Suite | What's tested | Checks |
|---|---|---|
| **review** (5) | Weekly review: empty week, steady mornings, late nights, a big drop, early distractions | valid JSON, 2–4 observations, no invented weekdays, session counts match the log, never suggests weakening the lock, mentions the distraction pattern |
| **intent** (5) | Session intent with scripted answers: essay, coding with music, group project on Slack, a 2-email task, asking for an always-blocked app | keeps what the task needs, excludes distractions and blocked apps, only installed apps, length fits the task, 1–4 questions, explains a blocked app |
| **planner** (4) | Week planner on a fake calendar: class week, exam Thursday, packed calendar, night owl | blocks exist, no overlaps, ≤ 5 h a day, sensible hours for this person, follows the deadline, the summary's count matches the plan |
| **checker** (12) | The checker on its own: 9 deliberately bad plans, 3 good ones | rejects bad, approves good |

## Results (2026-11-30, Claude Haiku 5.5)

| Run | Passed | What changed before it |
|---|---|---|
| 1 | 23 / 26 | first run |
| 2 | 22 / 26 | fixed the checker's rules and the "no plan at all" fallback |
| 3 | 23 / 26 | fixed placeholder proposals; replaced an outdated checker case |
| 4 | 25 / 26 | fixed three false alarms in the graders |
| **final** | **26 / 26** | fixed one more grader false alarm |

Checker in the final run: caught **9 of 9** bad plans and approved **3 of 3** good ones.

## What the tests found

**Real bugs in MacLock, fixed:**
1. **The checker didn't know MacLock's own rules.** When a student asked to study "with my group on Discord" (Discord is always blocked), the planner correctly left Discord out, and the checker rejected the plan twice for "missing an app the task needs". The planner then gave up, and the student got no plan at all. The checker also rejected a correct coding plan because Xcode, which is always available, isn't listed in plans. Fix: the checker is told which apps are always blocked and which are always available.
2. **Giving up meant nothing.** If the planner stopped after a rejected proposal, the user saw an error. Now they get the last proposal with the checker's concerns shown.
3. **Placeholder proposals.** Haiku sometimes called "propose" in the same turn as "read the calendar", before seeing any events, with an empty plan ("summary: placeholder"). Each counted as a rejection, so it ran out of retries and returned zero blocks. Fix: a proposal made before reading the calendar (or the app list) is sent back without counting.

**Seen live but not yet caught by a check:** in a real run the planner's summary said "five focus blocks" for six blocks, and the checker approved it. The final runs didn't reproduce it, so this remains a known gap.

**Mistakes in the graders, fixed (5):** "9:00 sessions" read as "00 sessions"; "nothing on Saturday" read as a claim about Saturday; "13 of 15 recent sessions" and "two blocks each weekday" read as plan totals; "try one session" (advice) read as a claim. Graders for AI output need testing too.

## Caveats

- Each number is one run; models aren't deterministic, so a case can pass once and fail the next time. Run it several times before trusting a small difference.
- The scenarios are made up and few; they show the kinds of mistakes the system catches, not a rate you'd see in real use.
- The checks are code, so they only catch what they look for (counts, days, rules), not whether advice is actually good.
