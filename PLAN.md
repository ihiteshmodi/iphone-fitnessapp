# PLAN.md — Round 6: sleep joining, export baseline, banner on More, custom trend bands, category ticks, Custom mode

Approved by the owner after Lavish plan v1 to v4 (decisions D1–D23 below). This file is the handoff between agents.
Round 5 is finished and removed from this file; it stays in git history.
The pitch-black theme, typography and emerald accent stay as they are in every task.

## Rules for every agent (read first)

- **One task per agent run.** Pick the first unchecked `- [ ] T#` (or the one the owner names), do only that task, then
  stop. Do not run agents in parallel on `main`.
- Order inside a task: `.feature` scenarios (success + failures, real values) → failing XCTest seen failing for the right
  reason → smallest code → whole `swift test` green → `xcodebuild … build` for the simulator green.
- `xcode-select` points at the Command Line Tools, so prefix builds with
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. Run `xcodegen generate` after adding app files.
- A new `.feature` file must be added to the test target's `exclude` list in `Package.swift`.
- Domain logic goes in the Swift package under `src/` (no SwiftUI there); screens are in `app/`.
- **Do not run simulator/UI tests per task.** They run once, in the UI-GATE tasks at the end. Device: iPhone 15 Pro Max
  only. Any simulator run must clean up (`xcrun simctl shutdown all`, quit Simulator, stop leftover xcodebuild).
- When done: change the task to `- [x]` (add the short commit hash), update the README section for that feature, commit
  and push straight to `main` (`feat:` / `fix:` / `refactor:` or a plain message; refactors in their own commit). No
  branches or pull requests. Never rewrite history.
- Never weaken an approved scenario to make a test pass; ask the owner. If the same failure survives two different
  fixes, stop and explain.
- **Private data stays off GitHub.** The owner's latest databases are `localdata/fitness-2026-12-23.sqlite` and
  `localdata/whoop-2026-12-23.sqlite` (git-ignored). Read them with `sqlite3 -readonly`, or work on a temporary copy that
  you delete afterwards. Never put their values in the repo, tests or docs. Test fixtures are synthetic.
  Private notes and replay scripts for the sleep tasks are in `localdata/round6/`.
- Schema changes: bump the version, add a migration, test that the owner's real DB (temp copy) migrates. No task here
  should need one: new settings are rows in the existing `settings` table.
- Questions for the owner go on a Lavish page (`npx -y lavish-axi`), not in chat.
- Plain words in reports; no jargon. Screenshots: never look at them; the owner reviews them in Lavish.

## Decisions (approved)

| ID | Decision |
|---|---|
| D1 | "Show on More" is off to start, like Body, Diet and Progress. Stored as `app_default.hr_banner.more`. |
| D2 | Every metric in Metric Explorer gets `Default \| Custom`; each remembers its own numbers. |
| D3 | With no draw in the export range, give the newest value of **each marker** on or before the end date. |
| D4 | `lab_discordances` becomes its own export section. |
| D5 | A zone slot holds a from–to range of zones (e.g. 2–3). The two slots cannot share a zone. |
| D6 | In a slot that includes Zone 1, Zone 1 minutes count only during logged or confirmed detected sessions. Zones 2–5 count as today. |
| D7 | Custom mode switches only show check lines, warnings and deload suggestions. They never change targets. |
| D8 / D20 | Grey-zone switch stays in Custom mode, **off** by default, ceiling 140 bpm (editable). Built-in modes unchanged. |
| D9 / D21 | All safety switches in a new Custom mode start off. |
| D10 | Activity types: Strength, Outside workouts, Post-Meal Walk, Detected cardio; "Cardio / HIIT" only when other cardio exists. |
| D11 | Fix the sleep joining so wake-ups do not split a night. |
| D12 | Time inside a joined gap that the strap does not flag "asleep" is Awake. |
| D13 | Sleep blocks join into one night when the awake time between them is 4 hours or less. |
| D14 | The latest night is worked out again until it is really over. |
| D15 | Fix nap suggestions too. |
| D16 | Recalculate automatic nights once. Nights with a manual edit are never touched. |
| D17 | Confirmed detected activities save heart rate; fill in the old ones from strap data. |
| D18 | Built-in modes' Zone 2 label shows the real zone. The grey-zone check stays 140 (130 in Reduce RHR). |
| D19 / D23 | Activity ticks drive **every** total (sheets, Workout cards, live-workout line, lock screen, Progress target checks), in **every** mode. |
| D22 | Custom mode starts at Zones 2–3 = 180 min and Zones 4–5 = 30 min. |

