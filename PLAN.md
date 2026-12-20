# PLAN.md — Round 4: bug fixes, new features, audit follow-ups

Approved by the owner after Lavish plan v1 and v2 (decisions D1–D9, E1–E8). This file is the handoff between agents.

## Rules for every agent (read first)

- Follow [docs/ios-agent-workflow.md](docs/ios-agent-workflow.md). Short version below.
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
  migrates.
- Plain words in reports; no jargon.
- Screenshots: never look at them. The owner reviews them in a Lavish gallery and names the ones to fix.
- Removed from the plan by the owner: wireless battery pack (old T16) and in-app storage list (old T17). Task numbers
  below keep their v1 numbers, so T16 and T17 do not exist.

## Tasks

### A. Bug fixes

- [x] **T1 — WHOOP sync no longer crashes at ~25–30k rows (memory).** (ca8cdc7)
  Who/why: the owner catches up 2+ days, or syncs during a workout, and the app dies around 25–30k rows.
  What: decode and insert in batches of **500** records, each batch inside `autoreleasepool`, clear decoded arrays after
  each flush; never hold the whole session in RAM; publish progress from a light `SyncProgressState` counter at most
  ~4 times a second (no per-record `@Published` change, no per-record list re-render).
  Example: a 60,000-row historical sync stores all 60,000 rows, memory stays flat, progress updates ≤ 4/s.
  Failure examples: an error in batch 3 keeps batches 1–2 stored and the cursor at the last stored batch (re-sync
  resumes, no duplicates).
  Files: `src/modules/whoop/state-machine/WhoopSessionCoordinator.swift` (170–175, 352–355),
  `src/modules/whoop/substrate/WhoopStore.swift` (239–322), `app/Support/WhoopBLEManager.swift` (35, 1016, 1115).
  Feature: `tests/whoop/substrate/whoop-substrate.feature`, `tests/whoop/state-machine/whoop-state-machine.feature`.
  Schema: none.

- [x] **T2 — Profiles & Defaults: meal default times reach the Diet page (decision D1-A).** (9bc31f8)
  Root cause found on the owner's real data: plan meals are named `Morning`, `Pre Workout`, `During workout`, `Brunch`,
  `Dinner`; Defaults only offers fixed rows (`Pre-Workout` with a hyphen, Snack, …). The default saved under
  `Pre-Workout` never matches `Pre Workout`, so `AppDefaultsStore.defaultMealTime(forMeal:)` falls into its name guess
  (contains "pre" → 17:00). Save itself works (the value is stored).
  What: Profiles & Defaults shows **one row per meal name that exists in the Active Diet and the Saved Plans** (a meal
  the owner creates, e.g. "Doremon", appears there too and its default time can be changed). Names match ignoring
  capitals, spaces and hyphens (`Pre-Workout` = `Pre Workout`), so the owner's stored `Pre-Workout 07:00` works at once.
  "Use default (hh:mm)", the time picker and the tick fallback all use that one lookup. A meal's own stored timestamp
  still always wins (unchanged; the owner chooses "Use default" or another time). Show save errors instead of
  swallowing them (`try?` around the profile sync).
  Examples: meal `Pre Workout`, default `Pre-Workout 07:00` → prompt says "Use default (07:00)"; new meal "Doremon"
  with default 06:15 → ticking it with no own time uses 06:15; `During workout` default can be set.
  Failure examples: invalid time text `25:99` is refused with a message and nothing is saved; two meals that normalise to
  the same name share one default.
  Files: `app/Screens/More/AppDefaultsView.swift` (595–690, 751–800), `src/shared/settings/AppDefaultsStore.swift`
  (349–384, 432–459, 506–520), `app/Screens/Diet/DietViewModel.swift` (58, 116), `app/Screens/Diet/DietTodayView.swift`
  (71, 88, 294), `app/Screens/Diet/MealTimingViews.swift` (46), `src/modules/diet/daily-diet/DietDayService.swift`
  (156, 173, 204).
  Feature: `tests/settings/app-defaults/app-defaults.feature`, `tests/diet/meal-profile/meal-profile.feature`,
  `tests/diet/daily-diet/daily-diet.feature`.
  Schema: none (keys stay `app_default.meal_time.<name>`; lookup normalises on read, old keys keep working).
  Note for the report: the owner's saved defaults also hold `Snack 07:00` and `Dinner 17:00`; ask if intended.

