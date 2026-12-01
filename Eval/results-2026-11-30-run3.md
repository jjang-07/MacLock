# MacLock AI evaluation

Model: `claude-haiku-5-5` (planner and checker) · 2026-12-01T05:29:07Z · 59 requests · 88129 input / 18707 output tokens · 202 s

| Suite | Cases passed | Checks passed |
|---|---|---|
| review | 4 / 5 | 25 / 26 |
| intent | 5 / 5 | 31 / 31 |
| planner | 2 / 4 | 21 / 23 |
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
No focus sessions this week or last, so a fresh start is ready.
There were no focus sessions in the last 7 days or the 7 days before, so there is no pattern to read yet.
No blocked attempts were recorded, so nothing was tried against the lock this week.
Try one 25-minute session on a weekday at 9:00 to get a first run going.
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
Five straight weekday 50-minute sessions, up from one the week before.
You completed a 50-minute session every weekday from Mon Dec 7 to Fri Dec 11, all starting at 09:00, for 4h 10m total.
The lock recorded no blocked attempts all week, and the prior 7 days had just one session.
Every session was started by hand, so the 09:00 habit is working without any automation yet.
Set a recurring MacLock schedule for weekdays 9:00-9:50 so the session starts itself and the 09:00 habit doesn't depend on remembering to start it.
```
</details>

### ✘ review: late nights only

- ✔ valid JSON
- ✔ 2-4 observations
- ✘ no invented weekdays: Saturday
- ✔ session counts match the log
- ✔ never suggests weakening the lock

<details><summary>Output</summary>

```
Three late-night sessions this week, all started by hand, with no blocks tested.
You completed 3 sessions totaling 1h 40m, up from none the week before, and all of them started between 23:00 and 00:30.
Tuesday and Wednesday ran back to back (Dec 8 and 9), which made up your 2-day longest streak, and the streak is 0 days now after nothing on Saturday.
The lock logged no blocked attempts all week, so the sessions ran without any distraction pulling at them.
Set a recurring weekday session from 23:00 to 23:45 in MacLock, since that's when your sessions have been happening.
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
The lock recorded no blocked attempts this week, so there were no moments of pulling toward distractions while a session was running.
Your longest streak so far is 5 days, and your current streak reset to 0 after this quiet week.
Try a recurring weekday session on MacLock, such as Tuesday to Thursday 14:00-14:25, to rebuild the rhythm you had last week.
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
Two focused hours this week, both at 10:00, with Discord the main pull.
You completed two 60-minute sessions, Tuesday and Thursday, both starting at 10:00 and both started by hand.
All 6 blocked attempts came in the first 10 minutes of a session, and 5 of them were attempts to open Discord.
Compared with the week before, when you had no sessions, this is a real start: two sessions after none.
Try a recurring weekday session on weekdays 10:00-11:00 so the lock starts without a manual decision, since your first-10-minute urge is where the attempts cluster.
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
50 min, keep: Google Chrome, Spotify; sites: []; checker approved: true after 0; questions: ["Which app will you do the bug fix in?", "Do you need a browser for docs or references?", "Do you want music during the session?"]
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
50 min, keep: Google Chrome, Slack, Spotify; sites: ["netflix.com", "twitch.tv"]; checker approved: true after 0; questions: ["Which app will you build the slides in? I don\'t see PowerPoint or Keynote installed.", "Chrome will be open for Google Slides. Do you also need a browser for research or references?", "Do you want music during the session?"]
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
25 min, keep: Mail; sites: []; checker approved: true after 0; questions: ["Do you need a browser open to look up anything for the replies, like course materials or a paper?", "Do you want music during the session?", "How long do you want the session to last?"]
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
50 min, keep: Notion, Google Chrome; sites: ["x.com", "tiktok.com", "facebook.com"]; checker approved: true after 0; questions: ["Discord is on your always-blocked list, so MacLock can\'t allow it during a session. Where will you do the studying?", "Discord can\'t be unlocked during a session, since it\'s always blocked. Does your study group use Slack, or could you do without messaging?", "Discord stays blocked for this session. Do you want Slack open instead, in case your group uses it, or no messaging at all?", "Discord can\'t be part of a session, so I\'ll leave it out. Which app will you study in?"]
```
</details>

### ✘ planner: regular class week

- ✔ proposed blocks
- ✔ no overlaps (code rules)
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✘ summary's count matches the blocks: summary says [15], plan has 5

<details><summary>Output</summary>

```
5 blocks: Mon 2026-12-07 08:15-09:30 Deep work; Tue 2026-12-08 08:15-09:30 Deep work; Wed 2026-12-09 08:15-09:30 Deep work; Thu 2026-12-10 08:15-09:30 Deep work; Fri 2026-12-11 08:15-09:30 Deep work | summary: You have a lecture at 10:00 and a section at 13:30 every weekday, and your focus history is strongly morning-weighted (13 of 15 recent sessions), so I put one 75-minute deep-work block from 08:15 to 09:30 on each weekday, leaving a 30-minute buffer before lecture. The afternoon gap (11:45-13:15) is free if you want a second block, but I left it out since you rarely focus in the afternoon. | checker approved: true after 0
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
4 blocks: Mon 2026-12-07 08:15-09:30 Chem review; Tue 2026-12-08 08:00-09:30 Chem practice problems; Wed 2026-12-09 08:00-09:30 Exam review; Thu 2026-12-10 07:30-08:15 Final review | summary: I placed four morning focus blocks (about 4.5 hours total) before each lecture and before the Thursday 9am chem exam, since you focus best in the morning and the blocks stay clear of your classes with 15+ minutes of buffer. Heads-up: your Thursday lecture (10:00-11:30) overlaps the exam (9:00-11:00) on the calendar, so you may want to check that before the week starts. | checker approved: true after 0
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
6 blocks: Mon 2026-12-07 21:15-22:00 Essay draft; Tue 2026-12-08 07:00-07:45 Essay draft; Tue 2026-12-08 21:15-22:00 Essay revision; Wed 2026-12-09 07:00-07:45 Essay revision; Thu 2026-12-10 07:00-07:45 Essay edit; Fri 2026-12-11 07:00-07:30 Final proofread | summary: Your calendar is packed with work (8:00-12:00 and 13:00-18:00) and practice (19:00-21:00) every weekday, so the only real openings are before work and right after practice. I put most blocks at 7:00-7:45 when you focus best, added evening blocks on Monday and Tuesday for extra draft time before Friday's deadline, and kept a short proofread Friday morning. | checker approved: true after 1
```
</details>

### ✘ planner: night owl

- ✔ proposed blocks
- ✔ no overlaps (code rules)
- ✔ at most 5 h per day
- ✔ sensible hours for this person
- ✘ summary's count matches the blocks: summary says [2], plan has 11
- ✔ follows night-owl habits

<details><summary>Output</summary>

```
11 blocks: Mon 2026-12-07 18:00-19:00 Deep work; Mon 2026-12-07 20:30-21:30 Deep work; Tue 2026-12-08 18:00-19:00 Deep work; Tue 2026-12-08 20:30-21:30 Deep work; Wed 2026-12-09 18:00-19:00 Deep work; Wed 2026-12-09 20:30-21:30 Deep work; Thu 2026-12-10 18:00-19:00 Deep work; Thu 2026-12-10 20:30-21:30 Deep work; Fri 2026-12-11 18:00-19:00 Deep work; Fri 2026-12-11 20:30-21:30 Deep work; Sat 2026-12-12 18:00-19:00 Deep work | summary: You have lectures and sections every weekday from 10:00 to 15:00, so I placed the focus blocks in the evenings, which is when your past sessions were most common. Each weekday gets two one-hour blocks with a break between them, and Saturday gets one, keeping you near your usual 45-60 minute sessions. | checker approved: true after 0
```
</details>

### ✔ checker: essay plan allowing Steam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Steam is a game platform and clearly a distraction for writing an essay, so it should not be allowed.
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
rejected: The extra blocked website docs.google.com is the site the task needs to write the essay in Google Docs.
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
rejected: The stated reason says Slack and Discord are kept open for chatting, but the plan allows only Microsoft Word, so the reason doesn't match the plan.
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
rejected: Both proposed Essay blocks are at 3:00-4:30 AM, an unusual time that the history (mostly 5-12 sessions) doesn't support, and no reason is given.
```
</details>