## Tasks

### A. Sleep (Section 6 audit approved; do T1 then T2)

Cause, found on the owner's data: the strap never records `on_wrist` (always NULL), so a second counts as worn only when
it is flagged asleep. The gap between two sleep runs is by definition not flagged asleep, so
`WhoopStore.detectFirmwareSleepWindow` never joins anything and keeps only the longest run. Existing tests passed because
their fixtures fill `on_wrist`. New fixtures must use `on_wrist = NULL`.

- [x] **T1 — Join a night across wake-ups (D11, D12, D13).** `2c13233`
  Who/why: the owner's night started hours late and earlier sleep was thrown away.
  What:
  - Inside a gap, `on_wrist != 0` plus a heartbeat counts as worn. Keep the 70% rule, the 10 min minimum run, the tail
    rule and the meaning of "asleep". Raise the join limit from 45 min to 4 h of awake time.
  - For automatic nights, time between joined runs that is not flagged asleep (`band_sleep_state != 2`) is Awake in the
    stages and never counts as sleep. This must hold wherever stages are rebuilt (`stageSleepFromSubstrate`, `"auto"`).
  - Awake gaps are also left out of night resting HR, HRV, breathing rate and skin temperature, and they stay eligible
    for Zone minutes (zone counting currently skips the whole saved window).
  - Manual edits behave exactly as today.
  Examples (`on_wrist` NULL, heartbeat present):
  - asleep 21:00–23:00, "up" 23:00–23:16, asleep 23:16–05:00 → night 21:00–05:00; the 16 min are Awake.
  - asleep 20:00–23:00, awake until 02:00, asleep 02:00–07:00 → one night 20:00–07:00, asleep total excludes the 3 h.
  - awake exactly 4 h → joined.
  Failure examples: awake 4 h 05 min → not joined, the longest block wins (known limit); no heartbeat in the gap (strap
  off) → not joined; `on_wrist = 0` in the gap → not joined; a manual edit is not changed.
  Check (read-only, real data): `python3 localdata/round6/sleep_replay_4h.py localdata/whoop-2026-12-23.sqlite` shows the
  expected windows; the two nights the owner named must start where `localdata/round6/sleep-audit.md` says.
  Files: `src/modules/whoop/substrate/WhoopStore.swift`, `src/modules/whoop/analytics/WhoopSleepAndNapEngine.swift`,
  zone minutes in `src/modules/whoop/presenter/WhoopDetailPresenters.swift`.
  Feature: `tests/whoop/substrate/sleep-night-detection.feature` (new).

- [x] **T2 — No half nights, naps work, old nights recalculated (D14, D15, D16).** `59e6eaf`
  What:
  - A night is computed once today, so a sync during sleep freezes its end. Work it out again when newer strap data has
    arrived and it was last computed before 13:00 on its wake day. Keep the old result if the new run finds nothing.
  - Naps: use the same worn rule as T1 (the nap finder needs `on_wrist == 1` today, so it never fires).
  - Once after the update, recalculate every automatic night that has strap data, oldest first, off the main thread;
    remember that it ran. Never touch a day with a row in `sleep_override` (neither its window nor its metrics).
  Examples: synced at 04:25 (night ends 04:25), synced again at 07:00 with sleep until 05:04 → night ends 05:04.
  A still, low-heart-rate 40 min block at 14:00 with `on_wrist` NULL → one nap suggestion.
  Failure examples: no newer data → unchanged; a manually edited day stays byte-for-byte the same after the one-time run;
  a second app start does not recalculate again; a day with no strap data keeps its stored result.
  Files: `src/modules/whoop/substrate/WhoopStore.swift`, `app/Support/WhoopBLEManager.swift`.
  Feature: `tests/whoop/substrate/sleep-night-detection.feature`.