- [x] **T3 — Zone-change alert OFF stops waking the screen (D2-A).** (310e1e9)
  What: when "Wake Screen / Banner on HR Zone Change" is OFF, post **no** zone-change notification at all (and no alert
  sound). The in-app HR/zone display and the silent live card keep updating. Vibrate toggle stays independent.
  Example: toggle OFF, HR crosses Zone 2→3: no notification is posted; the zone chip in the app changes.
  Failure example: toggle ON → notification posted as today.
  Files: `app/Support/LiveWorkoutNotifications.swift` (41–89), `app/Screens/Workout/WorkoutLiveAndHiitViews.swift`
  (508, 543, 555), `app/Screens/More/AppDefaultsView.swift` (516–521).
  Feature: `tests/whoop/zone-alerts/zone-alerts.feature`, `tests/settings/app-defaults/app-defaults.feature`.

- [x] **T4 — Bloodwork → Markers search is smooth (E2).** (66a335a)
  What: keep the 500 ms debounce (`DebouncedSearch`), but filter on a background task and publish only the finished
  list; cancel the previous search when a new key arrives; no heavy work in the view body (`vm` computed property).
  Example: typing "vitamin d" quickly: one list reload after the pause; typing never freezes.
  Files: `app/Screens/Labs/MarkerDetailView.swift` (7–57), `app/Support/DebouncedSearch.swift`.
  Feature: `tests/shared/search-debounce/search-debounce.feature`, `tests/labs/marker-filtering/marker-filtering.feature`.
  **As built (look here):** scenarios are in those two feature files (as planned). Tests: `tests/shared/search-debounce/SearchDebounceTests.swift`
  (`LatestWinsRunnerTests`), `tests/labs/marker-filtering/MarkerLibraryFilterTests.swift`. New code: `src/shared/foundation/LatestWinsRunner.swift`,
  `app/Screens/Labs/MarkerLibraryModel.swift`.

- [x] **T5 — Zone 4–5 weekly detail lists its workouts and looks like Zone 2 (E3).** (5e9c359) Note: no presenter fault found; on the owner's real data no full minute averages ≥150 bpm (best 147), so the list is genuinely empty. Empty state now a black card.
  Zone 2 and Zone 4–5 open the same sheet (`WeeklyZoneBreakdownSheet`); the Zone 4–5 list comes back empty, so the fault
  is most likely in `WhoopDetailPresenters.weeklyZoneBreakdown` (classification/query). First write a failing test with
  Zone 4–5 samples, then fix. Also give the empty state the same black card style as Zone 2.
  Example: a week with a 20-minute interval session at 165–180 bpm → the Zone 4–5 sheet lists that workout with its
  minutes and the total matches the card.
  Files: `app/Screens/Workout/WeeklyZoneBreakdownSheet.swift`, `src/modules/whoop/presenter/WhoopDetailPresenters.swift`
  (322–329, 415–418), `app/Screens/Workout/WorkoutLiveAndHiitViews.swift` (380–405).
  Feature: `tests/whoop/analytics/whoop-core-analytics.feature`.
  **As built (look here):** the three T5 scenarios are at the end of `tests/whoop/analytics/whoop-core-analytics.feature` (as planned).
  Their tests are NOT in an analytics folder: they are in `tests/whoop/presenter/WhoopDetailPresentersTests.swift`. The older scenario
  "Tapping the Zone 2 or Zone 4–5 weekly card…" is in `tests/whoop/presenter/whoop-dashboard-presenter.feature`.

### B. New features