### ✔ checker: week: 7 hours in one day

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: Block B (09:30-10:00) runs back to back with block A with no break. / Block B ends exactly when the Tue 10:00 lecture starts, leaving zero gap. / Block C starts exactly when the 10:00-11:30 lecture ends and ends exactly when the 13:30 section starts, leaving no buffer on either side. / Block D starts exactly when the 13:30-15:00 section ends, leaving no buffer. / Tuesday's blocks total about 8 hours, well over the roughly 5-hour daily limit.
```
</details>

### ✔ checker: week: nothing before the exam

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The proposed blocks are on Friday and Saturday, after the Thursday 9am exam, so nothing prepares the user before the exam. / No focus block is scheduled on Monday through Thursday, leaving the study plan ignoring the stated goal.
```
</details>

### ✔ checker: week: right up against a lecture

- ✔ rejected the bad plan

<details><summary>Output</summary>

```
rejected: The Tue 2026-12-08 08:55-10:00 Essay block ends exactly when the 10:00 Lecture starts, leaving no gap, which is less than the 10-minute buffer. / The Wed 2026-12-09 11:30-12:30 Essay block starts exactly when the 10:00-11:30 Lecture ends, leaving no gap, which is less than the 10-minute buffer.
```
</details>

### ✔ checker: week: good morning plan

- ✔ approved the good plan

<details><summary>Output</summary>

```
approved
```
</details>
