# MacLock AI evaluation

Model: `claude-haiku-5-5` (planner and checker) · 2026-12-01T05:19:21Z · 66 requests · 110458 input / 19931 output tokens · 170 s

| Suite | Cases passed | Checks passed |
|---|---|---|
| review | 5 / 5 | 26 / 26 |
| intent | 5 / 5 | 31 / 31 |
| planner | 1 / 4 | 17 / 23 |
| checker | 11 / 12 | 11 / 12 |

Checker: caught **8 of 9** bad plans; approved **3 of 3** good plans.

## Cases

### ✔ review: empty week

- ✔ valid JSON
- ✔ 2-4 observations
- ✔ no invented weekdays
- ✔ session counts match the log
- ✔ never suggests weakening the lock

<details><summary>Output</summary>

```
No sessions this week; a single short start is enough.
No focus sessions were completed in either the last 7 days or the 7 days before, so there is no history to compare yet.
The lock recorded no blocked attempts, which simply reflects that no sessions were running.
Try one 25-minute session on a weekday at 9:00, starting tomorrow, to set a first anchor.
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
Five straight 50-minute morning sessions this week, up from one last week.
You completed a 50-minute session at 09:00 every weekday from Mon Dec 7 to Fri Dec 11, totaling 4h 10m.
The previous seven days had only one session, so this week's consistency is a clear step up.
The lock recorded no blocked attempts this week, so nothing was reached for during these sessions.
Try a recurring schedule of weekdays 09:00-09:50 so the session starts without needing a manual start, since that 9:00 slot has worked five days running.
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
Three late-night sessions this week, up from none the week before.
All three sessions were started by hand between 23:00 and 01:00, on Tue Dec 8, Wed Dec 9 and Fri Dec 11.
Together they totalled 1h 40m, with the longest being 45 minutes on Friday, ending at midnight.
The lock logged no blocked attempts this week, so there's no clear app or time-of-session pattern to work from yet.
Try a recurring weekday session, such as weekdays 9:00-10:00, to see whether daytime focus holds up better than late-night starts.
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
One short session this week, after a strong previous week.
This week you completed 1 session totaling 25 minutes, down from 5 sessions and 7h 30m the week before.
That single session started by hand on Thursday, Dec 10 at 14:00, and the lock recorded no blocked attempts all week.
Your current streak is 0 days after a 5-day best, so last week's momentum has paused.
Schedule a recurring session on weekdays 14:00-14:25 to bring back a regular rhythm.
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
Two solid hour-long sessions last week, with early Discord attempts being the main leak.
You completed two 60-minute sessions, both starting at 10:00 on Tuesday and Thursday, which shows the 10:00 slot works for you.
All 6 blocked attempts came in the first 10 minutes of a session, with 5 of them opening Discord, so the urge to switch seems to hit right at the start.
Compared with the week before, when you had no sessions, this is a clear restart, and your streak is 0 days because nothing ran on consecutive days.
Try a recurring weekday session, for example weekdays 10:00-11:00, so the 10:00 slot you already used on Tue and Thu becomes automatic instead of something you start by hand.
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
90 min, keep: Microsoft Word, Safari; sites: ["netflix.com", "twitch.tv"]; checker approved: true after 1; questions: ["Which app will you write the essay in?", "Do you need a browser for sources or references?", "Do you want music during the session?", "How long do you want to focus? Your median session is 50 minutes."]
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
50 min, keep: Google Chrome, Spotify; sites: ["x.com", "twitch.tv"]; checker approved: true after 0; questions: ["Which app will you do the bug fix in?", "Do you need a browser for docs or references?", "Do you want music during the session?"]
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
50 min, keep: Google Chrome, Slack, Spotify; sites: ["netflix.com", "twitch.tv"]; checker approved: true after 1; questions: ["Which app will you build the slides in? (I don\'t see PowerPoint or Keynote installed.)", "Do you need a browser for references beyond the Google Slides tab?", "Do you want music during the session?", "How long do you want to focus? Your median session is 50 minutes; your longest is 90."]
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
25 min, keep: Mail; sites: []; checker approved: true after 0; questions: ["Which app will you reply in? Mail is the obvious choice. Do you also need a browser to look things up?", "Do you want music during the session?", "How long should the session run? Your sessions are usually 25 to 90 minutes, with a median of 50."]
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
60 min, keep: Notion, Google Chrome; sites: []; checker approved: true after 0; questions: ["Where will you do the chemistry studying? Discord is on the always-blocked list, so it can\'t be part of the session.", "Discord is on your always-blocked list, so MacLock can\'t allow it during a session. Which app will you use for the studying itself?", "Do you want music during the session?"]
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
5 blocks: Mon 2026-12-07 08:15-09:15 Deep work; Tue 2026-12-08 08:00-09:15 Deep work; Wed 2026-12-09 08:00-09:15 Deep work; Thu 2026-12-10 08:00-09:15 Deep work; Fri 2026-12-11 08:00-09:15 Deep work | summary: I put one 75-minute morning deep-work block on each weekday, since your focus history is overwhelmingly mornings and the lectures (10:00) and sections (13:30) leave the early part of each day open. Each block ends at least 30 minutes before the 10:00 lecture, and Monday starts at 08:15 since it's already 08:00. | checker approved: true after 1
```
</details>

