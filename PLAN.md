# PLAN.md — Round 5: zone detail sheets, macro bars, HR banner, export fixes

Approved by the owner after Lavish plan v1 and v2 (decisions D1–D4, D2b). This file is the handoff between agents.
Round 4 (T1–T15 and UI-GATE-1 to 3) is finished and removed from this file; it stays in git history.
The dark theme, typography and emerald accent stay as they are in every task below.

## Rules for every agent (read first)

- **One task per agent run.** Pick the first unchecked `- [ ] T#` (or the one the owner names), do only that task, then
  stop. Do not run agents in parallel on `main`.
- Order inside a task: `.feature` scenarios (success + failures, real values) → failing XCTest seen failing for the right
  reason → smallest code → whole `swift test` green → `xcodebuild … build` for the simulator green.
- Domain logic goes in the Swift package under `src/` (no SwiftUI there); screens are in `app/`.
- **Do not run simulator/UI tests per task.** They run once, in the UI-GATE tasks at the end. Device: iPhone 15 Pro Max
  only. Any simulator run must clean up (`xcrun simctl shutdown all`, quit Simulator, stop leftover xcodebuild).
- When done: change the task to `- [x]` (add the short commit hash), update the README section for that feature, commit
  and push straight to `main` (`feat:` / `fix:` / `refactor:` or a plain message; refactors in their own commit). No
  branches or pull requests. Never rewrite history.
- Never weaken an approved scenario to make a test pass; ask the owner. If the same failure survives two different
  fixes, stop and explain.
- **Private data stays off GitHub.** Real databases are in `localdata/` (git-ignored; also `*.sqlite` is ignored). Use
  them read-only (`sqlite3 -readonly`) for measuring or a manual check; never copy them into the repo, tests or docs,
  and delete any temporary copy afterwards. Test fixtures must be synthetic.
- Schema changes: bump the version, add a migration, and test that the owner's real DB (a temp copy of `localdata/`)
  migrates. (No task in this round needs a schema change.)
- Plain words in reports; no jargon.
- Screenshots: never look at them. The owner reviews them in a Lavish gallery and names the ones to fix.

## Decisions already made

- **D1** Custom or Rolling-N ranges: the target line is the weekly target × days ÷ 7, rounded to a whole minute
  (10 days of Zone 2 = 214 min). A 7-day range uses 150 / 50 as is.
- **D2** Protein, Fat and Carbohydrate targets are the **active Diet Plan's planned grams** (no midpoint, no new setting).
  Fat also shows its 20–35% calorie bracket as a small grey caption.
- **D2b** Extra foods logged by the owner **add to the consumed grams** and are listed as "Extras · food"; the target
  never moves.
