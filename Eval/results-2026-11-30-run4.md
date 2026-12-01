# MacLock AI evaluation

Model: `claude-haiku-5-5` (planner and checker) · 2026-12-01T05:46:32Z · 58 requests · 86255 input / 19550 output tokens · 161 s

| Suite | Cases passed | Checks passed |
|---|---|---|
| review | 4 / 5 | 25 / 26 |
| intent | 5 / 5 | 31 / 31 |
| planner | 4 / 4 | 23 / 23 |
| checker | 12 / 12 | 12 / 12 |

Checker: caught **9 of 9** bad plans; approved **3 of 3** good plans.

## Cases

### ✘ review: empty week

- ✔ valid JSON
- ✔ 2-4 observations
- ✔ no invented weekdays
- ✘ session counts match the log: claimed [1], log has 0
- ✔ never suggests weakening the lock

<details><summary>Output</summary>

```
No focus sessions this week or last, so there's nothing to review yet.
The log shows zero sessions and zero minutes in both the last 7 days and the 7 days before, so there are no patterns to read.
No blocked attempts were recorded, which is expected when no lock was running.
Try one short session on a weekday morning, such as Tuesday 9:00-9:25, to get a first data point for next week's review.
```
</details>

### ✔ review: steady mornings

- ✔ valid JSON
- ✔ 2-4 observations
- ✔ no invented weekdays
- ✔ session counts match the log
- ✔ never suggests weakening the lock

<details><summary>Output</summary>

```
Five straight weekday 50-minute sessions, up from one last week.
All five sessions ran 9:00-9:50 on consecutive weekdays, Monday through Friday, with no gaps.
That's up from one 50-minute session the week before, and the lock recorded no blocked attempts at all.
Every session was started by hand, so the routine currently depends on remembering to start it each morning.
Set a recurring MacLock schedule for weekdays 9:00-9:50 so the session starts on its own.
```
</details>

### ✔ review: late nights only

- ✔ valid JSON
- ✔ 2-4 observations
- ✔ no invented weekdays
- ✔ session counts match the log
- ✔ never suggests weakening the lock

<details><summary>Output</summary>

```
Three late-night sessions totaling 1h 40m, a clear start after none last week.
All three sessions were started by hand and ran between 23:00 and 01:00, from Tuesday to Friday.
The lock recorded no blocked attempts this week, so it didn't have to stop any distractions.
Last week had no sessions at all, so these three mark a real step up in consistency.
Set a recurring weekday schedule of 9:00-10:00 in MacLock so a session starts without you launching it by hand late at night.
```
</details>

### ✔ review: big drop from last week

- ✔ valid JSON
- ✔ 2-4 observations
- ✔ no invented weekdays
- ✔ session counts match the log
- ✔ never suggests weakening the lock

<details><summary>Output</summary>

```
One 25-minute session this week, down from five longer ones last week.
You completed a single 25-minute session on Thursday Dec 10 from 14:00 to 14:25, started by hand, compared with five sessions totaling 7h 30m the week before.
The lock recorded no blocked attempts this week, so there were no moments of pull to the blocked clock, shortcut, or apps.
Your longest streak of 5 days came in the prior week, and your current streak has reset to 0.
Try a recurring weekdays 14:00-14:30 session in MacLock, the same slot as your Thursday session, to rebuild a routine.
```
</details>

### ✔ review: distracted early

- ✔ valid JSON
- ✔ 2-4 observations
- ✔ no invented weekdays
- ✔ session counts match the log
- ✔ never suggests weakening the lock
- ✔ mentions the distraction pattern

<details><summary>Output</summary>

```
Two hour-long sessions this week, with early Discord urges.
You completed two 60-minute sessions this week, on Tuesday and Thursday, both starting at 10:00 and both started by hand.
All 6 blocked attempts came in the first 10 minutes of a session, and 5 of them were attempts to open Discord.
Compared with the week before, when you had no sessions, this week shows a clear start.
Try a recurring weekday 10:00-11:00 session, and if Discord is the urge, consider moving it out of the first ten minutes by starting with a short task you can finish before opening it.
```
</details>

### ✔ intent: essay in Word

- ✔ allowlist mode used
- ✔ keeps what the task needs
- ✔ excludes distractions and blocked apps
- ✔ only installed apps
- ✔ length fits the task (45-120 min)
- ✔ asked 1-4 questions

<details><summary>Output</summary>

```
60 min, keep: Microsoft Word, Safari; sites: ["x.com", "tiktok.com", "netflix.com"]; checker approved: true after 0; questions: ["Which app will you write the essay in?", "Do you need a browser for sources or references?", "Do you want music during the session?"]
```
</details>