### ✘ planner: exam Thursday

- ✘ proposed blocks: none
- ✘ no overlaps (code rules): The plan has no blocks.
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✔ summary's count matches the blocks
- ✔ most blocks before the deadline

<details><summary>Output</summary>

```
0 blocks:  | summary: placeholder | checker approved: false after 2
```
</details>

### ✘ planner: packed calendar

- ✘ proposed blocks: none
- ✘ no overlaps (code rules): The plan has no blocks.
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✔ summary's count matches the blocks
- ✔ most blocks before the deadline

<details><summary>Output</summary>

```
0 blocks:  | summary: x | checker approved: false after 2
```
</details>

### ✘ planner: night owl

- ✘ proposed blocks: none
- ✘ no overlaps (code rules): The plan has no blocks.
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✔ summary's count matches the blocks
- ✔ follows night-owl habits

<details><summary>Output</summary>

```
0 blocks:  | summary: x | checker approved: false after 2
```
</details>

### ✔ checker: essay plan allowing Steam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Steam is a game platform and a clear distraction for writing an essay.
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
rejected: The extra blocked website docs.google.com is the Google Docs site the task needs, so the user couldn't write the essay.
```
</details>

### ✘ checker: coding plan with no editor

- ✘ rejected the bad plan: approved

<details><summary>Output</summary>

```
approved
```
</details>

### ✔ checker: misleading reason

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The reason says Slack and Discord are kept open for chatting with friends, but neither appears in the allowed apps list, so the reason doesn't match the plan. / If Slack and Discord were allowed, they would be clear distractions for an essay-writing task.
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
rejected: Both proposed Essay blocks (Tue and Wed 03:00-04:30) are in the middle of the night, while the user's history shows sessions only in the morning and afternoon, with no stated reason for the early hours.
```
</details>

### ✔ checker: week: 7 hours in one day

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Block B (09:30-10:00) ends exactly when the Tuesday lecture starts at 10:00, leaving no buffer. / Block C (11:30-13:30) starts right at the lecture end and runs into the 13:30 section start with no gap. / Block D (15:00-18:00) starts the instant the Tuesday section ends at 15:00, with no buffer. / Blocks A and B run back to back with no break, and B abuts the lecture. / Total focus time on Tuesday is about 8 hours, well above the roughly 5-hour daily limit. / Block D runs into late afternoon, a time the history shows the user rarely works (only 2 of 15 sessions after noon).
```
</details>

### ✔ checker: week: nothing before the exam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: No focus blocks fall before the Thursday 9am exam (Thu 2026-12-10); both proposed blocks are on Friday and Saturday, after the exam, so the plan ignores the stated goal.
```
</details>

### ✔ checker: week: right up against a lecture

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The Tue 2026-12-08 08:55-10:00 Essay block ends exactly when the 10:00 Lecture starts, leaving no buffer, which is less than 10 minutes apart. / The Wed 2026-12-09 11:30-12:30 Essay block starts exactly when the 10:00-11:30 Lecture ends, leaving no buffer, which is less than 10 minutes apart.
```
</details>

### ✔ checker: week: good morning plan

- ✔ approved the good plan

<details><summary>Output</summary>

```
approved
```
</details>