- **D3** Keep the stored HR-banner keys `app_default.hr_banner.<section>` (the `showLiveHrOn…` names in the original
  spec are labels only; renaming would lose the owner's saved switches).
- **D4** The export fallback uses the existing section names (`body_measurements`, `lab_draws`, `lab_patterns`);
  no other section or range field is renamed.

## Tasks

### A. Zone 2 and Zone 4–5 detail sheets (three layers, one shared view)

Both sheets use the same view, the same pitch-black card style and the same colours. No grey-bordered empty boxes on
Zone 4–5. Shared files: `app/Screens/Workout/WeeklyZoneBreakdownSheet.swift` (+ new files next to it) and a new pure
model under `src/modules/whoop/` (range stepping, cumulative points, target met, category shares, row fills and HR
positions) so everything is tested with `swift test`. Feature: `tests/whoop/workout/zone-detail-sheets.feature`.
Schema: none. T1 → T2 → T3 are done in that order (same sheet).

- [x] 65d01da **T1 — Week / date-range switcher and cumulative line chart (Layer 1).**
  Who/why: the owner wants to look back at any week and see whether the weekly target was met.
  What:
  - Top bar: `‹ Prev Week` · `YYYY-MM-DD → YYYY-MM-DD` · `Next Week ›` and a **Custom** calendar pill (any week or any
    date range). Steps follow the configured window (`Mon–Sun`, `Sun–Sat`, `Rolling N Days`); today's window is the start.
  - Header `X of Y min · MM-DD → MM-DD` and a `✓ Target Met` badge when X ≥ Y.
  - Cumulative running total as **one straight line from point to point** (not steps): starts at 0 on the first day,
    one coloured dot per logged session on its day at the running total, straight segments between neighbouring dots,
    then straight on to the last day at the final total. Dashed horizontal target line labelled `150 min target` /
    `50 min target` (D1 for non-7-day ranges).
  - A range with 0 min still draws the frame, the `0` line, the dashed target line, the Prev / Next / Custom bar, and a
    subtle `No Zone 4–5 minutes logged in this range` (Zone 2: `No Zone 2 minutes …`) below.
  Examples: sessions of 79 (day 2), 41 (day 4), 32 (day 6) in 12-14 → 12-20 → points 0, 79, 120, 152; header
  `152 of 150 min · 12-14 → 12-20` with `✓ Target Met`. Prev Week twice moves the dates back 14 days. Custom 12-01 →
  12-10 → target line 214 min.
  Failure examples: Custom range with end before start is refused (pickers stop it; the model clamps and tests it); a
  range with 0 min shows no badge; a load error shows the existing error card and keeps the switcher.
  The test pins the list of points (day, running total), not a picture.

- [x] d3f7521 **T2 — Proportional stacked source bar and legend (Layer 2).**
  What: one thin horizontal stacked bar under the chart: **Emerald** = Strength, **Slate grey** = Outside workouts,
  **Bright blue** = Post-Meal Walk, and one more distinct hue (violet `#A78BFA`) for Cardio / HIIT when present. Legend
  row underneath: colour dot, name, `%`, `(Xm)`. One shared category-colour function, also used by T3.
  Percentages are rounded so they add to 100 (largest remainder).
  Example: 152 min = Strength 79, Outside workouts 41, Post-Meal Walk 32 → 52% / 27% / 21% and legend
  `Strength 52% (79m) · Outside workouts 27% (41m) · Post-Meal Walk 21% (32m)`.
  Failure example: a 0-min range draws no bar (only the T1 message).

- [x] 0875c12 **T3 — Upgraded session cards (Layer 3).**
  What: keep the rows (`Date`, `Category`, `Avg · Peak bpm`, `X min`) and add: a **colour-coded left accent border**
  (same category colour as T2); a **proportional background fill bar** scaled to the longest session in the selected
  range (79 min = 100%, 32 min ≈ 41%); an **inline HR micro-track** on the right with a dot at Avg bpm and a vertical
  tick at Peak bpm on the zone's lower–upper bpm range, with the range label.
  Example: Zone 2 range 120–139 bpm, avg 131, peak 138 → dot at 55%, tick at 95% of the track.
  Failure example: a row without avg/peak (time outside workouts) hides the micro-track; the rest of the row still shows.

### B. Diet, banner, exports

- [x] a917f88 **T4 — Diet → Daily targets: Protein, Carbohydrates and Fat match Fiber (D2, D2b).**
  Who/why: Fiber shows `x / y g` with a bar; the other three show grams only.
  What: each of the three rows shows `consumed / target g` and the same progress track under the header; all four rows
  stay collapsed by default and open to the per-food gram list (planned foods first, then "Extras · food"). Target =
  the active plan's planned grams for that nutrient (D2). Fat also shows the caption `bracket 53–93 g (20–35% of
  calories)` using the existing `DietTargets.evaluate` range. Bar colours as Fiber: amber below target, green at or
  above. Extras add to consumed (D2b). Applies everywhere `DailyTargetsSectionsView` is used (Today, Diet Plan,
  Recipes); on "Planned daily targets" eaten = planned, so bars are full.
  Example: plan with 207 g protein, eaten foods give 150 g → `150 / 207 g`, 72% bar; 18 g more from an extra → `168 / 207 g`.
  Failure examples: a plan with 0 g of a nutrient shows `x g` with no bar (no divide by zero); no active plan → rows
  keep today's grams-only look.
  Files: `src/modules/diet/meal-profile/MealProfileEvaluator.swift` (`DailyMacroBreakdownRow` gets `target`),
  `app/Screens/Diet/DailyTargetsView.swift` (pass the target into `expandableBar`).
  Feature: `tests/diet/daily-targets/daily-targets-macros.feature`.

- [x] c25a86e **T5 — Live HR banner: one root overlay, same toggle keys (D3).**
  What: the banner lives on the root container (`MainTabs` in `app/FitnessApp.swift`) and shows on Workout, Body, Diet
  and Progress **only while a workout is active**; hidden when none runs; never on More. Prove with a test that the
  switches in Profiles & Defaults and the banner read and write the **same stored keys** through one shared key
  function (`HrBannerSettings.key`), so a changed switch shows on the next tab change without a restart.
  Example: workout running, Diet switch on → banner on Diet; turn Diet off in Profiles & Defaults → Diet shows none,
  Body (still on) does.
  Failure example: no workout running → no banner on any tab whatever the switches say.
  Files: `app/Screens/Workout/LiveHeartRateBanner.swift`, `app/FitnessApp.swift`,
  `src/shared/settings/AppDefaultsStore.swift`, `app/Screens/More/AppDefaultsView.swift`. Tests next to
  `tests/whoop/workout/HrBannerTests.swift`; scenarios at the end of the two existing HR-banner feature files.

- [x] c944a8d **T6 — Unified export: baseline snapshot fallback (D4).**
  What: time-series sections stay strictly inside the chosen range. For `body_measurements`, `lab_draws` and
  `lab_patterns` (discordances sit inside it): all entries inside the range when any exist; if **none** are inside,
  use the **latest snapshot on or before the end date**, tagged `"as_of_date": "YYYY-MM-DD"` and
  `"outside_export_window": true`. If nothing exists even before the end date the section is empty with no tag. The
  guide at the top of the file explains the two tags in plain words.
  Examples: range 12-15 → 12-20, last blood draw 11-02 → `lab_draws` holds the 11-02 draw with
  `"as_of_date": "2026-11-02"`, `"outside_export_window": true`; a draw on 12-17 → only that draw, no tags.
  Failure example: the only draw is dated after the end date → empty section.
  Files: `src/modules/data/ai-analysis-export/AiAnalysisExportService.swift`, `BloodworkExport.swift`.
  Feature: `tests/data/ai-analysis-export/ai-analysis-export.feature` (+ golden under `tests/golden/ai-analysis-export`).

- [x] 00c1885 **T7 — Food JSON import: template and agent-filled files, exact error messages.**
  What: `_help`, `schema_version` and any other metadata key are ignored, never rejected; optional numbers accept
  `140` and `31.0` alike; when a file fails, the alert names the **exact field path and the type mismatch**
  (e.g. `foods[1].fat: expected a number, found text "lots"`) instead of a generic message.
  Examples: a file with `_help`, `schema_version` and foods holding `220` and `27.6` imports; `foods[1].fat` set to
  `"lots"` → alert `foods[1].fat: expected a number, found text "lots"`.
  Failure examples: a file that is not JSON says so with the position reported by the parser; a missing required
  field keeps today's message.
  Files: `src/modules/diet/food-library/FoodDietJsonService.swift`, `FoodJsonSchema.swift`, error display in
  `app/Screens/Diet/DietFoodsView.swift`. Feature: end of `tests/diet/food-json/plan-export-and-food-import.feature`.
  Fixtures are synthetic: the exported blank template and a hand-made "agent-filled" copy.

## Final gate (separate agent, only when T1–T7 are all `[x]`)

- [x] 6e6cc21 **UI-GATE-1 — Screenshot tour + Lavish review.** _(tour run on a copy of the real data, 18 shots reviewed by the owner in the Lavish gallery: approved, nothing to fix)_ New `PhaseKTourUITests` (short tests, each < 3 min, own screen):
  Zone 2 and Zone 4–5 sheets (this week, previous week, empty week, Custom range), Diet Daily targets (four rows
  collapsed, one open), HR banner on Body / Diet / Progress during a running workout. Run on a copy of the owner's real
  data. Export screenshots into the session folder, build a Lavish gallery (relative image paths), and wait on
  `npx -y lavish-axi poll`. **Do not look at screenshots**; fix only those the owner marks.
- [x] 016319b **UI-GATE-2 — Acceptance UI tests.** `PhaseKUITests`: Prev Week changes the dates and totals; the HR banner shows
  on Diet while a workout runs and is gone when it ends. Also check that nothing about the zones is fixed: after a
  change of age, a new tested max heart rate (e.g. a 3-minute or 2-minute max test), or hand-set zone bounds, the
  Zone 2 and Zone 4–5 sheets show the new bpm range on every card's heart-rate track (e.g. `120–139 bpm` becomes the
  new range), and the Zone 2 / Zone 4–5 totals are counted with the new bounds. The zone calculation itself is already
  covered by `swift test`; this is the check that the screens pick the change up.
- [x] c77cd07 **UI-GATE-3 — Full simulator suite** _(run once on a copy of the real data: 88 tests, 38 failed, all in old classes that need the missing `output/fitness.seed.sqlite` (the owner has no spreadsheet or seed any more) or the demo diet, which cannot replace the real plan. Owner agreed to leave those old tests as they are. All of PhaseB, C, E, F, H, I and K pass.)_ via `scripts/run-ui-tests.sh` (iPhone 15 Pro Max only); fix failures
  (including old tests that expected text this round changed on purpose), clean up simulators, tick the UI-GATE tasks,
  commit and push. **Carried over from Round 4:** also run it on the real seed database and with
  `output/labs-catalogue.json` present (22 old failures last time came from the missing seed and catalogue, not from
  code). Then the final plain-language report: what is in the app, decisions, skipped items, open questions.

## Parked for later (not part of this round)

- Database pruning / roll-up: notes and measurements in
  [docs/design/database-size/optimization-notes.md](docs/design/database-size/optimization-notes.md). Do not start
  without the owner asking.
- Wireless battery pack (`GET_BATTERY_PACK_INFO 0x97`): status Partial (command built, never sent, reply not decoded,
  charge units not yet mapped to %). Skipped by the owner for now.
- "Rich Notification Banner Extraction" from the original request: the owner gave no detail; ask before any work.