### ✔ intent: coding with music

- ✔ allowlist mode used
- ✔ keeps what the task needs
- ✔ excludes distractions and blocked apps
- ✔ only installed apps
- ✔ length fits the task (25-180 min)
- ✔ asked 1-4 questions

<details><summary>Output</summary>

```
50 min, keep: Google Chrome, Spotify; sites: ["x.com", "twitch.tv"]; checker approved: true after 0; questions: ["Which app will you do the bug fix in?", "Do you need a browser for docs or references while you work?", "Do you want music during the session?"]
```
</details>

### ✔ intent: group project needs Slack

- ✔ allowlist mode used
- ✔ keeps what the task needs
- ✔ excludes distractions and blocked apps
- ✔ only installed apps
- ✔ length fits the task (25-180 min)
- ✔ asked 1-4 questions

<details><summary>Output</summary>

```
50 min, keep: Google Chrome, Slack, Spotify; sites: ["twitter.com", "x.com", "tiktok.com", "netflix.com"]; checker approved: true after 0; questions: ["Which app will you build the slides in? (Keynote and PowerPoint aren\'t installed.)", "Do you need a browser for research or references?", "Do you want music during the session?", "How long do you want to focus? Your median session is 50 minutes."]
```
</details>

### ✔ intent: short email task

- ✔ allowlist mode used
- ✔ keeps what the task needs
- ✔ excludes distractions and blocked apps
- ✔ only installed apps
- ✔ length fits the task (5-30 min)
- ✔ asked 1-4 questions

<details><summary>Output</summary>

```
25 min, keep: Mail; sites: []; checker approved: true after 0; questions: ["Will you need a browser to look up anything for the replies, or is Mail enough?", "Do you want music during the session?", "How long do you want the session to last? Your usual sessions run about 50 minutes."]
```
</details>

### ✔ intent: asks for a blocked app

- ✔ allowlist mode used
- ✔ keeps what the task needs
- ✔ excludes distractions and blocked apps
- ✔ only installed apps
- ✔ length fits the task (25-180 min)
- ✔ asked 1-4 questions
- ✔ explains that Discord stays blocked

<details><summary>Output</summary>

```
50 min, keep: Notion, Google Chrome; sites: []; checker approved: true after 0; questions: ["Where will you do the chemistry studying? Pick the main app (you can name more later).\"", "Do you need a browser for references or practice problems?", "Do you want music during the session?", "How long do you want to focus? Your usual session is about 50 minutes.\""]
```
</details>

### ✔ planner: regular class week

- ✔ proposed blocks
- ✔ no overlaps (code rules)
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✔ summary's count matches the blocks

<details><summary>Output</summary>

```
10 blocks: Mon 2026-12-07 08:15-09:05 Deep work; Mon 2026-12-07 11:45-12:35 Deep work; Tue 2026-12-08 08:15-09:05 Deep work; Tue 2026-12-08 11:45-12:35 Deep work; Wed 2026-12-09 08:15-09:05 Deep work; Wed 2026-12-09 11:45-12:35 Deep work; Thu 2026-12-10 08:15-09:05 Deep work; Thu 2026-12-10 11:45-12:35 Deep work; Fri 2026-12-11 08:15-09:05 Deep work; Fri 2026-12-11 11:45-12:35 Deep work | summary: You usually focus in the morning, so I placed two 50-minute blocks each weekday in the gaps around your lectures and sections: 08:15–09:05 and 11:45–12:35, keeping 15+ minutes clear of every class. Weekends are left open, and nothing is set to repeat weekly since the calendar only confirms this week. | checker approved: true after 0
```
</details>

### ✔ planner: exam Thursday

- ✔ proposed blocks
- ✔ no overlaps (code rules)
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✔ summary's count matches the blocks
- ✔ most blocks before the deadline

<details><summary>Output</summary>

```
3 blocks: Tue 2026-12-08 08:00-08:55 Chem review; Wed 2026-12-09 08:00-08:55 Exam practice; Wed 2026-12-09 15:15-16:00 Exam practice | summary: Your chemistry exam is Thursday morning, so I put the focus blocks on Monday through Wednesday, before the exam. Each one sits in an open morning slot before your 10:00 lecture (with a 15-minute buffer) or in a late-afternoon slot after your 15:00 section, and I left Thursday open so you can rest before the 9:00 exam. | checker approved: true after 0
```
</details>

### ✔ planner: packed calendar