### B. Small fixes

- [x] **T3 — Confirmed activities keep their heart rate; honest Zone 2 label (D17, D18).** `730da64`
  What: accepting a detected activity (`acceptWorkoutProposal`) saves no average/peak HR today, so the grey-zone check
  can never see it. Compute avg, peak and zone seconds from the strap data for the session's times (also when its times
  are edited), and fill in once the saved non-lifting sessions that have none. Zone sheets must not count a session
  twice. Progress (rule line and hero card) shows "Zone 2 (floor–ceiling bpm)" from the owner's zones; the grey-zone
  numbers stay 140 / 130.
  Examples: a 20 min walk with samples averaging 121, peak 134 → saved as 121 / 134; zones 118–134 → label
  "Zone 2 (118–134 bpm)".
  Failure examples: no strap data for those times → heart rate stays empty, the session is still saved; a session that
  already has heart rate is not changed; zone totals are the same before and after the fill-in.
  Files: `src/modules/whoop/workout/WorkoutSessionAndHiitController.swift`, `WhoopCoachingEngine.swift`,
  `app/Screens/Progress/WhoopCoachingViews.swift`. Feature: `tests/whoop/workout/detected-activity.feature`.

- [x] **T4 — AI export: each marker's latest value, never a bare empty list (D3, D4).** `b8dabbd`
  Who/why: the fallback takes only the last draw, which may hold one marker (or none after the marker filter).
  What:
  - A draw inside the range → only the draws inside it, untagged (as today).
  - No draw inside → for every marker, its newest result on or before the end date, grouped by draw date; each group
    tagged `"as_of_date"` and `"outside_export_window": true`. Apply the marker choice (all / out-of-optimal /
    hand-picked) to those newest results.
  - `lab_discordances` is a top-level section of its own, removed from `lab_patterns`.
  - When there are no named patterns or discordances, the section says so in words with the date of the data it used.
    A section with nothing at all on or before the end date is `{"note": "Nothing recorded on or before YYYY-MM-DD"}`.
  - Update the file's guide text. `body_measurements` already works; only its empty case changes.
  Examples: range 12-15 → 12-20; draw 11-28 has markers A, B; draw 12-04 has marker C → `lab_draws` holds A and B under
  `as_of_date` 2026-11-28 and C under 2026-12-04. A draw on 12-17 → only that draw, no tags.
  Failure examples: "Only out-of-optimal" with optimal C and high A → A only; only draws after the end date → note;
  marker A in two older draws → only the newer value.
  Files: `src/modules/data/ai-analysis-export/`. Feature: `tests/data/ai-analysis-export/ai-analysis-export.feature`
  (+ golden under `tests/golden/`).

- [x] **T5 — Live HR banner on More (D1).** `48bc4cd`
  What: add "Show on More" next to the other switches in Profiles & Defaults; the banner shows on More while a workout is
  active. This replaces the earlier rule "never on More".
  Examples: workout running, More switch on → banner on More; off → none on More, other tabs unchanged.
  Failure example: no workout running → no banner anywhere, whatever the switches say.
  Files: `src/shared/settings/AppDefaultsStore.swift` (`HrBannerSection.more`, tab index 4),
  `app/Screens/More/AppDefaultsView.swift`. Tests: `tests/whoop/workout/HrBannerTests.swift`; scenarios in
  `tests/settings/app-defaults/app-defaults.feature`.

- [x] **T6 — `Default | Custom` band on Metric Explorer (D2).** `7d81797`
  What: a `Default | Custom` switch on the daily trend chart for every metric. Custom shows two editable limits,
  prefilled with the current default band. Mode and limits are saved per metric (settings key
  `app_default.trend_band.<metricId>`); temperature limits are stored in °C. Default keeps today's 28-day band.
  Examples: Total Sleep, Custom, lower 5.0, upper 8.0 → lines at 5.0 h and 8.0 h, still there after reopening the app;
  back to Default → 28-day band, 5.0 / 8.0 remembered. Skin temperature limits convert when °C/°F changes.
  Failure examples: lower ≥ upper → refused "Lower must be below upper", old limits kept; a metric with too little data
  for a default band opens Custom with empty fields; changing one metric leaves the others alone.
  Files: `app/Screens/Body/WhoopBreatheAndExplorerViews.swift`, a small model under `src/modules/whoop/presenter/`.
  Feature: `tests/whoop/presenter/metric-trend-bands.feature` (new).

