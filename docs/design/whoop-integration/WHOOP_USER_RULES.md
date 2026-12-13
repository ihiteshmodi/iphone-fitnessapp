# Whoop 5.0 integration (later)

Status: **not built.** This is the plan to come back to if the app ever reads Whoop data. The rules combine the program notes (Vol 06: cardio, recovery, sleep) with the operational thresholds from the Whoop optimization system.

To prevent orthosomnia and over-tracking, the integration is structured into **three distinct layers**:
1. **Daily Principles (Static In-App Guidance):** Non-obsessive execution guardrails shown as contextual tips—never tracked as pass/fail alarms.
2. **General Health Mode (Default):** Foundational daily checks for sustainable recovery, cardio base, sleep, and meal timing.
3. **Goal-Specific Modes (Manual Toggle Overrides):** User-selectable focus modes (**Maximizing VO2 Max**, **Maximizing HRV**, **Reducing RHR**) that dynamically override thresholds when specializing for a 90-day block without cluttering everyday life.

*(Note: Bloodwork panels and supplements remain intentionally excluded from this spec and live in the dedicated lab/supplement module.)*

---

## Data needed from Whoop (CSV export or API v2)
| Data | API v2 Endpoint / Source | Used for |
|---|---|---|
| Workouts: start, end, duration, sport, strain, average/max HR, time in zones 0–5 | `/v2/activity/workout` | Zone 2 minutes, Zone 4–5 minutes, gray-zone drift, long endurance detection, cardio vs. lifting spacing, diurnal frontloading |
| Max HR (measured or 1-mile calibration) | `/v2/user/measurement/body` + app override | Zone limits and `> 85%` max HR threshold |
| Daily resting HR, HRV (`hrv_rmssd_milli`), Recovery Score / Color | `/v2/recovery` | 2–4 week baselines, deload signals, red-recovery override logic |
| Cycle aggregates: daily strain, step count | `/v2/cycle` | Target strain verification, step-adjusted easy cardio duration (`Reducing RHR` mode) |
| Sleep: start, end, total stage time (light + SWS + REM), `nap` flag | `/v2/activity/sleep` | Dynamic sleep need by day type, steady wake time, gap since last meal, nap compliance |
| App Journal & Logs (built with integration) | Local app DB | Meal timestamps, pre-bed carbs/alcohol, caffeine cutoff (`< 100 mg` before 12:00 PM), lifting schedule |

---

## Layer 1: Daily Principles (Static Guidance / Non-Tracked Guardrails)
Displayed as lightweight coaching cards or pre-workout tips—not daily pass/fail flags:

* **Diurnal Stress Curve:** Frontload high physical, metabolic, and cognitive stress into the morning/early afternoon so cortisol and Whoop stress taper down to low lows by night ("high stress morning, low stress night").
* **Cardio Modality ("Vehicle") Matching:**
  * *Zone 2 / Easy days:* Use any enjoyable low-impact modality (cycling, brisk walking, swimming, pickleball) to accumulate volume without joint wear.
  * *Zone 4–5 / Hard days:* Prefer **running** or **rowing** (~86% muscle recruitment) so your cardiovascular system hits its ceiling before local leg fatigue stops you (cycling often causes quad failure before peak HR).
* **Workout Fueling by Intensity:**
  * *Easy (Zone 1–2):* Fasted is fine; no extra carbs needed.
  * *Moderate:* Add electrolytes (sodium).
  * *Hard (Intervals / Threshold / Long Run):* Take **30–60 g fast-digesting carbs** pre-workout with **minimal fat and low fiber** to prevent GI cramps, plus **30 g carbs/hour** for sessions lasting over 60 minutes.
* **Weekly Progression Ceiling:** Never increase total weekly cardio volume by more than **5%** week-over-week.
* **Session Definitions:**
  * *Strides:* **6–8 × 20-second** fast bursts (with 30 s walk rest) tacked onto the end of easy runs to maintain fast-twitch fibers without fatigue.
  * *Tempo / Threshold:* **20–40 minutes** at a sustained, uncomfortable pace (fastest pace sustainable for ~1 hour) to raise lactate clearance capacity.

---

## Layer 2: General Health Mode (Default Active Mode)
Runs automatically in the background for everyday health, recovery, and sustainable training:

| Check | Rule | Note |
|---|---|---|
| Zone 2 weekly minutes | At least **150 min/week** minimum in Zone 2; build toward **5 h/week** across Zone 1–2. Maintain consistently for **3 months** before expecting RHR/HRV shifts. | **HR Cap:** Keep heart rate between **110 and 140 bpm** (talk test wins if HR drifts). Starting from zero: 20–30 min × 3 days. |
| Gray zone | "Easy" sessions that drift above **140 bpm** (or Zone 2 ceiling) waste effort. | Flag the session and suggest slowing down (exempted for the weekly long endurance run in *Maximizing HRV* mode). |
| 80/20 intensity split | About **80% easy, 20% hard** weekly volume (1–2 hard interval/tempo sessions/week). | Weekly chart. Overridden by limiter splits when *Maximizing VO2 Max* mode is active. |
| Weekly load spacing | Follow **1 hard day** with **2 easy/rest days**. Never stack back-to-back high-strain days. Skip hard sessions when tired, after poor sleep, unfuelled, or on heavy leg days. | Uses workout strain + morning sleep/HRV. |
| Cardio vs. lifting & strength benchmark | Best on different days; next best 3–6 h apart; lift first if same session; keep intervals away from heavy leg days. **Strength benchmark note:** Compare actual weekly lifting time/frequency against the **3 h/week (3 × 45–60 min)** longevity guideline and note how close the current block is. | Evaluates actual lift sessions logged in the app without forcing rigid volume overrides. |
| HRV, RHR & strain override logic | Compare HRV/RHR against your **2–4 week average**. **Red recovery override:** If Whoop shows Red recovery *only* due to poor sleep or late-meal logs (not physical overload), keep normal strain target; if **3+ consecutive Red days** occur, trigger a rest/deload banner. | Never compare with other people or brands. Resting HR several beats above normal → tired, stressed, or ill. |
| Dynamic sleep duration | Minimum sleep scales by daily load: **≥ 7.0 h** on rest days, **≥ 7.5 h** on lifting days, **≥ 8.0 h** on endurance cardio days. | Computed from total stage sleep + that day's logged workout type. |
| Sleep consistency & naps | One wake time 7 days a week (stay within **30 min**; a weekend drifting 2 h late counts as jet lag). **Naps:** Standard naps **< 20 min before 2:00 PM**. If sleep-deprived, wake on time and take a **90-min nap** (after 3–4 h sleep) or **30-min nap** (after 6 h sleep) **before 1:00 PM**. | Uses Whoop sleep and `nap` start/end timestamps. |
| Deload signals | Scheduled deload every **4–6 weeks** (or drop volume **40–50% in week 4**) regardless of recovery score. Acute trigger: RHR up, sleep worse, HRV down for days (or `3+` consecutive Red recoveries). | Joins the existing key-lift-drop trigger. |

### Last meal, training & journal checks (shared across all modes)
| Check | Rule | Note |
|---|---|---|
| Last meal to sleep | Stop eating **3–4 hours** before bed (**6 hours** is ideal). | **Warn if `< 3 h`** before sleep onset; show an optimal badge at `4–6 h` and track the trend. |
| Carbs late | Keep most carbohydrate in daylight hours; a large carb dose right before bed can dull the night growth-hormone pulse. | Show the carbs of the last meal next to the gap. |
| Alcohol | Finish at least **3 h** before bed. | Flag when alcohol is logged inside 3 h. |
| Hard training cutoff | Best done in the **morning**; if trained later, finish hard sessions **2–3 h** before bed. | Uses session end time; warn if `< 2 h` before sleep onset. |
| Pre-bed protein | A slow protein before bed is optional (about 40 g). | A tip only, never a flag. |

**Built as part of the Whoop integration (not before):**
- **Meal timestamps:** Record the time a meal was eaten (either store the time a meal is ticked, or give each meal a usual time with an "ate at" override; ticking late the next morning must not count as the eating time).
- **Journal question addition:** Add a daily caffeine check-in item (`≤ 100 mg and finished before 12:00 PM`) to the existing app journal.

---

## Layer 3: Goal-Specific Modes (Manual Focus Overrides)
The user can manually toggle between **General Health** (default), **Maximizing VO2 Max**, **Maximizing HRV**, and **Reducing RHR** at any time (with an optional 90-day seasonal prompt). Activating a specialized mode applies the following overrides on top of General Health:

### Mode A: `Maximizing VO2 Max`
* **One-Time True Max HR Calibration:** Prompt a **1-mile time trial** (sprint the first 400 m all-out, then push the remaining 1,200 m as fast as possible; capture peak HR around minutes 4–5) to replace the inaccurate `220 − age` estimate.
* **Weekly Zone 4–5 Target (`50 min/week`):** Track **50 minutes/week above 85% max HR**, split across **3 structured interval sessions** (rotating formats such as `8×200 m` / 90 s rest, `4×800 m` / 3 min rest, `2×1 mile` / 5 min rest, or Norwegian `4×4` at 90–95% max HR with 3 min at ~70% between).
* **VO2 Max Limiter Test & Retest (`Every 8–12 weeks`):** Run a **10K keeping HR under `180 − age`** (or track lab/watch trend):
  * *Finish `> 60 min`:* **Aerobic power** is the limiter $\rightarrow$ keep **80% easy / 20% hard** split.
  * *Finish `< 60 min`, but fade on intervals / `< 10 min` hard efforts:* **Anaerobic battery** is the limiter $\rightarrow$ override weekly split to **60% easy / 30% anaerobic intervals / 10% aerobic power**.
  * *Top-end speed bottleneck:* **Processing power** is the limiter $\rightarrow$ override weekly split to **75% aerobic power / 15% anaerobic battery / 10% pure 20–30 s sprints**.