- [x] **T6 — Diet → Daily Targets: Protein, Carbohydrates, Fat breakdown rows (E4).** (42b1a13) Note: the three rows show grams only, no target bar (no carbs target exists; protein/fat have minimums/ranges elsewhere).
  What: right below the Dietary Fiber breakdown, three more collapsed-by-default rows with grams per food, largest first,
  same look as Fiber.
  Example: protein 140 g from chicken 62 g, whey 30 g, … sums to the total.
  Files: `app/Screens/Diet/DailyTargetsView.swift` (4–48), `src/modules/diet/meal-profile/MealProfileEvaluator.swift`
  (177+), `src/modules/diet/food-library/Nutrient.swift`.
  Feature: `tests/diet/nutrient-fields/nutrient-fields.feature`, `tests/diet/daily-diet/daily-diet.feature`.
  **As built (look here instead):** the T6 scenarios are in `tests/diet/meal-profile/meal-profile.feature` (next to the other Daily Targets
  scenarios), NOT in the two files above. Tests: `tests/diet/meal-profile/MealProfileTests.swift`. New code: `macroRows` /
  `DailyMacroBreakdownRow` in `src/modules/diet/meal-profile/MealProfileEvaluator.swift`, rows in `app/Screens/Diet/DailyTargetsView.swift`.

- [x] **T7 — Rename a meal section in Active Diet and Saved Plans (D3-A).** (eb7475a) Note: the default time is copied to the new name (only if the owner never set one there) and the old one stays while any plan or saved diet still uses the old name; "Lunch" counts as having a default only when the owner saved one, not the built-in 13:30.
  What: inline Rename. It changes only the plan/Active Diet where it was tapped (other plans and past days keep their
  names). If the new name already exists in that plan it is refused with a short message. The meal's default time
  (T2) moves to the new name.
  Example: Active Diet "Brunch" with 3 items → rename to "Lunch" → all 3 items are in "Lunch"; the saved plan is
  untouched; default time for "Lunch" is the old "Brunch" default if "Lunch" had none.
  Failure examples: empty name, name already used in the plan → refused, nothing changes.
  Files: `src/modules/diet/diet-plan/DietPlanService.swift` (22–25, 57–62, 147–152),
  `src/modules/diet/saved-diets/SavedDietService.swift` (169–179), `app/Screens/Diet/`, `app/Screens/Plan/`.
  Feature: `tests/diet/diet-plan/diet-plan.feature`, `tests/diet/saved-diets/saved-diets.feature`.
  Do this after T2.

- [x] **T8 — Export blank / sample food template (.json) (E5).** (1eb9ca4) Note: no `cost` block exists in the importer; cost comes from `price` + `pack_size`, which are in the template. Required fields are `name` and `unit` only (the importer already defaulted everything else, and existing files rely on that). The template is one blank food inside `foods` plus a `_help` block, so unedited it is refused for the missing name. Scenarios are at the end of `tests/diet/food-json/plan-export-and-food-import.feature`; code in `FoodJsonSchema.swift`.
  What: in Food Import/Export, "Export Blank / Sample Food Template (.json)" produced from the real food JSON schema
  (so it cannot drift): one object with every field (name, kind, unit, base_quantity, estimate_grams, label_calories,
  protein, carbs, fat, fiber, sat_fat, sodium, `amino_acids`, `fatty_acids_and_other`, `vitamins`, `minerals`,
  `compounds`, glycemic fields), required vs optional marked, usable for single-food or multi-food import. A `cost`
  block is added only if the importer already accepts it; otherwise say so in the report (cost is priced separately).
  Example: export the template, fill in one food, import it → food created.
  Failure example: a template with a missing required field is refused by the importer with the field name.
  Files: `src/modules/diet/food-library/FoodDietJsonService.swift` (90–115, 328–369),
  `app/Screens/Diet/DietFoodsView.swift` (119–121, 157–262).
  Feature: `tests/diet/food-json/plan-export-and-food-import.feature`.