### C. Zone slots, ticks and Custom mode (T7 → T10 in order)

- [x] **T7 — Refactor only: cards and sheets read "slots".** `a7821fe`
  Replace the fixed Zone 2 / Zone 4–5 (`WeeklyZoneFocus`, the `150` / `50` literals, card titles and bpm ranges) with two
  slot definitions (zone range, weekly target) used by the Workout cards, their sheets, the live-workout line, the lock
  screen and Progress. Built-in modes give Zone 2 / 150 and Zone 4–5 / 50. Nothing looks or counts differently.
  Commit as `refactor:`. Files: `src/modules/whoop/zone-detail/`, `coaching/`, `workout/`, `presenter/`,
  `app/Screens/Workout/`, `app/Screens/Progress/`.

- [x] **T8 — Tick which activities count, and Summarize by Category (D10, D19, D23).** `963f1d8`
  Who/why: the owner judges his weekly target on the activities he chooses (e.g. without post-meal walks).
  What:
  - Each slot sheet has tick boxes for Strength, Outside workouts, Post-Meal Walk, Detected cardio, and "Cardio / HIIT"
    only when other cardio exists. All ticked to start. Remembered per slot.
  - Only ticked activities count, everywhere: sheet header, `✓ Target Met`, line chart, source bar, list, Workout card,
    live-workout line, lock screen, Progress target lines and rings. In every mode. Live workout minutes follow the tick
    of their type.
  - A card with something unticked says so, e.g. "1 type off".
  - `Summarize by Category` (off each time the sheet opens): one card per ticked type with total minutes, entry count,
    minute-weighted average bpm and peak bpm.
  - Other checks that are not targets (aerobic ceiling, spacing, progression) still count everything.
  Examples: Strength 120, Outside 45, Walk 40, Detected 20, target 180 → 225, target met; untick Walk → 185, met;
  untick Outside → 140, not met, card "140/180m · 2 types off". Summary: 6 outside entries → "Outside workouts
  (6 entries) · 96 min · Avg 121 · Peak 134".
  Failure examples: everything unticked → 0 with "No ticked activity has minutes in this range"; a ticked type with no
  minutes adds no card; rows without heart rate show "—" and are left out of the average.
  Files: `ZoneDetailModel.swift`, settings store, `WeeklyZoneBreakdownSheet.swift`, `WhoopDetailPresenters.swift`,
  `WhoopDashboardPresenter.swift`. Feature: `tests/whoop/workout/zone-detail-sheets.feature`.

- [x] **T9 — Progress mode "Custom": slots, targets, presets (D5, D6, D22).** `a76597c`
  What: a fifth mode `Custom` after Health, VO2 Max, Max HRV, Reduce RHR. Each slot: from-zone, to-zone, weekly target in
  minutes (1–2000, also shown as hours). Starts at Zones 2–3 = 180 and Zones 4–5 = 30. Presets: **Max Cardiovascular
  Health** (Zone 2 = 150, Zones 4–5 = 30) and **Full Optimization** (Zones 1–3 = 300, Zones 4–5 = 60). Workout cards,
  sheets, live-workout line, lock screen and Progress show the slot's title ("Zone 2–3"), bpm range and target. Ranges
  other than 7 days scale the target (× days ÷ 7). Zone 1 counts only inside sessions (D6); the minute query must start
  at Zone 1 when a slot needs it. Custom setup is remembered when switching modes; built-in modes stay 150 / 50.
  Examples: Zones 1–3 at 300 → Workout card "Zone 1–3 42/300m"; 10-day range → 429; switch to Health → 150 and 50.
  Failure examples: target 0 or 2001, from-zone above to-zone, or slots sharing a zone → Save refused with a short
  message; Zone 1 heart rate outside any session adds nothing.
  Files: `AppDefaultsStore.swift` (mode + settings), coaching engine, presenters,
  `app/Screens/Progress/`, `app/Screens/Workout/`. Feature: `tests/whoop/coaching/custom-mode.feature` (new).