* **Weekly Cardio Ceiling (`7 h/week`):** Cap total weekly cardio at **7 hours/week** so high-volume aerobic work does not erode muscle mass or hormone levels.

### Mode B: `Maximizing HRV`
* **Weekly Zone 3–5 Long Endurance Protocol (Gray-Zone Exemption):** Replace standard Zone 2 long-run limits with **1 weekly long endurance session of 1.5–3 hours in Zone 3–5** (ramping gradually from `1.5×` $\rightarrow$ `2×` $\rightarrow$ `3×` normal easy session length). Suppress the gray-zone warning on this specific session.
* **4-Day Post-Endurance Rebound Tracker:**
  * *Day 1 (Morning after long session):* Expect elevated daytime stress, choppy sleep stress, and a ~35–50% drop in HRV (confirms adequate stimulus).
  * *Day 2 (Easy Zone 1–2 flush, ~50 min):* Expect stress trending down while remaining slightly choppy (if completely flat, flag that the long session was too easy).
  * *Days 3–4 (2 cardio-rest days):* Expect a flat stress curve and HRV rebounding above baseline to set new PRs.
  * *Max 2 cardio-rest days:* Warn if no aerobic stimulus occurs by Day 3 after a standard long session (prevents the 48–72 h plasma volume drop).

### Mode C: `Reducing RHR`
* **Step-Adjusted Easy Cardio Duration:** Dynamically scale required Zone 1–2 session duration (kept strictly at **110–130 bpm**) using Whoop cycle step counts:
  * `< 5,000 steps/day` $\rightarrow$ **40 min** easy cardio
  * `~5,000 steps/day` $\rightarrow$ **25 min** easy cardio
  * `> 10,000 steps/day` $\rightarrow$ **0 min** (skip standalone easy cardio on normal easy days; still add **+30 min** Zone 2 on the secondary weekly easy day)
* **Strict Caffeine Cutoff Check:** Activate active flagging on the journal's caffeine log—warn if daily intake exceeds **100 mg** or occurs after **12:00 PM**.
* **3-Week Microcycle Override:** Switch from the 4-week deload cycle to a 3-week progression: **Week 1** baseline $\rightarrow$ **Week 2** `+10%` duration across endurance, HIIT, and Zone 2 $\rightarrow$ **Week 3** `-50%` volume deload (Zone 2 only) $\rightarrow$ **Week 4** reset using Week 2 as the new baseline.

---

## Deliberately left out
- **Bloodwork & supplement rules.** Handled separately in the lab/supplement tracker (no ferritin, B12, folate, taurine, omega-3, or magnesium rules inside this integration).
- **Sleep stage percentages and 90-minute cycle tracking.** Tracker stage data is rough, and chasing it causes orthosomnia. Total sleep, timing, naps, and HRV/RHR trends are sufficient.
- **Standalone daily readiness obsession.** Single-day scores are only evaluated in context (e.g., overriding false-positive Red days caused by a late meal vs. 3+ consecutive Red days).
- **Generic 10,000-step daily goals.** Steps are only used as an input in *Reducing RHR* mode to scale easy cardio duration.
- **Non-trackable lifestyle protocols.** Mattress cooling (13°C), blackout blinds, 1–2 Hz delta audio, morning sunlight/10,000-lux lamp, breathwork protocols (Wim Hof / 4-7-8 / box breathing), sauna, and sports massages remain off-app habits.

## Open questions for when this is built
- **Sync method:** Whoop API v2 (OAuth 2.0, `/v2/cycle`, `/v2/recovery`, `/v2/activity/sleep`, `/v2/activity/workout`, `/v2/user/measurement/body`—supports up to 10 members in Sandbox without approval; note that API v2 returns session/cycle aggregates rather than per-second HR time series) vs. manual CSV export import. Because the app runs in LiveContainer without a backend server, a periodic CSV export import is simpler and avoids storing a `client_secret` on-device.
- **Initial history window:** Import at least **28 days (4 weeks)** of history on first load so the 2–4 week HRV/RHR baseline and 4–6 week deload counter populate immediately.