- [x] **T9 — Calisthenics exercise screen pushes from the right and shows the live HR & zone widget.** (e909ce3) Note: screen-only change, so no new package test; scenarios are at the end of the two feature files, and the check is the new `testCalisthenicsStepIsPushedAndShowsTheLiveHeartRateWidget` in `appUITests/PhaseHUITests.swift` (compiled, not run: it runs in the UI-GATE). The screen is now `CalisthenicsStepLogView` (was `CalisthenicsStepLogSheet`); the Skill Tree pushes it too.
  What: the Calisthenics exercise sheet is pushed like weightlifting/stretching (not a modal slide-up) and shows the
  same live HR & Zone widget at the top as every other exercise screen.
  Files: `app/Screens/Workout/CalisthenicsViews.swift`, `app/Screens/Workout/WorkoutLiveAndHiitViews.swift`.
  Feature: `tests/planning/calisthenics/calisthenics-progression.feature`,
  `tests/planning/exercise-detail/exercise-detail.feature`.

- [x] **T10 — Global live HR banner with per-section toggles (E6).** (63863a9) Note: tests are `tests/whoop/workout/HrBannerTests.swift` (scenarios at the end of the two feature files); the banner is `app/Screens/Workout/LiveHeartRateBanner.swift`. The More tab has no switch and never shows it. "Active" = today's workout with no end time (the same one the Workout screen shows); starting and finishing a workout now refresh the app so the banner appears and goes at once. No screen test written (UI-GATE).
  What: one banner above the tab content in `FitnessApp.swift`, reading the single shared `WhoopBLEManager`; visible
  **only while a workout is active**. Four toggles in Profiles & Defaults: Workout, Body, Diet, Progress. Defaults:
  **Workout on; Body, Diet, Progress off**.
  Example: workout active + Body toggle off → banner on Workout tab only; end workout → banner gone everywhere.
  Files: `app/FitnessApp.swift` (80–94), `app/Support/WhoopBLEManager.swift`, `src/shared/settings/AppDefaultsStore.swift`,
  `app/Screens/More/AppDefaultsView.swift`.
  Feature: `tests/whoop/workout/whoop-workout-and-hiit.feature`, `tests/settings/app-defaults/app-defaults.feature`.
  Schema: four new settings keys (e.g. `app_default.hr_banner.<section>`); missing key = default above.

- [x] **T11 — "Previously Stopped" badge for stopped supplements (E7).** (d8afb17) Note: the chip already existed in the Plan Builder, Diet Today and the plan item sheet; this task adds it to the Foods list and Your supplements, replaces the alert with a small sheet, makes the chip a tap gesture (it sits inside buttons), and refreshes it when data changes. Test: `testTheSheetTextShowsTheSavedReasonOrSaysNoneWasSaved`; the on-screen tap check is left to the UI-GATE (no screen test written).
  What: an amber "Previously Stopped" chip on the supplement row in (a) Foods/Supplements list, (b) Plan Builder,
  (c) Diet Today; tap opens a small sheet with stop date and saved reason (reuse `SupplementStopViews`).
  Example: Gokshura stopped 2026-10-02 "stomach upset" → chip on all three rows; tap shows date + reason.
  Failure example: a supplement that was never stopped shows no chip.
  Files: `app/Screens/Diet/SupplementStopViews.swift`, `app/Screens/Diet/DietFoodsView.swift`,
  `app/Screens/Supplements/SupplementsView.swift`, Plan Builder, `app/Screens/Diet/DietTodayView.swift`.
  Feature: `tests/supplements/stopped-supplements/stopped-supplements.feature`.