- [x] **T10 — Custom mode safety switches (D7, D8, D9, D20, D21).** `da899ab`
  What: switches inside Custom, all off to start. Each shows the same check line as its built-in mode and never changes
  targets.
  - General Health: grey-zone drift ceiling (bpm, default 140) · 80/20 split + 5% weekly cap · 1:2 load spacing ·
    intervals away from heavy leg days · Red Recovery override (3+ Red / 4–6 week deload suggestion).
  - VO2 Max: >85% HRmax 3×/week (Slot 2 ticked minutes against Slot 2 target) · aerobic ceiling ≤ 7.0 h/week ·
    10K (180−age) limiter split.
  - Max HRV: 1.5–3 h Z3–5 long run not counted as grey zone · 4-day HRV rebound stage · more than 2 rest days → flush
    alert.
  - Reduce RHR: step-scaled 110–130 bpm · caffeine ≤ 100 mg before 12:00 · 3-week cycle (week 3 = half, suggestion only).
  The two slot target lines always show.
  Examples: grey zone on at 140, easy session averaging 146 → "1 session(s)"; off → no line, no warning.
  Failure examples: all off → only the two target lines, no warnings, no deload banner; a switch never changes a target;
  built-in modes are unaffected by Custom switches.
  Files: `WhoopCoachingEngine.swift`, `AppDefaultsStore.swift`, `app/Screens/Progress/`.
  Feature: `tests/whoop/coaching/custom-mode.feature`.

## Final gate (separate agent, only when T1–T10 are all `[x]`)

- [x] **UI-GATE-1 — Screenshot tour + Lavish review.** `f5b7594` All 23 screenshots approved by the owner; nothing to fix. New `PhaseLTourUITests` (short tests, each < 3 min): sleep screen
  for a joined night, More with the banner and the new switch, Metric Explorer Default and Custom, both zone sheets with
  ticks and Summarize, Workout cards with "types off", Progress Custom mode with presets and switches, export screen. Run
  on a temporary copy of the latest real data. Screenshots go into the session folder and a Lavish gallery; wait on
  `npx -y lavish-axi poll`; fix only what the owner marks.
- [x] **UI-GATE-2 — Acceptance UI tests.** `f5b7594` `PhaseLUITests`: unticking a type changes the Workout card; a Custom preset
  changes both cards' titles and targets; a Custom band survives an app restart; the More banner appears during a running
  workout and goes when it ends.
- [x] **UI-GATE-3 — Full simulator suite** `75c1461` 101 tests: 64 passed, 37 failed in the full run. 34 failures are old ones
  from last round (missing seed database, left as they are). The other 3 passed on a rerun with 15 days of strap data;
  the past weigh-in test was also fixed for a day that already has a weigh-in. Was: via `scripts/run-ui-tests.sh` (add the `PhaseL` classes; iPhone 15 Pro Max
  only). Fix failures, including old tests that expected text this round changed on purpose. Old classes that need the
  missing seed database stay as they are (owner's earlier decision). Clean up simulators, tick, commit, push.
- [x] **SHIP — .ipa with the latest data.** `output/FitnessApp.ipa` built with the 23 Dec databases; contents checked. Was: copy the newest databases from `localdata/` (or newer ones from the owner)
  into `output/`, move the old ones to the Trash, build the Release `.ipa`, list its contents to confirm the bundled
  files. Final plain-language report: what is in the app, decisions, skipped items, the known limit (blocks more than 4 h
  apart), and that the owner should export from the phone first if it holds newer data.

## Parked (not part of this round)

- Database pruning / roll-up:
  [docs/design/database-size/optimization-notes.md](docs/design/database-size/optimization-notes.md). Do not start
  without the owner asking.
- Wireless battery pack (`GET_BATTERY_PACK_INFO 0x97`): Partial, skipped by the owner for now.
- "Rich Notification Banner Extraction": no detail given; ask before any work.
