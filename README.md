# Offline Fitness Tracker for iPhone: workouts, PRs, body, calories and diet

![Platform](https://img.shields.io/badge/platform-iOS%2016%2B-black)
![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20SQLite-F05138)
![Data](https://img.shields.io/badge/data-offline%2C%20one%20SQLite%20file-2ee887)
![License](https://img.shields.io/badge/license-PolyForm%20Noncommercial-blue)

> An offline iPhone app for strength training. Log your sets, see the weight to lift next for every exercise, spot your PRs at a glance, track body weight, calories and measurements, and keep a daily diet whose calories feed your calorie target. Everything lives in one SQLite file on your phone: no account, no server.

## Screens

Screenshots of the real app.

### Training

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-workout.png" width="170"><br><sub><b>Workout day</b><br>every exercise with its target; <i>All</i> shows everything</sub></td>
    <td align="center"><img src="docs/screenshots/02-remaining.png" width="170"><br><sub><b>Remaining</b><br>hides what is already logged today</sub></td>
    <td align="center"><img src="docs/screenshots/03-exercise-pr.png" width="170"><br><sub><b>PR banner</b><br>gold banner, next weight, estimated 1RM, gold ★ dot</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/04-log-sets.png" width="170"><br><sub><b>Log sets</b><br>warm-ups as reference, one main set, earlier sessions to edit</sub></td>
    <td align="center"><img src="docs/screenshots/05-add-set.png" width="170"><br><sub><b>Add set</b><br>− / + on weight and reps, reps start mid-range</sub></td>
    <td align="center"><img src="docs/screenshots/06-form-question.png" width="170"><br><sub><b>Clean-form check</b><br>asked once when you reach the top reps</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/07-muscle-editor.png" width="170"><br><sub><b>Muscles worked</b><br>pick a whole region or single muscles</sub></td>
    <td align="center"><img src="docs/screenshots/12-edit-plan.png" width="170"><br><sub><b>Edit plan</b><br>main sets, warm-up sets, rep range</sub></td>
    <td align="center"><img src="docs/screenshots/13-library.png" width="170"><br><sub><b>Exercise library</b><br>names, muscle groups, how-to</sub></td>
  </tr>
</table>

### Body, progress and settings

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/08-body.png" width="170"><br><sub><b>Body</b><br>calorie target, weekly weight, what your weight says</sub></td>
    <td align="center"><img src="docs/screenshots/09-body-calories.png" width="170"><br><sub><b>Daily calories</b><br>default from a date, edit any day</sub></td>
    <td align="center"><img src="docs/screenshots/10-progress.png" width="170"><br><sub><b>Progress</b><br>measurements with % from target, volume per muscle</sub></td>
    <td align="center"><img src="docs/screenshots/11-more.png" width="170"><br><sub><b>More</b><br>backup, deload, history start, past data</sub></td>
  </tr>
</table>

## Features

**Training**
- **Workout per day:** each exercise shows its working weight and a progression chip. Pick a day, tap an exercise, log.
- **All / Remaining filter:** *Remaining* hides the exercises you have already finished today, so the last ones are not many scrolls away. The app always opens on *All*.
- **Main and warm-up sets:** the main set is logged and counted (the circle reads 0/1). Warm-ups (0 to 3 per exercise, defaulting to `70%` and `90%` and editable in **More → Profile & Defaults**) are listed with their weights as a reference and are never logged.
- **Calisthenics Skill-Tree & DAG Progression System:** exercises support both **`weightlifting`** and **`calisthenics`**, backed by a configurable SQLite + JSON DAG (`output/calisthenics_pipelines.json`) pre-seeded with 5 pipelines (`pull_bar`, `compression_lever`, `inversion_press`, `planche`, `human_flag`) and 12 skill nodes (`pb_01_submax_pullups` through `hf_01_human_flag`). Unlocked active sub-steps surface automatically on matching workout days (`Mon`, `Wed`, `Fri`, or any custom bound day) with `CALISTHENICS` and `🔒 Tendon Lock` badges, graduate only when gate targets and Clean Form (+ zero tendon pain on locked straight-arm skills) pass, unlock multi-prerequisite child skills automatically, chart step level + reps/hold seconds without weight-drop flags, and remain 100% editable/exportable/importable inside **Calisthenics Skill Tree & Editor**. Tapping a Calisthenics card (or *Log Sets* in the Skill Tree) pushes the *Log Skill Step* screen in from the right, like a weightlifting or stretching exercise, with the same live heart-rate and zone widget pinned at the top.
- **Maintenance / Cardio / Mobility exercises:** a third exercise type (e.g. StairMaster 15 min, Cobra Stretches 3 × 30 s) measured in minutes or seconds. It sits in the plan, is ticked off with a timestamp (a set of weight 0 and the planned amount), and never shows a trend, PR banner, clean-form question or stagnant/declining warning. Older databases are upgraded by rebuilding the `exercises` table (SQLite cannot change a CHECK in place); plan JSON export/import keeps the type and unit.
- **Live HR and zone on every exercise screen:** the Workout screen's live heart-rate and zone widget is pinned at the top of each exercise (display only; the Workout screen keeps the lock-screen card and HIIT timer). The zone line reads "Zone 2: 24 min elapsed · target 150 min".
- **Numbered exercise pins in Workout History:** each past workout's heart-rate curve shows gold circles 1, 2, 3… at the time every exercise (weights, calisthenics, cardio, stretches) was completed (its last set), matching the numbered list under the chart, which is in completion order. Workouts logged without times show no pins.
- **Merge split workouts:** two finished workouts on one day with a gap under 10 minutes are offered as one: the "Merge Split Workout?" alert when you stop the second, and "Merge with Adjacent Workout" on any session in Workout History. The result runs from the first start to the last end, keeps both sessions' exercise logs (listed in completion order), and recalculates heart rate, zone minutes and Strain from the strap over the whole span (with no heart-rate data it adds the two sessions' zone time and keeps the higher Strain).
- **Tappable weekly zone cards:** the Zone 2 and Zone 4–5 cards on the Workout screen open a sheet listing every contributing date, workout name (or "Outside workouts"), average and peak heart rate and minutes in the zone. The rows add up to exactly the card's number (the card itself is computed from the same rows). **Look back at any week:** the sheet opens on today's window and has `‹ Prev Week` / `Next Week ›` (steps follow the weekly window: Mon–Sun, Sun–Sat or Rolling N days; Next is off once the range holds today) and a **Custom** pill for any date range. The header reads `152 of 150 min · 12-14 → 12-20` with a `✓ Target Met` badge once the target is reached. A straight cumulative line runs from 0 on the first day, with one dot per session at the running total, to the final total on the last day, against a dashed target line. For a range that is not 7 days the target is scaled (weekly target × days ÷ 7, rounded; 10 days of Zone 2 = 214 min). An empty range keeps the frame, the 0 line and the switcher with a short message. **Where the minutes came from:** one thin stacked bar under the chart splits the range by source — emerald Strength, slate grey Outside workouts, bright blue Post-Meal Walk and violet Cardio / HIIT (only the ones present) — with a legend of colour dot, name, percent and minutes (e.g. `Strength 52% (79m)`); percents are rounded so they always add up to 100. An empty range draws no bar. **Session cards:** each row keeps its date, name, `Avg · Peak bpm` and minutes, and adds a left border in its category colour, a background fill scaled to the longest session in the range (79 min = 100%, 32 min ≈ 41%) and a small heart-rate track with a dot at Avg and a tick at Peak on the zone's bpm range (Zone 2: its floor to just under the Zone 3 floor; Zone 4–5: the Zone 4 floor to max heart rate), labelled e.g. `120–139 bpm`. Time outside workouts has no Avg/Peak, so it shows no track.
- **Tick which activities count, and Summarize by Category:** each zone sheet has tick boxes for Strength, Outside workouts, Post-Meal Walk and Detected cardio (activities you confirmed from detection, pink), plus Cardio / HIIT (violet) only when other cardio exists. All start ticked and are remembered separately for each of the two cards. Only ticked types count, everywhere and in every Progress mode: the sheet header, `✓ Target Met`, line, source bar and list, the Workout cards, the live-workout line, the lock screen and the Progress targets. A card with something unticked says so, e.g. `140/180m · 2 types off`. The 5% weekly progression check, the aerobic ceiling and load spacing still count everything. **Summarize by Category** (off each time the sheet opens) shows one card per ticked type, e.g. `Outside workouts (6 entries) · 96 min · Avg 121 · Peak 134`, with the average weighted by minutes; rows without heart rate show `—` and are left out of it.
- **Activity timer with Timed Hold:** the HIIT button is now **Activity** and offers three modes: HIIT Time, HIIT HR and the new **Timed Hold** (get-ready countdown, hold, repeated for N sides or sets, e.g. 4 × 30 s with a 20 s get-ready). The strap buzzes at the countdown start, at each hold start and end, and with a long buzz when the last set ends. Presets saved earlier still load (get-ready defaults to 20 s).
- **Custom progress mode:** pick your own two zone slots (from-zone, to-zone and a weekly target of 1–2000 min, shown as hours too). It starts at Zones 2–3 = 180 min and Zones 4–5 = 30 min, with presets **Max Cardiovascular Health** (Zone 2 = 150, Zones 4–5 = 30) and **Full Optimization** (Zones 1–3 = 300, Zones 4–5 = 60). Save refuses a target outside 1–2000, a from-zone above the to-zone, or two slots that share a zone. While Custom is active, the Workout cards, sheets, live-workout line, lock screen and Progress show the slot titles (e.g. `Zone 2–3`), your bpm ranges and targets; a sheet range other than 7 days scales the target (× days ÷ 7). Zone 1 minutes count only during logged or confirmed activities. The setup is kept when you switch to another mode; the built-in modes stay at Zone 2 150 min and Zone 4–5 50 min.
- **Custom safety switches:** all off to start, so Custom shows only the two target lines, with no warnings and no deload banner. Each switch adds the same check line as its built-in mode and never changes a target. From General Health: gray-zone drift ceiling (your own bpm, default 140, allowed 80–220), 80/20 split with the 5% weekly cap, 1:2 load spacing, intervals away from heavy leg days, and the Red Recovery override (deload suggestion on 3+ Red days or at your 4–6 week deload). From VO2 Max: >85% HRmax 3×/week (Slot 2's ticked minutes against its target), the 7 h/week aerobic ceiling and the 10K limiter split. From Max HRV: the 1.5–3 h long run not counted as gray zone, the 4-day HRV rebound stage and the flush alert after more than 2 rest days. From Reduce RHR: step-scaled 110–130 bpm, caffeine ≤100 mg before 12:00 and the 3-week cycle (week 3 suggests half volume). Switches never change the built-in modes.
- **Activity Detected – what were you doing?:** an auto-detected heart-rate rise asks for a type (Post-Meal Walk, Casual Walk, Cardio / Run, Strength, Cycling, Sports, Ignore) instead of always becoming a workout. A post-meal walk is still saved, so its time counts toward Zone minutes, steps and Strain, but it is left out of Workout History and the logged-sessions list and is never offered for merging. Ignore dismisses the detection. Whatever you confirm keeps its average and peak heart rate and time in each zone from the strap (also after you change its times), so the grey-zone check can see it; sessions saved earlier without heart rate are filled in once after updating, without changing zone totals. Progress names your own Zone 2 range, e.g. `Zone 2 (118–134 bpm)`; the grey-zone drift ceiling stays 140 bpm (130 in Reducing RHR).
- **Body tab grid, Heart Rate explorer and Calories & Weight explorer:** below the four top tiles (Longevity & Vitality, Stress, Guided Breathing, 24-Metric Trends) come two half-width rows: Steps & Zones | Waking & Post-Meal, and Heart Rate | Calories & Weight. **Heart Rate**: live HR on top; Today / 7D / 30D with 15m / 30m / 1h bins (1m and 5m when one day is open from a dragged point); a shaded personal-normal band (last 30 days' 15-minute averages, mean ± 1 SD) and an average line labelled "Today's Average" or "7-Day / 30-Day Baseline". **Calories & Weight**: a draggable dual line with no axes, each line stretched between its own lowest and highest value (the three calorie lines share one scale), a white scrubber and a SELECTED box (kcal and weight to 2 decimals), a Same-Day (D) / Next-Day (D+1) weight toggle, and a checkbox for each of Total kcal, Planned kcal, Extra kcal and Weight kg so only the lines you want are drawn (Total and Weight start on; Extra shows dots on days extra food was logged).
- **Per-plan JSON export and single-food import:** *Export Plan (.json)* on the active plan (Diet → Plan) and *Export (.json)* on each saved diet write only that plan's foods and supplements (recipe ingredients included) with every nutrient group, glycemic load and cost, plus exact quantities, units and grams, through the share sheet. The file uses the same keys as the full export, so it imports back. *Import Foods (.json)* also accepts a single food object or a one-element array and never touches other foods; a new name is added, and a name that already exists asks "Override existing food data or keep current?" (with several clashes: Override all, Keep all or Review each). *Export Blank / Sample Food Template (.json)* (Diet → Foods) writes one empty food with every field the food export has, plus a help block that marks `name` and `unit` as required and says what each optional field does and what it is when left out; the calculated fields (calories, glycemic load, cost per base quantity) are there but ignored on import. Fill it in, or add more food objects, and import it. A food missing `name` or `unit` is refused with the number of the food and the field name, and nothing is added, so the unedited template is refused too. Cost has no block of its own: `price` and `pack_size` are the cost fields. `_help`, `schema_version` and any other key the importer does not read are ignored, never rejected, and `140` and `31.0` are accepted alike (so is a number written as text, like `"12"`). When a value has the wrong type the alert names the exact path and the mismatch, counting foods from 0 like the file, e.g. `foods[1].fat: expected a number, found text "lots"`; a file that is not JSON says so with the parser's position (`The file is not valid JSON: Invalid value around line 1, column 11.`).
- **Previously Stopped badge:** mark a supplement as stopped (date and optional reason) on its food form. An amber **Previously Stopped** chip then shows on its row in Diet → Foods, More → Supplements → Your supplements, the Plan Builder and Diet Today (and when you pick it for a plan); tap it for a small sheet with the stop date and your reason. A supplement that was never stopped shows no chip.
- **WHOOP backup as `.sqlite.gz`:** More → WHOOP Telemetry Database (and the WHOOP Band screen) offer **Full backup (.sqlite.gz)** (every table, lossless) and **Slim (.sqlite.gz, no raw debug frames)** (empties `raw_archive_frames`, `samples` and `events`). The screen shows *Preparing a safe copy… N s*, then *Compressing NN%*, then *Checking the file…*; the file is unpacked again and its integrity and every table's row count are checked, and only then does the share sheet open (any mismatch shows an error and nothing is shared). On the real 782 MB database a full backup is about a third of the size. **Import** takes `.sqlite.gz` (found by its first bytes, not its name) or a plain `.sqlite`/`.db`: it is unpacked to a staging file and checked (integrity, WHOOP tables, upgrade) before the current WHOOP database is backed up and swapped; a damaged, cut-off, empty or non-database file is refused and the live database is not touched. The Fitness database export stays a plain `.sqlite`.
- **Export for AI analysis (More → Tools):** one combined JSON for an agent. A checklist says what goes in: Diet plans · Daily intake · Supplements · Body weight & measurements · Bloodwork · Workouts · Workout HR curve. All are ticked except the curve, which is off by default and ticks Workouts with it (the curve belongs to each session). At least one must be ticked, or the Export button is disabled with a short hint. Your last ticks are remembered (one settings key, no schema change). The file holds only ticked sections and lists them in `meta.included`. Workouts give one summary per session: date, type, minutes, average and peak heart rate, minutes in each zone and the exercises as `[weight, reps]` sets (about 100 KB for 3 months of training); the curve adds one average per minute to each session, never the raw once-a-second stream. Pick a range (Current plan only, last 3 / 6 / 12 months, all time, custom dates) and blood markers (all, only out-of-optimal, or hand-picked and searchable). It opens with a guide describing every section (never how to analyse them) and holds: diet plan versions and what changed between them, full nutrition of the foods used, planned against eaten food per day, supplements (stopped ones with date and reason), body weight and measurements, workouts, blood draws with their context (fasting, alcohol, biotin, illness…) and results, and the active patterns. Each result keeps the ranges apart: `vault_standard_range`, `vault_optimal_range`, `lab_printed_range` (what the lab printed), `range_used_for_status` and the vault's named low/high bands. Named patterns (`lab_patterns`) and discordances (`lab_discordances`) are separate sections. Time-series sections stay strictly inside the range. When no blood draw is inside it, `lab_draws` gives every marker's newest result on or before the end date, grouped by draw date (the marker choice applies to those newest results); `body_measurements` likewise gives each site's latest reading. Such entries, and patterns or discordances worked out only from older data, are tagged `"as_of_date": "YYYY-MM-DD"` and `"outside_export_window": true`. A section with nothing to list is never a bare empty list: it is a `note` in words, such as `{"note": "Nothing recorded on or before YYYY-MM-DD"}`. The guide explains the tags and the note.
- **Workout History, Zone-Tinted Live HR Hero Card & Weekly Window:** open **Workout History** from the Workout tab to step through any day's logged exercises, exact set timestamps, continuous 1 Hz WHOOP HR curve, and Zone 0–5 breakdown. Starting a live workout displays a full-width **Zone-Tinted Hero Card** (`Z0`–`Z5` dynamic palette, `42 pt` BPM, `ZONE X · NAME`, elapsed clock, live sparkline, and real-time Zone target progress bar) paired with a single-glance Lock-Screen notification (`🟢 128 BPM — ZONE 2 (AEROBIC)`) throttled to Zone transitions + every 15 seconds. Weekly Zone 2, Zone 4–5, `80/20` split, `+5%` progression cap, and `3.0 h/wk` strength benchmarks follow a configurable **Weekly Window** (**Strict Calendar Week `Mon–Sun`** by default, any start weekday such as `Sun–Sat`, or **Rolling `N` Days**).
- **Cycle-scoped coaching & deload alerts:** dismissing a Deload, Training Setup, or WHOOP Coaching banner hides it for the active weekly cycle (`(rule_id, cycle_key, dismissed_at)`) rather than permanently muting future weeks.
- **Workouts & Routines JSON export/import:** export and import exercises, routines, saved workouts, and active workout plans as `.json` from **Plan** or **More → Tools** without losing historical `set_logs`.
- **Unified Back muscle group:** *Upper Back* and *Lower Back* are consolidated into one **Back** group across routines, exercise filters, and weekly volume tracking.
- **PRs in gold:** reaching the top of the rep range with clean form is a PR. It shows as a gold banner, a gold ★ on the best-set chart and a gold chip on the list, with the next weight worked out from your estimated 1RM. If the form was not clean the app says to repeat the weight instead.
- **Clean-form check:** one question, asked once per exercise per day when you reach the top reps: "Did every rep have a full contraction?".
- **Fast logging:** − / + buttons on weight (2.5 kg steps) and reps, reps start in the middle of the range, log a set for an earlier day, edit or delete any set, and look up or fix any past day.
- **Best-set chart:** the best set of each session as a line (kg above each point, reps below), plus the estimated 1RM after every set.
- **Muscle diagram:** shows which muscles an exercise trains. It is automatic and editable per exercise, with a picture for every side of the body that has a worked muscle.
- **Deload mode:** a lighter week that scales the weight and both ends of the rep range for display only, with an option to ignore deload sessions in your progress. Deload is only ever recommended (after 4–6 weeks without one, or 3+ Red recovery days): the banner offers **Turn on deload** or **Not now**, and workout targets scale only once Deload Mode is on.
- **Saved workouts:** Edit plan → Saved workouts keeps the whole workout plan under a name, lets you tap or preview any workout's days, muscle counts, and exercises before switching, and lets you duplicate, rename, or delete any saved workout (including presets). Logged sets belong to exercises, so history and working weights carry over.
- **Routines:** ready groups of exercises (like recipes for food), browsable by muscle (matching both exercise group labels and primary muscle anatomy such as *Back*, *Shoulders*, *Chest*, *Arms*, *Legs*). Create a routine from scratch with **+ New routine**, edit/duplicate/rename/delete any routine (including presets), save any workout day as a routine, and use *+ Add routine* on a day to copy its exercises in (exercises already there are skipped).
- **Coach presets:** coach routines and workouts (`output/meridian-presets.json`), synced silently on launch; use, duplicate, edit, rename, or delete them freely.
- **Plan, muscle coverage, and library editing:** add, rename, reorder and delete days and exercises, set main sets, warm-up sets and rep ranges, and name days by number or weekday. Each workout day header shows its working sets and primary muscle set counts, a top **Weekly muscle coverage** card checks all days combined against each muscle's weekly hard-set range (default `10–20`), and **Targets** lets you set custom `min–max` ranges (including `0` minimum) for any muscle region (respected by Room for improvement's Weekly sets check too).

**Body, WHOOP Telemetry & Global Search**
- **Global Search:** tap the magnifying glass at the top right of **Body** or top of **More** to jump straight to any metric, screen, workout tool, diet feature, or bloodwork panel.
- **WHOOP 4.0 / 5.0 / MG integration:** background BLE sync on a dedicated non-UI queue with multi-burst progress, automatic nocturnal sleep staging and HRV/RHR/Readiness scoring, date-bound 3-ring Triad card (tap any contributor metric on Recovery, Strain, or Sleep to inspect its history), a **Unified 4-Signal Overnight Canvas** with 28-day personal baseline bands and single vertical scrubber, a dedicated **24-Hour Waking & Post-Meal HR / Skin Temp** dual-line scrubber with Wake/Meal/Workout markers and one-tap `+25 min` zoom pills, a consolidated **Fitness Age & 5-Factor Vitality** card, a standalone **Stress** curve with translucent Workout bands and Meal (`ate_at`) markers, a dual-mode **`1h | 30m | 15m | 5m | 1m` Steps & HR Zones** timeline with a `< HH:00–HH:59 >` 1-hour focus picker (`Selected vs. All` and `Selected Zones Breakdown`), and **24-Metric Trends** (including intraday Heart Rate & Skin Temp binning at `1m`–`30m`). Every line chart across the app—including **`Body Weight · 14 Days`** with `kg` Y-axis scale labels—uses clean Start/End X-axis dates and finger-drag scrubbing.
- **Weigh-ins:** log your weight on any day, edit or delete old ones (auto-synced into **More → Profile & Defaults**).
- **Calories & deliberate Goal Mode:** a daily default that starts on a date you choose, a single-day override, and an explicit **Goal Mode** (`Maintain`, `Cut`, `Bulk`). Diet breaks, refeeds, and cutting-speed checks fire **only** when Goal Mode is explicitly set to *Cut*, so natural weight loss while eating cleaner at Maintenance never triggers cutting alerts.
- **Effective calories:** digestion uses part of what you eat (protein 25%, carbs 7.5%, fat 1.5%, alcohol 0%: the middle of the vault's ranges). The Body card shows total and effective side by side; *Details* breaks the cost down by macro and chooses whether targets and maintenance use total or effective calories. Saved diets show both too.
- **Refeeds (while cutting):** a card on Body lets you pick refeed weekdays or dates, with the vault's guidance (1–2 days at maintenance, extra mostly carbs, protein and fat unchanged). On a refeed day it shows the maintenance target and you mark it *Refeed done*, *Normal day* or *Skipped*. After 6 weeks of deliberate cutting Room for improvement suggests a 1–2 week diet break (stronger at 12), and cut-rate checks wait 3 days after a refeed.
- **What your weight says & Bloodwork:** your actual deficit or surplus from the weight trend sits right above **Bloodwork** on Body, above *Recent weigh-ins* and *Recent calories*.
- **Break mode:** start a break today or plan one with dates (More → Break mode). Break days need no food, workouts or weigh-ins and are left out of the calorie maths. Afterwards the Body tab says *Recalibrating* until there are 14 days of weigh-ins after the break (two clean weeks to compare), and keeps a *Before your break* card with maintenance, what you were eating, whether you were cutting or bulking, and your weight before and after.
- **Calorie history:** step back (‹ ›) or pick any past day on the Body tab to see maintenance, calories eaten, deficit or surplus, the target and cutting macros as they stood that day, worked out only from weigh-ins and food up to then.
- **Measurements & site units:** targets that grow or reduce in `in`, `mm`, `cm`, or `%` (caliper skinfolds in `mm`, body fat in `%`, tape sites in `in`/`cm`), % from target, and a colour tolerance (green, amber, red). Open a site and tap **+ Add reading** or switch its unit.
- **Volume per muscle:** training volume over time for each muscle group.

**Diet**
- **Food library:** foods, supplements and packaged snacks with nutrition (per 100 g, per serving or per piece) and price. Optional extra nutrients fold away by group: 11 amino acids, MUFA/PUFA/trans fat, EPA/DHA/ALA/omega-6 and the omega-3 form, alcohol (7 kcal/g) and caffeine, 15 vitamins (including **Vitamin D** in `mcg` and **Vitamin D3** in `IU`, which combine automatically at `40 IU = 1 mcg` and display both `mcg` and `IU` on targets and coverage screens), 10 minerals, and **Compounds & functional ingredients** (**Creatine monohydrate**, **Glycine**, and **Psyllium husk** in `g`). A blank is *unknown*, never 0, and recipes add their ingredients up; a trans-fat extra shows a red dot and its grams. Calories come from the label when you type them, otherwise from protein, carbs and fat. Editing a food updates every day that used it.
- **Recipes:** a recipe is made of other foods, for one piece or a whole batch ("makes 9 pieces", "makes 1000 g"). Its nutrition, cost, **Glycemic Load**, **per-meal Amino Acids**, and **Daily Target nutrients** (fiber, vitamins, minerals, omegas, compounds — with expandable per-ingredient contributors) are worked out automatically from the current ingredients. *Cook for* shows every ingredient scaled to another amount (11 pieces → 5) without changing the recipe, and *Duplicate as a new recipe* copies it under a new name to make a variation (Maintenance shake → Soybean shake).
- **Daily plan & live nutrition feedback:** your meals and quantities, with live **Planned daily targets** (`X of Y met`, expandable by nutrient to see which planned foods supply how much and spot missing vitamins/minerals) plus per-meal kcal/protein/fat/GL and a **GL & aminos** button right on every planned meal card so you never build a meal blind. On **Today → Daily targets**, every row (Fiber, then **Protein, Carbohydrates and Fat** (like Fiber they read `eaten / planned g` with a progress bar, amber below and green at or above the active plan's planned grams; Fat adds a small caption such as `bracket 53–93 g (20–35% of calories)`; extra foods add to what was eaten and never move the target; closed until tapped, then grams per food, planned foods largest first and "Extras · food" last, adding up to the day's total; Planned daily targets show full bars, and a recipe's profile or a day with no plan keeps grams only), Vitamins including Vitamin D in both `mcg` and `IU`, Minerals, Omegas, and Compounds) also taps open to list contributing foods and meals in descending order with amounts and `%` share. A plan change starts on a date you choose (today by default) and never rewrites earlier days. Nothing counts on Today until you tick it: tick an item, or one box to tick a whole meal, as you eat. A new meal can be placed anywhere ("After Brunch"), and the ↑ ↓ arrows move a meal; like every plan change they apply from the edit date, so earlier days keep their meals. The pencil next to a meal name **renames** it from the edit date on (a blank name, or a name already used in that plan, is refused and nothing changes); its items, ticks and times that day follow the new name, other diets and earlier days keep the old one, and the meal's default time carries over to the new name unless you already set one for it.
- **Extras:** log something that is not in the plan by pieces, grams or share of a pack ("4 biscuits" from a 250 g pack of 35), see the result before saving, and re-add recent extras in one tap. Tap an extra to change how much (3 pieces to 4) without adding another, or remove it. Each extra can say when it was eaten (Morning, Noon, Evening, Night; guessed from the clock) and carry a note, and the list is grouped by time of day.
- **Quick add:** for food with no label. *By weight* logs grams against a preset food whose unit stands for a weight (fill in "grams one unit stands for" on the food); *Calories only* logs just the calories. Both take a name of their own ("Kaju katli"). Upgrading to schema 19 makes "Extra calorie batches" 12.7 g carbs + 5.5 g fat per 100 kcal batch (70/30 by grams, as outside snacks and sweets are mostly carbs) standing for 20 g of food, and recounts every day it was logged.
- **Did you eat these?** When you open today in Diet, planned meals of the last 7 days that were left unticked are listed: *Ate it* ticks the meal on its day, *Skipped* records that you really skipped it so the app stops asking. Break days and days with typed calories are never asked about.
- **Daily plan, calorie-sorted meals, proportional fiber & smart meal-time prompt:** items inside each meal sort highest-to-lowest by calories (keeping `0 kcal` supplements at the bottom). Fiber targets scale proportionally at **`14 g / 1,000 kcal`** for both individual recipes and your planned daily calories (without an artificial `28 g` recipe floor). When ticking a meal on Today more than 1 hour away from its default meal time, an inline prompt lets you keep the current clock time, use the default meal time, or pick a custom time. **More → Profile & Defaults** lists one default-time row for every meal in the Active Diet and the Saved Plans (including meals you create), and names match ignoring capitals, spaces and hyphens, so `Pre-Workout` and `Pre Workout` share one default. A wrong time (e.g. `25:99`) is refused with a message and nothing is saved. A meal row with a saved time has a ✕ button that removes it (the meal goes back to its built-in or fallback time), and saved times for meals that are in no current plan are listed underneath with their own ✕, because a new meal with the same name would pick them up.
- **Saved diets (editable in place) & Foods/Diet JSON round-trip:** Plan → Saved diets keeps any diet under a name, and tapping **Preview / Edit** lets you add foods, change quantities, move meals, or delete items directly inside a saved diet without altering your active plan until you choose *Use from…*. The pencil beside a meal renames it inside that saved diet only. **Export Foods & Diet Plan (.json)** and **Import Foods (.json)** serialize every food's macros, 40+ micronutrients/aminos/fatty acids/compounds, GI & Glycemic Load, cost/pack metadata, recipes, active plan, and saved diets for external AI review while keeping historical meal ticks intact.
- **Multivitamin stack builder:** defaults *With today's food* to your **full planned daily diet** (even before meals are ticked) and lets you switch the food baseline to any Saved Diet, individual meal, or eaten-so-far profile.
- **Cycles:** an item can follow a cycle: weeks on and off counted Monday to Sunday (for example 2 on, 1 off), days on and off, chosen weekdays, or training days. Off days are greyed, not counted in calories or cost, and need no tick.
- **Targets:** protein is a minimum (180 g by default). Fat follows the vault: 20–35% of the day's calories, and never under 0.8 g per kg of 7-day average body weight (whichever is higher is the minimum). All the numbers are editable.
- **Cost and calories:** every day shows its total calories, macros and cost. The Body tab, the weekly average and the calorie target use these days.

**Supplements** (More → Tools → Supplements)
- **Library:** every supplement the vault covers, *worth taking*, *conditional* or *not recommended*, with the reason, dose, forms, timing, cycling, test-first markers, interactions and side effects. Search a product before you buy it. Where the vault gives two different numbers both are shown as *unresolved*. Each test-first line shows your latest matching lab result (or "not tested yet").
- **Your supplements:** each supplement in your foods is matched to the library, and daily grams of Creatine monohydrate (`3–5 g`), Glycine (`3–5 g`), and Psyllium husk (`5–10 g`) sum across all foods, blends (such as a mass gainer), recipes, and supplements regardless of product naming. Room for improvement flags a dose outside the vault's range, a not-recommended product, test-first supplements with your latest result for each test, and starting two new supplements less than 2 weeks apart.
- **Multivitamin stack & optimizer:** preloads verified Brand-Claim profiles (*Centrum Men*, *MuscleBlaze Biozyme 5 in 1*, *MuscleBlaze MB-Vite Daily*, *A to Z Multivitamin*, alongside *Becadexamine*), lists every tracked vitamin and mineral explicitly with `0 / target` when absent (never `"unknown"`), lets you combine 0–3 units across multiple multivitamins in *Tablets only* or *With today's food* mode, flags fat-soluble (A, D, E, K) and Upper Limit breaches, and includes a one-tap **Suggest Best Stack** optimizer for highest safe target coverage.
- The library file (`output/supplement-library.json`) is in the repository and bundled at build time.

**AI diet review** (More → Tools → Export diet for AI review)
- Writes one markdown file: the planned day meal by meal (calories, protein, fibre, leucine), the eaten average over the logged days of the last 14 (each nutrient against its daily target, plus which nutrients have no data), extras eaten, supplements with their library verdict, and open Room for improvement items.
- Share it with an agent that has read the vault. It checks what the app deliberately does not: iron vs tea and coffee, soaking and sprouting, omega-6 sources, absorption pairings and supplement timing. Reviews are saved to `docs/reviews/`, which is git-ignored.
- Run it whenever the diet changes.

**Bloodwork** (Body → Bloodwork; shown when `output/labs-catalogue.json` is bundled)
- **Guided quick-start & ★ Mandatory Core Tests:** a 4-step plain-English *How Bloodwork Works* walkthrough, gold **★ Core** badges on the ~22 foundational Tier-1 markers, and a top *★ X Mandatory Core Tests Pending* tracker splitting *Never tested* vs *Retest due* so you never wonder if all 80+ markers must be ordered at once.
- **Bloodwork Dashboard & latest-per-marker engine:** combines strictly the newest logged value of each marker across split draws (ignoring superseded older results), runs all 101 multi-marker rules, 6 clinical pattern engines, and 5 discordances against that unified snapshot, and presents a compact scannable hub (*Combined interpretations*, *Needs attention*, *★ Core tested*, *All tested*, and *Tested by system* ordered attention-first) that opens dedicated drill-down views on tap.
- **Changes (Improved / Deteriorated):** the dashboard's fourth card (beside *Needs attention*, *★ Core tested* and *All tested*) and a *Changes* tab in the tested-markers list show which markers moved out of or into optimal. Pick the range: *Overall* (first-ever draw to the latest), *Since last draw* (the latest two draws), *Since last N draws* (stepper; the latest draw against the one N draws earlier) or *Custom dates* (only draws inside them). **Deteriorated** = Optimal at the start, now Suboptimal / Lab High / Lab Low; **Improved** = not Optimal at the start, now Optimal. Status is read exactly as on the marker page. A marker with fewer than 2 draws in the range, or no optimal band to judge by, is not listed. Each row shows the old → new value and status words with both dates; tap it to open the marker, or tap the graph button to see the same zone-coloured, tappable trend chart as the marker page, limited to the range.
- **Markers quick chips & custom filter:** filter the marker catalogue in one tap (*All*, *★ Core*, *★ Core · Not done*, *★ Core · Done*, *Non-Core · Done*, *Non-Core · Not done*, *Optimal*, *High*, *Low*) or open **Custom filter** to combine Tier × Testing status (including *Retest due*) × Reading × System chapters. Typing in the search box waits half a second after your last key, then filters on a background thread and shows only the finished list (a newer search cancels an older one, so typing never freezes).
- **Visual range bars & gene-adjusted targets:** proportional color-coded horizontal spectrum bars (*Low → Normal → Optimal green → High*) with a glowing **You** pin on every numeric marker screen and compact mini-bars inside each draw, dynamically shifting optimal bounds and displaying *Standard optimal → Your gene target* when `MTHFR`, `APOE e4`, `HFE`, or `Factor V + TRT` genotypes are active.
- **Five-tier status & exact pattern signatures:** every reading is placed as *clinically low* (below the lab range), *suboptimal low*, *optimal*, *suboptimal high* or *clinically high*, so drift inside the lab range never reads as out of range; a band the vault itself names low or high is clinical even inside the lab range. Alerts, the six patterns, simple patterns, retest/follow-up suggestions and dashboard "outside range" counts trigger only on clinically low/high; suboptimal values appear only in the dashboard's areas for improvement. A value inside a band the vault itself tags optimal or acceptable reads as optimal (green). Every computed ratio the owner listed (HOMA-IR, TG:HDL, Free T3:rT3, NLR, MLR, TSAT, BUN:Creatinine, AST:ALT, corrected calcium, T:E2, QUICKI, FAI, LH:FSH, Na:K) uses the owner's optimal / suboptimal / clinical cutoffs, in `LabRatioCutoffs`. The six pattern engines (`02.14.01`–`02.14.05`, `02.15.01`) fire only when their exact `patterns.json` numbers are met (for example Thyroid Conversion needs TSH 1.0–2.5, Free T4 1.0–1.4, Free T3 < 3.0, rT3 > 15 and FT3/rT3 < 0.15); Inflammation Cascade needs a repeat hs-CRP > 1.0 taken 2–4 weeks apart, as the vault says. A subtype never raises a pattern on its own.
- **Draw methods for your body (⚑ Special draw):** every `specimen_and_assay` entry is compiled; the planner and each marker screen show the methods that fit your sex and context (TRT/HRT, steroids, biotin), required ones in red (male Estradiol needs ultrasensitive LC-MS/MS; ACTH a chilled tube on ice), preferred ones in amber (Free T by equilibrium dialysis, hs-CRP, RBC magnesium/folate). A red **⚑ Special draw** pill sits beside **★ Core** wherever the routine method would mislead you.
- **Computed ratios with an explanation:** adds Free Androgen Index, LH:FSH, QUICKI and Na:K next to corrected calcium and T:E2 (the vault's bands win where it already defines a ratio); every ratio (these and HOMA-IR, TG:HDL, AST:ALT, BUN:Creatinine, NLR, MLR, TSAT, Mentzer, FT3:rT3, non-HDL) opens a screen with its formula, required markers, optimal band, what high and low mean and the caveats. The dashboard lists the latest ratios.
- **Trend charts with zone bands:** each marker's history chart is shaded green (optimal), amber (inside the lab range but not optimal) and red (outside the lab range).
- **Multi-profile support & 193-marker AI JSON template:** switch between **Hitesh** (default) and family profiles (each with its own name, sex, birth date, draws, genotypes, and personal overrides). Export a complete **193-marker JSON template** (`id`, `name`, `unit`, `description`, `"included": false`, `"value": null`), upload a `.json` file or paste AI-filled JSON (with markdown-fence, trailing-comma, and unit-case tolerance), and choose which profile receives the import.
- **Draws, full editing & smart unit scaling:** add or edit any draw (date, time, lab with 1-tap saved lab-name chips, and all 16 pre-analytic prep fields), and edit or delete any individual logged result directly from its draw or marker screen without deleting the whole draw. Each result row shows the expected unit and typical range, auto-converts marker-specific conventional/SI/molar/affine units (including glucose, lipids/cholesterol `mmol/L`, albumin & hemoglobin `g/L`, hormones `pmol/L` / `nmol/L` / `µmol/L`, BUN `urea mmol/L`, and magnesium/zinc/selenium molar units, while reading isoform-variable markers such as Lp(a) directly against native `nmol/L` or `mg/dL` bands), warns and offers a 1-tap unit switch on 10×/100×/1000× scale mismatches, accepts custom unit multipliers when a lab prints an unlisted unit, and supports `< LOD` detection limits, dipstick words, titers (`1:80`), assay selection (`LC-MS/MS`, `Equilibrium dialysis`, `Immunoassay`), and paired Systolic/Diastolic blood pressure.
- **Pre-analytic validity gate:** checks collection time (7–10 AM hormone peak), fasting (skipping fasting-exempt markers), biotin/training/alcohol/iron/illness washouts, assay pitfalls, and urinalysis specific gravity (`< 1.005` dilution masking, `> 1.030` concentration artifact) and squamous contamination before flagging a result.
- **Demographic strata, reading & trajectory:** selects the matching reference and optimal stratum for your sex, age at draw date, assay/specimen, and modifiers; unions adjacent undisputed optimal sub-bands while keeping true vault contradictions as *disputed zone*; reads `needsLabRange` tests against your lab's ULN; and tracks draw-over-draw deltas, annualized velocity (PSA, eGFR, Globulin, Cortisol:DHEA-S vs personal baseline), 2-draw persistence, and baseline resets when switching commercial labs.
- **Calculated ratios & 6 pattern engines:** works out same-draw and latest-snapshot ratios (HOMA-IR, TG:HDL, TC:HDL, non-HDL, remnant cholesterol, globulin, A/G, BUN/creatinine, AST/ALT, corrected calcium and sodium, anion gap, transferrin saturation, UIBC, NLR and MLR including auto-derived differential counts, Mentzer, zinc:copper, T:E2, DHT/T, Free T3:reverse T3, Cortisol:DHEA-S, Free PSA %, spot UACR), evaluates the 6 multi-marker pattern engines (*Thyroid Conversion*, *HPA Axis Dysregulation*, *Inflammation Cascade*, *Iron & Inflammation*, *Metabolic Dysfunction Cluster*, *Heart Risk*) with matched phenotypes, progression stages, differential look-alikes, read-only Diet/Training/Waist context, and cross-marker discordance alerts.
- **Safety escalation & stepped actions:** unconditional and symptom-paired panic checks, multilineage cytopenia detection, specialist routing, stepped interventions (*Foundations → Nutrition → Supplements → Educational Tier 4* when drug notes are on), and red *What not to do* guardrails.
- **Plan a draw:** sex-filtered baseline panels with per-marker draw/assay notes, automatic reflex follow-up `co_tests` for out-of-optimal markers, conditional reverse-triggered genetic tests, `07.04.*` *Do Not Buy* guardrails, optional Tier 2/3 upgrades, interactive Draw-Day Checklist (*Night before*, *Morning of*, *Post-draw*, *What to record*), prep countdown timeline, and retest windows.
- **Bidirectional Genetics (Volume 07), quick filter chips, TRT/Rx context & AI export:** 24 clinical gene rules across Forward (`Genotype → Bloodwork/Diet/Rx`) and Reverse (`Bloodwork/Meds/Context → Conditional Genetic Test` for unlogged `HFE`, `FUT2`, `HLA-DQ2/DQ8`, `LCT/MCM6`, `G6PD`, `Factor V / Prothrombin`, and `CYP2D6/2C19`, toggled On by default in **TRT & Rx**), quick filter chips & search (*All*, *Worth knowing*, *Conditional · Triggered*, *Conditional*, *Logged*, *Not tested*, *Skip / Do Not Buy*), strict **Skip / Do Not Buy — Test Phenotype Directly** (`07.04.*`) locks, **Clinical-Grade / Physician-Ordered Lab** vs consumer SNP-chip warnings, mandatory gluten and post-hemolysis assay-timing guardrails, and `# Conditional Genetic Tests Warranted` in `labs-review-<date>.md`.

**Room for improvement** (Diet → Today)
- **Today:** what fired today or yesterday, worst first: trans fat (Fix), leucine under 3 g in a protein meal, fiber under 14 g per 1,000 kcal (with the psyllium fix), fat outside 20–35% / under 0.8 g per kg, EPA + DHA under 250 mg, caffeine in the evening (stop 8–10 h before bed), and your own rules: flax or chia, collagen not counted. *Dismiss* hides an item for that day.
- **Trends:** each rule over 7, 30 or 90 days as a strip (red fired, green fine, grey no data) with "fired on x of y days".
- **Setup:** one-time fixes to the diet plan: fewer than 3 protein meals, planned meals under 3 g leucine, low fiber or fat, omega-3 form not rTG or algae. They go away when the plan is fixed, or *Accept* them.
- **Training:** back-to-back weekdays that train the same muscle (leave ~48 h; spreading days uses more of the 24–48 h protein window), a deload recommended when a key lift (the first exercise of a day) drops 2 sessions in a row, 4–6 weeks pass without one, or recovery signs pile up (**Turn on deload** or **Not now**; nothing switches deload mode on by itself), a stalled key lift (no new best in 4 sessions), weekly hard sets per muscle outside 10–20, and a cut outside 0.5–1% of body weight a week or a surplus outside 5–10% (only when Goal Mode is explicitly set to *Cut* or *Bulk*).
- **Labs:** doctor alerts, results outside optimal (with the vault's actions for that side), disputed zones, patterns across markers, retests due and gene items; *Dismiss* hides one. **Archived:** accepted items (still tracked) and rules that don't apply to you (not checked); *Restore* brings them back.
- **Check-in (optional):** on Diet → Today, urine colour (Clear, Pale yellow, Dark yellow), a walk tick after each meal (any time that day; yesterday stays editable), heavy sweat yes/no, and once a week the signs of being under-recovered. Unanswered is no data. Dark urine 2 days running, clear 3 days running, and 3+ recovery signs two weeks running show up in Room for improvement; walks are only a weekly share.
- **Sweaty activity (More → Tools):** for a hike or long sweaty session, how much Himalayan salt and potassium chloride to put in the water you carry and how often to sip, from the vault's per-hour numbers. Your daily workout mix is left as it is.
- **Meal Profile (GL & Amino Acids) & Daily targets:** each real food meal (*Brunch*, *Dinner*) shows a **Meal Profile** sheet with total Meal Glycemic Load (`GL = Σ GI × Net Carbs / 100`, Low/Medium/High) and per-meal Amino Acids (`Leucine 2.9 g`, `Isoleucine 1.3 g`, `Histidine 1.0 g`, etc.), plus descending food contributor `%` drill-downs when you tap GL or any amino acid. Whole-day *Daily targets* tracks fiber, vitamins, minerals and omega-3/6 with `0 / target` for absent nutrients.

**WHOOP Band, Biometrics & 5-Mode Coaching** (Body, Workout, Diet, Progress & More → WHOOP Band / Defaults & Rules)
- **Direct BLE transport & hardware controls:** connects natively to WHOOP 4.0 (Harvard), WHOOP 5.0, and WHOOP MG (Maverick) over CoreBluetooth with state restoration (`com.openwhoop.ble.central`), zero-duty `StandingConnect` auto-reconnect, Gen5 `0x78` R22 8-flag unlock, live historical sync progress bar (*Syncing · Up to [Date, Time] (%)* / *Synced up to …*), Normal (`Exact`) & Smart Wake (`0x60` light-sleep window) 7-day silent alarms (`0x42` / `0x43` / `0x45`), wrist vibration tests (`0x13` / `0x4F`), user-gated `0x1D` Restart Band, and a Battery Drain History chart.
- **Byte-exact decoders & atomic pre-ACK durability:** verifies CRC-8/CRC-16/CRC-32 wire frames, decodes Gen4 `R24`/`v12` & `R10` and Gen5/MG `v18` 1 Hz records (signed skin temperature in `°C` or `°F`, `-5000` sentinel handling, dynamic acceleration, sleep states, and subsecond `beat_ts_ms` RR reconstruction), and commits every burst under `PRAGMA synchronous = FULL` inside `BEGIN IMMEDIATE ... COMMIT` before transmitting `0x17` flash-trim ACK. Long catch-up syncs (tens of thousands of rows) are stored in batches of 500 as they arrive, so memory stays flat; the strap is only told to trim at the end of the burst, and an error mid-way keeps the stored batches and sends a negative ACK so the next sync resumes without duplicates. The sync progress on screen refreshes at most 4 times a second.
- **Dedicated Recovery, Strain, OpenStrap-style Sleep & Steps screens:** tapping each hoop on **Body** opens its dedicated drill-down — **Recovery** (drivers, 21d illness baseline check, and 31-day color-coded draggable bar graph), **Day Strain** (cumulative intraday `0–21` Banister TRIMP curve and HR Zones 1–5), **Sleep** (4-lane Awake/REM/Light/Deep hypnogram, optical stage confidence ranges, concrete `p20–p80` Against-Usual bars, 4 synchronized overnight HR/HRV/Breathing/Skin-Temp charts, 7d wake consistency, and nap compliance), and **Steps & Zones** (hourly steps graph, interactive HR Zone 0–5 checkmark step calculator, and `stepTicksPerStep` gait filter without HealthKit). Auto-detected workouts and naps surface in a prominent review banner right under the triad.
- **One night stays one night:** waking up does not split the night. Sleep blocks with up to 4 hours awake between them are one night, as long as the strap stayed on with a heartbeat. The awake time shows as Awake, never counts as sleep, is left out of night resting heart rate, HRV, breathing rate and skin temperature, and can still count toward zone minutes. Blocks more than 4 hours apart are not joined; the longest one is the night. A night you edited by hand is left as it was.
- **No half nights, and naps work:** a night worked out while you were still asleep is worked out again when newer strap data arrives, if it was last worked out before 13:00 on the morning you woke. Once after updating, every automatic night that has strap data is recalculated in the background (nights you edited by hand are never touched). Lying still with a low heart rate for a while during the day is offered as a nap once; dismissing it sticks.
- **Longevity, Live Treadmill VO2, Outdoor GPS VO2, Breathe & 24-Metric Explorer:** Nes 2011 Waist VO2 Max (auto-synced strictly from `site = 'Waist'`, excluding `'Belly Button'`) & Uth 2004 fallback, Gompertz Vitality & Body Age, **Live Treadmill VO2 Run (`0x03`)** with editable post-run **Treadmill Display Distance**, Outdoor GPS 1-km Split submax VO2 Max, Guided Breathing (`23` protocols + L2 `Calm Me` with 1-pulse inhale vs spaced 2-pulse exhale wrist haptics), 24-hour Baevsky Stress & 3-Process Alertness Forecast, and a touch-scrubbable **24-Metric Trends** explorer with 28-day personal normal bands. Each metric's daily chart has a **Default | Custom** switch: Default draws the 28-day band; Custom draws your own lower and upper limits (prefilled with the current band, or empty when there is too little data for one), saved per metric as `app_default.trend_band.<metricId>`. Temperature limits are stored in °C and follow the °C / °F choice; a lower limit that is not below the upper one is refused.
- **Workout Live Zones, Dual-Mode HIIT & 5-Mode Coaching:** live `0x03` workout HR, true rolling 7-day Zone 2 (`/150m`) & Zone 4–5 (`/50m`) waking 1 Hz minutes, post-workout Timeline × HR chart with `✓` exercise set pins, Dual-Mode Concentric HIIT (**Time Intervals** plus **HR Threshold** in *Fixed Rounds*, *Total Duration*, or *Open ∞* modes with `10s` hysteresis), **5-Mode Coaching** (*General Health*, *Maximizing VO2 Max*, *Maximizing HRV*, *Reducing RHR*, *Custom*) separating your **Active Focus ✓** from live mode **Previewing**, live EWMA `CTL (42d) / ATL (7d) / TSB` trend, **Live WHOOP Peak-HR Calibration Test** (+ 30d 1 Hz peak detector), editable meal `ate_at` & pre-sleep cutoffs on **Diet**, centralized **Defaults & Rules**, and a 115-marker **JSON Lab Tests Inserter** on **Bloodwork**. **HR zone-change alerts** are off by default: with *Wake Screen / Banner on HR Zone Change* off, no zone-change notification is posted at all (the live card stays passive and the in-app zone chip keeps following your heart rate); *Vibrate on HR Zone Change* works on its own and vibrates the phone. Tap the **Zone 2** or **Zone 4–5** weekly card to see each workout (or time outside workouts) behind it; a full minute is counted in the zone its average heart rate falls in, so short spikes inside a lower-zone minute do not count. An empty week shows a black card saying so, and a failed read shows the reason instead of a false empty list. **Coaching rules use your real sessions:** the Progress rules card checks 1:2 hard-day spacing, a lift and cardio less than 3 h apart on the same day, and a new row, **Intervals away from heavy leg days** (amber when an interval or hard cardio session is the day before, the same day or the day after a day with 6+ quad/hamstring/glute sets). Block week counts from your last logged deload day (else your first training day), and hard training too close to bed uses the one *Hard training cutoff* from Defaults & Rules (also used by the Diet check-in). With fewer than 2 training days in the last 14 days a row says *Not enough data* instead of a green tick. The scheduled deload is 4–6 weeks (App Defaults). A slim **live heart-rate banner** (BPM, zone, elapsed time) shows above the tabs only while a workout is active, on the tabs you switch on in *Profiles & Defaults* (Workout on; Body, Diet, Progress and More off to start). It lives once on the root container, and the switches and the banner read and write the same stored keys through one key function, so a changed switch shows on the next tab change without a restart.
- **Dual-database architecture (`fitness.sqlite` + `whoop.sqlite`):** stores high-volume 1 Hz / RR telemetry in a dedicated `whoop.sqlite` file compatible with OpenStrap `.db` exports alongside independent Import / Export / Merge controls so weekly workout/diet/labs backups stay fast and lightweight.

**Data**
- **Two offline SQLite files** on the phone: `fitness.sqlite` (workouts, body, diet, supplements, bloodwork, genetics) and optional `whoop.sqlite` (1 Hz & RR band telemetry, compatible with OpenStrap `.db` exports). Export, restore, or import either independently. Older files are upgraded automatically.

## Quick Start

For developers. Developed with Xcode 27.1 (Swift 6.4); the package targets iOS 16 and later. You also need [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/ihiteshmodi/iphone-fitnessapp.git
cd iphone-fitnessapp

swift test                # logic tests, no simulator needed
# Expected (last lines): Executed 533 tests, with 10 tests skipped and 0 failures (0 unexpected)
#   the 10 skipped need a seeded database (see "Configuration")

xcodegen generate         # creates FitnessApp.xcodeproj from project.yml
# Expected: Created project at .../FitnessApp.xcodeproj

open FitnessApp.xcodeproj # pick an iPhone simulator and press Run
# Expected: the app opens on "Set up your data"; choose "Start empty" to try it
```

## Everyday commands

```sh
swift test                                   # logic tests, no simulator needed
WHOOP_REAL_SIZE=1 swift test --filter WhoopBackupTests/testRealSize   # round-trips a temp copy of localdata/whoop-*.sqlite (about a minute)
cd tools/seed-db && python -m pytest         # seed tool tests (needs its own venv)
xcodegen generate                            # creates FitnessApp.xcodeproj from project.yml
scripts/run-ui-tests.sh WorkoutFlowUITests   # one UI test class, live progress, Ctrl-C to stop
```

The UI test runner shows a live progress bar and stops when the tests finish. It runs on the iPhone 15 Pro Max simulator, the only device the app is used on (it finds the simulator by name; set `SIM_UDID` to use another). It uses `output/fitness.seed.sqlite` (build it with `tools/seed-db/build_seed_db.py`), or the database named in `UI_SEED_DB`; `DietUITests` and the `PhaseA`, `D`, `G`, `H`, `I` and `J` classes add the made-up demo diet on top. `PhaseJUITests` covers round 4 (meal default times, meal rename, Previously Stopped, compressed WHOOP export; the WHOOP test needs `UI_WHOOP_SEED_DB`), and `PhaseJTourUITests` is its screenshot tour. `PhaseKUITests` covers round 5 (Prev Week and empty-week on the zone sheets, the live heart-rate banner on Diet, and zones that follow a new age, tested max heart rate or hand-set bounds; needs `UI_WHOOP_SEED_DB`), and `PhaseKTourUITests` is its screenshot tour. `PhaseLUITests` covers round 6 (unticking an activity type, a Custom preset, a Custom trend band that survives a restart and the banner on More; needs `UI_WHOOP_SEED_DB` with data in the current week), and `PhaseLTourUITests` is its screenshot tour (set `TEST_RUNNER_UIGATE_NIGHT=yyyy-MM-dd` to show one night on the sleep screen).

34 older UI tests are switched off (they show as "skipped"), because they expect the data in the old `output/fitness.seed.sqlite`, and neither that file nor the spreadsheet it was built from is available. They are the ones calling `UITestSeed.skipUntilTestDataIsBack()`, and include all of `WorkoutFlowUITests`; remove that call to switch a test back on. The runner does not start a class whose tests are all switched off.

Layout review: `PhaseATourUITests` screenshots every Phase A screen. Run it on a migrated copy of your own database to see real names and amounts:

```sh
UI_SEED_DB=/path/to/migrated.sqlite scripts/run-ui-tests.sh PhaseATourUITests
xcrun xcresulttool export attachments --path .uitest-logs/PhaseATourUITests.xcresult --output-path .shots
```

## Build an unsigned .ipa (for LiveContainer)

```sh
xcodegen generate
xcodebuild -project FitnessApp.xcodeproj -scheme FitnessApp -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath .derived-device \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
# ** BUILD SUCCEEDED **
mkdir -p Payload && cp -R .derived-device/Build/Products/Release-iphoneos/FitnessApp.app Payload/ && zip -qry FitnessApp.ipa Payload
# FitnessApp.ipa is created in the current folder
```

If `output/fitness.sqlite` exists at build time it is bundled and offered as **Load my data** on first launch. Without it the build contains no data and the app starts on **Set up your data**.

## Install the .ipa on your iPhone

The .ipa you build is unsigned, so it has to be installed with a sideloading tool. Pick one:

**LiveContainer** ([project page](https://github.com/khanhduytran0/LiveContainer))
1. Install LiveContainer on your iPhone (it is itself sideloaded, see its README).
2. Get `FitnessApp.ipa` onto the phone (AirDrop, iCloud Drive or the Files app).
3. In LiveContainer open the **Apps** tab, tap **+**, and choose `FitnessApp.ipa`. Wait for it to finish installing.
4. Tap the app in the list to launch it.
5. If the file picker will not let you select a database file inside the app, open the app's settings in LiveContainer and turn on **Fix File Picker**.

**AltStore or SideStore** ([AltStore](https://altstore.io), [SideStore](https://sidestore.io))
1. Install AltStore or SideStore on your iPhone and sign in with your Apple ID.
2. Put `FitnessApp.ipa` on the phone, open the store app, go to **My Apps**, tap **+** and choose the file.
3. With a free Apple ID the app expires after 7 days; refresh it from the store app to keep it.

**Sideloadly** (Mac or Windows, [sideloadly.io](https://sideloadly.io))
1. Connect your iPhone, open Sideloadly and drag `FitnessApp.ipa` into it.
2. Enter your Apple ID and click **Start**.
3. On the iPhone, open **Settings → General → VPN & Device Management** and trust your Apple ID profile.

On iOS 16 and later you may also need to turn on **Developer Mode** (**Settings → Privacy & Security → Developer Mode**) and restart the phone. Menu names can differ slightly between versions.

## Usage

### Track your diet

1. **Diet** tab → **Foods**: add your foods (**+ New food**) with their label values, and recipes (**+ New recipe**) with their ingredients.
2. **Plan**: add each food to a meal with its quantity. Changes start on the date shown at the top (today by default). Tap an item to give it a cycle, such as 2 weeks on and 1 week off.
3. **Today**: nothing counts until you tick it. Tap an item to tick it as eaten, or tap the box next to a meal's name to tick or clear the whole meal. **+ Add extra** logs anything else.

Worked example (a 250 g pack of 35 biscuits, label per 100 g: 480 kcal, protein 7, carbs 70, fat 18; you ate 4):

```text
One piece:   250 ÷ 35 = 7.14 g
4 pieces:    4 × 7.14 = 28.6 g
Calories:    480 × 28.6 ÷ 100 = 137 kcal  (protein 2.0 g, carbs 20.0 g, fat 5.1 g)
```

Importing an existing spreadsheet of foods and a diet is possible with [`tools/diet-import`](tools/diet-import/README.md).

### Log a workout day

1. **Workout** tab: pick a day. Each card shows the working weight and a chip: green *Increase reps*, amber *Same weight, clean*, or gold *★ Go to 72.5*.
2. Tap **Remaining** to hide the exercises you have finished.
3. Open an exercise. Follow the warm-up weights, then tap **+ Add set**. Weight and reps have − / + buttons; tap a number to type it.
4. If the reps reach the top of the range, the app asks **"Did every rep have a full contraction?"**. Yes counts as a PR; No means the same weight next time.

Worked example (rep range 10 to 15, last session 35 kg × 15, answered Yes):

```text
Banner:        ★ PR last time · clean form — Increase weight to 40 kg
Est. 1RM:      35 × (1 + 15 / 30) = 52.5 kg
Next weight:   52.5 ÷ (1 + 10 / 30) = 39.4 → rounded to the nearest 2.5 kg = 40 kg
Do today:      40 kg   (warm-ups at 70% = 28 kg and 90% = 36 kg when 2 warm-up sets are planned)
```

## Configuration

There are no environment variables or secrets. The app is configured by settings stored in the database (change them in the app) and by two optional build-time files.

### Settings (stored in the `settings` table)

| Setting | Where in the app | Default | Required |
|---|---|---|---|
| Count history from | More → Progress history | `2026-08-31` (seeded) | No |
| Name days by | More → Plan / Edit plan | numbers | No |
| Deload on | More → Deload week | off | No |
| Deload weight multiplier | More → Deload week | `1` | No |
| Deload reps multiplier (both ends of the rep range) | More → Deload week | `0.75` | No |
| Ignore deload sessions in progress | More → Deload week | on | No |
| Protein g per lb | Body → Macro rules | `1.2` | No |
| Fat % of calories | Body → Macro rules | `25` | No |
| Protein minimum (diet) | Diet → Plan → Targets | `180` g | No |
| Fat share of calories (diet) | Diet → Plan → Targets | `20` % | No |
| Fat ceiling per lb of body weight (diet) | Diet → Plan → Targets | `0.4` g | No |
| Live heart-rate banner (`app_default.hr_banner.workout` / `.body` / `.diet` / `.progress` / `.more`) | More → Profiles & Defaults | Workout on; Body, Diet, Progress, More off | No |
| Metric Explorer band (`app_default.trend_band.<metricId>`) | Body → 24-Metric Trends → the metric's chart | Default (28-day band) | No |
| Custom mode slots (`app_default.custom.slot1` / `slot2`) | Progress → Custom | Zones 2–3 = 180 min, Zones 4–5 = 30 min | No |
| Custom safety switches and gray-zone ceiling (`app_default.custom.switches` / `gray_ceiling`) | Progress → Custom | all off, `140` bpm | No |
| Activity types left out of each zone card (`whoop.zone_types_off.first` / `.second`) | Workout → a zone card's sheet | none (all ticked) | No |
| Measurement tolerance | Progress → ±3% | `3` % (amber beyond it, red beyond 10%) | No |

### Build-time and launch options

| Option | What it does | Default | Required |
|---|---|---|---|
| `output/fitness.sqlite` | If presNon-personal coach routine & workout templates; in the repository, bundled, and synced silently on launch | bundled | No |
| `output/nutrient-values.csv` | Approved reference nutrient & glycemic-index values for foods (`name,key,amount`); in the repository, bundled, and synced silently on launch | bundled | No |
| `output/supplement-library.json` | The vault's supplement library; in the repository and bundled (More → Supplements) | absent (library hidden) | No |
| `output/labs-catalogue.json` | The bloodwork and genetics catalogue compiled by `tools/labs-catalogue/compile_clinical_rules.py` (and `merge_catalogue.py`); in the repository (owner's choice) and bundled when present | absent (Labs hidden) | No |
| `-UITestImportPath <file>` | Simulator tests only: import this database at launch | unset | No |
| `-UITestInitialTab <0-4>` | Simulator tests only: start on a tab (0 Workout, 1 Body, 2 Diet, 3 Progress, 4 More) | `0` | No |

## Reference

This app has **no server and no HTTP API**. This section documents the local database and the rules the screens follow.

### Database tables (schema version 25)

| Table | Holds |
|---|---|
| `exercises` | Library: name, muscle group, how-to |
| `plan_days`, `plan_entries` | Training days and their exercises: main `sets`, `warmup_sets` (0 to 3), min and max reps |
| `set_logs` | Every logged set: date, exercise, weight kg, reps, deload flag |
| `form_checks` | Clean-form answer per exercise per day (1 clean, 0 not clean) |
| `saved_workouts`, `saved_workout_days`, `saved_workout_entries` | Whole workout plans kept under a name |
| `routines`, `routine_entries` | Ready groups of exercises with sets and rep ranges |
| `exercise_muscles` | Muscles chosen per exercise (no rows means automatic) |
| `muscle_set_targets` | Optional per-muscle weekly hard-set range overrides (`min_sets`, `max_sets`, defaulting to `10–20`) |
| `body_weights`, `body_measurements`, `measurement_targets` | Weigh-ins, readings, targets with a grow or reduce direction and unit (`in`, `mm`, `cm`, `%`) |
| `calorie_defaults`, `calorie_entries` | Calories per day from a start date, and single-day overrides |
| `food_nutrients` | Extra nutrients per food (leucine, trans, epa, vitamin_d…); no row means unknown |
| `foods`, `recipe_items` | Foods, supplements and packaged snacks with nutrition, glycemic index (`0–115`) and price; recipes and their ingredient lines |
| `diet_plans`, `diet_plan_items` | The daily plan from a start date, with each item's meal, quantity and cycle |
| `diet_meal_skips` | Planned meals knowingly skipped on a day |
| `diet_day_ticks`, `diet_extras` | Plan items ticked as eaten on a day, and extras eaten on top of the plan (with an optional name, time of day and note) |
| `saved_diets`, `saved_diet_items` | Diets kept under a name: a copy of the plan's meals, foods, quantities and cycles |
| `break_periods` | Break mode: start and end day of each break (no end while it is still on) |
| `insight_dismissals`, `insight_rules` | Room for improvement: items dismissed for a day, and rules accepted or marked as not applying |
| `checkins`, `meal_walks`, `recovery_signs` | The optional check-in: urine and sweat per day, walks after meals, weekly recovery signs |
| `refeed_days` | Refeed dates chosen while cutting and what each day was marked |
| `lab_draws` | Blood draws: date, time, lab and pre-analytic state (fasted hours, hard training in 72 h, alcohol, biotin/iron stopped, recent illness, sleep, acute stress, vaccine/surgery, medications, cycle day) |
| `lab_results` | One result per marker per draw: numeric value, optional `<` / `>` limit operator, paired secondary value (BP diastolic), qualitative/titer text, custom unit multiplier, specimen/assay, and optional printed lab range |
| `lab_genotypes` | One genotype per gene, picked from that gene's table in the genetics volume, with the date it was entered |
| `settings` | The settings above |

The schema lives in `src/shared/database/schema.sql`. Older files are upgraded in place when opened (versions 1 to 6 are covered by tests).

### Rules

| Rule | Definition |
|---|---|
| Estimated 1RM | Epley: `weight × (1 + reps ÷ 30)` |
| PR | A session reaching the top of the rep range with clean form (older sessions without an answer count as clean). Not during deload |
| Next weight after a PR | `1RM ÷ (1 + min reps ÷ 30)`, rounded to the nearest 2.5 kg, always above the weight lifted |
| Reps in Add set | Start at `ceil((min + max) ÷ 2)`, for example 8 to 16 gives 12 |
| Warm-ups | Driven by **More → Profile & Defaults** (default `70%` and `90%` of working weight; 3 warm-ups uses `55%`, `70%`, `90%`) |
| Calorie target | Maintenance = calories eaten minus the daily surplus implied by the change between the last two 7-day average weights (3,500 kcal per lb). Calories eaten = the average of the 7 days ending the day **before** the latest weigh-in, so a morning weigh-in never pulls in the day still being logged; a diet day with nothing ticked and no extras is left out, not counted as 0. Target = maintenance × goal multiplier |
| Calories on a day | The value typed for that day, else the ticked items of the diet plan in force plus extras (0 until something is ticked), else the default plus any extras |
| Food calories | The label value when typed, otherwise `4 × protein + 4 × carbs + 9 × fat` |
| Recipe | Ingredients added up, divided by what the recipe makes. Always worked out from the current foods |
| One piece | The weight typed for a piece, else `pack size ÷ pieces in the pack` |
| Diet fat range | Minimum = the larger of `20% × calories ÷ 9` and `7-day average weight in kg × 0.8`; maximum = `35% × calories ÷ 9` |
| Cycle | Weeks on and off count from a Monday and repeat; days on and off count from any date; weekdays and training days follow the calendar |
| Measurement colour | Only the wrong direction counts: within the tolerance is green, beyond it amber, beyond 10% red |

### Errors the app shows (validation messages)

| Message | When |
|---|---|
| `Reps must be at least 1` / `Weight cannot be negative` | Adding or editing a set |
| `Pick today or an earlier date` | Logging or editing a set for a future day |
| `Warm-up sets must be between 0 and 3` | Saving a plan entry |
| `Min reps cannot exceed max reps` | Saving a plan entry |
| `Tolerance must be between 0% and 50%` | Changing the measurement tolerance |
| `Log body weight for both of the last two weeks` | Calorie target without enough weigh-ins |
| `A food with that name already exists` / `Give the food a name` | Saving a food |
| `Flour is used by a recipe, a plan, a saved diet or a logged day` | Deleting a food that is still in use |
| `A recipe cannot contain itself` | Adding an ingredient that leads back to the recipe |
| `Enter an amount above 0` / `Loose rice has no piece size` | Adding an extra |
| `Choose at least one weekday` / `A weekly cycle starts on a Monday` | Saving a cycle |
| `Target must be 1 to 2000 minutes` / `From-zone cannot be above to-zone` / `The two slots cannot share a zone` | Saving the Custom mode slots |
| `Gray-zone ceiling must be 80 to 220 bpm` | Saving the Custom mode gray-zone ceiling |

## Database file

The live file is `Documents/fitness.sqlite` inside the app. Copy it out (Files app, or LiveContainer's "Open Data Folder") to back it up, or use **Export** in the More tab. To restore, copy a `.sqlite` file into the same `Documents` folder: it is listed on the first screen and under **More → Backup**. Older database versions are upgraded automatically on open.

```bash
sqlite3 fitness.sqlite "select count(*) from set_logs;"
# one number: how many sets you have logged
sqlite3 fitness.sqlite "select performed_on, weight_kg, reps from set_logs order by id desc limit 1;"
# one row, for example: 2026-10-26|35.0|15
```

## Layout

| Path | What |
|---|---|
| `src/shared/` | SQLite schema and wrapper, settings, exercise library |
| `src/modules/<capability>/<feature>/` | Domain logic per feature (planning, logging, nutrition, progress, data) |
| `tests/<capability>/<feature>/` | `.feature` scenarios and the XCTest specs that mirror them |
| `app/` | SwiftUI app (screens, theme, view models) |
| `appUITests/` | Simulator UI tests and the screenshot tours |
| `tools/seed-db/` | Python tool that builds a seeded database from a spreadsheet |
| `tools/diet-import/` | Python tool that imports a diet spreadsheet (foods, recipes, plan) into the database, and writes a made-up demo diet for the UI tests |
| `tools/anatomy/` | The muscle diagram source; `node tools/anatomy/generate-swift.js` writes the Swift data file |
| `docs/design/` | Impact maps, HTML mockups of every screen, and their screenshots |
| `scripts/run-ui-tests.sh` | UI test runner with a live progress bar |

## License

Licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE). You may use, change and build on this app for noncommercial purposes, such as personal use, hobby projects, study, and non-profit or educational use. Commercial use needs my permission: contact me through my [GitHub profile](https://github.com/ihiteshmodi).
