# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users
One person, the owner: a founder running a company with partners, finishing one remaining
university course on their own (no attendance), and training at the gym three times a week on
days that change every week. They plan the week on Sunday evening, glance at the day in the
morning, mark what got done during the day, and close the day in the evening. No other users
for now.

## Product Purpose
A personal weekly life planner that replaces the owner's Google Sheets planner
(`docs/reference/Haftalik_Planlayici.xlsx`) on the phone. It holds the week's time blocks
(plan vs done), tasks and projects, the course (deadlines, weighted grade, topic plan), the gym
program with double progression, nutrition and body tracking, and notes. Success: complete like
the spreadsheet, but easier, so it "makes life easier".

## Positioning
Built for exactly one life and its four areas (work, course, gym, nutrition), not a generic
to-do or calendar app. Plan vs done per time block with a one-tap "ok", and the computed values
the spreadsheet had (overdue, days left, weighted course average, next workout target weight,
protein/calorie vs targets) shown where they are needed.

## Operating Context
- Sunday evening (15 min): review last week, open the new week, place the three gym days,
  course and work blocks, write the week's goals.
- Every morning (3 min): look at today, set the day's three priorities.
- During the day or evening (3 min): mark done blocks, enter sleep, water, energy and meals.
- Gym day: check the workout card before going, log sets at the gym from the phone.
- Today screen use is spread evenly over morning, daytime and evening; it follows the system
  light/dark appearance.

## Capabilities and Constraints
- Flutter app (`mobile/`), designed for iPhone only (Android build kept, not designed for).
  NestJS backend (`backend/`), offline-first: every screen reads the local Drift store and
  syncs in the background.
- Tags/areas: iş, ders, spor, kişisel, dinlenme (time blocks); task areas add beslenme,
  toplantı, fikir. Block status: planlandı, ok (done as planned), başka şey yapıldı, atlandı.
- Default targets: 3 gym days/week, 140 g protein, 2400 kcal, 2.5 L water, 7.5 h sleep,
  2.5 kg progression step.
- UI language Turkish (tr-TR). Full spec: `docs/APP_BRIEF.md`; API: `ai-context/contracts.md`.
- Open: the day's three priorities have no data field yet; targets cannot be edited from the
  app yet; course info (name, teacher, target grade) has no entity.

## Evidence on Hand
Real data lives in the owner's local store and the backend; the seed loads the exercise catalog
and the A/B/C full-body program. No other content, testimonials or assets.

## Product Principles
- Today first: what matters now is visible without hunting through tabs.
- Calm, not crowded: show less at once and let the owner open more on demand.
- One tap for the common action (mark a block "ok", complete a task).
- Works offline, always; sync is quiet.
- Personal tool, no gamification needed.
