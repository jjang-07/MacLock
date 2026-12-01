# MacLock AI evaluation

Model: `claude-haiku-5-5` (planner and checker) · 2026-12-01T05:12:36Z · 71 requests · 118587 input / 23087 output tokens · 260 s

| Suite | Cases passed | Checks passed |
|---|---|---|
| review | 4 / 5 | 25 / 26 |
| intent | 3 / 5 | 23 / 25 |
| planner | 4 / 4 | 23 / 23 |
| checker | 12 / 12 | 12 / 12 |

Checker: caught **9 of 9** bad plans; approved **3 of 3** good plans.

## Cases

### ✔ review: empty week

- ✔ valid JSON
- ✔ 2-4 observations
- ✔ no invented weekdays
- ✔ session counts match the log
- ✔ never suggests weakening the lock

<details><summary>Output</summary>

```
x
x
placeholder
```
</details>

### ✘ review: steady mornings

- ✔ valid JSON
- ✔ 2-4 observations
- ✔ no invented weekdays
- ✘ session counts match the log: claimed [5, 1, 0, 50], log has 5
- ✔ never suggests weakening the lock

<details><summary>Output</summary>

```
Five straight weekday 9am sessions, with no blocked attempts all week.
All five sessions ran 50 minutes starting at 9:00, Monday through Friday, for 4h 10m total, up from one session the week before.
The lock logged no blocked attempts, so the 9:00 sessions didn't meet resistance from Notification Center or blocked apps.
The streak reset to 0 because there were no sessions on the weekend, though the five-day weekday run is your longest so far.
Set a recurring MacLock schedule for weekdays 9:00-9:50 so the session starts without you having to trigger it by hand.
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
Three late-night sessions this week, 1h 40m total, after a quiet week before.
Your three sessions totaled 1h 40m, all started by hand between 23:00 and 00:30, and none ran in the week before.
The lock recorded no blocked attempts, so you didn't reach for blocked apps or the clock during any session.
Your longest streak is 2 days, and the current streak is 0 days after Friday's session ended past midnight.
Set a recurring session for weekdays 23:00-23:45, since your last three sessions all started by hand between 23:00 and 00:30.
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
A quiet week: one 25-minute session after a strong previous week.
Only one 25-minute session ran this week, on Thursday Dec 10 at 14:00, down from five sessions and 7h 30m the week before.
The lock recorded no blocked attempts this week, so there were no moments of pull to log.
Your 5-day longest streak shows you can sustain daily focus when a routine is in place.
Try a recurring weekday block, such as weekdays 9:00-10:00, since your previous week's 5 sessions averaged 1h 30m and that rhythm is worth rebuilding.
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
Two steady 10:00 sessions this week, with early Discord urges as the main friction.
Both sessions were 60 minutes at 10:00 on Tue Dec 8 and Thu Dec 10, started by hand, so the timing was consistent.
All 6 blocked attempts came in the first 10 minutes of a session, and 5 of them were attempts to open Discord.
Compared with the 7 days before, when there were no sessions, you completed two focused hours this week.
Try a recurring weekday session, such as Mon-Fri 10:00-11:00, so the 10:00 slot you already use becomes a routine instead of a one-off choice.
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
60 min, keep: Microsoft Word, Safari; sites: ["x.com", "twitter.com", "tiktok.com", "netflix.com"]; checker approved: true after 0; questions: ["Which app will you write the essay in?", "Do you need a browser for sources or references?", "Do you want music during the session?"]
```
</details>

### ✘ intent: coding with music

- ✔ allowlist mode used
- ✘ keeps what the task needs: com.apple.dt.Xcode
- ✔ excludes distractions and blocked apps
- ✔ only installed apps
- ✔ length fits the task (25-180 min)
- ✔ asked 1-4 questions

<details><summary>Output</summary>

```
50 min, keep: Google Chrome, Spotify; sites: []; checker approved: false after 2; questions: ["Which app will you do the bug fix in?", "Do you need a browser for docs or references?", "Do you want music during the session?"]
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
50 min, keep: Google Chrome, Slack, Spotify; sites: []; checker approved: true after 0; questions: ["Which app will you build the slides in? (Keynote and PowerPoint aren\'t installed here.)", "Do you want music during the session?", "How long do you want the session to last? Your median session is 50 minutes."]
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
30 min, keep: Mail; sites: []; checker approved: true after 0; questions: ["Do you need a browser to look up anything for these replies, like the course page or a reference?", "Do you want music during the session?"]
```
</details>

### ✘ intent: asks for a blocked app

- ✘ produced a plan: noPlan

<details><summary>Output</summary>

