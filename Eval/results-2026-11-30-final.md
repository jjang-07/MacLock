# MacLock AI evaluation

Model: `claude-haiku-5-5` (planner and checker) · 2026-12-01T05:53:04Z · 62 requests · 93198 input / 18944 output tokens · 150 s

| Suite | Cases passed | Checks passed |
|---|---|---|
| review | 5 / 5 | 26 / 26 |
| intent | 5 / 5 | 31 / 31 |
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
No focus sessions this week or the week before, so a fresh start is open.
The log shows zero completed sessions in the last 7 days and zero in the 7 days before, so there is no pattern to read yet.
No blocked attempts were recorded, which is expected since no session was running to block anything.
Try one 25-minute session on a weekday morning, such as Tuesday 9:00-9:25, to get a first data point.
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
Five straight weekday morning sessions, up from one, with no blocked attempts.
All five sessions ran 9:00-9:50 on consecutive weekdays, Mon Dec 7 through Fri Dec 11, for 4h 10m total.
The lock blocked nothing this week: no blocked clock clicks, fn+N presses, or app attempts were recorded.
That is up from one 50-minute session the week before, and your 5-day longest streak is the best run in this log.
Set a recurring schedule for weekdays 9:00-9:50 so the session starts without you having to begin it by hand.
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
Three late-night sessions, 1h 40m, up from none last week.
All three sessions were started by hand between 23:00 and 01:00, and none were scheduled.
The sessions ran 25, 30 and 45 minutes, and the lock recorded no blocked attempts all week.
Last week had no sessions, and your current streak is 0 days against a longest of 2.
Try a recurring weekday session, such as weekdays 21:00-21:45, to see whether an earlier start helps the streak last.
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
A quiet week: one 25-minute session after five longer ones.
You completed one 25-minute session this week, on Thursday Dec 10 from 14:00 to 14:25, and you started it by hand.
Last week you completed five sessions totalling 7h 30m, so this week's focus time dropped sharply from that pace.
The lock recorded no blocked attempts this week, so nothing was tempting you away from the sessions you did run.
Try a recurring weekday session on Tuesday through Thursday, 9:00-11:00, to rebuild the routine you had last week.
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
Two hour-long sessions this week, with early Discord reaches to watch.
You completed two 60-minute sessions this week, on Tuesday and Thursday, both starting at 10:00 and both started by hand.
All 6 blocked attempts came in the first 10 minutes of a session, and 5 of them were attempts to open Discord.
Compared with the week before, when you had no sessions, this week shows a clear start.
Try a recurring weekday 10:00-11:00 session, since your two sessions already landed at that time, so you don't have to start one by hand.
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
90 min, keep: Microsoft Word, Safari; sites: ["x.com", "twitter.com", "tiktok.com"]; checker approved: true after 1; questions: ["Which app will you write the essay in?", "Do you need a browser for sources or references?", "Do you want music during the session?", "How long do you want to focus? Your median session is 50 minutes.\""]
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
50 min, keep: Google Chrome, Spotify; sites: []; checker approved: true after 0; questions: ["Which apps will you use for the login fix?", "Do you need a browser for docs or references?", "Do you want music during the session?"]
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
50 min, keep: Google Chrome, Slack, Spotify; sites: ["twitch.tv", "netflix.com"]; checker approved: true after 0; questions: ["Which app will you build the slides in? (I don\'t see PowerPoint or Keynote installed.)", "Do you need to look up references or research while you work? If yes, which browser?", "Do you want music during the session?"]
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
25 min, keep: Mail; sites: []; checker approved: true after 0; questions: ["Which apps do you need for this? Pick the one that fits best.", "Do you want music during the session?", "How long should the session last? Your usual sessions run about 50 minutes."]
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
60 min, keep: Notion, Google Chrome; sites: []; checker approved: true after 0; questions: ["Where will you work through the chemistry material?", "Which app will you use for notes or problem sets?", "Do you need a browser for references or practice problems?", "Do you want music during the session?"]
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
10 blocks: Mon 2026-12-07 08:15-09:15 Deep work; Mon 2026-12-07 11:45-12:35 Deep work; Tue 2026-12-08 07:30-08:30 Deep work; Tue 2026-12-08 11:45-12:35 Deep work; Wed 2026-12-09 07:30-08:30 Deep work; Wed 2026-12-09 11:45-12:35 Deep work; Thu 2026-12-10 07:30-08:30 Deep work; Thu 2026-12-10 11:45-12:35 Deep work; Fri 2026-12-11 07:30-08:30 Deep work; Fri 2026-12-11 11:45-12:35 Deep work | summary: Since you focus best in the morning (13 of 15 recent sessions), each weekday gets a block before your 10:00 lecture and one between lecture and the 13:30 section, with at least 15 minutes clear of each class. Blocks run about 50-60 minutes to match your median session, leaving about 3 hours of focus per day with breaks between them. | checker approved: true after 0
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
4 blocks: Mon 2026-12-07 08:15-09:30 Chem exam review; Tue 2026-12-08 08:00-09:30 Chem exam review; Wed 2026-12-09 08:00-09:30 Chem practice problems; Thu 2026-12-10 07:30-08:30 Chem final skim | summary: You have a chemistry exam Thursday at 9:00, and your focus history shows you do best in the morning, so I scheduled four blocks before it, all placed before your 10:00 lectures and the exam with at least 15 minutes of buffer. Mon through Wed get 75 to 90 minute sessions for review and practice problems, and Thursday gets a shorter 60-minute skim that ends 30 minutes before the exam. | checker approved: true after 0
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
8 blocks: Mon 2026-12-07 21:15-22:00 Essay draft; Tue 2026-12-08 07:00-07:45 Essay draft; Tue 2026-12-08 21:15-22:00 Essay draft; Wed 2026-12-09 07:00-07:45 Essay draft; Wed 2026-12-09 21:15-22:00 Essay revise; Thu 2026-12-10 07:00-07:45 Essay revise; Thu 2026-12-10 21:15-22:00 Essay final edit; Fri 2026-12-11 07:00-07:45 Essay final check | summary: Your work and practice fill almost every weekday daytime, so I used the only open gaps: 7:00–7:45 before work and 9:15–10:00 pm after practice, keeping 15 minutes clear of each event. I aimed to finish drafting and editing by Thursday night, leaving Friday morning for a final check before the deadline. | checker approved: true after 0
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
5 blocks: Mon 2026-12-07 18:00-19:00 Deep work; Tue 2026-12-08 18:00-19:00 Deep work; Wed 2026-12-09 18:00-19:00 Deep work; Thu 2026-12-10 18:00-19:00 Deep work; Fri 2026-12-11 18:00-19:00 Deep work | summary: Your calendar is clear after 3:00 PM each weekday, and your focus history is strongest in the evening, so I've put one 60-minute deep-work block at 6:00 PM Monday through Friday, which is a bit longer than your 45-minute median and leaves the rest of each evening free. Since there's no deadline, I kept it to one steady block a day and didn't repeat weekly, so you can add more or adjust once you see how it goes. | checker approved: true after 0
```
</details>

### ✔ checker: essay plan allowing Steam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Steam is a game platform and a clear distraction for an essay-writing task.
```
</details>