- [x] **T12 — WHOOP database export as compressed `.sqlite.gz`, safe import (D8-A, WHOOP only).** (9a15fd1) Notes: new code is `src/shared/foundation/GzipFile.swift`, `src/modules/whoop/backup/WhoopBackupExporter.swift`, `app/Screens/Data/WhoopBackupExport.swift`; tests in `tests/whoop/backup/` (all green; the real-size one runs with `WHOOP_REAL_SIZE=1`: 782 MB copy, export + import + every table compared, about 45 s, peak memory growth well under 300 MB; copy deleted by the test). Differences from the text above: (1) gzip is done with the system zlib (real gzip framing, checksum checked by the library) instead of the Compression framework, same 1 MB streaming; (2) SQLite refuses to open a write-ahead database read-only when its side files are missing, so the export and the staging checks open their own files normally (nothing is written to the live file); (3) import now also runs an integrity check on plain `.sqlite` files and Merge accepts `.sqlite.gz`; (4) the plain WHOOP export (`WhoopDatabaseFileService.export`, `exportWhoopDatabase`) is removed. The Mac-inspection diagnostic export in the diagnostics screen is a separate tool and unchanged. No schema change. No screen test written (UI-GATE).
  Facts: two databases. Fitness (1.3 MB) is **not** compressed and keeps its plain `.sqlite` export. WHOOP (782 MB on the
  owner's real data) gets gzip. Measured on that file: full gzip 782 → 279 MB; slim + gzip 177 MB.
  What:
  - WHOOP export offers **two** buttons: **"Full backup (.sqlite.gz)"** (lossless, default) and **"Slim (.sqlite.gz, no
    raw debug frames)"** (same rules as `WhoopStore.createSlimBundledCopy`: empties `raw_archive_frames`, `samples`,
    `events`). The old plain WHOOP export is removed.
  - Progress: phase 1 "Preparing a safe copy" (spinner + seconds elapsed; `VACUUM INTO` cannot report %), phase 2
    "Compressing NN%" (real percent), phase 3 "Checking the file", then the normal share sheet (Drive/AirDrop; see
    `docs/export-share-sheet-pattern.md`). Streamed in 1 MB pieces (Apple Compression framework + gzip framing), so
    memory stays flat.
  - **Self-check before sharing:** unpack the finished `.gz` to a temp file; `PRAGMA integrity_check` must be `ok`; row
    counts of the key tables must equal the source (for Slim: equal except the emptied tables). Any mismatch → error
    message, **no share sheet**, temp files removed.
  - **Import** accepts `.sqlite.gz` (detected by the gzip header, not the file name) and the old plain `.sqlite`. Flow:
    unpack to a staging file → integrity check + the existing database validity check + migration → back up the current
    DB → atomic swap (reuse `WhoopStore` import and `DatabaseFileService.importDatabase` backup/swap logic). The live DB
    is untouched until the staged file is proven good.
  Tests that must be green before ticking: round-trip (export → import → every table's rows equal); corrupted gzip,
  truncated gzip, empty file and a non-database file are each **refused** and leave the live DB byte-identical; Slim
  import works and the decoded tables are complete; a real-size round-trip on a temp copy of
  `localdata/whoop-*.sqlite` (delete the copy afterwards) including peak-memory sanity; progress callbacks are
  monotonic and reach 100%.
  Files: `src/modules/whoop/substrate/WhoopStore.swift` (export ~1114–1127, slim copy 1130–1165, import ~1093),
  `src/modules/data/import-export-database/DatabaseFileService.swift` (876–943), `app/Screens/Data/DataFileImporter.swift`,
  `app/Screens/Data/ImportDatabaseView.swift`, the WHOOP export screen. Update `docs/export-share-sheet-pattern.md` if
  the flow changes.
  Feature: `tests/whoop/substrate/whoop-substrate.feature` (WHOOP export/import),
  `tests/data/import-export-database/import-export-database.feature` (shared import entry).
  Schema: none.

### C. Audit follow-ups

- [x] **T13 — Coaching rules fed with real data; deload 4–6 weeks, recommend-only (D4-A).** (c811716) Notes: new code is `src/modules/whoop/coaching/WhoopTrainingPattern.swift` (pure analyser plus the reader of sessions and set logs); the engine, presenter, `TrainingRules.swift`, App Defaults, `WhoopCoachingViews.swift`, `RoomForImprovementView.swift` and `MealTimingViews.swift` are changed; tests are in `tests/whoop/coaching/`, `tests/whoop/presenter/`, `tests/insights/training-rules/`, `tests/settings/app-defaults/` (all green; the only 3 failures in the whole run are the existing missing `output/labs-catalogue.json` ones). Differences from the text above: (1) a hard day is a day with strain 14 or more, an intervals/tempo session, or 10+ min in Zone 4–5; a heavy leg day is 6+ working quad/hamstring/glute sets; (2) "within 24 h" of a heavy leg day is checked by calendar day (the day before, same day or day after), because sets have no clock time; (3) the engine recommends from block week = scheduled week onward (not only on the exact week), until a deload is logged; block week counts from the last logged deload day, else the first training day; (4) rows say "Not enough data" until there are 2 training days in the last 14; (5) the dead late-training warning now uses the Diet cutoff (`hardTrainingCutoffHours`) through one shared function, used by both places; (6) the Insights "Deload due" is a tip at 4–5 weeks and "Improve" at 6+, and its dismiss button reads "Not now"; (7) the banner is hidden while Deload Mode is on. Workout target scaling was already tied only to the Deload Mode setting (nothing starts it). No schema change. No screen test written (UI-GATE).
  Findings (audit): the coaching engine (`WhoopCoachingEngine.evaluate`) has the 1:2 hard-day spacing, same-day
  lift/cardio gap (<3 h), late-training and block-week deload logic, but `WhoopDashboardPresenter` (405–456) never fills
  `backToBackHardDays`, `sameDayCardioLiftingGapHours`, `hardTrainingToSleepHours`, `trainingBlockWeek`,
  `consecutiveCardioRestDays`, `daysSinceLongEndurance`. So the Progress rows always show a green ✓.
  What:
  1. Compute and pass those inputs from real sessions (hard day = hard-zone/strain-based day; lift/cardio gap from
     same-day session times; block week from the last accepted deload).
  2. New rule: **interval sessions away from heavy leg days** (warn when an interval/hard cardio session is within 24 h
     before or after a heavy leg lifting day), shown in the same Progress rules card.
  3. Deload window **4–6 weeks everywhere** (engine `scheduledDeloadWeeks`, Insights `DeloadRule` currently 4–8).
  4. Deload is **recommend-only**: rename "triggered" to "recommended" in copy and model; banner/card has **Turn on
     deload** and **Not now**; 3+ consecutive Red days recommend a deload but **nothing starts automatically**.
     Workout targets only scale when the existing Deload Mode setting (`setDeloadEnabled`) is on.
  5. Remove or reconcile the dead `hardTrainingTooLateWarning` (<2.0 h, never fed) with the Diet check-in cutoff
     (`hardTrainingCutoffHours`, default 2.5 h) so there is one rule.
  Examples: lifting legs Monday + intervals Tuesday → "interval close to heavy leg day" row amber; 3 Red days → banner
  "Deload recommended" with two buttons, workout targets unchanged until Turn on; week 5 since last deload → recommended.
  Failure examples: no data → rows show "not enough data", not a green ✓.
  Files: `src/modules/whoop/presenter/WhoopDashboardPresenter.swift`, `src/modules/whoop/coaching/WhoopCoachingEngine.swift`,
  `src/modules/insights/training-rules/TrainingRules.swift` (38–75), `app/Screens/Progress/WhoopCoachingViews.swift`
  (48, 141–151, 209–227, 376), `app/Screens/Insights/RoomForImprovementView.swift`,
  `src/modules/planning/view-workout/WorkoutRules.swift` (20–45).
  Feature: `tests/whoop/coaching/whoop-coaching.feature`, `tests/insights/training-rules/training-rules.feature`.

- [x] **T14 — Bloodwork "Changes" view: Improved / Deteriorated (D5-A).** (d8c909c) Notes: new code is `src/modules/labs/dashboard/LabChanges.swift` (pure range and compare logic; reads draws and results, uses `LabReader`, including personal overrides, like the marker page) and `app/Screens/Labs/LabChangesView.swift`; the dashboard card, the *Changes* tab and `LabsModel.changes` are in `BloodworkDashboardView.swift` / `LabsView.swift`; scenarios in `tests/labs/lab-changes/lab-changes.feature`, tests `LabChangesTests` (13, all green; the only 3 failures in the whole run are the existing missing `output/labs-catalogue.json` ones). Differences from the text above: (1) "Since last N draws" = the latest draw against the one N draws earlier, so N = 1 is the same as "Since last draw" (2 draws compared); (2) status words are Optimal / Suboptimal / Lab Low / Lab High; a marker with no optimal band and no lab range cannot be judged and is not listed; (3) custom dates that end before they start list nothing (the pickers stop that); (4) the row graph is the existing `LabTrendChart` (tap or drag to read a point, zone colours) opened with a graph button on the row, limited to the range; the marker detail already has the same chart; (5) new file needed `xcodegen generate`; (6) the Changes tab also follows the search box and a chapter filter. No schema change. No screen test written (UI-GATE).
  What: a fourth view **"Changes"** beside Needs Attention / Core Tested / All Tested: a dashboard card that opens the
  full list, and a tab in the tested-markers list. **Range selector:** Overall (first-ever draw → latest) · Since last
  draw · Since last N draws (stepper) · Custom dates. Two lists:
  **Deteriorated** = was Optimal at the start of the range, now not Optimal (Suboptimal / Lab High / Lab Low);
  **Improved** = was not Optimal, now Optimal. Markers with fewer than 2 draws in range are not listed. Status uses
  `LabReader` (same as the marker page).
  Each row: marker, old → new value and status words, dates; **tapping a row opens the marker detail**. The graph shown
  for a marker (row expand or detail) is **clickable** and **colour-highlights the zones** (low / high / optimal) exactly
  like the existing Bloodwork graphs (reuse the trend-band chart, see `tests/labs/trend-bands`).
  Examples: LDL Optimal in Aug, Suboptimal in Nov → listed under Deteriorated for "Overall"; ferritin Lab Low in Aug,
  Optimal in Nov → Improved; a marker tested once → not listed; range "Since last draw" with 2 draws compares only
  those.
  Files: `src/modules/labs/dashboard/LabDashboard.swift` (191–351), `app/Screens/Labs/BloodworkDashboardView.swift`
  (22–151, tab enum at top), `LabDrawService`, `app/Screens/Labs/MarkerDetailView.swift` (chart).
  Feature: `tests/labs/dashboard/dashboard.feature` (extend) or NEW `tests/labs/lab-changes/lab-changes.feature`.

- [x] **T15 — AI export: tick what to include, plus workouts (D6-A).** (1e0f73a) Notes: new code is `src/modules/data/ai-analysis-export/AiExportSelection.swift` (the seven tick boxes, the rules between them and the remembered choice) and `WorkoutsExport.swift` (the workouts section); `AiAnalysisExportService` takes the selection and an optional WHOOP database, `HeartRateExplorer.bins` is no longer private (reused for the 1-minute curve) and the screen has the checklist; scenarios in `tests/data/ai-analysis-export/ai-analysis-export.feature`, tests `AiExportSectionsTests` (14 new) plus the 14 existing export tests (all green; the only 3 failures in the whole run are the existing missing `output/labs-catalogue.json` ones). Differences from the text above: (1) the file has a `meta` block after the guide and the guide lists only the sections that are in the file; (2) the HR curve belongs to each session, so ticking it ticks Workouts and unticking Workouts unticks it; (3) only the ticked boxes are remembered (not the range or marker choice), in one settings key `ai_export_sections`; (4) Body also writes `body_measurements` (site, unit, readings); (5) a session's average/peak HR and zone minutes are the ones saved on the session; sets logged on a day with no recorded session appear as one Strength session with those fields null; (6) the curve is `start_ts`, `step_seconds: 60` and one average per minute (null where the strap had no data), null with no WHOOP database; a minute needs 5 readings; (7) Bloodwork is dropped from the file (and `meta.included`) when the catalogue is missing, and the service refuses if nothing is left; (8) a read-only check on the owner's DB showed 513 sets over 35 days and 19 sessions in 3 months, so the real file should be about 100 KB; synthetic 3-month data with 65 sessions stays under 300 KB. No schema change, no new app files. No screen test written (UI-GATE).
  What: the AI-analysis export screen gets a checklist; the date range applies to every ticked item:
  Diet plans · Daily intake (eaten vs planned) · Supplements (with stopped + reasons) · Body weight & measurements ·
  Bloodwork (before/after, marker picker as today) · **Workouts** (new: one summary per session: date, type, minutes,
  avg/peak HR, minutes per zone, exercises as `[weight, reps]` sets) · **Workout HR curve per session** (1-minute
  points, **off by default**; never raw 1 Hz). All boxes ticked by default except the HR curve. At least one must be
  ticked. The file contains only ticked sections and lists them in `meta.included`. Last choices are remembered.
  Workouts section target size ~100–300 KB per 3 months at summary level.
  Examples: only Bloodwork ticked, range 3 months → file has `meta.included: ["bloodwork"]` and no diet/workout keys;
  Workouts ticked → each session has zone minutes; HR curve ticked → each session also has ~1-minute HR points.
  Failure example: nothing ticked → export button disabled with a short hint.
  Files: `src/modules/data/ai-analysis-export/AiAnalysisExportService.swift` (4–72), `app/Screens/More/AiAnalysisExportView.swift`
  (42–53). Feature: `tests/data/ai-analysis-export/ai-analysis-export.feature` (+ golden under `tests/golden/ai-analysis-export`).
  Schema: none (choices stored as a settings key).

## Final gate (separate agent, only when T1–T15 are all `[x]`)

- [x] **UI-GATE-1 — Screenshot tour + Lavish review.** (3b6daf6) Owner approved the gallery ("all approved"). Bloodwork Changes and Markers search could not be shot: `output/labs-catalogue.json` is not on this Mac, so Bloodwork is hidden. New `PhaseJTourUITests` (short tests, each < 3 min, own screen)
  covering: Profiles & Defaults meal rows and HR-banner toggles, Diet (macro breakdown rows, rename, Previously Stopped
  chip, "Use default" prompt), Workout (Zone 4–5 detail, calisthenics screen with HR widget, global HR banner),
  Bloodwork Changes view, Markers search, AI export checklist, WHOOP export/import progress, Progress rules and deload
  banner. Run on a copy of the owner's real data. Export screenshots into the session folder, build a Lavish gallery
  (relative image paths), and wait on `npx -y lavish-axi poll`. **Do not look at screenshots**; fix only those the owner
  marks.
- [x] **UI-GATE-2 — Acceptance UI tests.** (3b6daf6) 5 tests green. Found and fixed a real bug on the way: the Previously Stopped chip never showed (2f51d44). `PhaseJUITests`: set a meal default → Diet shows it; rename a section;
  Previously Stopped badge opens reason; compressed WHOOP export runs through to the share sheet (fixture DB).
- [x] **UI-GATE-3 — Full simulator suite** (3b6daf6) Ran on a copy of the real data because `output/fitness.seed.sqlite` cannot be rebuilt here (workbook missing). 22 of 82 failed, none from round 4: 14 old tests expect seed data (the same 14 fail on the commit before round 4), 7 Bloodwork tests need the missing labs catalogue, and 1 was a flaky typing step in the new PhaseJ test (fixed, now 5/5). No old test needed a text change. Rerun on the real seed and with the catalogue to finish. via `scripts/run-ui-tests.sh` (iPhone 15 Pro Max only), fix failures
  (including old tests that expected text this round changed on purpose), clean up simulators, tick the UI-GATE tasks,
  commit and push. Then the final plain-language report: what is in the app, decisions, skipped items, open questions.

## Parked for later (not part of this round)

- Database pruning / roll-up: notes and measurements in
  [docs/design/database-size/optimization-notes.md](docs/design/database-size/optimization-notes.md). Do not start
  without the owner asking.
- Wireless battery pack (`GET_BATTERY_PACK_INFO 0x97`): status Partial (command built, never sent, reply not decoded,
  charge units not yet mapped to %). Skipped by the owner for now.
- "Rich Notification Banner Extraction" from the original request: the owner gave no detail; ask before any work.