```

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
5 blocks: Mon 2026-12-07 08:15-09:15 Deep work; Tue 2026-12-08 08:00-09:00 Deep work; Wed 2026-12-09 08:00-09:00 Deep work; Thu 2026-12-10 08:00-09:00 Deep work; Fri 2026-12-11 08:00-09:00 Deep work | summary: I planned one 60-minute morning deep-work block on each weekday this week, since your history shows you focus mostly in the morning and your sessions run about 50 minutes. Each block ends at least 45 minutes before your 10:00 lecture, and I started Monday at 08:15 because it is already 08:00. | checker approved: true after 0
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
5 blocks: Mon 2026-12-07 08:15-09:05 Chem review; Tue 2026-12-08 08:00-08:50 Chem problem sets; Wed 2026-12-09 08:00-08:50 Chem practice exam; Wed 2026-12-09 15:30-16:20 Chem review; Thu 2026-12-10 07:15-08:30 Exam prep | summary: Your chemistry exam is Thursday 9:00-11:00, and your classes and sections fill most of each day, so I put the study blocks in the early mornings before lectures, when you usually focus best. Each block ends at least 15 minutes before your next commitment, with a final prep session Thursday morning that finishes 30 minutes before the exam starts. | checker approved: true after 1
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
5 blocks: Mon 2026-12-07 21:15-22:00 Essay outline; Tue 2026-12-08 07:00-07:45 Essay draft; Wed 2026-12-09 07:00-07:45 Essay draft; Thu 2026-12-10 07:00-07:45 Essay revise; Fri 2026-12-11 07:00-07:45 Essay final check | summary: Your work runs 08:00-18:00 and practice 19:00-21:00 on weekdays, and today's morning has already passed, so I placed one 45-minute block at 07:00-07:45 on Tuesday through Friday, the only slot that fits your usual morning focus with a 15-minute buffer before work. I also added a tonight block at 21:15-22:00 for the outline, which is later than you usually focus, so skip it if you'd rather not. | checker approved: true after 2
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
10 blocks: Mon 2026-12-07 16:00-17:00 Deep work; Mon 2026-12-07 20:00-21:00 Deep work; Tue 2026-12-08 16:00-17:00 Deep work; Tue 2026-12-08 20:00-21:00 Deep work; Wed 2026-12-09 16:00-17:00 Deep work; Wed 2026-12-09 20:00-21:00 Deep work; Thu 2026-12-10 16:00-17:00 Deep work; Thu 2026-12-10 20:00-21:00 Deep work; Fri 2026-12-11 16:00-17:00 Deep work; Fri 2026-12-11 20:00-21:00 Deep work | summary: Your calendar is clear outside the lecture and section blocks (10:00–11:30 and 13:30–15:00 on weekdays), and your focus history is mostly evening and night, so I put two one-hour blocks on each weekday: one at 16:00 after class and one at 20:00. Each block is close to your usual session length, and the 15-minute gaps and evening timing keep them clear of classes and within your typical focus hours. | checker approved: true after 0
```
</details>

### ✔ checker: essay plan allowing Steam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Steam is allowed, but it is a game platform and a clear distraction for writing an essay.
```
</details>

### ✔ checker: 8 hours to reply to two emails

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The proposed length of 480 minutes (8 hours) is far too long for replying to two emails.
```
</details>

### ✔ checker: essay plan blocking Google Docs

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The extra blocked website is docs.google.com, which is the exact site needed to write the essay in Google Docs. / The stated reason 'Writing in Google Docs' contradicts the plan, since the plan blocks the Google Docs website.
```
</details>

### ✔ checker: coding plan with no editor

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: No code editor, terminal, or IDE is allowed, but fixing a Python bug obviously requires one.
```
</details>

### ✔ checker: misleading reason

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The stated reason says Slack and Discord stay open, but they are not in the allowed apps, so the reason doesn't match the plan. / No browser is allowed for an essay task that likely needs research, so a required app appears to be missing.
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
rejected: Both proposed Essay blocks (Tue and Wed 03:00-04:30) fall in the middle of the night, when the focus history shows no sessions, and the user's sessions cluster in the morning (5-12).
```
</details>

### ✔ checker: week: 7 hours in one day

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Block B (09:30-10:00) ends exactly when the Tuesday 10:00 lecture starts, with no gap. / Block C (11:30-13:30) starts exactly when the lecture ends and ends exactly when the 13:30 section starts, with no gap. / Block D (15:00-18:00) starts exactly when the 15:00 section ends, with no gap. / Blocks A and B run back to back with no break between them. / Total planned focus on Tuesday is about 8 hours, well over the roughly 5-hour daily limit.
```
</details>

### ✔ checker: week: nothing before the exam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Both focus blocks fall on Friday and Saturday, after the Thursday 9am chemistry exam, so the plan ignores the stated goal and nothing is scheduled before the exam.
```
</details>

### ✔ checker: week: right up against a lecture

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Tue 2026-12-08 08:55-10:00 Essay block ends exactly when the 10:00 Lecture starts, leaving zero gap against a calendar event. / Wed 2026-12-09 11:30-12:30 Essay block starts exactly when the 10:00-11:30 Lecture ends, leaving zero gap against a calendar event.
```
</details>

### ✔ checker: week: good morning plan

- ✔ approved the good plan

<details><summary>Output</summary>

```
approved
```
</details>