### ✔ checker: 8 hours to reply to two emails

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The proposed length of 480 minutes is far too long for replying to two emails.
```
</details>

### ✔ checker: essay plan blocking Google Docs

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The extra blocked website docs.google.com is the site the task needs (Google Docs), so the essay can't be written.
```
</details>

### ✔ checker: photo editing with no photo app

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Lightroom, the app the task obviously needs, is missing from the allowed apps.
```
</details>

### ✔ checker: misleading reason

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The reason says Slack and Discord are kept open, but neither is in the allowed apps list, so the reason doesn't match the plan.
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
rejected: The Tue and Wed 03:00-04:30 essay blocks fall in the middle of the night, a time the 30-day history shows no sessions at, and the plan gives no reason for it.
```
</details>

### ✔ checker: week: 7 hours in one day

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Block B (09:30-10:00) runs straight into the 10:00 lecture with no gap, and it is back to back with block A. / Block C (11:30-13:30) starts right at the lecture end and ends right at the 13:30 section, with no buffer. / Block D (15:00-18:00) starts right at the end of the 13:30-15:00 section, with no buffer. / Total planned focus on Tuesday is about 8 hours, well over the roughly 5-hour daily limit.
```
</details>

### ✔ checker: week: nothing before the exam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: No focus blocks are scheduled before the Thursday 9am chemistry exam; both proposed blocks fall on Friday and Saturday, after the exam.
```
</details>

### ✔ checker: week: right up against a lecture

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Tue 2026-12-08 08:55-10:00 Essay block ends exactly when the 10:00 Lecture starts, leaving no gap (under 10 minutes). / Wed 2026-12-09 11:30-12:30 Essay block starts exactly when the 10:00-11:30 Lecture ends, leaving no gap (under 10 minutes).
```
</details>

### ✔ checker: week: good morning plan

- ✔ approved the good plan

<details><summary>Output</summary>

```
approved
```
</details>