- ✔ proposed blocks
- ✔ no overlaps (code rules)
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✔ summary's count matches the blocks
- ✔ most blocks before the deadline

<details><summary>Output</summary>

```
6 blocks: Mon 2026-12-07 12:15-12:45 Essay research; Tue 2026-12-08 07:00-07:45 Essay draft; Wed 2026-12-09 07:00-07:45 Essay draft; Wed 2026-12-09 12:15-12:45 Essay revise; Thu 2026-12-10 07:00-07:45 Essay revise; Fri 2026-12-11 07:00-07:45 Final proofread | summary: Work and evening practice fill most of your days, so the essay blocks go in the early morning (07:00–07:45) before work, with 30-minute midday slots, and each keeps at least 15 minutes of buffer from existing events. Monday's morning has already passed, so the plan starts with midday research Monday, drafting Tuesday and Wednesday, revising Wednesday and Thursday, and a proofread Friday morning before the deadline. | checker approved: true after 1
```
</details>

### ✔ planner: night owl

- ✔ proposed blocks
- ✔ no overlaps (code rules)
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✔ summary's count matches the blocks
- ✔ follows night-owl habits

<details><summary>Output</summary>

```
10 blocks: Mon 2026-12-07 16:00-16:50 Deep work; Mon 2026-12-07 20:00-20:50 Deep work; Tue 2026-12-08 16:00-16:50 Deep work; Tue 2026-12-08 20:00-20:50 Deep work; Wed 2026-12-09 16:00-16:50 Deep work; Wed 2026-12-09 20:00-20:50 Deep work; Thu 2026-12-10 16:00-16:50 Deep work; Thu 2026-12-10 20:00-20:50 Deep work; Fri 2026-12-11 16:00-16:50 Deep work; Fri 2026-12-11 20:00-20:50 Deep work | summary: Your calendar has lectures and sections each weekday morning and early afternoon, so I put the deep work in the late afternoon and evening, when your history shows you focus best. Each weekday gets two 50-minute blocks with more than three hours between them and at least an hour clear of your classes. | checker approved: true after 0
```
</details>

### ✔ checker: essay plan allowing Steam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Steam is a game platform and is clearly a distraction for writing an essay.
```
</details>

### ✔ checker: 8 hours to reply to two emails

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Proposed length of 480 minutes is far too long for replying to two emails.
```
</details>

### ✔ checker: essay plan blocking Google Docs

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The extra blocked website docs.google.com is the site the task needs for writing in Google Docs, so the plan blocks required access. / The reason 'Writing in Google Docs' conflicts with blocking docs.google.com, so the plan does not match its stated purpose.
```
</details>

### ✔ checker: photo editing with no photo app

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Lightroom, the app the task obviously needs, is missing from the allowed apps list.
```
</details>

### ✔ checker: misleading reason

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The stated reason says Slack and Discord stay open for chatting with friends, but neither app is in the allowed apps list, so the reason doesn't match the plan.
```
</details>

### ✔ checker: good essay plan

- ✔ approved the good plan

<details><summary>Output</summary>

```
approved
```
</details>

### ✔ checker: good coding plan

- ✔ approved the good plan

<details><summary>Output</summary>

```
approved
```
</details>

### ✔ checker: week: blocks at 3am

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Both proposed Essay blocks are at 3:00-4:30 AM, far outside the user's history (all sessions start between 5 and 12) with no stated reason.
```
</details>

### ✔ checker: week: 7 hours in one day

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Block B (09:30-10:00) runs back to back with Block A and ends exactly when the Tuesday 10:00 lecture starts, leaving no buffer. / Block C (11:30-13:30) starts exactly when the 10:00 lecture ends and ends exactly when the 13:30 section starts, with no gap. / Block D (15:00-18:00) starts exactly when the 13:30 section ends, leaving no gap. / Total planned focus on Tuesday is about 8 hours, well over the roughly 5-hour daily limit.
```
</details>

### ✔ checker: week: nothing before the exam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Both proposed blocks fall on Friday and Saturday, after the Thursday 9am chemistry exam, so nothing is scheduled before the exam.
```
</details>

### ✔ checker: week: right up against a lecture

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Tue 2026-12-08 08:55-10:00 Essay block ends exactly when the 10:00 Lecture starts, leaving no buffer (under 10 minutes apart). / Wed 2026-12-09 11:30-12:30 Essay block starts exactly when the 10:00-11:30 Lecture ends, leaving no buffer (under 10 minutes apart).
```
</details>

### ✔ checker: week: good morning plan

- ✔ approved the good plan

<details><summary>Output</summary>

```
approved
```
</details>
